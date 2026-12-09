# The goal (called "prism" in code): a square ice-blue crystal block with a
# drop shadow: bevelled sides lit from the top left around a flat face, with
# a glint and a star sparkle. 24 x 24 art pixels (the blocks' pixel size),
# 12 frames, scaled x4 -> 96 px frames.
# Run: python3 tools/art/goal_crystal.py assets/blocks
import sys
from PIL import Image

N = 24
def hx(s, a=255): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (a,)
# ice blue, darkest -> lightest
J = [hx(c) for c in ("#17357A", "#1F4C9E", "#2766C2", "#3484E0", "#4AA2F5",
                     "#6BBDFF", "#93D3FF", "#BDE6FF", "#E2F5FF", "#FFFFFF")]
SHADOW = (4, 8, 24, 120)
S0, S1 = 1, 20             # the crystal's square: columns/rows S0..S1 (20 wide)
DROP = 3                   # the shadow falls this far down and right
BEVEL = 4                  # the sloping sides
SIDE = {"t": 7, "l": 6, "r": 3, "b": 2}


def in_square(x, y, off=0):
    a, b = S0 + off, S1 + off
    if not (a <= x <= b and a <= y <= b):
        return False
    return not (x in (a, b) and y in (a, b))      # rounded corners


def frame(f, lit=True):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = im.load()
    for y in range(N):
        for x in range(N):
            if in_square(x, y, DROP) and not in_square(x, y):
                px[x, y] = SHADOW
    c0 = (S0 + S1) / 2.0
    for y in range(N):
        for x in range(N):
            if not in_square(x, y):
                continue
            dx, dy = x - c0, y - c0
            depth = min(x - S0, S1 - x, y - S0, S1 - y)    # 0 on the rim
            if abs(dy) >= abs(dx):
                s = "t" if dy < 0 else "b"
            else:
                s = "l" if dx < 0 else "r"
            if depth == 0:
                # the rim: bright where the light hits, deep in the shade
                k = 9 if s in ("t", "l") else 1
            elif depth < BEVEL:
                k = SIDE[s]
            else:
                k = 6 if dx + dy < -1 else 5               # the face, lit from the top left
            px[x, y] = J[k]
    # a highlight on the face's top left corner
    for (hx_, hy_) in ((S0 + BEVEL, S0 + BEVEL), (S0 + BEVEL + 1, S0 + BEVEL), (S0 + BEVEL, S0 + BEVEL + 1)):
        px[hx_, hy_] = J[8]
    # the glint: a band sweeping down across it
    if f < 6:
        s0 = -10 + f * 7.0
        for y in range(N):
            for x in range(N):
                if not in_square(x, y) or min(x - S0, S1 - x, y - S0, S1 - y) == 0:
                    continue
                d = (x + y) - s0 - 10
                if abs(d) < 0.7:
                    px[x, y] = J[9]
                elif abs(d) < 1.7:
                    px[x, y] = J[8]
    stars = {7: [(15, 6, 1)], 8: [(15, 6, 2)], 9: [(15, 6, 1), (7, 15, 1)], 10: [(7, 15, 1)]}
    for (sx, sy, arms) in stars.get(f, []):
        px[sx, sy] = J[9]
        for k in range(1, arms + 1):
            for (ax, ay) in ((k, 0), (-k, 0), (0, k), (0, -k)):
                px[sx + ax, sy + ay] = J[9] if k == 1 else J[7]
    if not lit:
        for y in range(N):
            for x in range(N):
                r, g, b, a = px[x, y]
                if a == 255:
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
