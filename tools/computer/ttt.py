"""Tic-tac-toe against a machine that can't be beaten (levels/machines/tictactoe.json).

You stand in a 3 x 3 pen walled with Switches: each square but the centre
has a Switch of its own in the wall next to it (the centre is "no Switch
on"). Press E to play your X on the square you're standing on. The machine
answers with its O. The board is the 3 x 3 Lamp display.

    pen           what you stand on; 8 Switches + "none of them" = 9 squares
    X / O bits    18 Index flip-flops over the ROM (one per square and player)
    ROM           ttt_rom.py: the board picks a row; the row says READY + the
                  empty squares (your turn), where O goes (its turn), or DRAW
    go            E pulse AND ready AND (the square you're on is empty)
    ready         an Index pair: go turns it off, READY coming back turns it on
    display       X / O lamps per square, plus WIN, DRAW and YOUR TURN lamps

Everything but the ROM sits above it and is wired by router.py.
"""
import sys
from grid import *
from parts import decoder_rom
from lifekit import LifeGrid, LAMPC, level_of
from router import Tile
import ttt_rom

BLACK, HOLD_BLACK = 8, 0

# literal m (x = 4m + 1 on the ROM's top edge): X_k = 2k, O_k = 18 + 2k, odd ones unused.
# The O columns leave the ROM's top in reverse order (O8 first), so the wires
# back to the O bits nest instead of crossing.
LIT = {}
for _k in range(9):
    LIT["X", _k] = 2 * _k + 1          # odd: literal 0 (x = 1) would box the gate in
    LIT["O", _k] = 18 + 2 * _k + 1
NL = 36
# display outputs: per board column c, the squares top to bottom, X then O --
# the order their wires peel off a channel left of that column
DISP = ["D%s%d" % (w, 3 * r + c) for c in range(3) for r in range(3) for w in "XO"]
ORDER = ["O%d" % k for k in range(8, -1, -1)] + ["READY"] + ["E%d" % k for k in range(8, -1, -1)] + \
    ["WIN", "DRAW"] + DISP
UP = set(range(len(ttt_rom.OUTS)))       # every output leaves through the top

TW, TH = 400, 200
# the power-on delay: DL_ROWS rows of DL_N buffer stages (wire, relay, power)
DL_ROWS, DL_N, ARM_X = 13, 115, 345
CK_ROWS, CK_N, CKX, CKY = 2, 22, 20, -150   # the E pulse's delay line (2 rows)     # routing tile: x 0..TW-1, machine y -TH+3 .. 2
OY = TH - 3


def rom():
    rows, data, nl = ttt_rom.rom(LIT)
    rows = [r + [0] * (NL - nl) for r in rows]
    perm = [ttt_rom.OUTS.index(o) for o in ORDER]
    data = [[d[i] for i in perm] for d in data]
    outs = ["r" + o for o in ORDER]
    g, OX = decoder_rom(rows, data, NL, outs, up=UP)
    return g, OX, len(rows)


class Board:
    """The tile, in machine coordinates (y < 0 above the ROM)."""

    def __init__(self):
        self.t = Tile(TW, TH)
        self.t.cross_cost = 40         # go round rather than through
        self.bedrock = []

    def c(self, x, y):
        return (x, y + OY)

    def P(self, x, y, *nets):
        self.t.P(self.c(x, y), *nets)

    def R(self, x, y, **watch):
        self.t.R(self.c(x, y), **watch)

    def I(self, x, y, side, net):
        self.t.I(self.c(x, y), side, net)

    def B(self, x, y, side, net):
        self.t.B(self.c(x, y), side, net)

    def N(self, x, y):
        self.t.N(self.c(x, y))

    def lay(self, net, *cells):
        self.t.lay(net, *[self.c(x, y) for x, y in cells])

    def keep(self, *cells):
        for x, y in cells:
            self.t.keep.add(self.c(x, y))

    def piece(self, x, y, code):
        self.t._put(self.c(x, y), code)

    def black(self, x, y):
        self.piece(x, y, BLACK)
        self.bedrock.append((x, y))

    # ------------------------------------------------------------ parts
    def frozen_index(self, x, y, trig, out_nets, up=True):
        """Index at (x, y), its power block on the far side from the ROM...
        Layout (up=True): trigger pin at (x, y-1) (net trig, frozen by a null at
        (x+1, y-1)), Index at (x, y), power at (x, y+1) feeding out_nets."""
        d = -1 if up else 1
        self.I(x, y, "N" if up else "S", trig)
        self.P(x, y - d, *out_nets)
        self.lay(trig, (x, y + d))
        self.t.nullok.add(trig)
        self.N(x + 1, y + d)
        self.keep((x - 1, y), (x + 1, y), (x + 2, y + d), (x + 1, y + 2 * d))

    def relay1(self, x, y, watch_side, net, out, null=None):
        """Relay at (x, y) watching `net` on watch_side, its power opposite
        feeding `out`; a null on side `null` inverts it."""
        dx, dy = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}[watch_side]
        self.R(x, y, **{watch_side: net})
        self.P(x - dx, y - dy, *([out] if isinstance(out, str) else out))
        sides = [(x + dy, y + dx), (x - dy, y - dx)]
        if null:
            nx, ny = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}[null]
            self.N(x + nx, y + ny)
            sides = [s for s in sides if s != (x + nx, y + ny)]
            for q in [(x + nx + a, y + ny + b) for a, b in DIRS if (x + nx + a, y + ny + b) != (x, y)]:
                self.keep(q)
        self.keep(*sides)

    def and2(self, x, y, a, b, out, out2=None, axis="NS"):
        """AND relay at (x, y). axis NS: watches W (a) and E (b), powers N
        (out2) and S (out). axis EW: watches N (a) and S (b), powers W (out2)
        and E (out)."""
        if axis == "NS":
            self.R(x, y, W=a, E=b)
            self.P(x, y + 1, *([out] if out else []))
            self.P(x, y - 1, *([out2] if out2 else []))
        else:
            self.R(x, y, N=a, S=b)
            self.P(x + 1, y, *([out] if out else []))
            self.P(x - 1, y, *([out2] if out2 else []))


