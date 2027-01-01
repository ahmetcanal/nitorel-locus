#!/usr/bin/env python3
"""Checks the Locus Night theme files without touching the desktop."""
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[1]
THEME = tomllib.loads((ROOT/"theme.toml").read_text(encoding="utf-8"))

class ThemeTests(unittest.TestCase):
    def test_palette_matches_colors_toml(self):
        # Omarchy 4.7 reads theme.toml, older releases read colors.toml.
        colors = tomllib.loads((ROOT/"colors.toml").read_text(encoding="utf-8"))
        self.assertEqual(colors.pop("mode"), THEME["theme"]["mode"])
        self.assertEqual(THEME["colors"], colors)

    def test_widgets_use_shipped_fonts(self):
        for section in ("desktop", "lock"):
            for widget in THEME[section]["widgets"]:
                with self.subTest(section=section, widget=widget["id"]):
                    self.assertTrue((ROOT/"fonts"/widget["font"]).is_file())
        self.assertTrue((ROOT/"fonts/OFL.txt").is_file())

    def test_font_is_the_launcher_font(self):
        launcher = ROOT/"shell/com.nitorel.locus/assets/fonts/outfit-medium.ttf"
        self.assertEqual((ROOT/"fonts/outfit-medium.ttf").read_bytes(), launcher.read_bytes())

    def test_bar_stays_with_the_user(self):
        # Nitorel Island only works on a bottom bar the user placed there.
        self.assertNotIn("bar", THEME)
        self.assertNotIn("dock", THEME)

    def test_lock_screen_does_not_show_music(self):
        self.assertNotIn("playing", [w["id"] for w in THEME["lock"]["widgets"]])

    def test_omarchy_accepts_theme_if_present(self):
        unpack = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy"))/"bin/omarchy-theme-unpack"
        if not unpack.is_file():
            self.skipTest("Needs Omarchy 4.7")
        with tempfile.TemporaryDirectory() as home:
            env = dict(os.environ, HOME=home, OMARCHY_PATH=str(unpack.parents[1]),
                       PATH=f"{unpack.parent}:{os.environ['PATH']}")
            result = subprocess.run([str(unpack), "--check", str(ROOT)], env=env,
                                    capture_output=True, text=True, timeout=60)
        self.assertEqual((result.returncode, result.stderr), (0, ""))

if __name__ == "__main__":
    unittest.main()
