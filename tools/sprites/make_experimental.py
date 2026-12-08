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


# ------------------------------------------------- chunky "tile" pattern (v2)
# The pattern from the reference blocks: a square tile on a 12 x 12 grid
# (each grid pixel = 2 art pixels = 8 screen pixels): a dark outline, a
# bright 1-pixel frame with a lit top-left corner, and a mid-tone inside.

def up12(img12):
    return img12.resize((N, N), Image.NEAREST)


def tile12(outline, frame, inner, light, lighter, pins=None):
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    for y in range(12):
        for x in range(12):
            if x in (0, 11) or y in (0, 11):
                c = outline
            elif x in (1, 10) or y in (1, 10):
                c = frame
            else:
                c = inner
            img.putpixel((x, y), c + (255,) if len(c) == 3 else c)
    img.putpixel((1, 1), lighter + (255,))
    img.putpixel((2, 1), light + (255,))
    img.putpixel((1, 2), light + (255,))
    if pins:
        for (x, y) in ((3, 3), (8, 3), (3, 8), (8, 8)):
            img.putpixel((x, y), pins + (255,))
    return img


def toggle_on_v2():
    return up12(tile12((60, 120, 58), (124, 226, 104), (98, 186, 86), (168, 240, 150), (214, 250, 204),
                       pins=(58, 126, 56)))


def toggle_off_v2():
    return up12(tile12((40, 22, 58), (104, 62, 140), (72, 40, 100), (140, 96, 176), (178, 140, 210),
                       pins=(150, 104, 190)))


def toggle_off():
    """A toggle block that's off: dark green floor, same tile and pins as on."""
    return up12(tile12((19, 35, 22), (46, 84, 52), (33, 60, 37), (92, 121, 97), (138, 159, 141),
                       pins=(104, 132, 108)))


def null_v2(lit):
    """Light pink tile; inside, the null slash instead of a flat middle."""
    if lit:
        o, f, i, l1, l2, sl = (196, 92, 136), (255, 200, 224), (255, 178, 210), (255, 224, 238), (255, 244, 250), (232, 64, 136)
    else:
        o, f, i, l1, l2, sl = (168, 92, 124), (244, 176, 204), (230, 152, 186), (250, 206, 224), (255, 230, 240), (180, 76, 120)
    img = tile12(o, f, i, l1, l2)
    # a ring in the middle with a slash through it (the null sign)
    for (x, y) in ((4, 3), (5, 3), (6, 3), (7, 3), (3, 4), (8, 4), (3, 5), (8, 5), (3, 6), (8, 6), (3, 7), (8, 7),
                   (4, 8), (5, 8), (6, 8), (7, 8)):
        img.putpixel((x, y), sl + (255,))
    for k in range(4):
        img.putpixel((7 - k, 4 + k), sl + (255,))
    return up12(img)


def teleport_v2():
    img = tile12((26, 10, 44), (92, 42, 146), (50, 22, 82), (140, 82, 200), (196, 150, 240))
    core = (248, 150, 255)
    ring = (170, 84, 232)
    for (x, y) in ((5, 3), (6, 3), (3, 5), (3, 6), (8, 5), (8, 6), (5, 8), (6, 8),
                   (4, 4), (7, 4), (4, 7), (7, 7)):
        img.putpixel((x, y), ring + (255,))
    for (x, y) in ((5, 5), (6, 5), (5, 6), (6, 6)):
        img.putpixel((x, y), core + (255,))
    out = up12(img)
    # a white spark in the very middle (art pixels)
    for (x, y) in ((11, 11), (12, 12), (11, 12), (12, 11)):
        out.putpixel((x, y), (255, 240, 255, 255))
    return out


