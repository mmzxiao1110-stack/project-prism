# The goal (called "prism" in code): one raw jade crystal, an uneven shard
# with a point a little off centre, cut into lit and shadowed faces (light
# from the top left). 24 x 24 art pixels, 12 frames, scaled x4 -> 96 px frames.
# Run: python3 tools/art/jade_gem.py assets/blocks
import sys
from PIL import Image

N = 24
def hx(s): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (255,)
OUT = hx("#07291C")
J = [hx(c) for c in ("#0B3F2A", "#115236", "#186843", "#208052", "#2C9A64",
                     "#41AF77", "#61C58F", "#8ADAAF", "#B8EED0", "#E4FFF1")]
GLINT = J[9]

TIP, UR, R, BR, BL, L, UL = (13.5, 0.5), (19.5, 7.0), (21.5, 14.0), (18.5, 23.0), (5.0, 23.0), (2.5, 13.0), (6.0, 5.0)
A, B, C = (12.0, 9.0), (14.5, 16.0), (8.0, 14.5)     # where the faces meet inside
OUTLINE = [TIP, UR, R, BR, BL, L, UL]
# faces, each with its shade (0 dark .. 9 light)
FACES = [
    ([TIP, UL, A], 7),
    ([TIP, A, UR], 5),
    ([UL, L, C, A], 6),
    ([A, C, B], 5),
    ([A, B, R, UR], 3),
    ([L, BL, C], 5),
    ([C, BL, BR, B], 4),
    ([B, BR, R], 1),
]
# light refracting inside the stone
REFRACT = {(10, 16), (11, 17), (11, 18), (16, 10), (16, 11), (17, 12)}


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
            # the ridges between faces catch the light
            for ax, ay in ((1, 0), (0, 1)):
                n = at(x + ax, y + ay)
                if n is not None and n != fc:
                    k = max(k, FACES[n][1]) + 1
                    break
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
    stars = {8: [(9, 6, 1)], 9: [(9, 6, 2)], 10: [(9, 6, 1)]}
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
