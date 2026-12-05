#!/usr/bin/env python3
"""Draws the experimental pieces' sprites (24 x 24 art pixels, saved 4x as
96 px PNGs in assets/blocks/). Re-run after changing a palette:

    python3 tools/sprites/make_experimental.py

Every sprite here is a placeholder you can replace with your own 96 x 96 PNG
of the same name (keep the name; 24 x 24 art at 4x)."""
from PIL import Image
import math, os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "blocks")
N = 24
ITEM = {"gold": (242, 193, 78), "red": (232, 86, 91), "blue": (79, 143, 232), "green": (92, 196, 106)}
ITEM_ORDER = ["gold", "red", "blue", "green"]


def new():
    return Image.new("RGBA", (N, N), (0, 0, 0, 0))


def save(img, name):
    img.resize((N * 4, N * 4), Image.NEAREST).save(os.path.join(OUT, name + ".png"))


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3]) + (255,)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def rounded(x, y, x0=0, y0=0, x1=23, y1=23, r=3):
    """Is (x, y) inside a pixel rounded rectangle?"""
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r + r * 0.6


def flat_block(base, inset=0, r=3, outline=None):
    """Flat block like the power block: body + 1px darker outline."""
    img = new()
    outline = outline or shade(base, 0.72)
    for y in range(N):
        for x in range(N):
            if rounded(x, y, inset, inset, 23 - inset, 23 - inset, r):
                edge = not all(rounded(x + dx, y + dy, inset, inset, 23 - inset, 23 - inset, r)
                               for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                img.putpixel((x, y), outline if edge else shade(base, 1.0))
    return img


def glossy_block(base, inset=0):
    """Glossy block like red / blue: light top, darker lower body, shine."""
    img = flat_block(base, inset)
    top = shade(base, 1.12)
    low = shade(base, 0.92)
    hi = mix(base, (255, 255, 255), 0.55)
    for y in range(N):
        for x in range(N):
            p = img.getpixel((x, y))
            if p[3] == 0 or p == shade(base, 0.72):
                continue
            img.putpixel((x, y), top if y < 10 else low)
    for x in range(3 + inset, 7):
        img.putpixel((x, 3 + inset), hi)
    img.putpixel((3 + inset, 4 + inset), hi)
    img.putpixel((3 + inset, 5 + inset), hi)
    return img


def put(img, x, y, c):
    if 0 <= x < N and 0 <= y < N:
        img.putpixel((x, y), c)


def rot(img, d):
    """Turn a sprite drawn facing right (DIRS 0) to face DIRS d."""
    return {0: img, 1: img.transpose(Image.ROTATE_180), 2: img.transpose(Image.ROTATE_270),
            3: img.transpose(Image.ROTATE_90)}[d]


# ---------------------------------------------------------------- null block
def null_block(lit):
    base = (52, 70, 140) if lit else (34, 44, 92)
    img = flat_block(base)
    sym = (150, 180, 255) if lit else (92, 112, 178)
    # The null sign: a ring with a slash through it.
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 11.5, y - 11.5)
            if 4.4 <= d <= 5.9:
                img.putpixel((x, y), sym)
    for k in range(-7, 8):
        put(img, 11 + k, 12 - k, sym)
        put(img, 12 + k, 12 - k, sym)
    return img


# -------------------------------------------------------------------- sensor
SENSOR = (104, 86, 162)


def sensor_idle():
    img = flat_block(SENSOR)
    ring = shade(SENSOR, 1.35)
    dark = shade(SENSOR, 0.7)
    for y in range(N):
        for x in range(N):
            if max(abs(x - 11.5), abs(y - 11.5)) in (3.5, 4.5):
                img.putpixel((x, y), ring)
    for (x, y) in ((11, 11), (12, 11), (11, 12), (12, 12)):
        img.putpixel((x, y), dark)
    return img