def sensor_v2(d, lit, idle=False):
    """The null block's tile and ring in dark blue (no slash), with a 3 x 2
    red indicator on the watched side: a 2 x 2 red block and a lighter 1 x 2
    strip nearer the watched cell. Drawn looking right (DIRS 0)."""
    img = tile12((12, 18, 52), (40, 62, 140), (24, 38, 96), (84, 108, 186), (132, 156, 222))
    ring = (104, 132, 214)
    for (x, y) in ((4, 3), (5, 3), (6, 3), (7, 3), (3, 4), (8, 4), (3, 5), (8, 5), (3, 6), (8, 6), (3, 7), (8, 7),
                   (4, 8), (5, 8), (6, 8), (7, 8)):
        img.putpixel((x, y), ring + (255,))
    if not idle:
        dot = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
        red, light = ((255, 56, 56), (255, 160, 150)) if lit else ((176, 26, 36), (226, 84, 88))
        for y in (5, 6):
            dot.putpixel((8, y), red + (255,))
            dot.putpixel((9, y), red + (255,))
            dot.putpixel((10, y), light + (255,))
        img.alpha_composite(rot(dot, d))
    return up12(img)


def power_block(lit):
    """The power block: the reference tile pattern in cream; brighter lit."""
    if lit:
        return up12(tile12((186, 166, 120), (255, 248, 226), (240, 228, 196), (255, 255, 244), (255, 255, 255)))
    return up12(tile12((110, 100, 78), (176, 164, 134), (148, 136, 110), (204, 194, 168), (228, 220, 198)))


def power_linked_v2(lit):
    """A sensor's power block: the power block with a filled circle."""
    img = power_block(lit)
    dot = (98, 82, 66)
    for y in range(N):
        for x in range(N):
            if math.hypot(x - 11.5, y - 11.5) <= 5.3:
                img.putpixel((x, y), dot + (255,))
    return img


def spike_v2():
    """Red, chunky (12 x 12 grid), grainy, square, with sharp spikes that are
    only a little uneven."""
    import random
    rnd = random.Random(11)
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    shades = [(170, 30, 40), (198, 46, 54), (224, 70, 74), (140, 20, 30)]
    dark = (92, 12, 20)
    tip = (255, 150, 146)
    for y in range(2, 10):
        for x in range(2, 10):
            edge = x in (2, 9) or y in (2, 9)
            img.putpixel((x, y), (dark if edge else rnd.choice(shades)) + (255,))
    # Three spikes a side, in nearly the same spots, one of them longer.
    spikes = {"top": [3, 5, 8], "bottom": [3, 6, 8], "left": [3, 6, 8], "right": [3, 5, 8]}
    longest = {"top": 5, "bottom": 3, "left": 8, "right": 5}
    for side, lst in spikes.items():
        for pos in lst:
            length = 2 if pos == longest[side] else 1
            for t in range(1, length + 1):
                if side == "top":
                    xy = (pos, 2 - t)
                elif side == "bottom":
                    xy = (pos, 9 + t)
                elif side == "left":
                    xy = (2 - t, pos)
                else:
                    xy = (9 + t, pos)
                img.putpixel(xy, (tip if t == length else shades[1]) + (255,))
    return up12(img)


def belt_v2(frame, on):
    """A conveyor belt in the old piston style: a rounded plate with a light
    top-left edge, rivets, and engraved chevrons, in cool steel shades. The
    chevrons slide right 2 art pixels per frame (6 frames = one chevron)."""
    img = new()
    outline = (44, 56, 82)
    light = (176, 200, 226)
    body = (118, 142, 176)
    shadow = (86, 106, 140)
    chev = (220, 252, 255) if on else (72, 90, 120)
    chev2 = (120, 230, 250) if on else (72, 90, 120)
    for y in range(N):
        for x in range(N):
            # A plain square plate, edge to edge.
            if x in (0, 23) or y in (0, 23):
                c = outline
            elif y == 1 or x == 1:
                c = light
            elif y == 22 or x == 22:
                c = shadow
            else:
                c = body
            img.putpixel((x, y), c)
    for (x, y) in ((3, 4), (20, 4), (3, 19), (20, 19)):
        img.putpixel((x, y), outline)
    for y in range(6, 18):
        off = abs(y - 11.5)
        for x in range(4, 20):
            ph = (x - frame * 2 + int(off)) % 12
            if ph in (0, 1):
                img.putpixel((x, y), chev if ph == 0 else chev2)
    return img


