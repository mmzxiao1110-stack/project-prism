# Prism block art: a beacon. A glass cube, bevelled with light from the top
# left so it bulges (no outline), standing on a dark base inside, with a
# white core in the middle that glows: lit, its halo pulses; unlit, the core
# is grey and the glass dim.
# 24x24 logical pixels, scaled x4 -> 96px tiles, 12-frame sheets.
import math
from PIL import Image
N, SC, FR = 24, 4, 12


def inside(x, y):
    cx, cy = min(x, N - 1 - x), min(y, N - 1 - y)
    return cx + cy >= 2          # chamfered corners


def hexc(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def mix(a, b, k):
    return tuple(a[i] + (b[i] - a[i]) * k for i in range(3))


GLASS = hexc('#9FD8E6')       # the glass, seen through to the dark inside
GLASS_HI = hexc('#DDF6FB')    # its lit bevel (top and left)
GLASS_LO = hexc('#5C9DB3')    # its shaded bevel (bottom and right)
INSIDE = hexc('#2A3A4E')      # the dark inside of the cube
BASE = hexc('#1A2230')        # the dark base the core sits on
BASE_TOP = hexc('#34465E')
WHITE = (1.0, 1.0, 1.0)
HALO = hexc('#CFF3FF')
GREY = hexc('#7C8A99')


def frame(f, lit):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    pulse = 0.5 + 0.5 * math.sin(f / FR * math.tau)
    for y in range(N):
        for x in range(N):
            if not inside(x, y):
                continue
            d = min(x, y, N - 1 - x, N - 1 - y)   # how far in from the edge
            if d < 3:
                # the glass shell: bevelled, lit from the top left
                c = GLASS
                if d == 0:
                    c = GLASS_HI if x + y < N - 1 else GLASS_LO
                elif d == 1:
                    c = mix(GLASS, GLASS_HI if x + y < N - 1 else GLASS_LO, 0.5)
            else:
                # seen through the glass: the dark inside, the base, the core
                c = mix(INSIDE, GLASS, 0.18)
                if y >= 16:
                    c = BASE_TOP if y == 16 else BASE
                # the core sits on the base; its glow rings it, and a beam
                # rises from it to the top of the glass
                cx, cy = x - 11.5, y - 12.5
                r = max(abs(cx), abs(cy))          # square rings round the core
                if r <= 3.0 and y <= 15:
                    c = WHITE if lit else GREY
                elif lit and y <= 15:
                    a = 0.7 + 0.3 * pulse
                    for edge, k in ((4.0, 0.7), (5.0, 0.42), (6.0, 0.2)):
                        if r <= edge:
                            c = mix(c, HALO, k * a)
                            break
                    if abs(cx) <= 1.0 and y < 10:
                        c = mix(c, WHITE, 0.45 + 0.35 * pulse)   # the beam
            if not lit:
                c = tuple(v * 0.6 for v in c)
            im.putpixel((x, y), tuple(int(round(v * 255)) for v in c) + (255,))
    return im.resize((N * SC, N * SC), Image.NEAREST)


for name, lit in (('prism_lit', True), ('prism_dark', False)):
    sheet = Image.new('RGBA', (N * SC * FR, N * SC))
    for f in range(FR):
        sheet.paste(frame(f, lit), (f * N * SC, 0))
    sheet.save(f'assets/blocks/{name}.png')
frame(3, True).save('assets/blocks/prism_icon.png')
