"""Draws the glow textures in media/glow/ (original art, standard library only).

Usage: python tools/make_glow_textures.py
White RGB everywhere, the shape lives in alpha, so tinting never leaves dark fringes.
A little noise before rounding hides banding in the soft falloffs.
"""
import math
import os
import random
import struct

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "media", "glow")
exp, sin, cos, pi = math.exp, math.sin, math.cos, math.pi


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def gauss(x, s):
    return exp(-0.5 * (x / s) ** 2)


def box(x, y, half, r):
    """Signed distance to a rounded square (negative inside)."""
    qx, qy = abs(x) - half + r, abs(y) - half + r
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r


def edge(x, y, w, h, margin=4):
    """Fades to nothing before the texture border, so nothing ever clips."""
    return smooth(0, margin * 2, w / 2 - abs(x)) * smooth(0, margin * 2, h / 2 - abs(y))


# x, y are pixels from the centre, y pointing down. --------------------------------

def halo(x, y):  # icon = middle half of the texture; hollow, so it never fogs the art
    d = box(x, y, 32, 8)
    a = 0.72 * exp(-d / 6.0) + 0.28 * exp(-d / 13.0) if d > 0 else exp(d / 2.6)
    return a * smooth(31, 12, d) * edge(x, y, 128, 128)


# rim, rimmask, iconmask, wash: icon = the middle 112 px, 8 px margin
def rim(x, y):
    d = box(x, y, 56, 9) + 2.4
    return gauss(d, 1.9) + 0.22 * exp(-abs(d) / 5.0) * smooth(7.5, 2, d)


def rimmask(x, y):
    d = box(x, y, 56, 9) + 2.4
    a = gauss(d, 3.4) + 0.46 * (exp(d / 10.0) if d < 0 else exp(-d / 3.6))
    return min(1.0, a) * smooth(10, 5, d)


def crest(x, y):  # a rim lit from above: bright on top, gone at the bottom
    v = (y + 56) / 112
    return min(1.0, 1.15 * rimmask(x, y)) * (0.10 + 0.90 * max(0.0, 1 - max(0.0, v)) ** 1.8)


def iconmask(x, y):
    return smooth(1.0, -3.0, box(x, y, 56, 9))


def wash(x, y):  # light spilling in over one edge of the icon
    v = (y + 56) / 112
    return max(0.0, 1 - v) ** 2.4 * (0.75 + 0.25 * cos(x / 56 * pi / 2)) * iconmask(x, y)


def moon(x, y):  # comet of light around the centre: soft head, long fading tail
    a = (math.atan2(-y, x) - 0.75 * pi) % (2 * pi)  # head at the top left, runs clockwise
    tail = exp(-a / 0.80) * smooth(0, 0.10, a) if a < pi else 0
    lead = gauss(2 * pi - a, 0.13) if a > pi else 0
    join = max(tail, lead, gauss(min(a, 2 * pi - a), 0.16))
    echo = 0.30 * gauss(a - pi, 0.42)  # faint answer on the far side
    return min(1.0, join + echo) * smooth(62, 54, math.hypot(x, y))


def sheen(x, y):  # polished-metal light band, one broad and one thin line
    u = x * cos(0.42) + y * sin(0.42)
    return (gauss(u, 9) * 0.85 + gauss(u + 21, 2.6) * 0.35) * edge(x, y, 128, 128, 8)


SHAFTS = [(-0.47, 0.045, 0.45), (-0.27, 0.075, 0.85), (-0.07, 0.038, 0.60), (0.08, 0.085, 1.0),
          (0.30, 0.045, 0.55), (0.45, 0.065, 0.65)]


def rays(x, y):  # uneven shafts fanning down from a point just above the top edge
    px, py = x, y + 74
    r, a = math.hypot(px, py), math.atan2(px, py)
    s = sum(k * gauss(a - c, w) for c, w, k in SHAFTS) + 0.14 * gauss(a, 0.30)
    return min(1.0, s) * smooth(12, 40, r) * smooth(118, 36, r) ** 1.3 * edge(x, y, 128, 128, 6)


def shaft(x, y):  # the single column of light that arrives first
    v = (y + 64) / 128
    w = 9 + 9 * v
    return (0.7 * gauss(x, w) + 0.3 * gauss(x, w * 0.35)) * smooth(0, 0.35, v) * smooth(1, 0.72, v)


def flash(x, y):
    r = math.hypot(x, y)
    return (0.55 * gauss(r, 9) + 0.45 * gauss(r, 21)) * smooth(62, 40, r)


def ring(x, y):
    d = math.hypot(x, y) - 48
    return (0.55 * gauss(d, 2.6) + 0.45 * (exp(d / 12) if d < 0 else exp(-d / 3.5))) * smooth(13, 6, d)


def nimbus(x, y, line=3.6):  # the halo: a flat ring seen from slightly below, nearer edge brighter
    k = 3.3
    r = math.hypot(x, y * k)
    a = math.atan2(y * k, x)
    # distance to the ellipse, corrected for the squash so the line keeps its weight
    grad = math.hypot(cos(a), sin(a) * k)
    d = (r - 50) / grad
    near = 0.72 + 0.28 * sin(a)
    return near * min(1.0, gauss(d, line) + 0.30 * exp(-abs(d) / 5.0)) * edge(x, y, 128, 64, 4)


def nimbusshade(x, y):  # soft dark backing, so the halo stands out on any icon
    return nimbus(x, y, 5.5)


def mote(x, y):
    r = math.hypot(x, y)
    return (0.65 * gauss(r, 2.0) + 0.35 * gauss(r, 5.0)) * smooth(15, 9, r)


def write(name, fn, w=128, h=128):
    rnd = random.Random(name)
    data = bytearray()
    for j in range(h - 1, -1, -1):  # TGA rows run bottom up
        for i in range(w):
            a = max(0.0, min(1.0, fn(i + 0.5 - w / 2, j + 0.5 - h / 2))) * 255
            if 0.4 < a < 254.6:
                a += rnd.random() - 0.5
            data += bytes((255, 255, 255, int(a + 0.5)))
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8) + data)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (halo, rim, rimmask, iconmask, wash, crest, moon, sheen, rays, shaft, flash, ring):
        write(fn.__name__, fn)
    write("nimbus", nimbus, 128, 64)
    write("nimbusshade", nimbusshade, 128, 64)
    write("mote", mote, 32, 32)
    print("wrote", ", ".join(sorted(os.listdir(OUT))))