def sensor_face(lit):
    """Looking right: a grille on the right edge, a red dot towards the
    power block side (left), a little in from the edge."""
    img = flat_block(SENSOR)
    light = shade(SENSOR, 1.45)
    dark = shade(SENSOR, 0.55)
    for y in range(4, 20):
        for x in range(17, 21):
            img.putpixel((x, y), dark if (y % 3 == 1) else light)
    red = (255, 70, 70) if lit else (176, 40, 52)
    for (x, y) in ((6, 11), (7, 11), (6, 12), (7, 12)):
        img.putpixel((x, y), red)
    if lit:
        glow = (255, 170, 160)
        for (x, y) in ((5, 11), (5, 12), (8, 11), (8, 12), (6, 10), (7, 10), (6, 13), (7, 13)):
            img.putpixel((x, y), glow)
    return img


# ------------------------------------------------------------- conveyor belt
def belt(frame, on):
    """A belt moving right. 6 frames: the chevrons slide right 1px per frame."""
    img = new()
    frame_c = (58, 58, 70) if not on else (70, 70, 84)
    rail = (40, 40, 50)
    deck = (30, 30, 38)
    chev = (120, 120, 132) if not on else (255, 206, 84)
    for y in range(1, 23):
        for x in range(0, 24):
            if y in (1, 22):
                img.putpixel((x, y), rail)
            elif y in (2, 21):
                img.putpixel((x, y), frame_c)
            else:
                img.putpixel((x, y), deck)
    for x in range(0, 24, 4):
        img.putpixel((x, 2), (90, 90, 104))
        img.putpixel((x, 21), (90, 90, 104))
    for y in range(5, 19):
        off = abs(y - 11.5)
        for x in range(24):
            if (x - frame + int(off)) % 6 in (0, 1):
                img.putpixel((x, y), chev)
    return img


# ---------------------------------------------------------------------- items
def ball():
    img = new()
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 11.5, y - 11.5)
            if d <= 6.6:
                c = (244, 244, 250) if d < 5.6 else (196, 198, 214)
                if x + y > 27 and d < 5.6:
                    c = (220, 222, 234)
                img.putpixel((x, y), c)
    for (x, y) in ((9, 8), (10, 8), (9, 9)):
        img.putpixel((x, y), (255, 255, 255))
    return img


def key(col):
    img = new()
    c = ITEM[col] + (255,)
    dk = shade(c, 0.62)
    hi = mix(c, (255, 255, 255), 0.55)
    # Bow (ring) on the left, shaft to the right, two teeth.
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 7.5, y - 11.5)
            if 2.2 <= d <= 4.9:
                img.putpixel((x, y), c if d < 4.1 else dk)
    for x in range(12, 20):
        for y in (11, 12):
            img.putpixel((x, y), c)
        img.putpixel((x, 13), dk)
    for (x, y) in ((17, 14), (17, 15), (19, 14), (19, 15), (19, 16)):
        img.putpixel((x, y), c)
    for (x, y) in ((6, 8), (7, 8), (5, 9)):
        img.putpixel((x, y), hi)
    return img


def coin(col):
    img = new()
    c = ITEM[col] + (255,)
    dk = shade(c, 0.6)
    hi = mix(c, (255, 255, 255), 0.6)
    for y in range(N):
        for x in range(N):
            d = math.hypot((x - 11.5) / 0.85, y - 11.5)
            if d <= 5.2:
                img.putpixel((x, y), dk if d > 4.2 else c)
    for y in range(9, 15):
        img.putpixel((11, y), dk)
        img.putpixel((12, y), dk)
    for (x, y) in ((9, 8), (9, 9), (10, 7)):
        img.putpixel((x, y), hi)
    return img


