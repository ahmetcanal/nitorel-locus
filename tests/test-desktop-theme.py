#!/usr/bin/env python3
"""Offline tests using a fake Omarchy theme switcher."""
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib
import unittest

ROOT=Path(__file__).resolve().parents[1]
BRIDGE=ROOT/"bridge/locus-desktop-theme"

class DesktopThemeTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.home=Path(self.temp.name)
        self.current=self.home/".local/state/omarchy/current/theme.name"
        self.current.parent.mkdir(parents=True)
        self.current.write_text("tokyo-night\n")
        b=self.home/"bin"
        b.mkdir()
        command=b/"omarchy"
        command.write_text("""#!/bin/sh
[ "$1" = theme ] || exit 3
if [ "$2" = set ]; then
    [ "$OMARCHY_THEME_SKIP_BACKGROUND" = 1 ] || exit 3
    printf '%s\\n' "$3" > "$HOME/.local/state/omarchy/current/theme.name"
    rm -rf "$HOME/.local/state/omarchy/current/theme"
    if [ -f "$HOME/force-scale" ]; then
        printf '4' > "$HOME/fake-scale"
    fi
elif [ "$2" = bg ] && [ "$3" = set ]; then
    ln -sfn "$4" "$HOME/.local/state/omarchy/current/background"
else
    exit 3
fi
""")
        command.chmod(0o755)
        (self.home/"fake-scale").write_text("1")
        hyprctl=b/"hyprctl"
        hyprctl.write_text("""#!/bin/sh
if [ "$1" = monitors ]; then
    printf '[{"name":"eDP-1","width":1920,"height":1080,"refreshRate":144,"scale":%s,"x":0,"y":0,"transform":0}]\\n' "$(cat "$HOME/fake-scale")"
elif [ "$1" = reload ]; then
    printf '1' > "$HOME/fake-scale"
else
    exit 3
fi
""")
        hyprctl.chmod(0o755)
        self.env=dict(os.environ, HOME=str(self.home), XDG_STATE_HOME=str(self.home/".local/state"),
                      PATH=str(b)+":/usr/bin:/bin")
    def tearDown(self):
        self.temp.cleanup()
    def run_bridge(self,*args,ok=True):
        p=subprocess.run(["python3",str(BRIDGE),*args],env=self.env,capture_output=True,text=True)
        self.assertEqual(p.returncode==0,ok,p.stdout+p.stderr)
        return p.stdout
    def test_light_dark_restore(self):
        self.run_bridge("apply","light","#79C9A1")
        theme=self.home/".config/omarchy/themes/nitorel-locus-light/colors.toml"
        data=tomllib.loads(theme.read_text())
        self.assertEqual(data["mode"],"light")
        self.assertEqual(data["accent"],"#79C9A1")
        self.assertGreater(len(data),23)
        self.assertEqual(self.current.read_text().strip(),"nitorel-locus-light")
        self.run_bridge("apply","dark","#82AFFF")
        self.assertEqual(self.current.read_text().strip(),"nitorel-locus-dark")
        self.run_bridge("restore")
        self.assertEqual(self.current.read_text().strip(),"tokyo-night")
    def test_wallpaper_survives_theme_replacement(self):
        current=self.current.parent
        image=current/"theme/backgrounds/original.webp"
        image.parent.mkdir(parents=True)
        image.write_bytes(b"original wallpaper")
        (current/"background").symlink_to(image)
        self.run_bridge("apply","light","#79C9A1")
        resolved=(current/"background").resolve(strict=True)
        self.assertEqual(resolved.read_bytes(),b"original wallpaper")
        self.assertIn("wallpapers",resolved.parts)

    def test_existing_monitor_profile_restored(self):
        profile=self.home/".config/hypr/hyprmoncfg-monitors.lua"
        profile.parent.mkdir(parents=True)
        profile.write_text("-- existing profile, not modified")
        (self.home/"force-scale").touch()
        self.run_bridge("apply","dark","#79C9A1")
        self.assertEqual((self.home/"fake-scale").read_text(),"1")
        self.assertEqual(profile.read_text(),"-- existing profile, not modified")

    def test_invalid_color(self):
        self.run_bridge("apply","light","not-hex",ok=False)
        self.assertEqual(self.current.read_text().strip(),"tokyo-night")
    def test_no_overwrite(self):
        folder=self.home/".config/omarchy/themes/nitorel-locus-light"
        folder.mkdir(parents=True)
        p=folder/"colors.toml"
        p.write_text("user owned")
        self.run_bridge("apply","light","#79C9A1",ok=False)
        self.assertEqual(p.read_text(),"user owned")
    def test_palette_no_write(self):
        data=tomllib.loads(self.run_bridge("palette","dark","#123ABC"))
        self.assertEqual(data["accent"],"#123ABC")
        self.assertFalse((self.home/".config/omarchy/themes").exists())
if __name__=="__main__":
    unittest.main()