def lamp_x(x0, y0, n=7):
    """A connected X: two staircase diagonals through an n x n box."""
    cells = set()
    for i in range(n):
        cells.add((x0 + i, y0 + i)); cells.add((x0 + n - 1 - i, y0 + i))
        if i + 1 < n:
            cells.add((x0 + i + 1, y0 + i)); cells.add((x0 + n - 2 - i, y0 + i))
    return sorted(cells)


def lamp_ring(x0, y0, n, gap=()):
    cells = [(x0 + i, y0) for i in range(n)] + [(x0 + i, y0 + n - 1) for i in range(n)] + \
            [(x0, y0 + j) for j in range(1, n - 1)] + [(x0 + n - 1, y0 + j) for j in range(1, n - 1)]
    return [c for c in cells if c not in gap]


def lamp_box(x0, y0, w, h):
    return [(x0 + i, y0 + j) for i in range(w) for j in range(h)]


# the pen: interior (0..2, 0..2) from PEN; per square: switch, its power, the stopper
PEN_SW = {0: ((0, -1), (0, -2), (0, -3)), 1: ((1, -1), (1, -2), (1, -3)),
          2: ((3, 0), (4, 0), (5, 0)), 5: ((3, 1), (4, 1), (5, 1)),
          8: ((2, 3), (2, 4), (2, 5)), 7: ((1, 3), (1, 4), (1, 5)),
          6: ((-1, 2), (-2, 2), (-3, 2)), 3: ((-1, 1), (-2, 1), (-3, 1))}
STUB = 5
PEN_WALL = [(2, -1), (3, 2), (0, 3), (-1, 0)]
PEN_CORNER = [(-1, -1), (3, -1), (3, 3), (-1, 3)]
# from each Switch's power: the wire out to the ring (pen-relative) and the way it runs
# per square: the wire from its Switch's power out to its buffer relay
# (pen-relative), the way the buffer faces, and which way the ring runs there
def _path(*legs):
    cells = [legs[0]]
    for x, y in legs[1:]:
        while cells[-1] != (x, y):
            cx, cy = cells[-1]
            cells.append((cx + (x > cx) - (x < cx), cy + (y > cy) - (y < cy)))
    return cells
PEN_OUT = {0: (_path((-1, -2), (-1, -4), (-5, -4), (-5, -10)), "N"),
           1: (_path((2, -2), (2, -10)), "N"),
           2: (_path((4, -1), (4, -3), (14, -3)), "E"),
           5: (_path((4, 2), (6, 2), (6, 4), (14, 4)), "E"),
           8: (_path((3, 4), (3, 6), (5, 6), (5, 14)), "S"),
           7: (_path((0, 4), (0, 7), (-2, 7), (-2, 14)), "S"),
           6: (_path((-2, 3), (-4, 3), (-4, 5), (-12, 5)), "W"),
           3: (_path((-2, 0), (-4, 0), (-4, -1), (-12, -1)), "W")}
RING = [0, 1, 2, 5, 8, 7, 6, 3]          # clockwise; the OR chain runs this way


