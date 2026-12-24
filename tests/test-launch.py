import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

LAUNCH = Path(__file__).resolve().parents[1] / "bridge/locus-launch"


class LaunchTests(unittest.TestCase):

    def command(self, installed, *args):
        with tempfile.TemporaryDirectory() as folder:
            for name in installed:
                path = Path(folder) / name
                path.write_text("#!/bin/sh\n")
                path.chmod(0o755)
            result = subprocess.run(
                [sys.executable, str(LAUNCH), *args, "--dry-run"],
                env={**os.environ, "PATH": folder},
                capture_output=True, text=True, check=True,
            )
            command = json.loads(result.stdout)
            return [Path(command[0]).name, *command[1:]]

    def test_native_app_wins(self):
        self.assertEqual(
            self.command(["nitorel", "nitorel-surf"], "marks"),
            ["nitorel", "--open", "marks"],
        )

    def test_web_fallback(self):
        self.assertEqual(
            self.command(["nitorel-surf"], "marks"),
            ["nitorel-surf", "https://marks.nitorel.com/app"],
        )

    def test_context_keeps_web_route(self):
        self.assertEqual(
            self.command(["nitorel", "nitorel-surf"], "day", "--context"),
            ["nitorel-surf", "https://day.nitorel.com/today"],
        )

    def test_context_plain_window(self):
        self.assertEqual(
            self.command(["nitorel"], "nitorel", "--context"), ["nitorel"]
        )


if __name__ == "__main__":
    unittest.main()