# -------------------------------------------------------------- the player
CAT = [
    "........................",
    "........................",
    "..aa..............aa....",
    "..aba............aba....",
    "..abba..........abba....",
    "..abcba........abcba....",
    "..abccbaaaaaaaabccba....",
    "..abbbbbbbbbbbbbbbba....",
    "..abbbbbbbbbbbbbbbba....",
    ".abbbbbbbbbbbbbbbbbba...",
    ".abbbbbbbbbbbbbbbbbba...",
    ".abbbbbbbbbbbbbbbbbba.aa",
    ".abbbbbbbbbbbbbbbbbbaaba",
    ".abbbbbbbbbbbbbbbbbbabba",
    ".abbbbbbbbbbbbbbbbbbabba",
    ".abbbbbbbbbbbbbbbbbbbba.",
    ".abbbbbbbbbbbbbbbbbbba..",
    ".abbbbbbbbbbbbbbbbbba...",
    "..abbbbbbbbbbbbbbbba....",
    "..adddddddddddddddda....",
    "..addaaddddddddaadda....",
    "...aa..aaaaaaaa..aa.....",
    "........................",
    "........................",
]


def player_cat():
    """The player: a chunky white cat (eyes are drawn by the game on top, at
    art pixels 7-8 and 14-15, rows 11-13)."""
    pal = {"a": (150, 150, 175), "b": (252, 252, 255), "c": (226, 214, 232), "d": (220, 222, 238)}
    img = new()
    for y, row in enumerate(CAT):
        for x, ch in enumerate(row[:N]):
            if ch in pal:
                img.putpixel((x, y), pal[ch] + (255,))
    return img


# ======================================================= 12 x 12 grid (v3)
# The O shared by the null block, the sensor and the teleport block.
SENSOR_O = [(4, 3), (5, 3), (6, 3), (7, 3), (3, 4), (8, 4), (3, 5), (8, 5), (3, 6), (8, 6), (3, 7), (8, 7),
            (4, 8), (5, 8), (6, 8), (7, 8)]
# Every block is drawn on a 12 x 12 grid only (each grid pixel = 8 screen
# pixels), from rows of letters. Junctions and the prism are the exception.

def grid12(rows, pal):
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in pal:
                img.putpixel((x, y), pal[ch] + (255,))
    return up12(img)


def n_block(kind):
    """The four N-blocks in the reference tile pattern."""
    pal = {
        "red": ((162, 56, 79), (251, 94, 114), (219, 79, 109), (248, 146, 165), (250, 178, 194)),
        "blue": ((68, 117, 142), (115, 197, 239), (94, 160, 193), (158, 208, 233), (187, 221, 237)),
        "grey": ((95, 95, 95), (187, 187, 187), (160, 160, 160), (210, 210, 210), (232, 232, 232)),
        # green slime: glue like grey (they never stick to each other)
        "slime": ((70, 120, 90), (170, 230, 185), (140, 205, 160), (200, 240, 210), (225, 250, 230)),
        "black": ((22, 22, 26), (76, 76, 84), (50, 50, 56), (104, 104, 112), (132, 132, 140)),
    }[kind]
    return up12(tile12(*pal))


def observer(tile, slash):
    """The observers' shared design (the old teleport skin): the null sign's
    ring and slash, with white pixels in the middle and two corners."""
    img = tile12(*tile)
    sl = slash + (255,)
    for xy in SENSOR_O:
        img.putpixel(xy, sl)
    for k in range(4):
        img.putpixel((7 - k, 4 + k), sl)
    for xy in ((6, 5), (5, 6), (4, 4), (7, 7)):
        img.putpixel(xy, (255, 255, 255, 255))
    return up12(img)


def blinker():
    return observer(((12, 18, 52), (40, 62, 140), (24, 38, 96), (84, 108, 186), (132, 156, 222)), (104, 132, 214))


def switch_idle():
    return observer(((52, 10, 16), (140, 34, 42), (96, 22, 30), (186, 80, 86), (222, 130, 132)), (222, 104, 110))


