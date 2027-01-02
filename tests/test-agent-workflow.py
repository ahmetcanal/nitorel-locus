from contextlib import closing
import tempfile, unittest, sqlite3, sys
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bridge/agents"))
from workflow import Workflow
from task_queue import Conflict, Invalid

D={"text":"sample draft","limitations":["draft only"],"evidence":["sample source"]}
R={**D,"decision":"pass"}
class WorkflowTests(unittest.TestCase):
    def setUp(self):
        self.t=tempfile.TemporaryDirectory();self.p=Path(self.t.name)/"a.sqlite";self.w=Workflow(self.p)
    def tearDown(self):self.t.cleanup()
    def create(self,command="Hermes araştır",key="flow-0001"):return self.w.submit(command,key)
    def produce(self):
        a=self.create();c=self.w.claim(a["id"],"sage","producer")
        return self.w.finish(a["id"],c["lease_token"],D)
    def test_handoff_restart(self):
        a=self.produce();self.assertEqual(a["state"],"review_queued")
        w=Workflow(self.p);b=w.claim(a["id"],"sentinel","reviewer")
        self.assertEqual(b["draft"],D);r=w.finish(a["id"],b["lease_token"],R)
        self.assertEqual(r["state"],"draft_ready");self.assertFalse(r["live_verified"])
        self.assertNotIn("lease_token",w.get(a["id"]))
        self.assertEqual([e["event"] for e in w.events(a["id"])],["submitted","produce_claimed","producer_finished","review_claimed","review_finished"])
    def test_idempotent(self):
        self.assertEqual(self.create()["id"],self.create()["id"])
        with self.assertRaises(Conflict):self.create("içerik hazırla")
    def test_restricted(self):
        for command in ("içerik yayınlasana","devam","denetle","bunu kaydet"):
            with self.assertRaises(Invalid):self.create(command)
    def test_wrong_role(self):
        a=self.create()
        with self.assertRaises(Conflict):self.w.claim(a["id"],"sentinel","reviewer")
    def test_same_worker_rejected(self):
        a=self.produce()
        with self.assertRaises(Conflict):self.w.claim(a["id"],"sentinel","producer")
    def test_review_fail(self):
        a=self.produce();b=self.w.claim(a["id"],"sentinel","reviewer")
        self.assertEqual(self.w.finish(a["id"],b["lease_token"],{**R,"decision":"fail"})["state"],"review_failed")
    def test_review_blocked(self):
        a=self.produce();b=self.w.claim(a["id"],"sentinel","reviewer")
        self.assertEqual(self.w.finish(a["id"],b["lease_token"],{**R,"decision":"blocked"})["state"],"blocked")
    def test_cancel_late_result(self):
        a=self.create();b=self.w.claim(a["id"],"sage","producer")
        self.w.cancel(a["id"],b["revision"])
        with self.assertRaises(Conflict):self.w.finish(a["id"],b["lease_token"],D)
    def test_expire(self):
        a=self.create();b=self.w.claim(a["id"],"sage","producer")
        with closing(sqlite3.connect(self.p)) as c, c:c.execute("UPDATE workflows SET lease_until=0")
        self.assertEqual(self.w.get(a["id"])["state"],"interrupted")
        with self.assertRaises(Conflict):self.w.finish(a["id"],b["lease_token"],D)
    def test_expiry_persists_after_rejected_finish(self):
        a=self.create();b=self.w.claim(a["id"],"sage","producer")
        with closing(sqlite3.connect(self.p)) as c, c:c.execute("UPDATE workflows SET lease_until=0")
        with self.assertRaises(Conflict):self.w.finish(a["id"],b["lease_token"],D)
        with closing(sqlite3.connect(self.p)) as c, c:
            self.assertEqual(c.execute("SELECT state FROM workflows WHERE id=?",(a["id"],)).fetchone()[0],"interrupted")
            self.assertEqual(c.execute("SELECT event FROM workflow_events ORDER BY seq DESC LIMIT 1").fetchone()[0],"lease_expired")
    def test_no_fake_approve(self):
        a=self.create();b=self.w.claim(a["id"],"sage","producer")
        with self.assertRaises(Invalid):self.w.finish(a["id"],b["lease_token"],{**D,"permission":"approved"})
    def test_claim_exclusivity(self):
        a=self.create()
        def take(i):
            try:self.w.claim(a["id"],"sage",f"worker-{i}");return 1
            except Conflict:return 0
        with ThreadPoolExecutor(max_workers=8) as ex:self.assertEqual(sum(ex.map(take,range(8))),1)
if __name__=="__main__":unittest.main()
