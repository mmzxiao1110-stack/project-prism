"""Bad Apple!! on a 32 x 24 Lamp screen: each E shows the next frame.

Frames are the opening of the video (from frame 40, every 8th frame, 32 of
them), boxed down to 32 x 24 and cut to black / white (badapple_frames.txt).

A 5-bit counter picks a row of a frame ROM. There are two ROMs, one each side
of the screen, so each screen row is fed from both ends: the left ROM lights
the left 16 pixels, the right ROM the right 16. Each output wire drops down
beside the screen to its row's gutter (16 wires, one per pixel, a staircase so
nothing crosses), runs along it to its pixel and ends in a relay that holds
the pixel's power block; the power block lights the pixel's Lamp.
"""
import os
from grid import *
from parts import decoder_rom, acc_cell
from lifekit import LifeGrid, LAMPC, level_of

R, NL, W, H = 32, 5, 32, 24     # frames, counter bits, screen size
HALF = W // 2
P = 40                          # pixel pitch across
LH = 23                         # lamp height
RP = HALF + 1 + LH              # row pitch: gutter, relay row, lamp
NA = HALF * H                   # outputs per ROM
HERE = os.path.dirname(os.path.abspath(__file__))


def load_frames(path=os.path.join(HERE, "badapple_frames.txt")):
    blocks = open(path).read().strip("\n").split("\n\n")
    out = [[[1 if ch == "#" else 0 for ch in row] for row in b.split("\n")] for b in blocks]
    assert len(out) >= R and all(len(f) == H and all(len(r) == W for r in f) for f in out)
    return out[:R]


def relabel(g, fn):
    """A copy of g with every net name n replaced by fn(n)."""
    out = Grid()
    out.cell = dict(g.cell)
    out.net = {c: fn(n) for c, n in g.net.items()}
    out.feeds = {c: {fn(n) for n in ns} for c, ns in g.feeds.items()}
    out.fixed = {fn(n): v for n, v in g.fixed.items()}
    return out


def lits(pfx):
    """Maps a part's literal nets L<k> to <pfx><k>, and prefixes the rest."""
    def fn(n):
        if n[0] == "=":
            return fn(n[1:])
        if n[0] == "L" and n[1:].isdigit():
            return pfx + n[1:]
        return n if n[0] in "AB" and n[1:].isdigit() else pfx + "_" + n
    return fn


def counter():
    """NL-bit counter, +1 per E. Bit k leaves on net L<k> at (4k+1, -1),
    right above a decoder's literal input at (4k+1, 0)."""
    g = Grid()
    top = -19
    for i in range(NL):
        g.paste(acc_cell(i, i == 0, i == NL - 1, out="L%d" % i), 10 * i, top, "c%d_" % i)
    g.power((4, top - 1), "X0")             # bit 0 adds 1 on every E
    for k in range(NL):
        x0, jy = 10 * k + 1, top + 8 + 2 * k
        g.path("L%d" % k, (x0, top + 7), (x0, jy))
        g.path("L%d" % k, (x0, jy), (4 * k + 1, jy))
        g.path("L%d" % k, (4 * k + 1, jy), (4 * k + 1, -1))
    return g


def rows_bits():
    return [[(r >> k) & 1 for k in range(NL)] for r in range(R)]


BK = 48                         # ROM columns per bank (one counter + decoder each)
HH = H // 2                     # rows fed from above (the rest from below)
NB = HALF * HH // BK            # banks per side per half


def mirror_y(g):
    out = Grid()
    out.cell = {(x, -y): v for (x, y), v in g.cell.items()}
    out.net = {(x, -y): v for (x, y), v in g.net.items()}
    out.feeds = {(x, -y): v for (x, y), v in g.feeds.items()}
    out.fixed = dict(g.fixed)
    return out


def bank(rom, outs, pfx):
    """Counter + decoder + ROM for len(rom[0]) outputs, nets prefixed."""
    dec, OX = decoder_rom(rows_bits(), rom, NL, outs)
    keep = set(outs)
    fn = lambda n: n if n in keep else pfx + n
    g = Grid()
    g.paste(relabel(dec, lambda n: fn(n[1:] if n[0] == "=" else n)))
    g.paste(relabel(counter(), fn))
    return g, OX


def slots():
    """For each (side, half, j) the screen row, pixel and gutter track of ROM
    column j (j counts the half's columns left to right). Columns nearest the
    screen feed the rows nearest their ROMs, so no two wires cross."""
    n = HALF * HH
    out = {}
    for j in range(n):
        q = n - 1 - j
        out["A", 0, j] = (q // HALF, HALF - 1 - q % HALF, q % HALF)
        out["B", 0, j] = (j // HALF, HALF + j % HALF, j % HALF)
        out["A", 1, j] = (HH + j // HALF, HALF - 1 - j % HALF, j % HALF)
        out["B", 1, j] = (HH + q // HALF, HALF + q % HALF, q % HALF)
    return out


def build(frames):
    g = LifeGrid()
    sl = slots()
    _, OX = decoder_rom(rows_bits(), [[0] * BK for _ in range(R)], NL)
    BW = OX + 4 * BK + 2              # bank pitch
    SX = NB * BW + 2                  # screen's left edge
    OB = SX + P * W + 4               # right banks' origin
    Y0 = 3 * R + 2                    # first gutter
    YB = Y0 + RP * H + 1 + 3 * R      # bottom banks' mirror line (outputs at YB - 3R)
    pix = [[None] * W for _ in range(H)]
    for side, base in (("A", 0), ("B", OB)):
        for half in (0, 1):
            for b in range(NB):
                js = range(b * BK, (b + 1) * BK)
                rom = [[frames[f][sl[side, half, j][0]][sl[side, half, j][1]] for j in js] for f in range(R)]
                outs = ["%s%d_%d" % (side, half, j) for j in js]
                bg, _ = bank(rom, outs, "%s%d%d_" % (side, half, b))
                if half:
                    g.paste(mirror_y(bg), base + b * BW, YB)
                else:
                    g.paste(bg, base + b * BW, 0)
            for j in range(HALF * HH):
                y, k, i = sl[side, half, j]
                n = "%s%d_%d" % (side, half, j)
                cx = base + (j // BK) * BW + OX + 4 * (j % BK)
                G = Y0 + RP * y
                xk = SX + P * k + P // 2
                g.path(n, (cx, YB - 3 * R if half else 3 * R), (cx, G + i))
                g.path(n, (cx, G + i), (xk, G + i))
                g.path(n, (xk, G + i), (xk, G + HALF - 1))
                g.relay((xk, G + HALF))
                lamp = "px%d_%d" % (k, y)
                g.power((xk, G + HALF + 1), lamp)
                g.fixed[lamp] = LAMPC
                g.wire(lamp, *[(x, yy) for x in range(SX + P * k + 1, SX + P * (k + 1))
                               for yy in range(G + HALF + 1, G + HALF + 1 + LH)
                               if (x, yy) != (xk, G + HALF + 1)])
                pix[y][k] = (xk, G + HALF + 2)
    return g, pix


def level(name="Bad Apple"):
    g, pix = build(load_frames())
    x0, y0, x1, y1 = g.bounds()
    return level_of(g, name, player=(x0 - 1, y1 + 1)), pix


if __name__ == "__main__":
    import time
    t = time.time()
    g, pix = build(load_frames())
    x0, y0, x1, y1 = g.bounds()
    print(x1 - x0 + 1, "x", y1 - y0 + 1, len(g.cell), "cells", round(time.time() - t, 1), "s")
    print(g.check()[:10])