def teleport_plain():
    """The teleport block: a dark purple tile with a hollow square in the
    middle."""
    img = tile12((26, 10, 44), (92, 42, 146), (64, 28, 104), (140, 82, 200), (196, 150, 240))
    for y in range(4, 8):
        for x in range(4, 8):
            if x in (5, 6) and y in (5, 6):
                continue  # hollow: the middle 2 x 2 shows the tile behind
            img.putpixel((x, y), (150, 92, 214, 255))
    return up12(img)


def teleport_v3():
    """The null block's design in dark purple; the slash's middle 2 pixels
    are white."""
    img = tile12((26, 10, 44), (92, 42, 146), (50, 22, 82), (140, 82, 200), (196, 150, 240))
    sl = (178, 92, 240, 255)
    for xy in SENSOR_O:
        img.putpixel(xy, sl)
    for k in range(4):
        img.putpixel((7 - k, 4 + k), sl)
    img.putpixel((6, 5), (255, 255, 255, 255))
    img.putpixel((5, 6), (255, 255, 255, 255))
    # A checker inside the O: white in its upper-left and bottom-right
    # corners too.
    img.putpixel((4, 4), (255, 255, 255, 255))
    img.putpixel((7, 7), (255, 255, 255, 255))
    return up12(img)


LAVENDER = {
    "light": ((104, 84, 150), (196, 176, 236), (170, 148, 220), (222, 210, 246), (242, 236, 252)),
    "mid": ((72, 54, 116), (160, 136, 214), (132, 108, 192), (194, 178, 232), (224, 214, 244)),
}
LAVENDER_MARK = {"light": (120, 88, 186), "mid": (86, 58, 152)}


def teleport_lavender(shade="light"):
    """The teleport block in lavender: same tile, filled square in the middle."""
    img = tile12(*LAVENDER[shade])
    for y in range(4, 8):
        for x in range(4, 8):
            img.putpixel((x, y), LAVENDER_MARK[shade] + (255,))
    return up12(img)


def index_lavender(shade="mid"):
    """The Index in lavender: the observers' ring, slash and white pixels."""
    return observer(LAVENDER[shade], LAVENDER_MARK[shade])


def power_linked_v3(lit):
    """A sensor's power block: the power block with the sensor's O, filled."""
    img = power_block(lit).resize((12, 12), Image.NEAREST)
    dot = (98, 82, 66, 255)
    for (x, y) in SENSOR_O + [(x, y) for x in range(4, 8) for y in range(4, 8)]:
        img.putpixel((x, y), dot)
    return up12(img)


def belt_v3(frame, on):
    """The conveyor belt on the 12 grid: a steel plate (old piston style) with
    rivets and a chevron that slides 1 grid pixel per frame."""
    if on:   # brushed steel: lit rim, lighter top half, darker bottom half
        o, l, b, sh = (176, 196, 226), (214, 226, 242), (138, 160, 194), (84, 102, 136)
        b2 = (116, 138, 172)
    else:    # the same plate, much darker
        o, l, b, sh = (92, 104, 130), (128, 142, 168), (70, 82, 106), (44, 52, 70)
        b2 = (58, 68, 90)
    rows = [
        ".oooooooooo.",
        "ollllllllllo",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "olbbbbbbbbso",
        "osssssssssso",
        ".oooooooooo.",
    ]
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    pal = {"o": o, "l": l, "b": b, "s": sh}
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in pal:
                col = b2 if (ch == "b" and y >= 6) else pal[ch]
                img.putpixel((x, y), col + (255,))
    # a metal glint along the top edge
    img.putpixel((2, 1), (236, 242, 250, 255) if on else l + (255,))
    img.putpixel((3, 1), (236, 242, 250, 255) if on else l + (255,))
    for (x, y) in ((2, 2), (9, 2), (2, 9), (9, 9)):
        img.putpixel((x, y), o + (255,))
    chev = (28, 84, 190) if on else (40, 48, 68)
    for y in range(3, 9):
        off = int(abs(y - 5.5))
        for x in range(2, 10):
            if (x - frame - (2 - off)) % 6 == 0:
                img.putpixel((x, y), chev + (255,))
    return up12(img)


