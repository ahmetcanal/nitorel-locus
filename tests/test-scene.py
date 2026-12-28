#!/usr/bin/env python3
"""Offline tests for living wallpapers, using a fake Omarchy."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]

class SceneTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.home = Path(self.temp.name).resolve() / "home"
        self.root = Path(self.temp.name).resolve() / "app"
        shutil.copytree(REPO / "bridge", self.root / "bridge")
        self.ids = [s["id"] for s in json.loads((REPO / "bridge/scenes.json").read_text())]
        (self.root / "backgrounds/loops").mkdir(parents=True)
        for name in self.ids:
            (self.root / f"backgrounds/{name}.webp").write_bytes(b"still " + name.encode())
            (self.root / f"backgrounds/loops/{name}.mp4").write_bytes(b"loop")
        self.link = self.home / ".local/state/omarchy/current/background"
        self.link.parent.mkdir(parents=True)
        (self.link.parent / "theme.name").write_text("tokyo-night\n")
        self.own = self.home / "Pictures/my wall.png"
        self.own.parent.mkdir()
        self.own.write_bytes(b"mine")
        self.link.symlink_to(self.own)
        fake = self.home / "bin/omarchy"
        fake.parent.mkdir()
        # The real shell repoints the link after the command has returned.
        fake.write_text("""#!/bin/sh
[ -f "$HOME/reject" ] && exit 1
case "$1 $2 $3" in
"theme bg set") (sleep 0.3; ln -sfn "$4" "$HOME/.local/state/omarchy/current/background") >/dev/null 2>&1 & ;;
"theme set "*) printf '%s\\n' "$3" > "$HOME/.local/state/omarchy/current/theme.name" ;;
*) exit 3 ;;
esac
""")
        fake.chmod(0o755)
        self.env = dict(os.environ, HOME=str(self.home),
                        XDG_STATE_HOME=str(self.home / ".local/state"),
                        PATH=f"{fake.parent}:/usr/bin:/bin")

    def tearDown(self):
        self.temp.cleanup()

    def run_bridge(self, *args, tool="locus-scene", ok=True):
        p = subprocess.run(["python3", str(self.root / "bridge" / tool), *args],
                           env=self.env, capture_output=True, text=True)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return p.stdout

    def state(self):
        return json.loads(self.run_bridge("list"))

    def test_live_still_restore(self):
        self.assertEqual(self.state()["current"], "")
        self.run_bridge("apply", "06-synapse", "live")
        s = self.state()
        self.assertEqual((s["current"], s["motion"], s["restorable"]), ("06-synapse", "live", True))
        self.run_bridge("apply", "08-genesis", "still")
        s = self.state()
        self.assertEqual((s["current"], s["motion"]), ("08-genesis", "still"))
        # The first non-Locus wallpaper is kept across scene changes.
        self.run_bridge("restore")
        self.assertEqual(self.link.resolve(), self.own)
        self.assertFalse(self.state()["restorable"])

    def test_rejects(self):
        self.run_bridge("apply", "../secret", ok=False)
        (self.root / "backgrounds/loops/06-synapse.mp4").unlink()
        self.run_bridge("apply", "06-synapse", "live", ok=False)
        (self.home / "reject").touch()
        self.run_bridge("apply", "07-archive", ok=False)
        self.assertEqual(self.link.resolve(), self.own)

    def test_user_file_with_scene_name_is_not_ours(self):
        mine = self.own.with_name("06-synapse.webp")
        mine.write_bytes(b"mine too")
        self.link.unlink()
        self.link.symlink_to(mine)
        self.assertEqual(self.state()["current"], "")

    def test_theme_seeding_links_loops_and_upgrades_old_stills(self):
        folder = self.home / ".config/omarchy/backgrounds/nitorel-locus-dark"
        folder.mkdir(parents=True)
        shutil.copy(REPO / "design/masters/06-synapse.webp", folder)
        (folder / "07-archive.webp").write_bytes(b"user picture")
        self.run_bridge("apply", "dark", "#79C9A1", tool="locus-desktop-theme")
        self.assertEqual((folder / "06-synapse.webp").read_bytes(), b"still 06-synapse")
        self.assertTrue((folder / "loops/06-synapse.mp4").is_file())
        self.assertEqual((folder / "07-archive.webp").read_bytes(), b"user picture")
        self.assertFalse((folder / "loops/07-archive.mp4").exists())

    def test_every_scene_ships_complete(self):
        source = (REPO / "bridge/locus-desktop-theme").read_text()
        for name in self.ids:
            for path in (f"backgrounds/{name}.webp", f"backgrounds/loops/{name}.mp4",
                         f"shell/com.nitorel.locus/assets/scenes/{name}.webp"):
                self.assertTrue((REPO / path).is_file(), path)
            old = hashlib.sha256((REPO / f"design/masters/{name}.webp").read_bytes()).hexdigest()
            self.assertIn(old, source)

if __name__ == "__main__":
    unittest.main()