def build():
    rg, OX, R = rom()
    b = Board()
    t = b.t
    # ---- keep the ROM out of the tile: its top rows are pieces / wires, the rest kept
    for (x, y), v in rg.cell.items():
        if y > 2 or not (0 <= x < TW):
            continue
        if (x, y) in rg.net:
            b.lay(rg.net[(x, y)].lstrip("="), (x, y))
        else:
            b.t._put(b.c(x, y), v)
            if v == POWER:
                b.t.feeds[b.c(x, y)] = {n.lstrip("=") for n in rg.feeds[(x, y)]}
    for x in range(TW):
        for y in range(0, 3):
            if b.c(x, y) not in t.piece and b.c(x, y) not in t.wire:
                b.keep((x, y))
    for x in range(TW):                    # margins: nothing wraps around the tile
        b.keep((x, -OY))
    for y in range(-OY, 3):
        b.keep((TW - 1, y))         # x = 0 may hold wires: TW-1 stops the wrap
    # ---- the 18 bits: power at y=-2 feeds the literal (x, -1) and a state copy
    for (who, k), m in LIT.items():
        x = 4 * m + 1
        b.lay("L%d" % m, (x, -1))
        b.frozen_index(x, -3, "t%s%d" % (who, k), ["L%d" % m, "s%s%d" % (who, k)])
        if who == "X":                       # t = sel AND go
            b.and2(x, -6, "sel%d" % k, "go", "t%s%d" % (who, k))
        else:                                # t = the ROM's O move AND arm
            b.and2(x, -6, "rO%d" % k, "arm", "t%s%d" % (who, k))
    # ---- the pen. Each Switch's power runs out to a buffer relay; the buffer's
    #   power feeds the square's wire (q<k>) on out, and a short spur of the ring
    #   beside it. The ring is an OR chain going clockwise: each link touches one
    #   buffer power and is carried over that square's wire by a crossing relay,
    #   so the last link is "any of the 8 Switches" -- NOT that is the centre.
    PX, PY = 100, -75
    for k, (sw, pw, st) in PEN_SW.items():
        b.piece(PX + sw[0], PY + sw[1], 17)        # Switch
        b.P(PX + pw[0], PY + pw[1], "p%d" % k)
        b.black(PX + st[0], PY + st[1])
    for x, y in PEN_WALL:
        b.black(PX + x, PY + y)
    b.keep(*[(PX + x, PY + y) for x, y in PEN_CORNER])
    b.keep(*[(PX + x, PY + y) for x in range(3) for y in range(3)])
    player = (PX + 1, PY + 1)
    D4 = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}
    CW = {"N": (1, 0), "E": (0, 1), "S": (-1, 0), "W": (0, -1)}
    OPP = {"N": "S", "S": "N", "E": "W", "W": "E"}
    at = lambda base, *vs: (PX + base[0] + sum(v[0] for v in vs), PY + base[1] + sum(v[1] for v in vs))
    neg = lambda v, n=1: (-v[0] * n, -v[1] * n)
    mul = lambda v, n: (v[0] * n, v[1] * n)
    rgn = lambda i: "rg%d" % i
    for i, k in enumerate(RING):
        path, side = PEN_OUT[k]
        o, tt = D4[side], CW[side]
        b.lay("p%d" % k, *[at(c) for c in path])
        e = path[-1]
        P = (e[0] + 2 * o[0], e[1] + 2 * o[1])     # the buffer's power
        b.R(*at(e, o), **{OPP[side]: "p%d" % k})
        b.keep(at(e, o, tt), at(e, o, neg(tt)))
        b.P(*at(P), "q%d" % k, rgn(i - 1))
        b.lay("q%d" % k, at(P, o), at(P, mul(o, 2)))
        # spur of the link coming in: P - t, P - 2t, out to P - 2t + 3o, P - t + 3o
        b.lay(rgn(i - 1), at(P, neg(tt)), at(P, neg(tt, 2)), at(P, neg(tt, 2), o),
              at(P, neg(tt, 2), mul(o, 2)), at(P, neg(tt, 2), mul(o, 3)), at(P, neg(tt), mul(o, 3)))
        C = at(P, mul(o, 3))                          # crossing: q out, the ring on
        b.t.R(b.c(*C), **{{(0, -1): "N", (0, 1): "S", (1, 0): "E", (-1, 0): "W"}[neg(o)]: "q%d" % k,
                          {(0, -1): "N", (0, 1): "S", (1, 0): "E", (-1, 0): "W"}[neg(tt)]: rgn(i - 1)})
        b.P(*at(P, mul(o, 4)), "sel%d" % k)
        b.P(*at(P, tt, mul(o, 3)), rgn(i))
        b.keep(at(P, tt, mul(o, 2)), at(P, tt, mul(o, 4)), at(P, neg(tt), mul(o, 2)), at(P, neg(tt), mul(o, 4)))
        b.lay("sel%d" % k, *[at(P, mul(o, 4 + j)) for j in range(1, 1 + STUB)])
    # the last link runs up the left side into NOT: sel4 = no Switch on
    b.lay(rgn(7), *[(PX - 17, PY + y) for y in range(-3, -7, -1)])
    b.relay1(PX - 17, PY - 7, "S", rgn(7), "sel4", null="W")
    b.lay("sel4", *[(PX - 17, PY - 9 - j) for j in range(STUB)])

    # ---- emsel = OR over k of (sel<k> AND E<k>): a row of AND relays right
    #   above the ROM's E outputs (rE<k> runs straight up into the S pin, sel<k>
    #   comes straight down into the N pin). A power block joins no wires, so
    #   the OR is a chain four rows lower, flowing right to left: each link is
    #   one wire touching the AND powers on either side of it (via the cell
    #   between them) and the previous link's crossing power, and a crossing
    #   relay carries it over the next rE wire to the left.
    EY = -20
    CY = EY + 4
    xs = [OX + 4 * ORDER.index("E%d" % (8 - j)) for j in range(9)]   # left to right: E8 .. E0
    link = lambda j: "emsel" if j < 0 else "ems%d" % j
    for j, ex in enumerate(xs):
        k = 8 - j
        b.R(ex, EY, N="sel%d" % k, S=("rEu%d" if j < 8 else "rE%d") % k)
        b.P(ex - 1, EY, link(j - 1))
        b.P(ex + 1, EY, *([link(j)] if j < 8 else []))
        b.lay("sel%d" % k, *[(ex, EY - i) for i in range(1, 6)])   # come in from straight above
        if j == 8:                                 # the chain starts left of the last rE wire
            b.lay("rE%d" % k, *[(ex, y) for y in range(-1, EY, -1)])
            continue
        b.lay("rE%d" % k, *[(ex, y) for y in range(-1, CY, -1)])   # up from the ROM to the chain
        # link j: the cell between the relays, down to CY
        b.lay(link(j), *[(ex + 2, y) for y in range(EY, CY + 1)], (ex + 1, CY))
        b.R(ex, CY, S="rE%d" % k, E=link(j))      # crossing: rE up, the chain left
        b.P(ex, CY - 1, "rEu%d" % k)
        b.P(ex - 1, CY, link(j - 1))
        b.lay("rEu%d" % k, (ex, CY - 2), (ex, EY + 1))
        b.keep((ex - 1, CY - 1), (ex + 1, CY - 1), (ex - 1, CY + 1), (ex + 1, CY + 1))
    # emsel leaves the chain's left end and READY its own column, both straight
    # up past the O wires, so neither boxes in the E row's sel pins
    xr = OX + 4 * ORDER.index("READY")
    b.lay("emsel", *[(xr + 2, y) for y in range(CY, -37, -1)])
    b.lay("rREADY", *[(xr, y) for y in range(-1, -37, -1)])
    # ---- E clock, go and ready: above the O wires, left of the E row
    LX, LY = 150, -40
    b.B(LX - 3, LY, "W", "clk")                   # a Blinker on a powered red block:
    b.lay("clk", (LX - 4, LY))                    # one "ck" pulse per E
    b.P(LX - 5, LY, "clk")
    t.fixed["clk"] = RED
    b.P(LX - 2, LY, "ckd0")
    # E waits CK_DELAY rounds, so it reads which square you're on only after
    # the pen's signals have settled (the centre's comes through 8 relays)
    # (the E row's OR chain is the slow part: ~3 rounds per square it passes)
    n = 0
    for row in range(CK_ROWS):
        y = CKY - 2 * row
        right = row % 2 == 0
        for j in range(CK_N):
            x = CKX + 3 * j if right else CKX + 3 * CK_N - 1 - 3 * j
            d = 1 if right else -1
            out = "ck" if n == CK_ROWS * CK_N - 1 else "ckd%d" % (n + 1)
            if not (row and j == 0):
                b.lay("ckd%d" % n, (x, y))
            b.R(x + d, y, **{"W" if right else "E": "ckd%d" % n})
            b.P(x + 2 * d, y, out)
            if j == CK_N - 1 and out != "ck":      # turn up to the next row
                b.lay(out, (x + 2 * d, y - 1), (x + 2 * d, y - 2))
            n += 1
    b.keep((LX - 3, LY - 1), (LX - 3, LY + 1))
    b.and2(LX + 3, LY, "ck", "emsel", "g1")       # g1 = ck AND emsel
    # ready = A xor B: A flips on go, B flips when the ROM says READY again.
    #   [go relay][P goA][goA][A][P ready][B][rdyT][P rdyT][READY relay]
    RX_, RY_ = LX + 16, LY + 6
    b.ready_at = (RX_, RY_)
    b.P(RX_, RY_, "ready")
    for side, trig, dx in (("W", "goA", -1), ("E", "rdyT", 1)):
        b.I(RX_ + dx, RY_, side, trig)
        b.lay(trig, (RX_ + 2 * dx, RY_)); t.nullok.add(trig)
        b.N(RX_ + 2 * dx, RY_ - 1)
        b.keep((RX_ + dx, RY_ - 1), (RX_ + dx, RY_ + 1), (RX_ + 2 * dx - 1, RY_ - 1),
               (RX_ + 2 * dx + 1, RY_ - 1), (RX_ + 2 * dx, RY_ - 2), (RX_ + 3 * dx, RY_ - 1),
               (RX_ + 3 * dx, RY_ + 1))
    # go = g1 AND ready; its east power drives goA, its west one the X gates
    b.R(RX_ - 4, RY_, N="g1", S="ready")
    b.P(RX_ - 3, RY_, "goA")
    b.P(RX_ - 5, RY_, "go")
    b.and2(RX_ + 4, RY_, "rREADY", "arm", None, out2="rdyT", axis="EW")   # READY AND arm
    # ---- arm: the delay line above the tile (machine()) ends in this relay.
    #   Relays start off, so the ROM's outputs flicker for ~1000 rounds after
    #   the level loads; nothing listens to them (O moves, READY) until arm.
    t.keep.discard(b.c(ARM_X, -OY))
    b.lay("armin", (ARM_X, -OY))
    b.relay1(ARM_X, -OY + 1, "N", "armin", "arm")
    screen(b, OX)
    return b, rg, OX, R, player


