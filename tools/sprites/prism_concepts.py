"""Five prism concepts, 12 x 12 grid (8 px per grid pixel = 96 px), 12 frames each.
Not used by the game yet. Run: python3 tools/sprites/prism_concepts.py <out folder>"""
import math, colorsys, sys
from PIL import Image

OUT = sys.argv[1]
G = 12

def hsv(h, s=0.75, v=1.0, a=255):
    r, g, b = colorsys.hsv_to_rgb(h % 1.0, s, v)
    return (int(r * 255), int(g * 255), int(b * 255), a)

def corner(x, y):
    return (x in (0, G - 1)) and (y in (0, G - 1))

def up(img):
    return img.resize((96, 96), Image.NEAREST)

C = 5.5

def ang(x, y):
    return (math.atan2(y - C, x - C) / (2 * math.pi)) % 1.0

def rainbow_bg(img, f, s=0.45, v=1.0):
    """No outline, no black: a soft rainbow running diagonally across the
    tile, drifting each frame. Only the 4 corner pixels are cut."""
    for y in range(G):
        for x in range(G):
            if not corner(x, y):
                img.putpixel((x, y), hsv((x + y) / 22 + f / 12, s, v))

# 1. Crystal gem: an 8-facet rainbow diamond on a pastel rainbow.
def gem(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    rainbow_bg(img, f, 0.3)
    for y in range(G):
        for x in range(G):
            dx, dy = x - C, y - C
            m = abs(dx) + abs(dy)
            if m <= 5.0:
                facet = math.floor(ang(x, y) * 8) / 8
                img.putpixel((x, y), hsv(facet + f / 12, 0.85 if m > 2.5 else 0.5, 1.0 if m > 2.5 else 1.0))
    for xy in ((5, 5), (6, 6), (5, 6), (6, 5)):
        img.putpixel(xy, (255, 255, 255, 255))
    return up(img)

# 2. Light splitter: a pale glass triangle, a white beam in, a wide rainbow out.
def splitter(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    rainbow_bg(img, f, 0.5, 0.88)
    for x in range(0, 4):
        img.putpixel((x, 7), (255, 255, 255, 255))
    for y in range(G):
        for x in range(7, G):
            if corner(x, y):
                continue
            spread = (x - 6) * 0.9
            if abs(y - 7) <= spread:
                img.putpixel((x, y), hsv((y - 7 + spread) / (2 * spread + 1) * 0.85 + f / 24, 0.85, 1.0))
    for y in range(2, 10):
        half = (y - 2) * 0.55
        for x in range(G):
            if abs(x - C) <= half + 0.01:
                img.putpixel((x, y), (255, 255, 255, 255) if abs(x - C) > half - 1.2 else hsv(0.6 + (y - 2) / 16 + f / 24, 0.08, 1.0))
    return up(img)

# 3. Rainbow core: a turning rainbow swirl round a white core.
def core(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    for y in range(G):
        for x in range(G):
            if corner(x, y):
                continue
            d = math.hypot(x - C, y - C)
            if d < 1.6:
                img.putpixel((x, y), (255, 255, 255, 255))
            else:
                h = ang(x, y) + d * 0.06 - f / 12
                img.putpixel((x, y), hsv(h, min(0.9, 0.25 + d * 0.13), 1.0))
    return up(img)

# 4. Stained glass: 4 x 4 panes of rainbow glass, no lead; colours rotating.
def stained(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    for py in range(4):
        for px in range(4):
            hue = (px + py) / 7 + f / 12
            for y in range(py * 3, py * 3 + 3):
                for x in range(px * 3, px * 3 + 3):
                    if corner(x, y):
                        continue
                    shine = (x - px * 3) + (y - py * 3) == 0
                    img.putpixel((x, y), hsv(hue, 0.25 if shine else 0.7, 1.0))
    for xy in ((5, 5), (6, 6)):
        img.putpixel(xy, (255, 255, 255, 255))
    return up(img)

# 5. Pyramid from above: a full rainbow wheel, each face a little brighter or
# darker, a white apex.
def pyramid(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    for y in range(G):
        for x in range(G):
            if corner(x, y):
                continue
            dx, dy = x - C, y - C
            face = (0 if dx > 0 else 2) if abs(dx) > abs(dy) else (1 if dy > 0 else 3)
            light = [1.0, 0.86, 0.93, 1.0][face]
            img.putpixel((x, y), hsv(ang(x, y) + f / 12, [0.75, 0.8, 0.7, 0.6][face], light))
    for xy in ((5, 5), (6, 5), (5, 6), (6, 6)):
        img.putpixel(xy, (255, 255, 255, 255))
    return up(img)

CONCEPTS = [("crystal_gem", gem), ("light_splitter", splitter), ("rainbow_core", core),
            ("stained_glass", stained), ("pyramid", pyramid)]
for name, fn in CONCEPTS:
    strip = Image.new("RGBA", (96 * 12, 96), (0, 0, 0, 0))
    for f in range(12):
        strip.paste(fn(f), (96 * f, 0))
    strip.save(f"{OUT}/prism_{name}.png")
print("ok")
