"""The Game of Life machine: one tile per Life cell, laid out with router.py.

Each tile holds its cell's state S in an Index block. Every E, each tile's
Blinker clock pulses once and the Index takes the next state, worked out from
the 8 neighbours:
  u, d   = the cells above / below          w = u + d             (w1 w0)
  v      = u + d + S, sent left and right      (v1 v0)
  count  = vL + vR + w = o + 2 * (l1 + r1 + w1 + k), o / k = sum / carry of
           l0 + r0 + w0
  next   = exactly one of (l1, r1, w1, k)  and  (o or S)
         = (l1 ^ r1 ^ w1 ^ k) and not (l1 & r1 or w1 & k) and (o or S)
The state leaves up and down along the "spine" (right), which crosses the
left / right wires through Relays.
"""
from router import Tile
from grid import RED, POWER, RELAY, INDEX, SENSOR, NULL, DIRS
from lifekit import LAMPC

W, E = 36, 8            # tile width, extra height in the middle
H = 30 + E
X = W - 4               # the spine column


def r(y):
    """Frame rows below the middle move down by E."""
    return y if y < 20 else y + E


def frame(t):
    # ---- spine: S flows up from the head and down to the exit
    t.R((X, 2), S="S2", E="u_in"); t.P((X, 1), "S3"); t.P((X - 1, 2), "u")
    t.R((X, 5), S="S1", E="s_in"); t.P((X, 4), "S2"); t.P((X - 1, 5), "s")
    t.R((X, 8), S="S0", W="yE"); t.P((X, 7), "S1"); t.P((X + 1, 8), "Yo")
    t.R((X, r(20)), N="S0", E="r_in"); t.P((X, r(21)), "S4"); t.P((X - 1, r(20)), "r")
    t.R((X, r(23)), N="S4", W="v"); t.P((X, r(24)), "Sx"); t.P((X + 1, r(23)), "Vo")
    t.R((X, H - 1), S="S3"); t.P((X, H - 2), "d")          # reads the tile below
    t.R((X + 2, 0), N="Sx"); t.P((X + 2, 1), "u_in")        # reads the tile above
    t.R((W - 1, 5), E="yW"); t.P((W - 2, 5), "s_in")       # R1 reader
    t.R((W - 1, r(20)), E="vL"); t.P((W - 2, r(20)), "r_in")  # R0 reader
    t.R((0, 8), W="Yo"); t.P((1, 8), "m")                  # L1 reader
    t.R((0, r(23)), W="Vo"); t.P((1, r(23)), "l")          # L0 reader
    t.lay("S0", *[(X, y) for y in range(9, r(20))])
    t.lay("Sx", (X, r(25)), (X + 1, r(25)), *[(X + 2, y) for y in range(r(25), H)])
    t.lay("u_in", (X + 2, 2), (X + 1, 2))
    t.lay("s_in", (X + 1, 5))
    t.lay("Yo", (X + 2, 8), (X + 3, 8))
    t.lay("r_in", (X + 1, r(20)))
    t.lay("Vo", (X + 2, r(23)), (X + 3, r(23)))
    # ---- the chords: y (v1) along row 7, v (v0) along row r(26)
    t.R((6, 7), N="u", E="y"); t.P((6, 8), "u2"); t.P((5, 7), "yW")
    t.R((14, 7), N="s", W="y"); t.P((14, 8), "s2"); t.P((15, 7), "yE")
    t.lay("yW", (4, 7), (3, 7), (3, 6), (3, 5), (2, 5), (1, 5), (0, 5))
    t.lay("y", *[(x, 7) for x in range(7, 14)])
    t.lay("yE", *[(x, 7) for x in range(16, X - 1)], (X - 2, 8), (X - 1, 8))
    t.lay("u", *[(x, 2) for x in range(6, X - 1)], (6, 3), (6, 4), (6, 5), (6, 6))
    t.lay("s", *[(x, 5) for x in range(14, X - 1)], (14, 6))
    t.R((6, r(26)), S="d", E="v"); t.P((6, r(25)), "d2"); t.P((5, r(26)), "vW")
    t.R((3, r(23)), W="l", S="vW"); t.P((4, r(23)), "l2"); t.P((3, r(22)), "vL")
    t.lay("vL", (3, r(21)), (3, r(20)), (2, r(20)), (1, r(20)), (0, r(20)))
    t.lay("vW", (4, r(26)), (3, r(26)), (3, r(25)), (3, r(24)))
    t.lay("v", *[(x, r(26)) for x in range(7, X - 1)], (X - 2, r(25)), (X - 2, r(24)),
          (X - 2, r(23)), (X - 1, r(23)))
    t.lay("d", *[(x, H - 2) for x in range(6, X)], (6, H - 3))
    # ---- side B: l1 and l0 cross the u / d wires
    t.R((6, 10), N="u2", W="m"); t.P((6, 11), "u3"); t.P((7, 10), "m2")
    t.R((6, r(23)), S="d2", W="l2"); t.P((6, r(22)), "d3"); t.P((7, r(23)), "l3")
    t.lay("m", (2, 8), (2, 9), (2, 10), (3, 10), (4, 10), (5, 10))
    t.lay("l", (2, r(23)))
    t.lay("u2", (6, 9))
    t.lay("d2", (6, r(24)))
    t.nocross |= {"S0", "y", "v", "yE", "u", "s", "d", "yW", "vW", "vL", "m", "l",
                  "Sx", "u_in", "s_in", "Yo", "r_in", "Vo", "S1", "S2", "S3", "S4",
                  "u2", "d2", "l2"}


