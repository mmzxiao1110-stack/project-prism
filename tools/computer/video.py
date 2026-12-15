"""A no-piston video player: each E shows the next frame of a 16-frame, 8 x 8
animation. A 4-bit counter (E counts) picks a row of a frame ROM; the ROM's 64
outputs fan out into the screen, one staircase channel per screen row."""
from grid import *
from parts import *

R, NL, W, H = 16, 4, 8, 8      # frames, counter bits, screen size
PITCH, ROWP = 8, 17            # pixel pitch across / down

def rows_bits():
    return [[(r >> k) & 1 for k in range(NL)] for r in range(R)]

def build(frames):
    g = Grid()
    rom = [[frames[f][y][x] for y in range(H) for x in range(W)] for f in range(R)]
    dec, OX = decoder_rom(rows_bits(), rom, NL, ["O%d" % j for j in range(W * H)])
    g.paste(dec)
    # ---- frame counter above the decoder: bit k feeds literal k
    top = -17
    for i in range(NL):
        g.paste(acc_cell(i, i == 0, i == NL - 1, out="L%d" % i), 10 * i, top, "c%d_" % i)
    g.power((4, top - 1), "X0")             # bit 0 adds 1 on every E
    for k in range(NL):
        x0, jy = 10 * k + 1, top + 8 + 2 * k
        g.path("L%d" % k, (x0, top + 7), (x0, jy))
        g.path("L%d" % k, (x0, jy), (4 * k + 1, jy))
        g.path("L%d" % k, (4 * k + 1, jy), (4 * k + 1, -1))
    # ---- screen, left of the ROM. Row y is fed by channel y (8 wires, one per pixel)
    Dx, C0 = OX - W * PITCH - 2, 3 * R + 2
    pix = []
    for y in range(H):
        c = C0 + ROWP * y
        for k in range(W):
            j, n = W * y + k, "O%d" % (W * y + k)
            col, xk = OX + 4 * j, Dx + PITCH * k + 3
            g.path(n, (col, 3 * R), (col, c + k))
            g.path(n, (col, c + k), (xk, c + k))
            g.path(n, (xk, c + k), (xk, c + 7))
            g.relay((xk, c + 8))
            p = "px%d_%d" % (k, y)
            g.power((xk, c + 9), p)
            g.wire(p, *[(x, yy) for x in range(xk - 3, xk + 4) for yy in range(c + 9, c + 16)
                        if (x, yy) != (xk, c + 9)])
            pix.append([xk, c + 9])
    return g, pix

# ---- the animation: an apple rolls in from the right, hops, and rolls out left
APPLE = ["...#....",
         "..##.#..",
         ".######.",
         "########",
         "########",
         "########",
         ".######.",
         "..#..#.."]

def frames():
    out = []
    hop = [0, 0, 0, 0, 0, 0, 1, 2, 2, 1, 0, 0, 0, 0, 0, 0]
    for f in range(R):
        dx = [7, 5, 4, 2, 1, 0, 0, 0, 0, 0, -1, -2, -4, -5, -7, -8][f]
        dy = -hop[f]
        fr = [[0] * W for _ in range(H)]
        for y in range(H):
            for x in range(W):
                sx, sy = x - dx, y - dy
                if 0 <= sx < 8 and 0 <= sy < 8 and APPLE[sy][sx] == "#":
                    fr[y][x] = 1
        out.append(fr)
    return out

def level(name="Video"):
    g, pix = build(frames())
    x0, y0, x1, y1 = g.bounds()
    return g.level(name, player=(x0 - 1, y1 + 1))

if __name__ == "__main__":
    for f, fr in enumerate(frames()):
        print(f); print("\n".join("".join("#" if v else "." for v in row) for row in fr))
    g, pix = build(frames())
    x0, y0, x1, y1 = g.bounds(); print(x1 - x0 + 1, "x", y1 - y0 + 1)
    print(g.check()[:10])