# ------------------------------------------------------------ the game screen
# A black frame holding only lamps: the 3 x 3 board (X, O and a cursor box
# that follows the square you stand on) and YOUR TURN / I WIN / DRAW. Every
# lamp is fed by a relay outside the frame through a lead across the frame;
# the centre square's leads run in the gaps between squares.
SQ, GAP = 15, 5                 # a square (cursor box) and the gap between squares
SP = 4                          # track pitch beside the screen (room to cross)
BX, BY = 277, -150              # the board's top-left (machine coordinates)
BW = 3 * SQ + 2 * GAP           # 55
FX0, FX1, FY0, FY1 = BX - 3, BX + BW + 2, BY - 10, BY + BW + 8     # the frame
YP = FY1 + 14                    # the port row: every screen wire ends here, going down
PORT_X0 = BX - 52                   # from here right, below the port row, is kept for them

FONT = {   # 3 x 5; every piece of a letter touches its bottom row (the underline)
    "Y": ["X.X", "XXX", ".X.", ".X.", ".X."], "O": ["XXX", "X.X", "X.X", "X.X", "XXX"],
    "U": ["X.X", "X.X", "X.X", "X.X", "XXX"], "R": ["XXX", "X.X", "XX.", "X.X", "X.X"],
    "T": ["XXX", ".X.", ".X.", ".X.", ".X."], "N": ["XX.", "X.X", "X.X", "X.X", "X.X"],
    "D": ["XX.", "X.X", "X.X", "X.X", "XXX"], "A": ["XXX", "X.X", "XXX", "X.X", "X.X"],
    "W": ["X...X", "X...X", "X.X.X", "X.X.X", "XXXXX"], "I": ["XXX", ".X.", ".X.", ".X.", "XXX"],
    " ": ["...", "...", "...", "...", "..."]}


