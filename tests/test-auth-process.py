import json
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

WORKER = r'''
import json
import os
import runpy
import sys
import time
from pathlib import Path

root = Path(sys.argv[1])
mode = sys.argv[2]
state = Path(os.environ["QA_STATE"])
events = state.parent / "events"

auth = runpy.run_path(str(root / "bridge/locus-auth"))
g = auth["main"].__globals__

def load():
    return json.loads(state.read_text())

def save(value):
    temp = state.with_suffix(".tmp")
    temp.write_text(json.dumps(value))
    os.replace(temp, state)

def request(path, data=None, token=None, form=False):
    if path == "token":
        with events.open("a") as f:
            f.write("rotation\n")

        if mode == "crash":
            (state.parent / "rotation-started").touch()
            time.sleep(120)

        time.sleep(0.3)

        return {
            "access_token": "new-access",
            "refresh_token": "new-refresh",
            "expires_in": 3600
        }

    if path == "userinfo":
        return {"sub": "qa-user"}

    raise AssertionError("Unexpected request")

g.update({
    "load": load,
    "save": save,
    "request": request
})

try:
    if mode == "mcp":
        mcp = runpy.run_path(str(root / "bridge/locus-mcp"))
        mg = mcp["execute"].__globals__
        mg["AUTH"] = dict(g)

        def rpc(token, method, params):
            assert token == "new-access"
            assert not load().get("verification_pending")
            return {"state": "verified"}

        mg["rpc"] = rpc

        result = mcp["execute"](
            "tools/list", {},
            expected_subject="qa-user"
        )
        print(json.dumps(result))
    else:
        sys.argv = ["locus-auth", "status"]
        auth["main"]()

except auth["ReauthRequired"]:
    print(json.dumps({"state": "reauth_required"}))
    sys.exit(2)
'''


class ProcessTests(unittest.TestCase):

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)

        self.directory = Path(self.temp.name)
        self.state = self.directory / "session.json"
        self.events = self.directory / "events"

        self.state.write_text(json.dumps({
            "client_id": "qa-client",
            "access_token": "old-access",
            "refresh_token": "old-refresh",
            "expires_at": 0,
            "sub": "qa-user"
        }))

        self.env = {
            **os.environ,
            "XDG_RUNTIME_DIR": self.temp.name,
            "QA_STATE": str(self.state)
        }

    def start(self, mode):
        process = subprocess.Popen(
            [sys.executable, "-c", WORKER, str(ROOT), mode],
            env=self.env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True
        )
        self.addCleanup(self.cleanup_process, process)
        return process

    def cleanup_process(self, process):
        if process.poll() is None:
            process.kill()
        process.communicate(timeout=10)

    def result(self, process):
        stdout, stderr = process.communicate(timeout=20)
        self.assertEqual(stderr, "")
        return process.returncode, json.loads(stdout)

    def rotations(self):
        return self.events.read_text().splitlines()

    def test_concurrent_auth_and_mcp(self):
        processes = [
            self.start(mode)
            for mode in ("status", "mcp") * 3
        ]

        for process in processes:
            code, result = self.result(process)
            self.assertEqual(code, 0)
            self.assertEqual(result["state"], "verified")

        self.assertEqual(self.rotations(), ["rotation"])

        value = json.loads(self.state.read_text())
        self.assertEqual(value["refresh_token"], "new-refresh")
        self.assertEqual(value["sub"], "qa-user")
        self.assertNotIn("refresh_pending", value)
        self.assertNotIn("verification_pending", value)

    def test_sigkill_during_rotation(self):
        process = self.start("crash")
        marker = self.directory / "rotation-started"
        deadline = time.monotonic() + 10

        while not marker.exists():
            if time.monotonic() >= deadline:
                self.fail("Rotation did not start")
            time.sleep(0.05)

        pending = json.loads(self.state.read_text())
        self.assertTrue(pending["refresh_pending"])
        self.assertTrue(pending["reauth_required"])

        process.kill()
        process.communicate(timeout=10)

        self.assertEqual(process.returncode, -signal.SIGKILL)

        for mode in ("status", "mcp"):
            code, result = self.result(self.start(mode))
            self.assertEqual(code, 2)
            self.assertEqual(result["state"], "reauth_required")

        self.assertEqual(self.rotations(), ["rotation"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
