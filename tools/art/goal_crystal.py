# The goal (called "prism" in code): an ice-blue crystal, a hexagon pointing
# up and down, filling its tile like a block, with a glint and a star sparkle. Lit from the top left. 24 x 24 art pixels (the blocks' pixel
# size), 12 frames, scaled x4 -> 96 px frames.
# Run: python3 tools/art/goal_crystal.py assets/blocks
import sys
from PIL import Image

N = 24
def hx(s, a=255): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (a,)
# ice blue, darkest -> lightest
J = [hx(c) for c in ("#17357A", "#1F4C9E", "#2766C2", "#3484E0", "#4AA2F5",
                     "#6BBDFF", "#93D3FF", "#BDE6FF", "#E2F5FF", "#FFFFFF")]
RIM_DARK = hx("#122A63")
BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

CX, CY = 12.0, 12.0
TOP, BOT = 0.0, 24.0          # the points
HALF_W = 10.5                 # half its width
SHOULDER = 6.5                # how far the slanted edges reach down from each point
SC = 1.5                      # the inner facets' scale (they were drawn for a smaller crystal)
BOB = [0] * 12                # it sits still, like a block


def inside(x, y, grow=0.0):
    """Is (x, y) in the hexagon (grown by `grow` pixels)?"""
    dy_top = y - (TOP - grow)
    dy_bot = (BOT + grow) - y
    if dy_top < 0 or dy_bot < 0:
        return False
    w = HALF_W + grow
    lim = w * min(1.0, dy_top / SHOULDER, dy_bot / SHOULDER)
    return abs(x - CX) <= lim


def face(x, y):
    """The facet: 6 around a smaller inner hexagon (the table)."""
    dx, dy = x - CX, y - CY
    if abs(dx) < 3.2 * SC and abs(dy) < 4.2 * SC and abs(dx) * 0.9 + abs(dy) * 0.55 < 3.6 * SC:
        return "table"
    upper = dy < -abs(dx) * 0.55
    lower = dy > abs(dx) * 0.55
    if upper:
        return "tl" if dx < 0 else "tr"
    if lower:
        return "bl" if dx < 0 else "br"
    return "l" if dx < 0 else "r"


SHADE = {"tl": 7, "tr": 6, "l": 6, "r": 3, "bl": 4, "br": 2, "table": 5}


def frame(f, lit=True):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = im.load()
    bob = BOB[f]
    for y in range(N):
        for x in range(N):
            p = (x + 0.5, y + 0.5 - bob)
            if not inside(*p):
                continue
            edge = not all(inside(p[0] + ax, p[1] + ay) for ax, ay in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            fc = face(*p)
            k = SHADE[fc]
            if fc == "table":
                k = 7 if (p[0] - CX) + (p[1] - CY) < -2.5 else 5
            if edge:
                # a bright rim where the light hits, a deep one in the shade
                c = J[9] if (p[0] - CX) * 0.6 + (p[1] - CY) < -1 else (J[1] if (p[0] - CX) + (p[1] - CY) > 2 else J[6])
                px[x, y] = c
                continue
            px[x, y] = J[k]
    # the highlight: a bright streak on the upper left facet
    for (hxp, hyp) in ((6, 6), (6, 7), (5, 8), (5, 9), (7, 5), (8, 4)):
        if px[hxp, hyp + bob][3] == 255:
            px[hxp, hyp + bob] = J[9]
    # the glint: a band sweeping down across it
    if f < 6:
        s0 = -8 + f * 7.0
        for y in range(N):
            for x in range(N):
                c = px[x, y]
                if c[3] != 255:
                    continue
                d = (x + y) - s0 - 10
                if abs(d) < 0.7:
                    px[x, y] = J[9]
                elif abs(d) < 1.7:
                    px[x, y] = J[8]
    # a four-point star sparkle beside it
    stars = {7: [(16, 6, 1)], 8: [(16, 6, 2)], 9: [(16, 6, 1), (8, 17, 1)], 10: [(8, 17, 1)]}
    for (sx, sy, arms) in stars.get(f, []):
        px[sx, sy] = J[9]
        for k in range(1, arms + 1):
            for (ax, ay) in ((k, 0), (-k, 0), (0, k), (0, -k)):
                px[sx + ax, sy + ay] = J[9] if k == 1 else J[7]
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
frame(8).save(f"{dst}/prism_icon.png")
