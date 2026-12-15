"""Modules for the computer. Each returns a Grid with local coords; nets named
'=x' are shared (not prefixed when pasted)."""
from grid import *

def dff():
    """D flip-flop, 6 wide x 7 tall. Pins: D at (1,0) (from above), CLK line along y=7
    (pin (1,6)), Q leaves at (3,2) going west->? Q net 'Q' covers (5,4),(5,3),(5,2),(4,2),(3,2)."""
    g = Grid()
    g.wire("D", (1, 0))
    g.relay((1, 1))            # sees D
    g.power((1, 2), "X")       # D xor Q
    g.relay((2, 2))            # sees Q (east)
    g.wire("X", (1, 3), (1, 4))
    g.relay((1, 5))            # AND(X, CLK)
    g.power((0, 5)); g.power((2, 5), "T")
    g.wire("=CLK", (1, 6))
    g.wire("T", (3, 5)); g.null((3, 4))
    g.put((4, 5), INDEX)
    g.power((5, 5), "Q")
    g.wire("Q", (5, 4), (5, 3), (5, 2), (4, 2), (3, 2))
    return g

def clock():
    """E -> one-round pulse on CLK. 3 wide: power (0,0) keeps red block (1,0) on; Blinker (1,1) watches
    it (power below at (1,2)) -> CLK wire starts at (1,3)."""
    g = Grid()
    g.power((0, 0), "clksrc"); g.wire("clksrc", (1, 0)); g.fixed["clksrc"] = RED
    g.put((1, 1), SENSOR); g.power((1, 2), "=CLK")
    return g

def decoder_rom(rows_bits, rom, nlits, outs=None, up=()):
    """NOR-plane decoder + XOR-tap ROM. rows_bits[r] = literal bits row r matches;
    rom[r] = output bits of row r. Literal k enters at (4k+1, 0) from above
    (net '=L<k>'); output column j leaves at (OX + 4j, 3*len(rows)) going down
    (net '=O<j>'). Returns (grid, OX)."""
    g = Grid()
    R = len(rows_bits)
    outs = outs or ["O%d" % j for j in range(len(rom[0]))]
    DW = 4 * nlits          # decoder width
    JX = DW + 1             # junction relay x
    RX = DW + 3             # rom origin x
    ncol = len(rom[0])
    for r in range(R):
        y = 3 * r
        for k in range(nlits):
            x = 4 * k
            lit = ("=L%d" % k) if r == 0 else "lit%d_%d" % (k, r)
            g.wire(lit, (x + 1, y))
            g.relay((x + 1, y + 1))
            if r + 1 < R:
                g.power((x + 1, y + 2), "lit%d_%d" % (k, r + 1))
            g.power((x + 2, y + 1), "acc%d_%d" % (r, k + 1))
            g.relay((x + 2, y))
            g.power((x + 3, y), "acc%d_%d" % (r, k + 1))
            g.wire("acc%d_%d" % (r, k + 1), (x + 3, y + 1), (x + 4, y + 1))
            if rows_bits[r][k]:
                g.null((x + 2, y - 1))
        g.relay((JX, y + 1)); g.null((JX, y + 2))
        g.power((JX + 1, y + 1), "row%d_0" % r)
        for j in range(ncol):
            x = RX + 4 * j
            seg = "row%d_%d" % (r, j)
            g.wire(seg, (x, y + 1), (x + 1, y + 1))
            g.relay((x + 2, y + 1))
            if j + 1 < ncol:
                g.power((x + 3, y + 1), "row%d_%d" % (r, j + 1))
            if j in up:     # this column flows upwards: output at the top
                if rom[r][j]:
                    g.wire(seg, (x, y))
                if r < R - 1:
                    g.wire("col%d_%d" % (j, r), (x + 2, y + 2))
                g.power((x + 2, y), ("col%d_%d" % (j, r - 1)) if r > 0 else "=" + outs[j])
                g.relay((x + 1, y))
            else:
                if rom[r][j]:
                    g.wire(seg, (x, y + 2))
                if r > 0:
                    g.wire("col%d_%d" % (j, r), (x + 2, y))
                nxt = ("col%d_%d" % (j, r + 1)) if r + 1 < R else "=" + outs[j]
                g.power((x + 2, y + 2), nxt)
                g.relay((x + 1, y + 2))
    for j in range(ncol):
        g.wire("=" + outs[j], (RX + 4 * j + 2, -1 if j in up else 3 * R))
    return g, RX + 2