def text(word, x0, y0):
    """Lamp cells of `word` (top-left x0, y0) plus its underline."""
    cells, x = [], x0
    for ch in word:
        for r, row in enumerate(FONT[ch]):
            cells += [(x + c, y0 + r) for c, v in enumerate(row) if v == "X"]
        x += len(FONT[ch][0]) + 1
    cells += [(q, y0 + 5) for q in range(x0, x - 1)]
    return cells


def _line(a, b):
    out = [a]
    while out[-1] != b:
        x, y = out[-1]
        out.append((x + (b[0] > x) - (b[0] < x), y + (b[1] > y) - (b[1] < y)))
    return out


def _comp(cells, seed):
    """The 4-connected piece of `cells` holding `seed`."""
    cells, out, todo = set(cells), set(), [seed]
    while todo:
        c = todo.pop()
        if c in out or c not in cells:
            continue
        out.add(c)
        todo += [(c[0] + dx, c[1] + dy) for dx, dy in DIRS]
    return out


def screen_layout():
    """The screen's lamps (net -> cells) and feeds [(lamp, input, side, frame cell)]."""
    glyph, lead, feed = {}, {}, []      # net -> cells; net -> lead cells; (net, input, side, end)
    out = {"W": lambda y: (FX0, y), "E": lambda y: (FX1, y), "N": lambda x: (x, FY0), "S": lambda x: (x, FY1)}
    exits = {0: "W", 3: "W", 6: "W", 2: "E", 5: "E", 8: "E", 1: "N", 7: "S"}
    # per side, in square-local coordinates: (glyph, first lead cell) for X, O, cursor
    starts = {"W": {"X": (3, 4), "O": (1, 8), "C": (-1, 12)},
              "E": {"X": (11, 4), "O": (13, 8), "C": (15, 12)},
              "N": {"X": (4, 3), "O": (8, 1), "C": (12, -1)},
              "S": {"X": (4, 11), "O": (8, 13), "C": (12, 15)}}
    inp = {"X": "rDX%d", "O": "rDO%d", "C": "sel%d"}
    for k in range(9):
        r, c = divmod(k, 3)
        sx, sy = BX + (SQ + GAP) * c, BY + (SQ + GAP) * r
        glyph["lX%d" % k] = [(x, y) for x, y in lamp_x(sx + 4, sy + 4)]
        glyph["lO%d" % k] = lamp_ring(sx + 2, sy + 2, 11)
        glyph["lC%d" % k] = lamp_ring(sx, sy, SQ)
        for w in "XOC":
            net = "l%s%d" % (w, k)
            if k == 4:     # the centre: X up the left gap, cursor down it, O up the right one
                side = {"X": "W", "C": "W", "O": "E"}[w]
                lx, ly = starts[side][w]
                lane = sx - 3 if side == "W" else sx + SQ + 2
                a = (sx + lx, sy + ly)
                path = _line(a, (lane, a[1]))
                if w == "C":
                    path += _line((lane, a[1] + 1), (lane, FY1)); side = "S"; end = (lane, FY1)
                else:
                    path += _line((lane, a[1] - 1), (lane, FY0)); side = "N"; end = (lane, FY0)
            else:
                side = exits[k]
                lx, ly = starts[side][w]
                a = (sx + lx, sy + ly)
                end = out[side](a[1] if side in "WE" else a[0])
                path = _line(a, end)
            lead[net] = path
            feed.append((net, inp[w] % k, side, end))
    # the words: YOUR TURN above the board, DRAW and I WIN under it
    words = {"lYOUR": ("YOUR", BX, BY - 8, "rREADY"), "lTURN": ("TURN", BX + 40, BY - 8, "rREADY"),
             "lDRAW": ("DRAW", BX - 2, BY + BW + 2, "rDRAW"), "lIWIN": ("I WIN", BX + 34, BY + BW + 2, "rWIN")}
    for net, (wd, x0, y0, src) in words.items():
        glyph[net] = text(wd, x0, y0)
    ul = BY - 3                                   # the top words' underline row
    lead["lYOUR"] = _line((BX - 1, ul), (FX0, ul))      # out the sides, along the underline
    lead["lTURN"] = _line((BX + BW, ul), (FX1, ul))
    lead["lDRAW"] = [(BX + 7, FY1)]
    lead["lIWIN"] = [(BX + 45, FY1)]
    feed.append(("lYOUR", "rREADY", "W", (FX0, ul)))
    feed.append(("lTURN", "rREADY", "E", (FX1, ul)))
    for net, x in (("lDRAW", BX + 7), ("lIWIN", BX + 45)):
        feed.append((net, words[net][3], "S", (x, FY1)))
    # a lead cuts a gap in any other lamp it crosses (and the cells beside it)
    taken = {c: n for n, cs in lead.items() for c in cs}
    lamps = {}
    for net in glyph:
        cells = [c for c in glyph[net] if not any(taken.get(q, net) != net for q in
                                                    [c] + [(c[0] + dx, c[1] + dy) for dx, dy in DIRS])]
        allc = set(cells) | set(lead[net])
        lamps[net] = _comp(allc, lead[net][0])     # pieces cut off by gaps stay dark: drop them
    return lamps, feed


