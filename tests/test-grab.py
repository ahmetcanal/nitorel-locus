import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

# Each fake tool logs its call and answers from files in $QA.
PASTE = """#!/usr/bin/env python3
import os, sys
from pathlib import Path
name = "primary" if "--primary" in sys.argv else "clipboard"
text, types = (Path(os.environ["QA"]) / f"{name}{s}" for s in ("", ".types"))
if not text.exists():
    sys.exit(1)
if "--list-types" in sys.argv:
    print(types.read_text() if types.exists() else "text/plain")
else:
    sys.stdout.write(text.read_text())
"""
COPY = '#!/bin/sh\ncat > "$QA/copied"\n'
NOTIFY = '#!/usr/bin/env python3\nimport json, os, sys\n' \
    'open(os.environ["QA"] + "/notes", "a").write(json.dumps(sys.argv[-2:]) + "\\n")\n'
SECRET = '#!/bin/sh\n[ -f "$QA/session" ] && cat "$QA/session"\nexit 0\n'
MCP = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
qa = Path(os.environ["QA"])
with (qa / "saves").open("a") as log:
    log.write(json.dumps([sys.argv[1], json.load(sys.stdin)]) + "\\n")
reply = json.loads((qa / "reply").read_text())
print(json.dumps(reply))
sys.exit(reply["state"] != "saved")
"""


class GrabTests(unittest.TestCase):

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.qa = Path(folder.name)
        for name in ("bin", "bridge"):
            (self.qa / name).mkdir()
        for name in ("locus-grab", "locus-auth"):
            shutil.copy(ROOT / "bridge" / name, self.qa / "bridge" / name)
        for path, body in {
            "bin/wl-paste": PASTE, "bin/wl-copy": COPY, "bin/notify-send": NOTIFY,
            "bin/secret-tool": SECRET, "bridge/locus-mcp": MCP,
        }.items():
            (self.qa / path).write_text(body)
            (self.qa / path).chmod(0o755)
        self.put("session", '{"sub": "qa-user"}')
        self.reply("saved")

    def put(self, name, text):
        (self.qa / name).write_text(text)

    def reply(self, state, **extra):
        self.put("reply", json.dumps({"state": state, **extra}))

    def lines(self, name):
        path = self.qa / name
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def grab(self):
        return subprocess.run(
            [sys.executable, str(self.qa / "bridge/locus-grab")], timeout=30,
            capture_output=True, text=True,
            env={**os.environ, "QA": str(self.qa), "XDG_RUNTIME_DIR": str(self.qa),
                 "PATH": f"{self.qa / 'bin'}:{os.environ['PATH']}"}).returncode

    def test_link_goes_to_marks(self):
        self.put("primary", " https://example.com/a?b=1 \n")
        self.assertEqual(self.grab(), 0)
        [[command, payload]] = self.lines("saves")
        self.assertEqual((command, payload["url"], payload["subject"]),
                         ("save-mark", "https://example.com/a?b=1", "qa-user"))
        self.assertRegex(payload["operation_id"], r"^[A-Za-z0-9_.:-]{16,128}$")
        self.assertEqual(self.lines("notes"), [["Saved to Marks", "https://example.com/a?b=1"]])

    def test_everything_else_goes_to_dump(self):
        for text in ("Süt al", "see https://example.com", "https://a.com\nhttps://b.com",
                     "file:///etc/passwd", "https://", "http://[bad", "https://me:pw@example.com"):
            with self.subTest(text):
                self.put("primary", text)
                self.assertEqual(self.grab(), 0)
                command, payload = self.lines("saves")[-1]
                self.assertEqual((command, payload["text"]), ("capture", text))

    def test_invisible_characters_do_not_hide_a_link(self):
        # Selected in a chat, a link brings the object mark of the copy button beside it.
        for text in ("https://example.com/locus-test\n\ufffc\n", "\u200b https://a.com/b\ufeff \u2060"):
            with self.subTest(ascii(text)):
                self.put("primary", text)
                self.assertEqual(self.grab(), 0)
                command, payload = self.lines("saves")[-1]
                self.assertEqual(command, "save-mark")
                self.assertRegex(payload["url"], r"^https://[a-z./-]+$")
        self.put("primary", "a \ufffcb 👩\u200d💻")
        self.assertEqual(self.grab(), 0)
        self.assertEqual(self.lines("saves")[-1][1]["text"], "a b 👩\u200d💻")
        self.put("primary", "\ufffc\n")
        self.assertEqual(self.grab(), 1)

    def test_selection_wins_over_clipboard(self):
        self.put("clipboard", "copied")
        self.assertEqual(self.grab(), 0)
        self.put("primary", "selected")
        self.assertEqual(self.grab(), 0)
        self.assertEqual([p["text"] for _, p in self.lines("saves")], ["copied", "selected"])

    def test_password_manager_copy_is_never_sent(self):
        self.put("clipboard", "hunter2")
        self.put("clipboard.types", "text/plain\nx-kde-passwordManagerHint")
        self.assertEqual(self.grab(), 1)
        self.assertEqual(self.lines("saves"), [])
        self.assertNotIn("hunter2", json.dumps(self.lines("notes")))

    def test_nothing_selected(self):
        self.assertEqual(self.grab(), 1)
        self.assertEqual(self.lines("notes"), [["Not saved", "Select some text or a link first."]])

    def test_failure_is_reported_and_keeps_the_text(self):
        self.put("primary", "keep me")
        for state, words in (("offline", "No connection."), ("error", "not confirmed"),
                             ("reauth_required", "Sign in again")):
            with self.subTest(state):
                self.reply(state)
                self.assertEqual(self.grab(), 1)
                title, body = self.lines("notes")[-1]
                self.assertEqual(title, "Not saved")
                self.assertIn(words, body)
                self.assertEqual((self.qa / "copied").read_text(), "keep me")

    def test_long_text_and_missing_account_are_not_sent(self):
        self.put("primary", "x" * 2001)
        self.assertEqual(self.grab(), 1)
        self.assertEqual(len((self.qa / "copied").read_text()), 2001)
        (self.qa / "session").unlink()
        self.put("primary", "short")
        self.assertEqual(self.grab(), 1)
        self.assertIn("Sign in first", self.lines("notes")[-1][1])
        self.assertEqual(self.lines("saves"), [])

    def test_retry_reuses_the_operation_and_repeat_press_saves_once(self):
        self.put("primary", "once")
        self.reply("offline")
        self.grab()
        self.reply("saved")
        self.assertEqual(self.grab(), 0)
        self.assertEqual(self.grab(), 0)
        saves = self.lines("saves")
        self.assertEqual(len(saves), 2)
        self.assertEqual(saves[0], saves[1])
        # Later the same text is a new note.
        state = self.qa / "nitorel-locus-grab.json"
        self.assertNotIn("once", state.read_text())
        state.write_text(json.dumps({**json.loads(state.read_text()), "saved_at": 1}))
        self.grab()
        saves = self.lines("saves")
        self.assertEqual(len(saves), 3)
        self.assertNotEqual(saves[2][1]["operation_id"], saves[0][1]["operation_id"])

    def test_preview_is_short_and_escaped(self):
        self.put("primary", "<b>bold</b>\n" + "x" * 200)
        self.assertEqual(self.grab(), 0)
        [[_, body]] = self.lines("notes")
        self.assertTrue(body.startswith("&lt;b&gt;bold&lt;/b&gt; x"))
        self.assertTrue(body.endswith("…"))


if __name__ == "__main__":
    unittest.main()