def ball_v3():
    return grid12([
        "............",
        "............",
        "....gggg....",
        "...gwwwwg...",
        "..gwhwwwwg..",
        "..gwwwwwwg..",
        "..gwwwwwwg..",
        "..gwwwwwwg..",
        "...gwwwwg...",
        "....gggg....",
        "............",
        "............",
    ], {"g": (176, 178, 196), "w": (244, 244, 250), "h": (255, 255, 255)})


def key_v3(col):
    c = ITEM[col]
    return grid12([
        "............",
        "............",
        "............",
        "............",
        ".ddd........",
        "dcccd.......",
        "dc.ccccccc..",
        "dcccd.dcdcd.",
        ".ddd...d.d..",
        "............",
        "............",
        "............",
    ], {"c": c, "d": tuple(int(v * 0.62) for v in c)})


def coin_v3(col):
    c = ITEM[col]
    return grid12([
        "............",
        "............",
        "............",
        "....dddd....",
        "...dhccdd...",
        "...dccdcd...",
        "...dccdcd...",
        "...dccccd...",
        "....dddd....",
        "............",
        "............",
        "............",
    ], {"c": c, "d": tuple(int(v * 0.6) for v in c), "h": tuple(min(255, int(v + (255 - v) * 0.6)) for v in c)})


def door_v3(col, kind):
    c = ITEM[col]
    dk = tuple(int(v * 0.6) for v in c)
    hole = (20, 20, 26)
    rows = [
        "oooooooooooo",
        "occcccccccco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "ocmmmmmmmmco",
        "occcccccccco",
        "oooooooooooo",
    ]
    if kind == "key":
        mark = [(5, 3), (6, 3), (4, 4), (5, 4), (6, 4), (7, 4), (5, 5), (6, 5), (5, 6), (6, 6), (5, 7), (6, 7)]
        inner = [(5, 4), (6, 4)]
    else:
        mark = [(5, 3), (6, 3), (4, 4), (7, 4), (4, 5), (7, 5), (4, 6), (7, 6), (4, 7), (7, 7), (5, 8), (6, 8)]
        inner = [(5, 5), (5, 6), (6, 5), (6, 6)]
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    pal = {"o": dk, "c": c, "m": (46, 44, 56)}
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            img.putpixel((x, y), pal[ch] + (255,))
    for xy in mark:
        img.putpixel(xy, c + (255,))
    for xy in inner:
        img.putpixel(xy, hole + (255,))
    return up12(img)


PISTON_PAL = {"a": (30, 26, 48), "b": (42, 36, 67), "c": (96, 83, 147), "d": (61, 53, 94),
              "e": (216, 212, 234), "f": (113, 100, 159), "g": (87, 76, 132)}


def piston_v3():
    """The piston facing right, on the 12 grid."""
    return grid12([
        ".bbbbbb..aa.",
        "beeeeeeb.cda",
        "beffffgb.cda",
        "bebfffgb.cda",
        "befbffgb.cda",
        "beffbfgb.cda",
        "beffbfgb.cda",
        "befbffgb.cda",
        "bebfffgb.cda",
        "beffffgb.cda",
        "bggggggb.cda",
        ".bbbbbb..aa.",
    ], PISTON_PAL)


def piston_head_v3():
    return grid12([
        ".........aa.",
        ".........cda",
        ".........cda",
        ".........cda",
        ".........cda",
        "eeeeeeeeecda",
        "ccccccccccda",
        ".........cda",
        ".........cda",
        ".........cda",
        ".........cda",
        ".........aa.",
    ], PISTON_PAL)


CAT12 = [
    "gg........gg",
    "gwg......gwg",
    "gwwg....gwwg",
    "gwwwggggwwwg",
    "gwwwwwwwwwwg",
    "gwwwwwwwwwwg",
    "gwwwwwwwwwwg",
    "gwwwwwwwwwwg",
    "gwwwwwwwwwwg",
    "gwwwwwwwwwwg",
    "gwwwwwwwwwwg",
    "gggggggggggg",
]
CAT_PAL = {"g": (150, 150, 150), "w": (255, 255, 255)}