def screen_tracks(feed):
    """Each feed's wire from its relay's pin to the port row under the screen,
    nested so none cross: the left side and the top-left go down the left of
    the screen, the right side and the top-right down the right, the bottom
    straight down. Returns [(input, cells)], ordered by port, left to right."""
    cx = BX + BW // 2
    d = {"W": (-1, 0), "E": (1, 0), "N": (0, -1), "S": (0, 1)}
    pin = lambda f: (f[3][0] + 3 * d[f[2]][0], f[3][1] + 3 * d[f[2]][1])
    out = []
    for grp, side, sgn, x0 in (("A", "W", -1, FX0 - 5), ("B", "E", 1, FX1 + 5)):
        wes = sorted([f for f in feed if f[2] == side], key=lambda f: -f[3][1])       # bottom first
        tops = sorted([f for f in feed if f[2] == "N" and (f[3][0] < cx) == (grp == "A")],
                      key=lambda f: f[3][0] * -sgn)                                   # nearest corner first
        for r, f in enumerate(wes + tops):
            xt = x0 + sgn * SP * r
            px, py = pin(f)
            if f[2] == side:
                cells = _line((px, py), (xt, py))
            else:
                yt = FY0 - 5 - 2 * (r - len(wes))
                cells = _line((px, py), (px, yt)) + _line((px, yt), (xt, yt))[1:]
            cells += _line(cells[-1], (xt, YP))[1:]
            out.append((xt, f[1], cells))
    for f in feed:
        if f[2] == "S":
            px, py = pin(f)
            out.append((px, f[1], _line((px, py), (px, YP))))
    out.sort()
    return [(src, cells) for x, src, cells in out]


