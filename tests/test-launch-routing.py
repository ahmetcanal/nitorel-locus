import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "bridge/locus-launch"


class RoutingTests(unittest.TestCase):
    def run_route(self, module, installed):
        with tempfile.TemporaryDirectory() as directory:
            for binary in installed:
                path = Path(directory) / binary
                path.write_text("#!/bin/sh\nexit 0\n")
                path.chmod(0o755)
            result = subprocess.run(
                [sys.executable, str(SCRIPT), module, "--dry-run"],
                env={**os.environ, "PATH": directory},
                capture_output=True, text=True,
            )
            if not result.returncode:
                command = json.loads(result.stdout)
                return [Path(command[0]).name, *command[1:]]
            return None

    def test_native_wins(self):
        for app, key in {
            "nitorel": "profil", "dump": "dump", "marks": "marks",
            "marks-save": "marks", "marks-writing": "marks-writing",
            "day": "day", "day-panel": "day", "habit": "habit",
            "habit-panel": "habit", "knowledge-search": "profil",
        }.items():
            with self.subTest(app=app):
                self.assertEqual(self.run_route(app, ["nitorel", "nitorel-surf", "xdg-open"]),
                                 ["nitorel", "--app", key])

    def test_fallback(self):
        self.assertEqual(self.run_route("marks-writing", ["nitorel-surf", "xdg-open"]),
                         ["nitorel-surf", "https://marks.nitorel.com/app?view=folio"])
        self.assertEqual(self.run_route("nitorel", ["xdg-open"]),
                         ["xdg-open", "https://nitorel.com/profil"])
        self.assertEqual(self.run_route("habit", ["xdg-open"]),
                         ["xdg-open", "https://habit.nitorel.com/habit/app"])

    def test_surf_is_independent(self):
        self.assertEqual(self.run_route("surf", ["nitorel", "nitorel-surf"]), ["nitorel-surf"])
        self.assertIsNone(self.run_route("surf", ["nitorel"]))

    def test_reject_unknown_or_no_browser(self):
        self.assertIsNone(self.run_route("https://example.com", ["nitorel", "xdg-open"]))
        self.assertIsNone(self.run_route("dump", []))


if __name__ == "__main__":
    unittest.main()