# ---------------------------------------------------------------- gates
def AND(t, c, axis, a, b, out1=None, out2=None):
    """AND relay at c reading a and b. axis 'v': a above, b below, powers
    west (out1) and east (out2); axis 'h': a west, b east, powers north / south."""
    x, y = c
    o1 = [out1] if out1 else []
    o2 = [out2] if out2 else []
    if axis == "v":
        t.R(c, N=a, S=b); t.P((x - 1, y), *o1); t.P((x + 1, y), *o2)
    else:
        t.R(c, W=a, E=b); t.P((x, y - 1), *o1); t.P((x, y + 1), *o2)


def XOR(t, c, axis, a, b, out):
    """Power block at c held by two relays: axis 'h' relays west / east of it
    reading further west (a) / east (b); axis 'v' above / below it."""
    x, y = c
    t.P(c, out)
    if axis == "h":
        t.R((x - 1, y), W=a); t.R((x + 1, y), E=b)
    else:
        t.R((x, y - 1), N=a); t.R((x, y + 1), S=b)


def BUF(t, c, side, net, out, invert=None):
    """Relay at c reading `side`, power on the far side feeding out."""
    dx, dy = {"E": (1, 0), "W": (-1, 0), "S": (0, 1), "N": (0, -1)}[side]
    t.R(c, **{side: net})
    t.P((c[0] - dx, c[1] - dy), out)
    if invert:
        t.N(invert)


def OR(t, c, a, b, out):
    """a R P o P R b, laid out east-west, centred on c (an out wire)."""
    x, y = c
    t.R((x - 2, y), W=a); t.P((x - 1, y), out)
    t.lay(out, c)
    t.P((x + 1, y), out); t.R((x + 2, y), E=b)


def dff(t, k):
    """Latch by the spine: Xp = nx xor S; h = Xp and ck; Index(h) -> PQ -> S0
    and the lamp SL. Clock: Blinker on K."""
    x0 = X - 5
    t.R((x0, k - 4), N="nx"); t.P((x0, k - 3), "Xp"); t.R((x0 + 1, k - 3), E="SL")
    t.lay("Xp", (x0, k - 2), (x0, k - 1))
    t.R((x0, k), N="Xp", S="ck"); t.P((x0 - 1, k)); t.P((x0 + 1, k), "h")
    t.lay("h", (x0 + 2, k)); t.N((x0 + 2, k - 1))
    t.I((x0 + 3, k), "W", "h"); t.P((x0 + 4, k), "SL", "S0")
    t.keep |= {(x0 + 3, k + 1), (x0 + 2, k + 1), (x0 + 4, k + 1), (x0 + 3, k + 2)}
    t.init = (x0 + 3, k + 1)                                 # null here: starts alive
    t.P((x0, k + 2), "ck"); t.B((x0 - 1, k + 2), "W", "K")
    t.lay("K", (x0 - 2, k + 2)); t.P((x0 - 2, k + 3), "K"); t.fixed["K"] = RED
    t.lay("SL", (x0 + 2, k - 3), (x0 + 3, k - 3), (x0 + 4, k - 3), (x0 + 4, k - 2), (x0 + 4, k - 1))
    t.lamp.add("SL"); t.fixed["SL"] = LAMPC
    t.nullok.add("h")
    t.nocross |= {"SL", "K", "h", "ck", "Xp"}