def screen(b, OX):
    lamps, feed = screen_layout()
    lit = set()
    for net, cells in lamps.items():
        b.lay(net, *sorted(cells))
        b.t.lamp.add(net)
        b.t.fixed[net] = LAMPC
        lit |= cells
    # the frame, and nothing routed inside it
    for x in range(FX0, FX1 + 1):
        for y in range(FY0, FY1 + 1):
            if (x, y) in lit:
                continue
            if x in (FX0, FX1) or y in (FY0, FY1):
                b.piece(x, y, BLACK)
            else:
                b.keep((x, y))
    # a relay outside the frame for every lamp
    d = {"W": (-1, 0), "E": (1, 0), "N": (0, -1), "S": (0, 1)}
    for net, src, side, (ex, ey) in feed:
        dx, dy = d[side]
        b.relay1(ex + 2 * dx, ey + 2 * dy, side, src, net)
    # the wires from the relays to the port row, and room below it kept for them
    tracks = screen_tracks(feed)
    for src, cells in tracks:
        b.lay(src, *cells)
        b.t.roots.setdefault(src, set()).add(b.c(*cells[-1]))     # fed from the port end
        for x, y in cells:        # wires routed later keep their distance (halo_cost)
            for k in (2, 3):
                for q in ((x + k, y), (x - k, y), (x, y + k), (x, y - k)):
                    b.t.near.setdefault(b.c(*q), set()).add(src)
    nets = {src for src, _ in tracks if src[1:] in set(ORDER[19:])}   # the ROM's: they fan in below
    # the fan-in: each ROM wire from its port down to its ROM output, all moving
    # left (or straight); the further right, the lower it turns, so none cross
    ports = sorted((cells[-1][0], src) for src, cells in tracks if src in nets)
    for rank, (px, src) in enumerate(reversed(ports)):
        lx = OX + 4 * ORDER.index(src[1:])
        assert lx <= px, (src, lx, px)
        yh = -3 - 2 * rank
        b.lay(src, *(_line((px, YP + 1), (px, yh)) + _line((px, yh), (lx, yh)) + _line((lx, yh), (lx, -2))))
    for x in range(PORT_X0, TW - 1):
        for y in range(YP + 1, -1):
            c = b.c(x, y)
            if c not in b.t.piece and c not in b.t.wire and c not in b.t.keep:
                b.t.guard[c] = nets
    # the band between the screen's bottom and the port row is for the two
    # bottom cursor wires (sel4, sel7): the others reach their tracks higher up
    for x in range(PORT_X0 - 40, FX1 + 1):
        for y in range(FY1 + 4, YP + 1):
            c = b.c(x, y)
            if c not in b.t.piece and c not in b.t.wire and c not in b.t.keep:
                b.t.guard[c] = {"sel4", "sel7"}
    # the ROM's outputs come out in port order; wire those first, then the
    # ones from elsewhere (the cursor, YOUR TURN), which have to cross
    rom_nets = set(ORDER[19:])
    b.screen_nets = [n for n in dict.fromkeys(src for src, _ in tracks) if n[1:] in rom_nets] + \
                    [n for n in dict.fromkeys(src for src, _ in tracks) if n[1:] not in rom_nets]



def _port_order():
    lamps, feed = screen_layout()
    order = [src[1:] for src, _ in screen_tracks(feed) if src.startswith("r") and src != "rREADY"]
    return list(dict.fromkeys(order))


ORDER = ORDER[:19] + _port_order()
assert sorted(ORDER[19:]) == sorted(["WIN", "DRAW"] + DISP)


ROUTE_FIRST = ["ready", "arm"] + ["rO%d" % k for k in range(8, -1, -1)] + \
    ["emsel", "ckd0", "ck", "g1", "go", "rREADY"] + ["rg%d" % i for i in range(7)] + \
    ["sel%d" % k for k in range(8, -1, -1)] + \
    ["rWIN", "rDRAW"] + ["r" + d for d in reversed(DISP)]


def route(b, tries=40, log=False):
    import copy
    # rREADY (YOUR TURN) goes with the E clock's wires: its gate sits among them
    first = [n for n in ROUTE_FIRST if n not in b.screen_nets or n == "rREADY"]
    for n in first:
        # the sel wires keep room between them, so later ones can cross
        b.t.halo_cost = 3 if n.startswith("sel") or n == "rREADY" else 0
        b.t.route(n)
    b.t.halo_cost = 0
    # the screen's wires: when one can't get through, start them over with
    # that one first (rip up and retry)
    order = [n for n in b.screen_nets if n not in first]
    base = copy.deepcopy(b.t)
    for attempt in range(tries):
        if log: print("order", order[:6], flush=True)
        try:
            for n in order:
                b.t.halo_cost = 3 if n.startswith("sel") or n == "rREADY" else 0
                b.t.route(n)
            return b.t.ncross
        except ValueError as e:
            bad = next(n for n in order if ("net %s:" % n) in str(e))
            if log:
                print("try", attempt, "failed on", bad, flush=True)
            order.remove(bad)
            order.insert(0, bad)
            b.t = copy.deepcopy(base)
    raise ValueError("screen wiring failed after %d tries" % tries)


def delay_line(g):
    """DL_ROWS x DL_N buffer stages snaking above the tile, from an always-on
    power block to the arm relay's wire (one round per stage)."""
    top = -OY - 2 - 2 * (DL_ROWS - 1)
    assert ARM_X == 3 * DL_N and DL_ROWS % 2 == 1
    g.power((0, top), "dl0")
    n = 0
    for r in range(DL_ROWS):
        y = top + 2 * r
        d, xa = (1, 1) if r % 2 == 0 else (-1, ARM_X)
        for j in range(DL_N):
            x = xa + d * 3 * j
            if not (r % 2 == 1 and j == 0):
                g.wire("dl%d" % n, (x, y))
            g.relay((x + d, y))
            last = r == DL_ROWS - 1 and j == DL_N - 1
            out = "armin" if last else "dl%d" % (n + 1)
            g.power((x + 2 * d, y), out)
            if j == DL_N - 1 and not last:     # turn down to the next row
                g.wire(out, (x + 2 * d, y + 1), (x + 2 * d, y + 2))
            n += 1
    g.wire("armin", (ARM_X, -OY - 1))
    return n


