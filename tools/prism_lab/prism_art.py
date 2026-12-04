# Prism block art: a square glass gem whose whole face is a bright rainbow.
# 24x24 logical pixels, scaled x4 -> 96px tiles, 12-frame sheets.
import colorsys, math
from PIL import Image
N, SC, FR = 24, 4, 12
def inside(x, y):
    # chamfered square: cut 2px corners
    cx, cy = min(x, N-1-x), min(y, N-1-y)
    return cx + cy >= 2
def rim(x, y):
    return any(not (0 <= x+dx < N and 0 <= y+dy < N and inside(x+dx, y+dy)) for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)))
def frame(f, lit):
    im = Image.new('RGBA', (N, N), (0,0,0,0))
    t = f / FR
    for y in range(N):
        for x in range(N):
            if not inside(x, y): continue
            u, v = (x+0.5)/N - 0.5, (y+0.5)/N - 0.5
            # rainbow swirls around the centre and drifts diagonally
            ang = math.atan2(v, u) / (2*math.pi)
            hue = (ang + (u+v)*0.35 - t) % 1.0
            r2 = math.hypot(u, v) / 0.707
            sat = 0.42 + 0.22*r2
            val = 1.0 - 0.10*r2
            if not lit:
                sat *= 0.35; val *= 0.45
            r, g, b = colorsys.hsv_to_rgb(hue, sat, val)
            # glass bevel: light from the top left
            if rim(x, y):
                k = 0.55 if (x+y) < N-1 else -0.35
            elif x in (1, N-2) or y in (1, N-2):
                k = 0.25 if (x+y) < N-1 else -0.15
            else:
                k = 0.0
            # facet diagonals (cut lines from the corners to the centre)
            if (x == y or x == N-1-y) and 3 <= x <= N-4 and abs(x-11.5) > 2:
                k += 0.18
            if k > 0: r, g, b = r+(1-r)*k, g+(1-g)*k, b+(1-b)*k
            else: r, g, b = r*(1+k), g*(1+k), b*(1+k)
            im.putpixel((x, y), (int(r*255), int(g*255), int(b*255), 255))
    if lit:
        # a sparkle that twinkles in the top-left facet
        s = abs(math.sin(t*math.pi*2))
        a = int(160 + 95*s)
        for p in ((6,5),(5,6),(6,6),(7,6),(6,7)):
            im.putpixel(p, (255,255,255,a if p != (6,6) else 255))
        # bright core
        for p in ((11,11),(12,11),(11,12),(12,12)):
            c = im.getpixel(p); im.putpixel(p, tuple(int(c[i]+(255-c[i])*0.7) for i in range(3))+(255,))
    return im.resize((N*SC, N*SC), Image.NEAREST)
for name, lit in (('prism_lit', True), ('prism_dark', False)):
    sheet = Image.new('RGBA', (N*SC*FR, N*SC))
    for f in range(FR): sheet.paste(frame(f, lit), (f*N*SC, 0))
    sheet.save(f'assets/blocks/{name}.png')
frame(0, True).save('assets/blocks/prism_icon.png')
big = Image.new('RGBA', (96*4+30, 96), (20,24,40,255))
for f in range(4): big.paste(frame(f*3, True), (f*(96+10), 0), frame(f*3, True))
big.resize((big.width*2, big.height*2), Image.NEAREST).save('/tmp/prism_preview.png')
