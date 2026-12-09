# Prism block art: a tuna. No outline: a dark navy back, a silver stripe and
# a white belly round it out; yellow finlets toward the tail. Its tail swishes
# and a glint runs down its side. Unlit, it's dim and greyed.
# 24x24 logical pixels, scaled x4 -> 96px tiles, 12-frame sheets.
import colorsys
from PIL import Image
N, SC, FR = 24, 4, 12

C = {'B': '#1D3560', 'b': '#2B5486', 'm': '#6F93B8', 's': '#BCCCDD', 'w': '#EEF3F7',
     'y': '#F2C230', 'E': '#0E1420', 'i': '#F5F7FA', 'f': '#22426E', 'p': '#8FAACB',
     'g': '#5F83AA', 'G': '#FFFFFF'}

# The body, column by column: its top and bottom rows.
XS =  [5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23]
TOP = [11, 10, 10, 9, 9, 8, 8, 7, 7, 7, 7, 7, 7, 8, 8, 9, 9, 10, 11]
BOT = [12, 13, 13, 14, 14, 15, 15, 16, 16, 16, 16, 16, 16, 15, 15, 15, 14, 13, 12]
# The forked tail, by column: (row, colour); the rows shift as it swishes.
TAIL = {4: [(11, 'B'), (12, 'b')],
        3: [(10, 'B'), (11, 'B'), (12, 'b'), (13, 'b')],
        2: [(9, 'B'), (10, 'B'), (13, 'b'), (14, 'b')],
        1: [(8, 'B'), (9, 'B'), (14, 'b'), (15, 'b')],
        0: [(7, 'B'), (16, 'b')]}
SWISH = [0, 0, 1, 1, 1, 0, 0, 0, -1, -1, -1, 0]   # the fork's offset, by frame


def tuna(f):
    g = [[None] * N for _ in range(N)]
    top = dict(zip(XS, TOP))
    bot = dict(zip(XS, BOT))
    for x, a, b in zip(XS, TOP, BOT):
        for y in range(a, b + 1):
            # bands level across the body: dark back, silver stripe, white belly
            g[y][x] = 'B' if y < 10 else 'b' if y == 10 else 'm' if y == 11 else 's' if y == 12 else 'w'
            if x <= 7 and y >= 12:
                g[y][x] = 's' if y == 12 else 'm'
    for x, ps in TAIL.items():
        k = SWISH[f] if x < 3 else 0   # the fork swings; its root stays
        for y, c in ps:
            g[y + k][x] = c
    for x, y in [(12, 6), (13, 6), (14, 6), (13, 5), (14, 5), (14, 4)]:
        g[y][x] = 'f'                                   # dorsal fin
    for x in (6, 8):
        g[top[x] - 1][x] = 'y'; g[bot[x] + 1][x] = 'y'  # finlets
    g[bot[10] + 1][10] = 'y'; g[bot[11] + 1][11] = 'y'
    for x, y in [(15, 12), (14, 12), (13, 13), (14, 13), (12, 13)]:
        g[y][x] = 'p'                                   # pectoral fin
    for y in (11, 12, 13):
        if g[y][17] in ('m', 's', 'b'):
            g[y][17] = 'g'                              # gill
    g[10][19] = 'i'; g[10][20] = 'E'; g[11][19] = 'i'   # eye
    g[12][22] = 'b'                                     # mouth
    # a glint running down the stripe, head to tail, then resting
    gx = 21 - f * 2
    if 6 <= gx <= 21 and g[11][gx] == 'm':
        g[11][gx] = 'G'
        if g[11][gx + 1] == 'm':
            g[11][gx + 1] = 's'
    return g


def frame(f, lit):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    g = tuna(f)
    for y in range(N):
        for x in range(N):
            if g[y][x] is None:
                continue
            c = tuple(int(C[g[y][x]][i:i + 2], 16) / 255 for i in (1, 3, 5))
            if not lit:
                h, s, v = colorsys.rgb_to_hsv(*c)
                c = colorsys.hsv_to_rgb(h, s * 0.5, v * 0.55)
            im.putpixel((x, y), tuple(int(round(v * 255)) for v in c) + (255,))
    return im.resize((N * SC, N * SC), Image.NEAREST)


for name, lit in (('prism_lit', True), ('prism_dark', False)):
    sheet = Image.new('RGBA', (N * SC * FR, N * SC))
    for f in range(FR):
        sheet.paste(frame(f, lit), (f * N * SC, 0))
    sheet.save(f'assets/blocks/{name}.png')
frame(FR - 1, True).save('assets/blocks/prism_icon.png')
