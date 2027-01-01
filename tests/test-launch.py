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

    def test_web_request_uses_default_browser(self):
        self.assertEqual(
            self.command(["nitorel", "nitorel-surf", "xdg-open"], "day", "--web"),
            ["xdg-open", "https://day.nitorel.com/today"],
        )

    def test_research_opens_its_own_page(self):
        url = "https://marks.nitorel.com/app?view=research"
        self.assertEqual(self.command(["nitorel-surf"], "marks-research"), ["nitorel-surf", url])
        self.assertEqual(
            self.command(["nitorel", "xdg-open"], "marks-research", "--web"), ["xdg-open", url])

    def test_default_browser_without_nitorel_or_surf(self):
        for app in json.loads((LAUNCH.parent / "applications.json").read_text()):
            if app["id"] == "surf":
                continue
            page = app["argv"][1] if len(app["argv"]) == 2 else "https://nitorel.com/profil"
            self.assertEqual(self.command(["xdg-open"], app["id"]), ["xdg-open", page])

    def test_missing_app_is_said_out_loud(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "log"
            notify = Path(folder) / "notify-send"
            notify.write_text(f'#!/bin/sh\necho "$*" >> "{log}"\n')
            notify.chmod(0o755)
            for args, said in ((["surf", "--dry-run"], False), (["surf"], True)):
                result = subprocess.run(
                    [sys.executable, str(LAUNCH), *args], env={**os.environ, "PATH": folder},
                    capture_output=True, text=True)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(log.exists(), said)
            self.assertIn("Nitorel Surf is not installed", log.read_text())

    def test_catalog_offers_both_buttons_for_research(self):
        catalog = json.loads(subprocess.run(
            [sys.executable, str(LAUNCH.with_name("locus-catalog"))],
            capture_output=True, text=True, check=True).stdout)
        entries = {entry["id"]: entry for entry in catalog}
        self.assertTrue(entries["marks-research"]["links"])
        self.assertFalse(entries["surf"]["links"])

    def test_no_web_route_when_native_app_is_installed(self):
        for app in json.loads((LAUNCH.parent / "applications.json").read_text()):
            command = self.command(["nitorel", "nitorel-surf"], app["id"])
            self.assertFalse(any("://" in part for part in command), command)
            if app["id"] != "surf":
                self.assertEqual(command[0], "nitorel")


if __name__ == "__main__":
    unittest.main()
