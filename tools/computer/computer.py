"""The TESERRA 4-bit computer: 8 instructions, one 4-bit accumulator, no pistons.
Each E is one clock tick. At PC, picking the row by whether ACC == 0:
    ACC += X ; PC = N
"""
from grid import *
from parts import *

def rows_bits():
    # row r = pc*2 + z ; literal 0 is "ACC != 0", literals 1..3 are PC bits 2, 1, 0
    return [[1 - (r & 1), (r >> 3) & 1, (r >> 2) & 1, (r >> 1) & 1] for r in range(16)]

OUTS = ["N0", "N1", "N2", "X0", "X1", "X2", "X3"]

def rom_of(prog):
    """prog[pc] = (X, N, Xz, Nz): ACC += X, PC = N when ACC != 0; Xz / Nz when ACC == 0."""
    rom = []
    for r in range(16):
        pc, z = r >> 1, r & 1
        x, n, xz, nz = prog.get(pc, (0, pc, 0, pc))
        X, N = (xz, nz) if z else (x, n)
        rom.append([(N >> b) & 1 for b in range(3)] + [(X >> b) & 1 for b in range(4)])
    return rom

def build(prog):
    g = Grid()
    dec, OX = decoder_rom(rows_bits(), rom_of(prog), 4, OUTS, up={0, 1, 2})
    g.paste(dec)                       # column j at x = OX + 4j: N0..N2 out the top, X0..X3 out the bottom
    Y0 = 48
    # ---- accumulator: one row of 4 bits under the decoder
    sx, top = -1, Y0 + 5
    for i in range(4):
        g.paste(acc_cell(i, i == 0, i == 3), sx + 10 * i, top, "a%d_" % i)
        col, pin, jy = OX + 4 * (3 + i), sx + 10 * i + 4, Y0 + 1 + i
        g.path("X%d" % i, (col, Y0 + 1), (col, jy))
        g.path("X%d" % i, (col, jy), (pin, jy))
        g.path("X%d" % i, (pin, jy), (pin, top - 1))
    bus_y = top + 7
    g.path("L0", (sx, bus_y), (-3, bus_y))
    g.path("L0", (-3, bus_y), (-3, -2))
    g.path("L0", (-3, -2), (1, -2)); g.wire("L0", (1, -1))
    # ---- program counter: three D flip-flops above the ROM
    yb = -4
    for b in range(3):
        col, d = OX + 4 * b, 17 + 8 * b
        g.paste(dff_top("N%d" % b, "L%d" % (3 - b)), d - 1, yb - 8, "p%d_" % b)
        g.path("N%d" % b, (col, -1), (col, -2))
        g.path("N%d" % b, (col, -2), (d, -2))
        g.path("N%d" % b, (d, -2), (d, yb + 1))
        q, qy, lx = d + 4, yb - 10 - b, 13 - 4 * b
        g.path("L%d" % (3 - b), (q, yb - 9), (q, qy))
        g.path("L%d" % (3 - b), (q, qy), (lx, qy))
        g.path("L%d" % (3 - b), (lx, qy), (lx, -1))
    return g, sx, top

def cells(sx, top):
    acc = [[sx + 10 * i, top + 3] for i in range(4)]
    pc = [[17 + 8 * b + 4, -4 - 9] for b in range(3)]
    return acc, pc

if __name__ == "__main__":
    g, sx, top = build({})
    print(g.ascii())
    x0, y0, x1, y1 = g.bounds(); print(x1 - x0 + 1, "x", y1 - y0 + 1)

# The program it ships with: count 9 down to 0, then 4, 8, 12, 0, and again.
DEMO = {
    0: (9, 1, 9, 1),     # ACC += 9, go to 1
    1: (15, 1, 4, 2),    # ACC != 0: ACC -= 1, stay   |  ACC == 0: ACC += 4, go to 2
    2: (4, 2, 0, 0),     # ACC != 0: ACC += 4, stay   |  ACC == 0: go to 0
}

def level(prog=DEMO, name="Computer"):
    g, sx, top = build(prog)
    x0, y0, x1, y1 = g.bounds()
    return g.level(name, player=(x0 - 1, y1 + 1))

# Digits of pi: 3 1 4 1 5 9 2 6, then again. Each step adds the difference to
# the next digit (mod 16). 8 instructions = 8 digits.
PI = {
    0: (13, 1, 3, 1),    # 6 -> 3 (start: 0 -> 3)
    1: (14, 2, 0, 1),    # 3 -> 1
    2: (3, 3, 0, 2),     # 1 -> 4
    3: (13, 4, 0, 3),    # 4 -> 1
    4: (4, 5, 0, 4),     # 1 -> 5
    5: (4, 6, 0, 5),     # 5 -> 9
    6: (9, 7, 0, 6),     # 9 -> 2
    7: (4, 0, 0, 7),     # 2 -> 6
}