def local_clock(g, pin_power, blinker, red, red_power, net):
    """A Blinker on a powered red block: every E it pulses its power block
    `pin_power` (which feeds `net`) for one round."""
    g.power(pin_power, net)
    g.put(blinker, SENSOR)
    g.wire("clk_" + net, red); g.fixed["clk_" + net] = RED
    g.power(red_power, "clk_" + net)

def dff_pc(D="D", Q="Q"):
    """D flip-flop with its own clock. D enters (1,0) from above, Q (=Q) leaves (6,2) east."""
    g = Grid()
    g.wire("=" + D, (1, 0))
    g.relay((1, 1)); g.power((1, 2), "X"); g.relay((2, 2))   # X = D xor Q
    g.wire("X", (1, 3), (1, 4))
    g.relay((1, 5)); g.power((0, 5)); g.power((2, 5), "T")   # AND(X, CLK)
    g.wire("ck", (1, 6))
    local_clock(g, (1, 7), (0, 7), (-1, 7), (-1, 8), "ck")
    g.wire("T", (3, 5)); g.null((3, 4))
    g.put((4, 5), INDEX); g.power((5, 5), "=" + Q)
    g.wire("=" + Q, (5, 4), (5, 3), (5, 2), (4, 2), (3, 2), (6, 2))
    return g

def acc_cell(i, first=False, last=False, out=None):
    """One accumulator bit for a row of bits (10 wide, 8 tall). Local coords:
    carry in (=C<i>) at (0,0) from the left, X enters (4,0) from above,
    carry out leaves (9,0) into the next bit's (0,0), the ACC != 0 bus (=L0)
    runs along y=7. Bit = toggles on X pulses + toggles on carry-in rising."""
    g = Grid()
    if not first:
        g.wire("=C%d" % i, (0, 0))
    g.put((0, 1), INDEX)                    # toggles on carry in
    g.power((0, 2), "a")
    g.put((1, 2), INDEX)                    # toggles on X pulses
    g.wire("T", (2, 1), (2, 2)); g.null((2, 0))
    g.wire("=X%d" % i, (4, 0))
    g.relay((4, 1)); g.power((3, 1), "T"); g.power((5, 1))   # AND(X, CLK)
    g.wire("ck", (4, 2))
    g.power((5, 2), "ck"); g.put((6, 2), SENSOR)
    g.wire("clk", (7, 2)); g.fixed["clk"] = RED; g.power((7, 1), "clk")
    g.wire("a", (0, 3), *[(x, 4) for x in range(0, 9)])
    g.relay((1, 5))
    if out:                                 # bit -> its own output wire (1,7)
        g.power((1, 6), "=" + out); g.wire("=" + out, (1, 7))
    else:                                   # bit -> ACC != 0
        g.power((1, 6), "=L0")
        g.wire("=L0", *[(x, 7) for x in range(0, 10)])
    if not last:
        g.wire("a", (8, 3))
        g.relay((8, 2)); g.null((9, 2))     # NOT bit
        g.power((8, 1), "=C%d" % (i + 1))
        g.wire("=C%d" % (i + 1), (8, 0), (9, 0)); g.null((7, 0))
    return g


def dff_top(D="D", Q="Q"):
    """D flip-flop with its own clock, upside down: D enters (1,8) from below,
    Q leaves (5,-1) upwards."""
    g = Grid()
    g.wire("=" + D, (1, 8))
    g.relay((1, 7)); g.power((1, 6), "X"); g.relay((2, 6))   # X = D xor Q
    g.wire("X", (1, 5), (1, 4))
    g.relay((1, 3)); g.power((0, 3)); g.power((2, 3), "T")   # AND(X, CLK)
    g.wire("ck", (1, 2))
    local_clock(g, (1, 1), (0, 1), (-1, 1), (-1, 0), "ck")
    g.wire("T", (3, 3)); g.null((3, 4))
    g.put((4, 3), INDEX); g.power((5, 3), "Qi", "=" + Q)
    g.wire("Qi", (5, 4), (5, 5), (5, 6), (4, 6), (3, 6))
    g.wire("=" + Q, (5, 2), (5, 1), (5, 0), (5, -1))
    return g