def machine():
    """The whole level: ROM + the routed tile. Returns (LifeGrid, player, bedrock, pins)."""
    b, rg, OX, R, player = build()
    route(b)
    g = LifeGrid()
    g.paste(rg)
    tg = b.t.grid()
    for (x, ty), v in tg.cell.items():
        y = ty - OY
        if y >= 0 and (x, y) in g.cell:
            continue                       # the ROM's own top rows
        if (x, ty) in tg.net:
            g.wire(tg.net[(x, ty)], (x, y))
        elif (x, ty) in tg.feeds:
            g.power((x, y), *tg.feeds[(x, ty)])
        else:
            g.put((x, y), v)
    g.fixed.update(tg.fixed)
    delay_line(g)
    lane = lambda o: (OX + 4 * ORDER.index(o), -5)
    pins = {"X": [(4 * LIT["X", k] + 1, -2) for k in range(9)], "O": [(4 * LIT["O", k] + 1, -2) for k in range(9)],
            "ready": b.ready_at, "READY": lane("READY"), "WIN": lane("WIN"), "DRAW": lane("DRAW")}
    return g, player, b.bedrock, pins, b.t.ncross


def level(name="Tic-tac-toe"):
    g, player, bedrock, pins, nx = machine()
    lvl, (x0, y0) = level_of(g, name, player=player)
    H, W = len(lvl["blocks"]), len(lvl["blocks"][0])
    blk = lambda x, y: lvl["blocks"][y - y0][x - x0] if 0 <= y - y0 < H and 0 <= x - x0 < W else -1
    for x, y in bedrock:
        lvl["blocks"][y - y0][x - x0] = BLACK
    # A cell is a block or a hold, never both: a black block is locked by a
    # black hold NEXT to it, and so is every black block joined to that one
    # (a black hold takes only black, so it grabs no wire). One hold per
    # black blob, on a free cell with no Switch or relay beside it (a hold
    # counts as a piece to those).
    def safe(h, c):
        """May a hold sit on h with c beside it?"""
        v = blk(*c)
        if v in (-1, BLACK, 0, 1, 2, 3, 4, 5):
            return True
        if v != 17:
            return False
        pw = [(c[0] + dx, c[1] + dy) for dx, dy in N4 if blk(c[0] + dx, c[1] + dy) == 7]
        # a Switch with one power watches only the side facing away from it
        return len(pw) == 1 and h != (2 * c[0] - pw[0][0], 2 * c[1] - pw[0][1])
    N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
    inside = {(player[0] + i, player[1] + j) for i in (-1, 0, 1) for j in (-1, 0, 1)}
    left = set(bedrock)
    N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
    while left:
        blob, todo = set(), [left.pop()]
        while todo:
            c = todo.pop()
            blob.add(c)
            for dx, dy in N4:
                nb = (c[0] + dx, c[1] + dy)
                if nb in left:
                    left.discard(nb)
                    todo.append(nb)
        spot = None
        for c in sorted(blob):
            for dx, dy in N4:
                h = (c[0] + dx, c[1] + dy)
                if h in inside or blk(*h) != -1 or lvl["holds"][h[1] - y0][h[0] - x0] != -1:
                    continue
                if all(safe(h, (h[0] + ex, h[1] + ey)) for ex, ey in N4):
                    spot = h
                    break
            if spot:
                break
        assert spot, "no free cell to lock the black blob at %s" % (sorted(blob)[0],)
        lvl["holds"][spot[1] - y0][spot[0] - x0] = HOLD_BLACK
    return lvl, (x0, y0), pins, player


def compact(lvl):
    """Drop each row's trailing empties (free-roam levels load short rows)."""
    for key in ("blocks", "holds"):
        rows = []
        for r in lvl[key]:
            n = len(r)
            while n and r[n - 1] == -1:
                n -= 1
            rows.append(r[:n])
        lvl[key] = rows
    lvl.pop("pistons", None)
    return lvl


def export(path=None):
    import json, os
    path = path or os.path.join(os.path.dirname(__file__), "..", "..", "levels", "machines", "tictactoe.json")
    lvl, org, pins, player = level()
    lvl = compact(lvl)
    with open(path, "w") as f:
        json.dump(lvl, f, separators=(",", ":"))
    return lvl, org, pins, player


if __name__ == "__main__" and sys.argv[1:] == ["export"]:
    lvl, org, pins, player = export()
    print("wrote tictactoe.json", len(lvl["blocks"][0]) if lvl["blocks"] else 0, "rows", len(lvl["blocks"]))
elif __name__ == "__main__":
    import time
    t0 = time.time()
    g, player, bedrock, pins, nx = machine()
    x0, y0, x1, y1 = g.bounds()
    print("size", x1 - x0 + 1, "x", y1 - y0 + 1, "crossings", nx, "secs", round(time.time() - t0, 1))
    print(g.check()[:10])