def logic(t):
    # y = (u & d) or (w0 & S), into the y head
    t.P((10, 8), "y"); t.R((10, 9), S="xb")
    t.P((12, 8), "y"); t.R((12, 9), S="ws")
    AND(t, (10, 18), "v", "u3", "d3", "xb", "x")          # x = u & d (twice)
    XOR(t, (14, 18), "v", "u3", "d3", "w0")               # w0 = u ^ d
    AND(t, (20, 12), "h", "w0", "Sa", "ws", None)         # w0 & S
    BUF(t, (X - 1, 11), "E", "S0", "Sa")                  # S taps
    BUF(t, (X - 1, 22), "E", "S0", "Sb")
    # v = w0 ^ S (S4 below the r crossing)
    t.P((X - 2, r(22)), "v"); t.R((X - 1, r(22)), E="S4"); t.R((X - 3, r(22)), W="w0")
    # o, k = sum / carry of l0 + r0 + w0
    XOR(t, (14, 25), "h", "l3", "r", "p")                 # p = l0 ^ r0
    AND(t, (19, 27), "h", "l3", "r", "k1", None)          # l0 & r0
    XOR(t, (10, 22), "h", "p", "w0", "o")                 # o = p ^ w0
    AND(t, (22, 25), "v", "w0", "p", None, "k2")          # w0 & p
    OR(t, (20, 22), "k2", "k1", "k")                      # k
    # z: the "not exactly one" part
    AND(t, (14, 12), "v", "s2", "m2", None, "z9")         # l1 & r1
    AND(t, (18, 16), "v", "x", "k", None, "z10")          # w1 & k
    OR(t, (12, 14), "z9", "z10", "bad")
    BUF(t, (12, 16), "N", "bad", "nb", invert=(11, 16))   # nb = not bad
    # parity
    t.P((17, 10), "e"); t.R((16, 10), W="m2"); t.R((18, 10), E="x"); t.R((17, 9), N="s2")
    XOR(t, (22, 18), "v", "e", "k", "f")                  # f = e ^ k
    OR(t, (16, 20), "o", "Sb", "o2")                      # o or S
    AND(t, (22, 21), "h", "f", "o2", "g", None)           # g = f & (o or S)
    AND(t, (20, 15), "h", "g", "nb", "nx", None)          # next


ORDER = ["y", "v", "SL", "h", "ck", "K", "Xp", "k", "bad", "o2",
         "u3", "d3", "x", "xb", "w0", "Sa", "Sb", "ws", "l3", "r", "p", "k1", "k2", "o",
         "m2", "s2", "z9", "z10", "nb", "e", "f", "g", "nx"]


def build():
    t = Tile(W, H)
    frame(t)
    dff(t, 18)
    logic(t)
    return t


def validate(t):
    """Each observer: its power blocks and watched sides, as the engine sees them."""
    errs = []
    for c, v in sorted(t.piece.items()):
        if v not in (RELAY, INDEX, SENSOR):
            continue
        pw = [d for d, (dx, dy) in enumerate(DIRS)
              if t.piece.get(t.w((c[0] + dx, c[1] + dy))) == POWER]
        if v == RELAY:
            if len(pw) == 1:
                watch = [pw[0] ^ 1]
            elif len(pw) in (2, 3):
                watch = [d for d in range(4) if d not in pw]
            else:
                errs.append("relay %s has %d powers" % (c, len(pw)))
                continue
        else:
            if len(pw) != 1:
                errs.append("observer %s has %d powers" % (c, len(pw)))
                continue
            watch = [pw[0] ^ 1]
        for d in watch:
            q = t.w((c[0] + DIRS[d][0], c[1] + DIRS[d][1]))
            if q not in t.pin and t.piece.get(q) != NULL:
                errs.append("observer %s watches %s, not a pin" % (c, q))
    return errs


def route_all(t, order=ORDER):
    nets = {t.b(n) for n in t.pin.values()} | {t.b(n) for ns in t.feeds.values() for n in ns}
    rest = sorted(nets - set(order))
    for n in [n for n in order if n in nets] + rest:
        t.route(n)
    return t


def show(t):
    print("   " + "".join(str(x % 10) for x in range(t.W)))
    for y, row in enumerate(t.ascii().split("\n")):
        print("%2d %s" % (y, row))


if __name__ == "__main__":
    t = build()
    print("\n".join(validate(t)) or "placement ok")
    try:
        route_all(t)
        print("routed, %d crossings" % len(t.crossings))
    finally:
        show(t)


def fill_lamp(t):
    """Grows the lamp SL into the tile's empty cells (a big pixel): any empty
    cell off the tile's border that touches no power block but its own (PQ),
    no null and no foreign lamp."""
    pq = [c for c, ns in t.feeds.items() if "SL" in ns][0]
    seg = [s for c, s in t.wire.items() if t.b(s) == "SL"][0]
    start = [c for c, s in t.wire.items() if s == seg]
    seen = set(start)
    st = list(start)
    while st:
        c = st.pop()
        for dx, dy in DIRS:
            q = (c[0] + dx, c[1] + dy)
            if q in seen or not (1 <= q[0] < t.W - 1 and 1 <= q[1] < t.H - 1):
                continue
            if q in t.piece or q in t.wire or q in t.pin or q in t.keep:
                continue
            bad = False
            for r_, wrap in t.nbw(q):
                p = t.piece.get(r_)
                if (p == POWER and r_ != pq) or p == NULL or r_ in t.keep:
                    bad = True
            if bad:
                continue
            seen.add(q)
            t.wire[q] = seg
            st.append(q)
    t.pq = pq
    return t
