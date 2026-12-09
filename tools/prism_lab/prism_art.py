# Prism block art: a square gem whose whole face is a flush rainbow (no bevel, no facets).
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
            # flush: no bevel or facet lines, just the rainbow edge to edge
            im.putpixel((x, y), (int(r*255), int(g*255), int(b*255), 255))
    return im.resize((N*SC, N*SC), Image.NEAREST)
for name, lit in (('prism_lit', True), ('prism_dark', False)):
    sheet = Image.new('RGBA', (N*SC*FR, N*SC))
    for f in range(FR): sheet.paste(frame(f, lit), (f*N*SC, 0))
    sheet.save(f'assets/blocks/{name}.png')
frame(0, True).save('assets/blocks/prism_icon.png')
big = Image.new('RGBA', (96*4+30, 96), (20,24,40,255))
for f in range(4): big.paste(frame(f*3, True), (f*(96+10), 0), frame(f*3, True))

