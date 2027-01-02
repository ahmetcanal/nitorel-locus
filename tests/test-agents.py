import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "bridge/agents"))
from task_queue import Queue, Conflict

class AgentsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.state = Path(self.tmp.name)
        self.env = {**os.environ, "XDG_STATE_HOME": str(self.state)}

    def tearDown(self):
        self.tmp.cleanup()

    def call(self, method, data=None, ok=True):
        p = subprocess.run([sys.executable, str(ROOT / "bridge/locus-agents"), method],
                           input=json.dumps(data or {}), env=self.env,
                           text=True, capture_output=True, timeout=15)
        out = json.loads(p.stdout)
        self.assertEqual(out["ok"], ok, out)
        self.assertEqual(p.returncode, 0 if ok else 2)
        return out["result"] if ok else out["error"]

    def submit(self, command="İçerik hazırla", key="test-request-001"):
        return self.call("submit", {"command": command, "client_request_id": key})

    def test_submit_preview_restart(self):
        t = self.submit()
        self.assertEqual(t["status"], "queued")
        p = self.call("preview-next")
        self.assertEqual(p["id"], t["id"])
        self.assertEqual(p["status"], "preview_ready")
        self.assertFalse(p["result"]["live_verified"])
        self.assertEqual(self.call("list")[0]["id"], t["id"])
        self.assertEqual([e["event"] for e in self.call("events", {"task_id": t["id"]})],
                         ["submitted", "claimed", "finished"])
        self.assertEqual(self.call("preview-next"), None)

    def test_idempotent(self):
        self.assertEqual(self.submit()["id"], self.submit()["id"])
        self.assertEqual(len(self.call("list")), 1)
        self.assertEqual(self.call("submit", {"command": "different", "client_request_id": "test-request-001"}, ok=False), "conflict")

    def test_approval_is_not_execution(self):
        t = self.submit("bunu yayınla")
        self.assertEqual(t["status"], "awaiting_approval")
        self.assertIsNone(self.call("preview-next"))
        a = self.call("approve", {"task_id": t["id"], "revision": t["revision"], "approval_id": "local-approval-001"})
        self.assertEqual(a["status"], "blocked")
        self.assertIsNone(self.call("preview-next"))

    def test_external_inflection_hints(self):
        for i, command in enumerate(("içerik yayınlasana","gönderir misin","müşteriye mesaj yolla","dosyayı silsene","paylaşsana")):
            with self.subTest(command=command):
                t = self.submit(command, f"external-hint-{i:03}")
                self.assertEqual(t["status"], "awaiting_approval")
        self.assertIsNone(self.call("preview-next"))
        self.assertEqual(self.submit("gönderi hazırla")["status"], "queued")

    def test_workflow_preview_queue(self):
        a = self.call("workflow-submit", {"command": "Hermes araştır", "client_request_id": "workflow-test-001"})
        self.assertEqual(a["state"], "produce_queued")
        self.assertFalse(a["live_verified"])
        self.assertEqual(self.call("workflow-list")[0]["id"], a["id"])
        self.assertEqual(self.call("workflow-get", {"workflow_id": a["id"]})["producer"], "sage")
        self.assertEqual(self.call("workflow-events", {"workflow_id": a["id"]})[0]["event"], "submitted")
        self.assertEqual(self.call("workflow-cancel", {"workflow_id": a["id"], "revision": a["revision"]})["state"], "cancelled")
    def test_workflow_context_and_external_rejected(self):
        self.assertEqual(self.call("workflow-submit", {"command": "Hermes araştır", "client_request_id": "workflow-invalid-001", "context": {"project_verified": True}}, ok=False), "invalid_request")
        self.assertEqual(self.call("workflow-submit", {"command": "içerik yayınlasana", "client_request_id": "workflow-invalid-002"}, ok=False), "invalid_request")
        self.assertEqual(self.call("workflow-list"), [])
    def test_cancel_and_stale_revision(self):
        t = self.submit()
        c = self.call("cancel", {"task_id": t["id"], "revision": t["revision"]})
        self.assertEqual(c["status"], "cancelled")
        self.assertEqual(self.call("cancel", {"task_id": t["id"], "revision": t["revision"]}, ok=False), "conflict")
        self.assertIsNone(self.call("preview-next"))

    def test_unverified_context_rejected(self):
        self.assertEqual(self.call("submit", {"command": "devam", "client_request_id": "bad-context-001", "context": {"project_verified": True}}, ok=False), "invalid_request")
        self.assertEqual(self.submit("devam")["status"], "blocked")

    def test_payload_is_not_shell(self):
        path = self.state / "must-not-exist"
        t = self.submit(f"İçerik hazırla $(touch {path})")
        self.assertIn("$(touch", t["command"])
        self.call("preview-next")
        self.assertFalse(path.exists())

    def test_credentials_not_echoed(self):
        self.assertEqual(self.call("submit", {"command": "api_key: abcdefghijklmnop", "client_request_id": "secret-test-001"}, ok=False), "invalid_request")
        self.assertEqual(self.call("list"), [])

    def test_private_state(self):
        self.call("health")
        db = self.state / "nitorel-locus/agents/queue.sqlite3"
        self.assertEqual(db.stat().st_mode & 0o777, 0o600)
        self.assertEqual(db.parent.stat().st_mode & 0o777, 0o700)

    def test_expired_claim_retry(self):
        t = self.submit()
        db = self.state / "nitorel-locus/agents/queue.sqlite3"
        q = Queue(db)
        c = q.claim("test")
        self.assertEqual(c["id"], t["id"])
        conn = sqlite3.connect(db)
        try:
            conn.execute("UPDATE tasks SET lease_until=0 WHERE id=?", (t["id"],))
            conn.commit()
        finally:
            conn.close()
        i = self.call("get", {"task_id": t["id"]})
        self.assertEqual(i["status"], "interrupted")
        self.assertIsNone(self.call("preview-next"))
        self.assertEqual(self.call("retry", {"task_id": i["id"], "revision": i["revision"]})["status"], "queued")
        self.assertEqual(self.call("preview-next")["status"], "preview_ready")
        with self.assertRaises(Conflict):
            q.finish(c["id"], c["lease_token"], "preview_ready", {})

    def test_health_no_model_invocation(self):
        self.assertEqual(self.call("health")["mode"], "preview_only")

    def test_catalog_panel_has_no_launch_target(self):
        p = subprocess.run([sys.executable, str(ROOT / "bridge/locus-catalog")],
                           text=True, capture_output=True, check=True)
        a = next(x for x in json.loads(p.stdout) if x["id"] == "agents-panel")
        self.assertEqual(a["action"], "agents-panel")
        self.assertFalse(a["links"])
        self.assertEqual(a["command"], "")

if __name__ == "__main__":
    unittest.main()