def door(col, kind):
    """Bedrock-like door: a dark metal block with a coloured frame and a
    keyhole (key door) or a coin slot (coin door)."""
    c = ITEM[col] + (255,)
    img = flat_block((46, 44, 56), outline=shade(c, 0.7))
    for y in range(N):
        for x in range(N):
            if img.getpixel((x, y))[3] and (x in (2, 21) or y in (2, 21)) and 2 <= x <= 21 and 2 <= y <= 21:
                img.putpixel((x, y), c)
    for x in range(4, 20, 3):
        for y in range(4, 20, 3):
            img.putpixel((x, y), (60, 58, 72))
    if kind == "key":
        for y in range(N):
            for x in range(N):
                if math.hypot(x - 11.5, y - 9.5) <= 2.6:
                    img.putpixel((x, y), c)
        for y in range(11, 17):
            for x in (11, 12):
                img.putpixel((x, y), c)
        for (x, y) in ((11, 9), (12, 9), (11, 10), (12, 10)):
            img.putpixel((x, y), (20, 20, 26))
    else:
        for y in range(N):
            for x in range(N):
                d = math.hypot((x - 11.5) / 0.85, y - 11.5)
                if 4.0 <= d <= 5.2:
                    img.putpixel((x, y), c)
        for y in range(9, 15):
            img.putpixel((11, y), (20, 20, 26))
            img.putpixel((12, y), (20, 20, 26))
    return img


# ------------------------------------------------------------ teleport block
def teleport():
    base = (52, 26, 82)
    img = glossy_block(base)
    rings = [(108, 50, 170), (160, 84, 230), (236, 140, 255)]
    for y in range(N):
        for x in range(N):
            d = abs(x - 11.5) + abs(y - 11.5)
            if 8 <= d < 9:
                img.putpixel((x, y), rings[0])
            elif 5 <= d < 6:
                img.putpixel((x, y), rings[1])
            elif d < 2.5:
                img.putpixel((x, y), rings[2])
    for k in range(4, 8):
        for (x, y) in ((11, k), (12, k), (11, 23 - k), (12, 23 - k), (k, 11), (k, 12), (23 - k, 11), (23 - k, 12)):
            if img.getpixel((x, y)) == shade(base, 1.12) or img.getpixel((x, y)) == shade(base, 0.92):
                img.putpixel((x, y), (82, 40, 126))
    return img


# --------------------------------------------------------------- spike block
def spike():
    """A cyan block with three small spikes on every side."""
    base = (54, 196, 214)
    img = glossy_block(base, inset=4)
    tip = (214, 252, 255)
    side = (120, 226, 238)
    dark = shade(base, 0.62)
    spike_img = new()
    for cx in (7, 12, 17):          # spikes along the top edge, pointing up
        rows = [(1, 0), (2, 1), (3, 2), (3, 3)]  # (y, half width)
        for y, hw in ((1, 0), (2, 1), (3, 1)):
            for x in range(cx - hw - (1 if hw else 0), cx + hw + 1):
                spike_img.putpixel((x, y), tip if y == 1 else (side if x < cx else dark))
    for d in range(4):
        layer = rot(spike_img, d)
        img.alpha_composite(layer)
    return img


# ------------------------------------------------------------- toggle blocks
def toggle_on():
    return glossy_block((84, 190, 98))


def toggle_off():
    img = flat_block((30, 18, 44), inset=1, outline=(44, 28, 64))
    for (x, y) in ((5, 5), (18, 5), (5, 18), (18, 18)):
        img.putpixel((x, y), (54, 34, 78))
    return img


if __name__ == "__main__":
    save(null_block(False), "null_off")
    save(null_block(True), "null_on")
    save(sensor_idle(), "sensor_idle")
    for d, name in enumerate(["right", "left", "down", "up"]):
        save(rot(sensor_face(False), d), "sensor_" + name)
        save(rot(sensor_face(True), d), "sensor_%s_lit" % name)
    for f in range(6):
        save(belt(f, False), "belt_off_%d" % f)
        save(belt(f, True), "belt_on_%d" % f)
    save(ball(), "ball")
    for col in ITEM_ORDER:
        save(key(col), "key_" + col)
        save(coin(col), "coin_" + col)
        save(door(col, "key"), "keydoor_" + col)
        save(door(col, "coin"), "coindoor_" + col)
    save(teleport(), "teleport")
    save(spike(), "spike")
    save(toggle_on(), "toggle_on")
    save(toggle_off(), "toggle_off")
    print("done")