def small_block():
    """The small block: the tile pattern, junction-sized (10 x 10 inside a
    1-pixel empty border on the 12 grid), pale silver."""
    t = tile12((110, 112, 130), (236, 236, 244), (206, 208, 222), (250, 250, 255), (255, 255, 255))
    t10 = t.resize((10, 10), Image.NEAREST)
    # rebuild at 10 x 10 so the frame is exactly 1 pixel
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    o, f, i, l1, l2 = (110, 112, 130), (236, 236, 244), (206, 208, 222), (250, 250, 255), (255, 255, 255)
    for y in range(10):
        for x in range(10):
            c = o if x in (0, 9) or y in (0, 9) else (f if x in (1, 8) or y in (1, 8) else i)
            img.putpixel((x + 1, y + 1), c + (255,))
    img.putpixel((2, 2), l2 + (255,))
    img.putpixel((3, 2), l1 + (255,))
    img.putpixel((2, 3), l1 + (255,))
    return up12(img)


# ------------------------------------------------------------- junctions
# Junctions on the 12 grid: rotationally symmetric, corners removed, a light
# frame all the way round, and a shaded middle square (darker ring, lighter
# 2 x 2 middle). (outline, light frame, body, window); the wild junction's
# window has 4 colours, one per quarter.
HOLDS = {
    "red": ((148, 13, 17), (246, 170, 173), (230, 23, 29), (242, 121, 125)),
    "blue": ((43, 101, 95), (157, 213, 207), (67, 158, 148), (124, 199, 191)),
    "off": ((40, 40, 46), (103, 103, 119), (62, 62, 72), (102, 102, 114)),
    "yellow": ((145, 113, 33), (245, 235, 212), (211, 170, 66), (234, 214, 164)),
    "green": ((64, 120, 39), (195, 230, 180), (99, 187, 62), (163, 217, 140)),
    "purple": ((56, 28, 152), (221, 213, 247), (97, 61, 219), (180, 163, 238)),
    "orange": ((151, 82, 15), (247, 212, 178), (231, 127, 27), (242, 184, 128)),
    "pink": ((139, 28, 74), (241, 189, 211), (212, 49, 117), (232, 143, 180)),
    "wild": ((61, 53, 94), (178, 171, 207), (96, 83, 147),
             ((234, 214, 164), (163, 217, 140), (124, 199, 191), (232, 143, 180))),
}
HOLD_ROWS = [
    "............",
    "..aaaaaaaa..",
    ".abbbbbbbba.",
    ".abccccccba.",
    ".abcwwwwcba.",
    ".abcwwwwcba.",
    ".abcwwwwcba.",
    ".abcwwwwcba.",
    ".abccccccba.",
    ".abbbbbbbba.",
    "..aaaaaaaa..",
    "............",
]


def junction(name, style="A"):
    """A metallic junction on the 12 grid. Style A: symmetric (a bright rim
    all the way round, glints in its 4 corners). Style B: a bevel lit from
    the top left. Both: a recessed, glowing middle square."""
    a0, b0, c0, w = HOLDS[name]
    base = mix(c0, (255, 255, 255), 0.18)[:3]
    out = shade(c0, 0.5)[:3]
    rim = mix(c0, (255, 255, 255), 0.7)[:3]
    dark = shade(c0, 0.72)[:3]
    white = (255, 255, 255)
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    for y, row in enumerate(HOLD_ROWS):
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            if ch == "a":
                col = out
            elif ch == "b":
                if style == "A":
                    col = rim
                else:
                    col = rim if (x <= 2 or y <= 2) and not (x >= 9 or y >= 9) else dark
                    if (x == 2 and y == 9) or (x == 9 and y == 2):
                        col = base
            elif ch == "c":
                col = base
            else:
                wc = w
                if isinstance(w[0], tuple):
                    wc = w[(1 if x >= 6 else 0) + (2 if y >= 6 else 0)]
                ring = x in (4, 7) or y in (4, 7)
                if ring:
                    if style == "A":
                        col = shade(wc, 0.62)[:3]
                    else:
                        col = shade(wc, 0.55)[:3] if (x == 4 or y == 4) and not (x == 7 or y == 7) else mix(wc, white, 0.35)[:3]
                else:
                    col = mix(wc, white, 0.45)[:3]
            img.putpixel((x, y), col + (255,))
    if style == "A":
        for xy in ((2, 2), (9, 2), (2, 9), (9, 9)):
            img.putpixel(xy, white + (255,))
    else:
        for xy in ((2, 2), (3, 2), (2, 3)):
            img.putpixel(xy, white + (255,))
    return up12(img)


