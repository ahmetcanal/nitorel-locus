import tomllib
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]

with (root / "colors.toml").open("rb") as f:
    colors = tomllib.load(f)

reference = (
    Path.home()
    / ".config/omarchy/themes/bellerophon/colors.toml"
)

with reference.open("rb") as f:
    expected = tomllib.load(f)

assert set(colors) == set(expected), "Schema mismatch"
assert colors["mode"] == "dark"

for key, value in colors.items():
    if key != "mode":
        assert re.fullmatch(r"#[0-9A-Fa-f]{6}", value), key

print("PASS: Omarchy v4 reference schema")
print("PASS: Valid TOML and HEX colors")
print(f"PASS: {len(colors)-1} color tokens")

def luminance(hex_color):
    rgb = [
        int(hex_color[i:i+2], 16) / 255
        for i in (1, 3, 5)
    ]
    rgb = [
        c / 12.92 if c <= 0.04045
        else ((c + 0.055) / 1.055) ** 2.4
        for c in rgb
    ]
    return sum(
        c * w for c, w in
        zip(rgb, (0.2126, 0.7152, 0.0722))
    )

failed = []

for bg in ("background", "lighter_background", "selection"):
    for fg in ("foreground", "dark_foreground", "accent"):
        a, b = sorted([
            luminance(colors[bg]),
            luminance(colors[fg])
        ])
        ratio = (b + 0.05) / (a + 0.05)
        status = "PASS" if ratio >= 4.5 else "FAIL"
        print(f"{status}: {fg}/{bg}: {ratio:.2f}:1")
        if ratio < 4.5:
            failed.append((fg, bg))

assert not failed, f"Contrast failures: {failed}"
print("PASS: All tested text contrast pairs")
