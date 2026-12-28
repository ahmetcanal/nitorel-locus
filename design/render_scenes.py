#!/usr/bin/env python3
"""Render the Locus living wallpapers from the painted masters.

For every scene this writes
  backgrounds/<scene>.webp         3840x2160 still, identical to loop frame 0
  backgrounds/loops/<scene>.mp4    3840x2160 seamless loop, played by Omarchy
  shell/.../assets/scenes/<scene>.webp   thumbnail used by Settings

All motion is a function of whole turns of one phase, so the last frame leads
straight back into the first. Encoding follows Omarchy's loop rules: H.264, one
keyframe, no B-frames, BT.709 tags.

Requires: numpy, opencv-python-headless, ffmpeg.
Usage: render_scenes.py [scene ...] [--height 2160] [--out DIR] [--frames N,N]
"""
import argparse
from concurrent.futures import ProcessPoolExecutor
import math
import multiprocessing
import os
from pathlib import Path
import subprocess

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
MASTERS = ROOT / "design/masters"
THUMBS = ROOT / "shell/com.nitorel.locus/assets/scenes"
FPS, SECONDS = 30, 12
FRAMES = FPS * SECONDS
TAU = math.tau

# Geometry is in fractions of the frame height, x measured from the left.
SCENES = {
    "06-synapse": dict(
        orb=(1.152, .51, .50, .013), wave=(1.152, .51, .21, 2), pulse=.75,
        dust=170, tint=(1.0, .80, .58)),
    "07-archive": dict(
        orb=(1.10, .46, .56, .010), wave=(1.05, .62, .30, 1), pulse=.40,
        water=.835, shafts=(1.02, -.12, .085), dust=210, tint=(1.0, .86, .68)),
    "08-genesis": dict(
        orb=(.886, .495, .50, .006), spin=(.886, .495, .46, 2.1),
        wave=(.886, .495, .24, 2), pulse=.60, dust=230, tint=(1.0, .78, .52)),
    "09-confluence": dict(
        bob=[(1.152, .49, .27, .34, 0.0, .0050), (.795, .33, .13, .15, 1.7, .0075),
             (1.462, .22, .19, .20, 3.0, .0065), (1.62, .66, .19, .26, 4.4, .0060),
             (.76, .87, .30, .19, 5.3, .0050), (.645, .56, .11, .10, 2.6, .0080)],
        sway=.0035, wave=(1.152, .49, .27, 2), pulse=.65, dust=190,
        tint=(.74, .90, 1.0)),
    "10-deep-focus": dict(
        bob=[(1.172, .465, .17, .40, 0.0, .0070)], wave=(1.172, .50, .20, 1),
        pulse=.55, water=.73, dry=(1.172, .845, .20), shafts=(.86, -.18, .10), dust=200,
        tint=(1.0, .86, .70)),
}


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Scene:
    def __init__(self, name, height):
        self.cfg = cfg = SCENES[name]
        self.h, self.w = h, w = height, height * 16 // 9
        rng = np.random.default_rng(sum(map(ord, name)))
        master = cv2.imread(str(MASTERS / f"{name}.webp"))[:, :, ::-1]
        img = cv2.resize(master.astype(np.float32) / 255, (w, h),
                         interpolation=cv2.INTER_LANCZOS4)
        # Recover the micro-contrast lost by resampling; skip near-black noise.
        s = h / 2160
        luma = img.mean(2)
        detail = img - cv2.GaussianBlur(img, (0, 0), 1.6 * s)
        img = np.clip(img + detail * (.75 * smoothstep(.10, .32, luma))[..., None], 0, 1)

        self.y, self.x = np.mgrid[0:h, 0:w].astype(np.float32) / h
        # Emissive map: bright, saturated paint is what glows.
        sat = img.max(2) - img.min(2)
        glow = smoothstep(.16, .62, sat) * smoothstep(.22, .70, img.max(2))
        self.glow = cv2.GaussianBlur(glow, (0, 0), 2.2 * s)
        small = cv2.resize(img * glow[..., None], (w // 8, h // 8), interpolation=cv2.INTER_AREA)
        bloom = (cv2.GaussianBlur(small, (0, 0), h / 8 * .012) * .6 +
                 cv2.GaussianBlur(small, (0, 0), h / 8 * .045) * .9)
        self.bloom = cv2.resize(bloom, (w, h), interpolation=cv2.INTER_CUBIC)
        self.img = img

        # Wave phase: distance from the source, bent by smooth noise so the
        # light travels along the structure instead of drawing clean rings.
        cx, cy, length, self.turns = cfg["wave"]
        noise = cv2.resize(rng.standard_normal((9, 16)).astype(np.float32), (w, h),
                           interpolation=cv2.INTER_CUBIC)
        self.wave = (np.hypot(self.x - cx, self.y - cy) / length * TAU + noise * 1.3).astype(np.float32)

        # Displacement = a*sin(phase) + b*cos(phase), sampled in frame heights.
        zero = lambda: np.zeros((h, w), np.float32)
        self.sx, self.cx_, self.sy, self.cy_ = zero(), zero(), zero(), zero()
        if "orb" in cfg:
            ox, oy, r, amp = cfg["orb"]
            q = np.clip(1 - ((self.x - ox) ** 2 + (self.y - oy) ** 2) / (r * 1.12) ** 2, 0, 1)
            depth = q * q * (3 - 2 * q)
            self.sx += amp * depth
            self.cy_ += amp * .42 * depth
        if "spin" in cfg:
            ox, oy, r, deg = cfg["spin"]
            dx, dy = self.x - ox, self.y - oy
            d = np.hypot(dx, dy) / r
            # Core and shell turn against each other.
            angle = math.radians(deg) * (smoothstep(.35, .85, d) * (1 - smoothstep(1.05, 1.75, d))
                                         - .9 * (1 - smoothstep(.22, .62, d)))
            self.sx += -dy * angle
            self.sy += dx * angle
        for bx, by, rx, ry, phase, amp in cfg.get("bob", ()):
            d = np.sqrt(((self.x - bx) / rx) ** 2 + ((self.y - by) / ry) ** 2)
            m = amp * (1 - smoothstep(.80, 1.75, d))
            self.sy += m * math.cos(phase)
            self.cy_ += m * math.sin(phase)
        self.sway = None
        if "sway" in cfg:
            m = cv2.GaussianBlur(glow, (0, 0), h * .02)
            self.sway = cfg["sway"] * np.clip(m * 2.2, 0, 1)
        self.water = None
        if "water" in cfg:
            top = cfg["water"]
            # Perspective: ripples lengthen and grow toward the viewer.
            depth = np.clip((self.y - top) / (1 - top), 0, 1)
            self.water = (smoothstep(.02, .35, depth) * (.25 + .75 * depth)).astype(np.float32)
            if "dry" in cfg:
                # The crystal hangs above the water; only its reflection ripples.
                ox, bottom, half = cfg["dry"]
                self.water *= 1 - ((1 - smoothstep(half * .85, half * 1.15, np.abs(self.x - ox))) *
                                   (1 - smoothstep(bottom - .012, bottom + .012, self.y)))
            self.ripple = (TAU * 9 * np.log1p(depth * 2.4)).astype(np.float32)
        self.shaft = None
        if "shafts" in cfg:
            ox, oy, gain = cfg["shafts"]
            self.theta = np.arctan2(self.x - ox, self.y - oy).astype(np.float32)
            reach = 1 - smoothstep(.15, 1.05, self.y)
            cone = np.exp(-(self.theta / .62) ** 2)
            self.shaft = (gain * reach * cone).astype(np.float32)

        self.grain = (rng.random((h, w, 1), np.float32) + rng.random((h, w, 1), np.float32) - 1) * .9 / 255
        n = cfg["dust"]
        self.dust = dict(
            x=rng.uniform(-.02, 1.8, n), y=rng.uniform(-.05, 1.05, n),
            # One drift path per loop, faded at both ends.
            vx=rng.uniform(-.045, .045, n), vy=rng.uniform(-.085, -.015, n),
            phase=rng.random(n), life=rng.integers(1, 3, n),
            size=(.0007 + .0010 * rng.random(n) + .0055 * rng.random(n) ** 9),
            gain=rng.uniform(.16, .62, n))
        focus = cfg.get("orb") or cfg["bob"][0]
        near = rng.random(n) < .6
        self.dust["x"][near] = (focus[0] + rng.normal(0, .34, n))[near]

    def particles(self, out, t):
        d, h, w = self.dust, self.h, self.w
        tint = np.array(self.cfg["tint"], np.float32)
        for i in range(len(d["x"])):
            age = (d["phase"][i] + t * d["life"][i]) % 1
            alpha = math.sin(math.pi * age) ** 1.4 * d["gain"][i]
            alpha *= .78 + .22 * math.sin(TAU * (3 * age + d["phase"][i]))
            sigma = max(.75, d["size"][i] * h)
            # Out-of-focus motes are large, so they must also be faint.
            alpha *= min(1, (.0021 * h / sigma) ** 1.25)
            px = (d["x"][i] + d["vx"][i] * (age - .5) + .006 * math.sin(TAU * age + i)) * h
            py = (d["y"][i] + d["vy"][i] * (age - .5)) * h
            r = int(sigma * 3.2) + 2
            x0, y0 = int(px) - r, int(py) - r
            xa, xb, ya, yb = max(0, x0), min(w, x0 + 2*r), max(0, y0), min(h, y0 + 2*r)
            if xa >= xb or ya >= yb:
                continue
            gx = np.exp(-((np.arange(xa, xb) - px) / sigma) ** 2 / 2)
            gy = np.exp(-((np.arange(ya, yb) - py) / sigma) ** 2 / 2)
            sprite = (np.outer(gy, gx) * alpha).astype(np.float32)[..., None] * tint
            region = out[ya:yb, xa:xb]
            region += sprite * (1 - np.clip(region, 0, 1))

    def frame(self, index):
        t = index / FRAMES
        p = TAU * t
        h = self.h
        sin, cos = math.sin(p), math.cos(p)
        dx = self.sx * sin + self.cx_ * cos
        dy = self.sy * sin + self.cy_ * cos
        if self.sway is not None:
            dx += self.sway * np.sin(self.y * 17 - 2 * p)
            dy += self.sway * np.sin(self.x * 13 + self.y * 5 - 2 * p)
        if self.water is not None:
            dx += self.water * (.0042 * np.sin(self.ripple - 3 * p + self.x * 5) +
                                .0024 * np.sin(self.ripple * 1.9 + 4 * p - self.x * 9))
            dy += self.water * .0016 * np.sin(self.ripple * 1.3 - 2 * p + self.x * 14)
        # Slow camera drift inside a small overscan.
        zoom = 1.012
        ax = self.w / h / 2
        mx = ((self.x - ax) / zoom + ax - dx + .0024 * sin) * h
        my = ((self.y - .5) / zoom + .5 - dy + .0016 * cos) * h
        warp = lambda a, mode: cv2.remap(a, mx, my, mode, borderMode=cv2.BORDER_REFLECT_101)
        out = warp(self.img, cv2.INTER_CUBIC)
        glow = warp(self.glow, cv2.INTER_LINEAR)
        bloom = warp(self.bloom, cv2.INTER_LINEAR)

        w1 = .5 + .5 * np.sin(self.wave - self.turns * p)
        w1 = w1 * w1 * (3 - 2 * w1)
        breath = .5 + .5 * math.sin(p + .8)
        gain = self.cfg["pulse"]
        out *= (1 + glow * gain * (w1 - .38))[..., None]
        out += bloom * (gain * (.10 + .34 * w1 + .10 * breath))[..., None]
        if self.shaft is not None:
            th = self.theta
            beams = (.5 + .26 * np.sin(th * 23 + p) + .16 * np.sin(th * 41 - 2 * p + 1.3)
                     + .10 * np.sin(th * 67 + 3 * p + 4))
            out += (self.shaft * np.clip(beams, 0, 1) ** 1.6)[..., None] * np.array([.62, .80, 1], np.float32)
        self.particles(out, t)
        # Soft shoulder keeps the glowing cores from clipping to flat white.
        knee = .82
        over = np.maximum(out - knee, 0)
        out = np.minimum(out, knee) + (1 - knee) * (1 - np.exp(-over / (1 - knee)))
        return np.clip((out + self.grain) * 255 + .5, 0, 255).astype(np.uint8)


_scene = None


def _init(name, height):
    global _scene
    cv2.setNumThreads(1)
    _scene = Scene(name, height)


def _frame(index):
    return _scene.frame(index).tobytes()


def write_image(path, rgb, quality):
    path.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(path), rgb[:, :, ::-1], [cv2.IMWRITE_WEBP_QUALITY, quality])


def render(name, height, out, only, workers):
    w = height * 16 // 9
    if only:
        scene = Scene(name, height)
        for i in only:
            write_image(out / f"{name}-{i:03d}.webp", scene.frame(i), 92)
        return
    target = out / "loops" / f"{name}.mp4"
    target.parent.mkdir(parents=True, exist_ok=True)
    ffmpeg = subprocess.Popen([
        "ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
        "-s", f"{w}x{height}", "-r", str(FPS), "-i", "-", "-an",
        "-vf", "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p",
        "-c:v", "libx264", "-preset", "slow", "-crf", "21", "-profile:v", "high",
        "-bf", "0", "-g", str(FRAMES), "-keyint_min", str(FRAMES), "-sc_threshold", "0",
        "-x264-params", "aq-mode=3:aq-strength=0.9:deblock=-1,-1", "-maxrate", "24M", "-bufsize", "48M",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-color_range", "tv",
        "-movflags", "+faststart", str(target)], stdin=subprocess.PIPE)
    # OpenCV's threads do not survive a fork, so later scenes would hang.
    with ProcessPoolExecutor(workers, multiprocessing.get_context("spawn"),
                             initializer=_init, initargs=(name, height)) as pool:
        # Bounded batches: a 4K frame is 25 MB.
        for start in range(0, FRAMES, workers * 2):
            batch = range(start, min(FRAMES, start + workers * 2))
            for i, raw in zip(batch, pool.map(_frame, batch)):
                if i == 0:
                    first = np.frombuffer(raw, np.uint8).reshape(height, w, 3)
                    write_image(out / f"{name}.webp", first, 93)
                    if out == ROOT / "backgrounds":
                        write_image(THUMBS / f"{name}.webp",
                                    cv2.resize(first, (640, 360), interpolation=cv2.INTER_AREA), 86)
                ffmpeg.stdin.write(raw)
    ffmpeg.stdin.close()
    if ffmpeg.wait():
        raise SystemExit(f"ffmpeg failed for {name}")
    print(f"{name}: {target.stat().st_size / 1e6:.1f} MB", flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("scenes", nargs="*", metavar="scene")
    p.add_argument("--height", type=int, default=2160)
    p.add_argument("--out", type=Path, default=ROOT / "backgrounds")
    p.add_argument("--frames", help="write only these frames as stills, e.g. 0,90")
    p.add_argument("--workers", type=int, default=max(1, min(4, os.cpu_count() or 1)))
    a = p.parse_args()
    if unknown := set(a.scenes) - set(SCENES):
        p.error("unknown scene: " + ", ".join(sorted(unknown)))
    only = [int(n) for n in a.frames.split(",")] if a.frames else None
    for name in a.scenes or SCENES:
        render(name, a.height, a.out.resolve(), only, a.workers)


if __name__ == "__main__":
    main()
