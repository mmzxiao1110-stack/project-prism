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

def build(prog, display=False):
    g = Grid()
    dec, OX = decoder_rom(rows_bits(), rom_of(prog), 4, OUTS, up={0, 1, 2})
    g.paste(dec)                       # column j at x = OX + 4j: N0..N2 out the top, X0..X3 out the bottom
    Y0 = 48
    # ---- accumulator: one row of 4 bits under the decoder
    sx, top = -1, Y0 + 5
    for i in range(4):
        g.paste(acc_cell(i, i == 0, i == 3, out="BA%d" % i if display else None), sx + 10 * i, top, "a%d_" % i)
        col, pin, jy = OX + 4 * (3 + i), sx + 10 * i + 4, Y0 + 1 + i
        g.path("X%d" % i, (col, Y0 + 1), (col, jy))
        g.path("X%d" % i, (col, jy), (pin, jy))
        g.path("X%d" % i, (pin, jy), (pin, top - 1))
    if display:
        add_display(g, sx, top)
        bus_y = top + 9
        g.path("L0", (sx - 1, bus_y), (-4, bus_y))
        g.path("L0", (-4, bus_y), (-4, -2))
        g.path("L0", (-4, -2), (1, -2)); g.wire("L0", (1, -1))
    else:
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

# ---- 2-digit display (00..15) of ACC, made of lamps
SEGS = ["abcdef", "bc", "abdeg", "abcdg", "bcfg", "acdfg", "acdefg", "abc", "abcdefg", "abcdfg"]
DCOLS = ["T", "e", "f", "a", "b", "g", "c", "d"]   # display ROM columns, left to right (T = tens "1")

def digit(g, ox, oy):
    """7-segment digit of lamps, 6 wide x 11 tall, top-left at (ox, oy)."""
    L = LAMP
    for x in range(1, 5):
        g.put((ox + x, oy), L); g.put((ox + x, oy + 10), L)            # a, d
    for x in range(1, 6):
        g.put((ox + x, oy + 5), L)                                     # g
    for y in (1, 2, 3, 7, 8, 9):
        g.put((ox, oy + y), L); g.put((ox + 5, oy + y), L)             # f e / b c