def junction24(name, style="A"):
    """The metallic junction on the 24 grid (same idea as junction(), with
    finer steps): 20 x 20 inside a 2-pixel border, corners cut."""
    a0, b0, c0, w = HOLDS[name]
    base = mix(c0, (255, 255, 255), 0.18)[:3]
    out = shade(c0, 0.5)[:3]
    rim = mix(c0, (255, 255, 255), 0.7)[:3]
    rim2 = mix(c0, (255, 255, 255), 0.4)[:3]
    dark = shade(c0, 0.72)[:3]
    dark2 = shade(c0, 0.86)[:3]
    white = (255, 255, 255)
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    for y in range(2, 22):
        for x in range(2, 22):
            if (x in (2, 21)) and (y in (2, 21)):
                continue  # corners cut
            d = min(x - 2, 21 - x, y - 2, 21 - y)  # rings from the outside in
            if d == 0:
                col = out
            elif d in (1, 2):
                if style == "A":
                    col = rim if d == 1 else rim2
                else:
                    lit = (x - 2 == d or y - 2 == d) and not (21 - x == d or 21 - y == d)
                    col = (rim if d == 1 else rim2) if lit else (dark if d == 1 else dark2)
            elif d < 6:
                col = base
            else:
                wc = w
                if isinstance(w[0], tuple):
                    wc = w[(1 if x >= 12 else 0) + (2 if y >= 12 else 0)]
                if d == 6:
                    if style == "A":
                        col = shade(wc, 0.6)[:3]
                    else:
                        top_left = (x - 2 == d or y - 2 == d) and not (21 - x == d or 21 - y == d)
                        col = shade(wc, 0.55)[:3] if top_left else mix(wc, white, 0.4)[:3]
                elif d == 7:
                    col = shade(wc, 0.85)[:3] if style == "A" else wc
                elif d == 8:
                    col = mix(wc, white, 0.4)[:3]
                else:
                    col = mix(wc, white, 0.7)[:3]
            img.putpixel((x, y), col + (255,))
    if style == "A":
        for (x, y) in ((3, 3), (4, 3), (3, 4), (20, 3), (19, 3), (20, 4), (3, 20), (4, 20), (3, 19), (20, 20), (19, 20), (20, 19)):
            img.putpixel((x, y), white + (255,))
    else:
        for (x, y) in ((3, 3), (4, 3), (5, 3), (3, 4), (3, 5), (4, 4)):
            img.putpixel((x, y), white + (255,))
    return img


def belt_v4(frame, on):
    """The conveyor belt (12 grid, facing right): a dark rubber track between
    two steel rails, tread lines across it and amber arrows on it. Each E,
    the treads and arrows slide one grid pixel per frame (6 frames)."""
    if on:
        o, r, k, t, t2, chev = (96, 104, 122), (182, 192, 210), (124, 132, 150), (36, 38, 48), (56, 59, 72), (255, 192, 64)
    else:
        o, r, k, t, t2, chev = (70, 76, 90), (124, 132, 148), (92, 98, 114), (30, 32, 40), (40, 42, 52), (92, 88, 76)
    img = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    for y in range(12):
        for x in range(12):
            if (x in (0, 11)) and (y in (0, 11)):
                continue  # corners cut
            if x in (0, 11) or y in (0, 11):
                col = o
            elif y in (1, 10):
                col = k if x % 3 == 2 else r   # rails, with rivets
            else:
                col = t2 if (x - frame) % 3 == 0 else t
            img.putpixel((x, y), col + (255,))
    for y in range(3, 9):
        off = int(abs(y - 5.5))
        for x in range(1, 11):
            if (x - frame - (2 - off)) % 6 == 0:
                img.putpixel((x, y), chev + (255,))
    return up12(img)


