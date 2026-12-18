import os
import runpy
import stat
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
AUTH = runpy.run_path(str(ROOT / "bridge/locus-auth"))


class BarrierTests(unittest.TestCase):

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)

        env = patch.dict(os.environ, {
            "XDG_STATE_HOME": directory.name
        })
        env.start()
        self.addCleanup(env.stop)

        self.path = AUTH["security_barrier_path"]()

    def test_initial_state(self):
        self.assertFalse(AUTH["security_barrier_active"]())

    def test_persistence(self):
        AUTH["set_security_barrier"]()

        fresh = runpy.run_path(
            str(ROOT / "bridge/locus-auth")
        )
        self.assertTrue(fresh["security_barrier_active"]())

    def test_permissions(self):
        AUTH["set_security_barrier"]()

        self.assertEqual(
            stat.S_IMODE(self.path.stat().st_mode), 0o600
        )
        self.assertEqual(
            stat.S_IMODE(self.path.parent.stat().st_mode), 0o700
        )

    def test_no_credentials(self):
        AUTH["set_security_barrier"]()
        self.assertEqual(
            self.path.read_bytes(), b"reauth_required"
        )

    def test_idempotent_cleanup(self):
        AUTH["set_security_barrier"]()
        AUTH["clear_security_barrier"]()
        AUTH["clear_security_barrier"]()
        self.assertFalse(AUTH["security_barrier_active"]())

    def test_symlink_rejected(self):
        self.path.parent.mkdir(mode=0o700, parents=True)

        target = self.path.parent / "protected"
        target.write_text("unchanged")
        self.path.symlink_to(target)

        with self.assertRaises(OSError):
            AUTH["set_security_barrier"]()

        self.assertEqual(target.read_text(), "unchanged")

    def test_unsafe_directory_rejected(self):
        self.path.parent.mkdir(mode=0o755, parents=True)
        self.path.parent.chmod(0o755)

        with self.assertRaises(RuntimeError):
            AUTH["set_security_barrier"]()

        self.assertFalse(self.path.exists())


if __name__ == "__main__":
    unittest.main()
