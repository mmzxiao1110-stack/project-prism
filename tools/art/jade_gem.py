# The goal (called "prism" in code): a square-cut jade gem filling the tile
# like the other blocks: a bevel stepping down from each side to a flat table
# face, lit from the top left. 24 x 24 art pixels, 12 frames, scaled x4 ->
# 96 px frames. Run: python3 tools/art/jade_gem.py assets/blocks
import sys
from PIL import Image

N = 24
def hx(s): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (255,)
OUT = hx("#07291C")
J = [hx(c) for c in ("#0B3F2A", "#115236", "#186843", "#208052", "#2C9A64",
                     "#41AF77", "#61C58F", "#8ADAAF", "#B8EED0", "#E4FFF1")]
GLINT = J[9]
# shade of each side of a step: top, left, right, bottom
OUTER = {"t": 7, "l": 6, "r": 2, "b": 1}
INNER = {"t": 5, "l": 5, "r": 3, "b": 3}
# light refracting inside the stone (on the table)
REFRACT = set()


def side(x, y):
    """Which side of the square (x, y) leans towards, and how far in it is."""
    dx, dy = x + 0.5 - 12, y + 0.5 - 12
    depth = 12 - max(abs(dx), abs(dy))
    if abs(dy) >= abs(dx):
        s = "t" if dy < 0 else "b"
    else:
        s = "l" if dx < 0 else "r"
    return s, depth


def frame(f, lit=True):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = im.load()
    for y in range(N):
        for x in range(N):
            corner = (x in (0, N - 1)) and (y in (0, N - 1))
            if corner:
                continue                        # rounded off, like the blocks
            s, depth = side(x, y)
            if depth < 1 or ((x in (1, N - 2)) and (y in (1, N - 2))):
                px[x, y] = OUT
                continue
            if depth < 4:                       # the outer bevel
                k = OUTER[s]
            elif depth < 6:                     # the inner step
                k = INNER[s]
            else:                               # the table: light from the top left
                t = (x + y) - 24
                k = 5 if t < -4 else (4 if t < 5 else 3)
                if (x, y) in REFRACT:
                    k += 2
            # the step edges catch the light on the lit sides
            if depth in (3.5, 5.5) and s in ("t", "l"):
                k += 1
            px[x, y] = J[k]
    # the glint: a band sweeping down across it
    if f < 7:
        s0 = -6 + f * 6.0
        for y in range(N):
            for x in range(N):
                c = px[x, y]
                if c[3] == 0 or c == OUT:
                    continue
                d = (x + y) - s0 - 12
                if abs(d) < 0.8:
                    px[x, y] = GLINT
                elif abs(d) < 2.0:
                    px[x, y] = J[8]
    stars = {8: [(6, 6, 1)], 9: [(6, 6, 2)], 10: [(6, 6, 1)]}
    for (sx, sy, arms) in stars.get(f, []):
        px[sx, sy] = GLINT
        for k in range(1, arms + 1):
            for (ax, ay) in ((k, 0), (-k, 0), (0, k), (0, -k)):
                px[sx + ax, sy + ay] = GLINT if k == 1 else J[8]
    if not lit:
        for y in range(N):
            for x in range(N):
                r, g, b, a = px[x, y]
                if a:
                    grey = (r + g + b) / 3
                    px[x, y] = tuple(int((v * 0.4 + grey * 0.6) * 0.55) for v in (r, g, b)) + (a,)
    return im.resize((N * 4, N * 4), Image.NEAREST)


dst = sys.argv[1]
for name, lit in (("prism_lit", True), ("prism_dark", False)):
    sheet = Image.new("RGBA", (96 * 12, 96))
    for f in range(12):
        sheet.paste(frame(f, lit), (96 * f, 0))
    sheet.save(f"{dst}/{name}.png")
frame(9).save(f"{dst}/prism_icon.png")