def add_display(g, sx, top):
    """ACC bits -> a decoder ROM under the accumulator -> two lamp digits.
    Each bit's own wire (BA<i>) also feeds the ACC != 0 line (L0), which runs
    along y = top + 9 and passes the bit wires through Relays (crossings)."""
    for i in range(4):
        X = sx + 10 * i
        g.wire("BA%d" % i, (X, top + 7), (X + 1, top + 8))
        g.relay((X - 1, top + 7))                # bit -> L0 (west)
        g.power((X - 2, top + 7), "L0" if i == 0 else "L0s%d" % i)
        if i:
            g.wire("L0s%d" % i, (X - 2, top + 8))
        g.relay((X + 1, top + 9))                # crossing: bit goes south, L0 goes west
        g.power((X, top + 9), "L0" if i == 0 else "L0s%d" % i)
        g.power((X + 1, top + 10), "B%d" % i)
        if i < 3:
            g.path("L0s%d" % (i + 1), (X + 9, top + 9), (X + 2, top + 9))
    # bits down to the decoder's literals at x = 4k
    # The display decoder sits to the right of the CPU, level with its ROM:
    # each bit runs down, right, up the CPU's right side, and into literal k.
    C0 = g.bounds()[2] + 3                  # first free column right of the CPU
    DX, DY = C0 + 7, 0
    for k in range(4):
        x0, jy = sx + 10 * k + 1, top + 12 + 2 * (3 - k)
        cx, ty, tx = C0 + 2 * (3 - k), DY - 2 - 2 * k, DX + 4 * k + 1
        g.path("B%d" % k, (x0, top + 11), (x0, jy))
        g.path("B%d" % k, (x0, jy), (cx, jy))
        g.path("B%d" % k, (cx, jy), (cx, ty))
        g.path("B%d" % k, (cx, ty), (tx, ty))
        g.path("B%d" % k, (tx, ty), (tx, DY - 1))
    rows = [[(v >> k) & 1 for k in range(4)] for v in range(16)]
    rom = [[int(v >= 10)] + [int(s in SEGS[v % 10]) for s in DCOLS[1:]] for v in range(16)]
    dec, OX = decoder_rom(rows, rom, 4, ["S" + c for c in DCOLS])
    for c in list(dec.net):                      # literal k is B<k>, not the CPU's L<k>
        if dec.net[c].startswith("=L"):
            dec.net[c] = "=B" + dec.net[c][2:]
    g.paste(dec, DX, DY, "d_")
    # outputs -> segments. ox, oy: ones digit; tens digit 15 to its left
    by, src = DY + 3 * 16, {c: DX + OX + 4 * j for j, c in enumerate(DCOLS)}
    ox = src["a"] - 2
    oy, tx = by + 16, ox - 15
    turn = {"e": 0, "g": 2, "T": 4, "b": 6, "f": 8, "d": 10, "a": 0, "c": 0}
    dst = {"T": tx + 8, "e": ox - 5, "f": ox - 3, "a": ox + 2, "b": ox + 10, "g": ox + 12, "c": ox + 14, "d": ox + 16}
    for c in DCOLS:
        n, ty = "S" + c, by + 2 + turn[c]
        g.path(n, (src[c], by), (src[c], ty))
        g.path(n, (src[c], ty), (dst[c], ty))
    digit(g, ox, oy); digit(g, tx, oy)
    for c, y in (("b", 2), ("g", 5), ("c", 8)):
        g.path("S" + c, (dst[c], by + 2 + turn[c]), (dst[c], oy + y))
        g.path("S" + c, (dst[c], oy + y), (ox + 8, oy + y))
        g.relay((ox + 7, oy + y)); g.power((ox + 6, oy + y))
    g.path("Sf", (dst["f"], by + 2 + turn["f"]), (dst["f"], oy + 2))
    g.relay((ox - 2, oy + 2)); g.power((ox - 1, oy + 2))
    g.path("Se", (dst["e"], by + 2 + turn["e"]), (dst["e"], oy + 8))
    g.path("Se", (dst["e"], oy + 8), (ox - 3, oy + 8))
    g.relay((ox - 2, oy + 8)); g.power((ox - 1, oy + 8))
    g.path("Sa", (dst["a"], by + 2 + turn["a"]), (dst["a"], oy - 3))
    g.relay((ox + 2, oy - 2)); g.power((ox + 2, oy - 1))
    g.path("Sd", (dst["d"], by + 2 + turn["d"]), (dst["d"], oy + 13))
    g.path("Sd", (dst["d"], oy + 13), (ox + 2, oy + 13))
    g.relay((ox + 2, oy + 12)); g.power((ox + 2, oy + 11))
    # tens: only b and c, both from one wire
    g.path("ST", (dst["T"], by + 2 + turn["T"]), (dst["T"], oy + 8))
    for y in (2, 8):
        g.relay((tx + 7, oy + y)); g.power((tx + 6, oy + y))
    g.notes["ones"], g.notes["tens"] = (ox, oy), (tx, oy)

def disp_cells(g):
    """Cells to read for the display: ones a..g, then tens b, c."""
    (ox, oy), (tx, ty) = g.notes["ones"], g.notes["tens"]
    at = {"a": (2, 0), "b": (5, 2), "c": (5, 8), "d": (2, 10), "e": (0, 8), "f": (0, 2), "g": (2, 5)}
    return [[ox + at[s][0], oy + at[s][1]] for s in "abcdefg"] + [[tx + 5, oy + 2], [tx + 5, oy + 8]]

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

def level(prog=DEMO, name="Computer", display=False):
    g, sx, top = build(prog, display)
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
