# The goal (called "prism" in code): one jade crystal, widest at its flat
# bottom and narrowing in straight lines to a point at the top, cut into lit
# and shadowed faces (light from the top left). 24 x 24 art pixels, 12 frames, scaled x4 -> 96 px frames.
# Run: python3 tools/art/jade_gem.py assets/blocks
import sys
from PIL import Image

N = 24
def hx(s): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (255,)
OUT = hx("#07291C")
J = [hx(c) for c in ("#0B3F2A", "#115236", "#186843", "#208052", "#2C9A64",
                     "#41AF77", "#61C58F", "#8ADAAF", "#B8EED0", "#E4FFF1")]
GLINT = J[9]

# widest at the flat bottom, narrowing in straight lines to the point
TIP, BR, BL = (12.5, 0.5), (21.0, 23.0), (3.0, 23.0)
M, NN, Q = (10.5, 17.0), (15.0, 11.0), (15.5, 23.0)  # where the faces meet
OUTLINE = [TIP, BR, BL]
# faces, each with its shade (0 dark .. 9 light), light from the top left
FACES = [
    ([TIP, BL, M], 7),
    ([TIP, M, NN], 5),
    ([TIP, NN, BR], 2),
    ([BL, Q, M], 5),
    ([M, Q, BR, NN], 3),
]
# light refracting inside the stone
REFRACT = {(13, 13), (13, 14), (14, 15), (11, 20), (12, 21)}


def inside(poly, x, y):
    n, c = len(poly), False
    for i in range(n):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % n]
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            c = not c
    return c


def face_of(x, y):
    p = (x + 0.5, y + 0.5)
    if not inside(OUTLINE, *p):
        return None
    for i, (poly, _) in enumerate(FACES):
        if inside(poly, *p):
            return i
    return 3


def frame(f, lit=True):
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = im.load()
    faces = [[face_of(x, y) for x in range(N)] for y in range(N)]
    def at(x, y):
        return faces[y][x] if 0 <= x < N and 0 <= y < N else None
    for y in range(N):
        for x in range(N):
            fc = faces[y][x]
            if fc is None:
                continue
            if any(at(x + ax, y + ay) is None for ax, ay in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = OUT
                continue
            k = FACES[fc][1]
            # the ridge from the point down the lit side catches the light
            if fc == 0 and at(x + 1, y) not in (None, 0):
                k = 8
            if (x, y) in REFRACT:
                k += 2
            px[x, y] = J[max(0, min(9, k))]
    # the glint: a band sweeping down across it
    if f < 7:
        s = -6 + f * 6.0
        for y in range(N):
            for x in range(N):
                c = px[x, y]
                if c[3] == 0 or c == OUT:
                    continue
                d = (x + y) - s - 12
                if abs(d) < 0.8:
                    px[x, y] = GLINT
                elif abs(d) < 2.0:
                    px[x, y] = J[8]
    stars = {8: [(11, 5, 1)], 9: [(11, 5, 2)], 10: [(11, 5, 1)]}
    for (sx, sy, arms) in stars.get(f, []):
        px[sx, sy] = GLINT
        for k in range(1, arms + 1):
            for (ax, ay) in ((k, 0), (-k, 0), (0, k), (0, -k)):
                if px[sx + ax, sy + ay][3] and px[sx + ax, sy + ay] != OUT:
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
