# The goal (called "prism" in code): a square-cut jade gem drawn on a 12 x 12
# grid and filling its tile like a block (so its pixels are twice the size of
# the blocks'): a bevel stepping down to a flat table face, lit from the top
# left. 12 frames, scaled x8 -> 96 px frames. Run: python3 tools/art/jade_gem.py assets/blocks
import sys
from PIL import Image

N = 12                     # the tile, in the gem's own pixels
G = 12                     # the gem fills it
O = 0
SCALE = 96 // N
def hx(s): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (255,)
OUT = hx("#DDFFEC")      # a bright rim
# bright jade, darkest -> lightest
J = [hx(c) for c in ("#1A7048", "#23875A", "#2FA36D", "#3FBC80", "#56D094",
                     "#74E0AA", "#97ECC2", "#BAF5D8", "#DBFCEB", "#F4FFF9")]
GLINT = J[9]
OUTER = {"t": 7, "l": 6, "r": 2, "b": 1}     # the bevel's sides
INNER = {"t": 5, "l": 5, "r": 3, "b": 3}     # the step inside it


def frame(f, lit=True):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = im.load()
    for gy in range(G):
        for gx in range(G):
            if gx in (0, G - 1) and gy in (0, G - 1):
                continue                                 # rounded corners
            dx, dy = gx + 0.5 - G / 2, gy + 0.5 - G / 2
            depth = G / 2 - max(abs(dx), abs(dy))        # 0.5 at the rim
            if depth < 1 or (gx in (1, G - 2) and gy in (1, G - 2)):
                c = OUT
            else:
                s = ("t" if dy < 0 else "b") if abs(dy) >= abs(dx) else ("l" if dx < 0 else "r")
                if depth < 3:
                    k = OUTER[s]
                elif depth < 4:
                    k = INNER[s]
                else:
                    k = 6 if gx + gy < G - 1 else 4     # the table, lit from the top left
                c = J[k]
            px[O + gx, O + gy] = c
    # the glint: a band sweeping down across it
    if f < 6:
        s0 = -1 + f * 3.0
        for gy in range(G):
            for gx in range(G):
                c = px[O + gx, O + gy]
                if c[3] == 0 or c == OUT:
                    continue
                d = (gx + gy) - s0 - 4
                if abs(d) < 0.6:
                    px[O + gx, O + gy] = GLINT
                elif abs(d) < 1.6:
                    px[O + gx, O + gy] = J[8]
    stars = {7: [(3, 3, 1)], 8: [(3, 3, 1)], 9: [(3, 3, 2)], 10: [(3, 3, 1)]}
    for (sx, sy, arms) in stars.get(f, []):
        sx, sy = O + sx, O + sy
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
    return im.resize((N * SCALE, N * SCALE), Image.NEAREST)


dst = sys.argv[1]
for name, lit in (("prism_lit", True), ("prism_dark", False)):
    sheet = Image.new("RGBA", (96 * 12, 96))
    for f in range(12):
        sheet.paste(frame(f, lit), (96 * f, 0))
    sheet.save(f"{dst}/{name}.png")
frame(9).save(f"{dst}/prism_icon.png")
