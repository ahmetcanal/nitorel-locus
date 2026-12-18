import fcntl
import runpy
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUTH = runpy.run_path(str(ROOT / "bridge/locus-auth"))
acquire = AUTH["acquire_auth_lock"]
AuthBusy = AUTH["AuthBusy"]


class LockTests(unittest.TestCase):

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        path = Path(directory.name) / "auth.lock"

        self.first = path.open("w")
        self.second = path.open("w")

        self.addCleanup(self.first.close)
        self.addCleanup(self.second.close)

    def test_uncontended_lock(self):
        acquire(self.first, timeout=0)

    def test_busy_nonblocking(self):
        acquire(self.first)
        started = time.monotonic()

        with self.assertRaises(AuthBusy):
            acquire(self.second, timeout=0)

        self.assertLess(time.monotonic() - started, 0.5)

    def test_bounded_wait(self):
        acquire(self.first)
        started = time.monotonic()

        with self.assertRaises(AuthBusy):
            acquire(self.second, timeout=0.3)

        elapsed = time.monotonic() - started
        self.assertGreaterEqual(elapsed, 0.3)
        self.assertLess(elapsed, 1.5)

    def test_lock_released(self):
        acquire(self.first)
        fcntl.flock(self.first, fcntl.LOCK_UN)
        acquire(self.second, timeout=0)


if __name__ == "__main__":
    unittest.main()
