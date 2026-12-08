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

def glass_tile(img, base=(30, 28, 44), edge=(70, 66, 96)):
    for y in range(G):
        for x in range(G):
            if corner(x, y):
                continue
            e = x in (0, G - 1) or y in (0, G - 1)
            img.putpixel((x, y), (edge if e else base) + (255,))
    img.putpixel((1, 1), (200, 200, 230, 255))

C = 5.5

# 1. Crystal gem: a diamond cut in four facets, hues turning, white rim.
def gem(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    glass_tile(img)
    for y in range(1, G - 1):
        for x in range(1, G - 1):
            dx, dy = x - C, y - C
            m = abs(dx) + abs(dy)
            if m <= 4.0:
                q = (0 if dx > 0 else 1) + (0 if dy > 0 else 2)
                v = [0.95, 0.8, 0.9, 1.0][q]
                img.putpixel((x, y), hsv(q / 4 + f / 12, 0.6 if m > 2 else 0.35, v))
            elif m <= 5.0:
                img.putpixel((x, y), (235, 235, 255, 255))
    for xy in ((5, 5), (6, 6)):
        img.putpixel(xy, (255, 255, 255, 255))
    return up(img)

# 2. Light splitter: a glass triangle, a white beam in, a rainbow out.
def splitter(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    glass_tile(img, (22, 22, 34), (60, 60, 84))
    for x in range(1, 4):
        img.putpixel((x, 7), (255, 255, 255, 255) if (x + f) % 3 else (190, 190, 215, 255))
    for k in range(4):
        hue = (k / 4 + f / 24) % 1.0
        for x in (9, 10):
            y = 5 + k + (x - 9) * (k - 1.5 > 0) - (x - 9) * (k - 1.5 < 0)
            if 1 <= y < G - 1:
                img.putpixel((x, int(y)), hsv(hue, 0.85, 1.0))
    for y in range(3, 10):
        half = (y - 3) * 0.5
        for x in range(1, G - 1):
            if abs(x - C) <= half + 0.01:
                edge = abs(abs(x - C) - half) < 0.6 or y == 9
                img.putpixel((x, y), (230, 240, 255, 255) if edge else (150, 180, 230, 255))
    return up(img)

# 3. Rainbow core: a ring of light circling a white core.
def core(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    glass_tile(img, (16, 14, 26), (52, 48, 72))
    for y in range(1, G - 1):
        for x in range(1, G - 1):
            d = max(abs(x - C), abs(y - C))
            ang = (math.atan2(y - C, x - C) / (2 * math.pi)) % 1.0
            if 2.5 <= d <= 3.5:
                head = (ang - f / 12) % 1.0
                img.putpixel((x, y), hsv(ang + f / 24, 0.8, 0.35 + 0.65 * (1 - head) ** 2))
            elif d < 1.0:
                img.putpixel((x, y), (255, 255, 255, 255))
            elif d < 2.0:
                img.putpixel((x, y), hsv(f / 12, 0.35, 1.0))
    return up(img)

# 4. Stained glass: 3 x 3 panes in dark lead, colours rotating round a white centre.
def stained(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    glass_tile(img, (40, 36, 52), (40, 36, 52))
    order = [0, 1, 2, 5, 8, 7, 6, 3]
    for py in range(3):
        for px in range(3):
            i = py * 3 + px
            col = (255, 255, 240, 255) if i == 4 else hsv(((order.index(i) + f // 2) % 8) / 8, 0.6, 0.95)
            for y in (2 + py * 3, 3 + py * 3):
                for x in (2 + px * 3, 3 + px * 3):
                    img.putpixel((x, y), col)
    return up(img)

# 5. Pyramid from above: four triangular faces, white seams and apex.
def pyramid(f):
    img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    glass_tile(img)
    for y in range(1, G - 1):
        for x in range(1, G - 1):
            dx, dy = x - C, y - C
            face = (0 if dx > 0 else 2) if abs(dx) > abs(dy) else (1 if dy > 0 else 3)
            light = [0.95, 0.7, 0.85, 1.0][face]
            if abs(abs(dx) - abs(dy)) < 0.1:
                img.putpixel((x, y), (255, 255, 255, 220))
            else:
                img.putpixel((x, y), hsv(face / 4 + f / 12, 0.65, light))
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
