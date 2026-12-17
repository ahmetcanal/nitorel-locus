import cairo
import math
import random
import tomllib
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
W, H = 3840, 2160

with (ROOT / "colors.toml").open("rb") as f:
    P = tomllib.load(f)

def rgb(key):
    h = P[key].lstrip("#")
    return tuple(int(h[i:i+2], 16)/255 for i in (0,2,4))

def ink(ctx, key, alpha=1):
    ctx.set_source_rgba(*rgb(key), alpha)

def circle(ctx, x, y, r, key, alpha=1, width=1):
    ink(ctx, key, alpha)
    ctx.set_line_width(width)
    ctx.arc(x, y, r, 0, math.tau)
    ctx.stroke()

def dot(ctx, x, y, r, key, alpha=1):
    ink(ctx, key, alpha)
    ctx.arc(x, y, r, 0, math.tau)
    ctx.fill()

def base():
    surface = cairo.ImageSurface(cairo.FORMAT_RGB24, W, H)
    ctx = cairo.Context(surface)

    gradient = cairo.RadialGradient(
        W*.62, H*.47, 0,
        W*.62, H*.47, W*.72
    )
    gradient.add_color_stop_rgb(0, *rgb("lighter_background"))
    gradient.add_color_stop_rgb(1, *rgb("darker_background"))

    ctx.set_source(gradient)
    ctx.paint()

    rng = random.Random(808)

    for _ in range(3500):
        dot(ctx, rng.uniform(0,W), rng.uniform(0,H),
            rng.uniform(.4,1.2), "foreground", .045)

    return surface, ctx

def origin(ctx):
    x,y = W*.63,H*.48

    for i in range(28):
        circle(ctx,x,y,70+i*28,
               "accent",.08+i*.003,1.4)

    for i in range(12):
        a = i*math.tau/12
        dot(ctx,x+650*math.cos(a),
            y+650*math.sin(a),4,"yellow",.65)

    dot(ctx,x,y,18,"yellow",.95)
    circle(ctx,x,y,42,"yellow",.55,2)

def relation(ctx):
    rng = random.Random(2026)
    points = []

    for i in range(75):
        a = rng.uniform(0,math.tau)
        r = rng.uniform(80,850)
        points.append((
            W*.62+math.cos(a)*r*1.3,
            H*.5+math.sin(a)*r*.8
        ))

    for i,(x,y) in enumerate(points):
        for xx,yy in points[i+1:]:
            d = math.hypot(xx-x,yy-y)
            if d < 290:
                ink(ctx,"accent",.32*(1-d/290))
                ctx.set_line_width(1.5)
                ctx.move_to(x,y)
                ctx.line_to(xx,yy)
                ctx.stroke()

        dot(ctx,x,y,rng.uniform(2,6),
            ["accent","cyan","yellow"][i%3],.75)

def structure(ctx):
    x,y = W*.63,H*.48

    for i in range(24):
        s = 70+i*30
        ctx.save()
        ctx.translate(x,y)
        ctx.rotate(math.pi/4+i*.009)
        ink(ctx,"foreground",.06+i*.004)
        ctx.set_line_width(1.5)
        ctx.rectangle(-s,-s,s*2,s*2)
        ctx.stroke()
        ctx.restore()

    circle(ctx,x,y,28,"yellow",.8,2)

def emergence(ctx):
    for i in range(72):
        ink(ctx,["accent","cyan","yellow"][i%3],.12)
        ctx.set_line_width(1.5)

        for j in range(1001):
            t = j*math.tau/1000
            r = 620+140*math.sin(5*t+i*.06)
            x = W*.62+r*math.cos(t+i*.015)
            y = H*.5+r*.72*math.sin(t)

            if j == 0:
                ctx.move_to(x,y)
            else:
                ctx.line_to(x,y)

        ctx.stroke()

def silence(ctx):
    for i in range(36):
        ink(ctx,"cyan",.035+i*.001)
        ctx.set_line_width(1.5)
        ctx.move_to(0,H*.68+i*13)
        ctx.curve_to(
            W*.32,H*.64+i*9,
            W*.68,H*.76+i*6,
            W,H*.66+i*13
        )
        ctx.stroke()

    dot(ctx,W*.68,H*.37,5,"yellow",.8)

ART = {
    "01-origin": origin,
    "02-relation": relation,
    "03-structure": structure,
    "04-emergence": emergence,
    "05-silence": silence,
}

with tempfile.TemporaryDirectory() as tmp:
    for name, draw in ART.items():
        surface, ctx = base()
        draw(ctx)

        png = Path(tmp) / f"{name}.png"
        output = ROOT / "backgrounds" / f"{name}.webp"

        surface.write_to_png(str(png))

        subprocess.run([
            "magick", str(png),
            "-strip", "-quality", "94",
            str(output)
        ], check=True)

        print(f"CREATED: {output.name}")