def belt_v5(frame, on):
    """The conveyor belt, 24 grid, in the piston's metallic purple: a plate
    like the piston body (lit top-left edge, shaded bottom-right, rivets)
    with an engraved arrow that slides 2 art pixels per frame on each E."""
    P = PISTON_PAL
    if on:
        edge, light, body, shadow, rivet, arrow = P["b"], P["e"], P["f"], P["g"], P["b"], (236, 230, 255)
    else:
        edge, light, body, shadow, rivet, arrow = P["a"], P["c"], P["g"], P["d"], P["a"], P["b"]
    img = new()
    for y in range(N):
        for x in range(N):
            if (x in (0, 23)) and (y in (0, 23)):
                continue
            if x in (0, 23) or y in (0, 23):
                col = edge
            elif (y == 1 or x == 1) and not (x == 22 or y == 22):
                col = light
            elif x == 22 or y == 22:
                col = shadow
            else:
                col = body
            img.putpixel((x, y), col + (255,))
    for (x, y) in ((3, 3), (20, 3), (3, 20), (20, 20)):
        img.putpixel((x, y), rivet + (255,))
    for y in range(6, 18):
        off = int(abs(y - 11.5))
        for x in range(4, 20):
            if (x - 2 * frame + off) % 12 in (0, 1):
                img.putpixel((x, y), arrow + (255,))
    return img


if __name__ == "__main__":
    save(null_v2(False), "null_off")
    save(null_v2(True), "null_on")
    save(power_block(False), "lamp_off")
    save(power_block(True), "lamp_on")
    save(power_linked_v3(False), "power_linked_off")
    save(power_linked_v3(True), "power_linked_on")
    save(blinker(), "sensor_idle")
    for d, name in enumerate(["right", "left", "down", "up"]):
        save(sensor_v2(d, False), "sensor_" + name)
        save(sensor_v2(d, True), "sensor_%s_lit" % name)
    for f in range(6):
        save(belt_v5(f, False), "belt_off_%d" % f)
        save(belt_v5(f, True), "belt_on_%d" % f)
    save(small_block(), "small_block")
    # Junctions keep their original art (assets/blocks/hold_*.png, 24 x 24);
    # junction() / junction24() above were tries.
    save(index_lavender("mid"), "index")  # the Index: the observers' design in mid lavender
    save(teleport_plain(), "teleport")
    save(switch_idle(), "switch_idle")
    save(toggle_on_v2(), "toggle_on")
    save(toggle_off(), "toggle_off")
    for kind, name in (("red", "block_red"), ("blue", "block_blue"), ("grey", "block_off"), ("black", "block_black"), ("slime", "block_slime")):
        save(n_block(kind), name)
    # Rounded corners, always: the square blocks' 4 corner grid pixels are cut
    # (the small block's sit 1 grid pixel in, as it's junction-sized).
    rounded_names = ["block_off", "block_black", "block_red", "block_blue", "lamp_off", "lamp_on",
                     "power_linked_off", "power_linked_on", "null_off", "null_on", "teleport",
                     "index", "switch_idle", "sensor_idle", "block_slime", "toggle_on", "toggle_off"]
    for nm in ["right", "left", "down", "up"]:
        rounded_names += ["sensor_" + nm, "sensor_%s_lit" % nm]
    for nm in rounded_names + ["small_block"]:
        path = os.path.join(OUT, nm + ".png")
        im = Image.open(path).convert("RGBA")
        o = 8 if nm == "small_block" else 0
        for cx in (o, 88 - o):
            for cy in (o, 88 - o):
                for y in range(cy, cy + 8):
                    for x in range(cx, cx + 8):
                        im.putpixel((x, y), (0, 0, 0, 0))
        im.save(path)
    # The player: assets/player_cat.png (12 x 13, your drawing), at 8x.
    cat = Image.open(os.path.join(OUT, "..", "player_cat.png")).convert("RGBA")
    cat.resize((96, 104), Image.NEAREST).save(os.path.join(OUT, "..", "player_body.png"))
    cat.resize((96, 104), Image.NEAREST).save(os.path.join(OUT, "..", "ui", "icon_player.png"))
    print("done")
