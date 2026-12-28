import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

CONTEXT = Path(__file__).resolve().parents[1] / "workspace/locus-context"

HYPRCTL = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
state = Path(os.environ["QA"])
args = sys.argv[1:]
if args[0] == "dispatch":
    with (state / "log").open("a") as log:
        log.write("hyprctl " + args[1] + "\\n")
elif args[0] == "monitors":
    print(json.dumps([{"name": "QA-1", "focused": True,
                       "activeWorkspace": {"id": int(os.environ["QA_WS"])}}]))
elif args[0] == "activeworkspace":
    print(json.dumps({"id": int(os.environ["QA_WS"]), "monitor": "QA-1"}))
else:
    print((state / "clients").read_text())
"""


class ContextTests(unittest.TestCase):

    def run_context(self, space, slot, clients):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "bin").mkdir()
            log = root / "log"
            tools = {"hyprctl": HYPRCTL}
            for name in ("nitorel", "nitorel-surf", "notify-send"):
                tools[name] = f'#!/bin/sh\necho "{name} $*" >> "{log}"\n'
            for name, body in tools.items():
                path = root / "bin" / name
                path.write_text(body)
                path.chmod(0o755)
            state = root / "omarchy/monitors"
            state.mkdir(parents=True)
            (state / "workspaces").write_text("1\tQA-1\n")
            (root / "clients").write_text(json.dumps(clients))
            subprocess.run(
                ["bash", str(CONTEXT), space], check=True, timeout=20,
                capture_output=True, text=True,
                env={**os.environ, "QA": folder, "QA_WS": str(10 + slot),
                     "XDG_STATE_HOME": folder,
                     "PATH": f"{root / 'bin'}:{os.environ['PATH']}"},
            )
            # The app is started detached; wait for it to write its line.
            for _ in range(50):
                if any(line.startswith("nitorel")
                       for line in log.read_text().splitlines()):
                    break
                subprocess.run(["sleep", "0.05"])
            return log.read_text().splitlines()

    def client(self, workspace):
        return {"class": "nitorel", "mapped": True, "address": "0xabc1",
                "workspace": {"id": workspace}}

    def test_window_comes_along(self):
        log = self.run_context("personal", 10, [self.client(12)])
        self.assertIn("nitorel --open day", log)
        move = next(line for line in log if "window.move" in line)
        self.assertIn('workspace = "20"', move)
        self.assertIn('window = "address:0xabc1"', move)
        self.assertLess(log.index(move), log.index("nitorel --open day"))

    def test_window_already_here(self):
        log = self.run_context("review", 9, [self.client(19)])
        self.assertIn("nitorel --open habit", log)
        self.assertFalse(any("window.move" in line for line in log))

    def test_app_not_running(self):
        log = self.run_context("inbox", 5, [])
        self.assertIn("nitorel --open dump", log)
        self.assertFalse(any("window.move" in line for line in log))


if __name__ == "__main__":
    unittest.main()
