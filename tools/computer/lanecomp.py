"""Compile a lane program (lanes.py ops) into a Life tile (router.Tile).

Lane i runs down column 2i. Lane 0 (B) carries d up, lane 2 (A) carries S
up; both run the whole tile. Rows 0-1: A's top end (to column 0, read by the
tile above) and the u relay; the DFF sits at the bottom.
"""
import os
os.environ.setdefault("LOGIC", "R")
from lanes import St, moves, gate_ready, apply_gate, GATES, FIXED, show
from router import Tile
from grid import RELAY, POWER, NULL, INDEX, SENSOR, RED
from lifekit import LAMPC

KIND = {g: k for g, k, a, b in GATES}


class Comp:
    def __init__(self, n, init):
        self.n, self.W = n, 2 * n
        self.cell = {}          # (x, y) -> ("W", net) | ("R", watch) | ("P", nets) | ...
        self.mark = {x: 1 for x in range(self.W)}
        self.lane = {}          # lane -> dict(net, start, last, sig)
        self.segs = []          # finished down-lane segments (col, net, start, end)
        self.up = {0: [], 2: []}  # up lane -> crossing rows
        self.upreads = {0: [], 2: []}
        self.uid = 0
        self.st = St(init, set(), set()).clean()
        for i, s in enumerate(init):
            if s and i not in FIXED:
                self.lane[i] = dict(net=self.new(s), start=2, last=2, sig=s)
                x = 2 * i
                self.put((x, 0), ("R", "N"), (x, 1), ("P", {self.lane[i]["net"]}))
                self.rows_used = 1

    def new(self, sig):
        self.uid += 1
        return "%s.%d" % (sig, self.uid)

    def c(self, x):
        return x % self.W

    def put(self, *kv):
        for i in range(0, len(kv), 2):
            (x, y), v = kv[i], kv[i + 1]
            k = (self.c(x), y)
            if k in self.cell and self.cell[k] != v:
                raise ValueError("cell %s taken by %s (want %s)" % (k, self.cell[k], v))
            self.cell[k] = v

    def need(self, y, cols2=(), cols3=(), cols1=()):
        for x in cols1:
            y = max(y, self.mark[self.c(x)] + 1)
        for x in cols2:
            y = max(y, self.mark[self.c(x)] + 2)
        for x in cols3:
            y = max(y, self.mark[self.c(x)] + 3)
        return y

    def setmark(self, y, *cols):
        for x in cols:
            self.mark[self.c(x)] = max(self.mark[self.c(x)], y)

    def net_at(self, i, y):
        """Net of lane i at row y (an up lane is resolved later)."""
        if i in FIXED:
            self.upreads[i].append(y)
            return ("UP", i, y)
        L = self.lane[i]
        assert y >= L["start"], (i, y, L)
        L["last"] = max(L["last"], y)
        return L["net"]

    def ready(self, i):
        return 0 if i in FIXED else self.lane[i]["start"]

    def upok(self, i, y, rows):
        """Up lane i: rows must avoid its crossings (relay, power rows)."""
        for c in self.up[i]:
            if any(r in (c, c - 1) for r in rows):
                return False
        return True

    def end(self, i, y=None):
        L = self.lane.pop(i)
        e = max(L["last"], L["start"]) if y is None else max(y, L["start"])
        self.segs.append((2 * i, L["net"], L["start"], e))
        self.setmark(e, 2 * i)

    def finish_dead(self, before):
        for i in list(self.lane):
            if self.st.lanes[i] is None:
                self.end(i)

    # ------------------------------------------------------------ ops
    def gate(self, g, i):
        a, m, b = 2 * i, 2 * i + 2, 2 * i + 4
        y = max(self.ready(i), self.ready(i + 2))
        if KIND[g] == "X":
            y = self.need(y, cols2=(a + 1, m, b - 1))
            while not all(self.upok(j, y, [y]) for j in (i, i + 2) if j in FIXED):
                y += 1
            na, nb = self.net_at(i, y), self.net_at(i + 2, y)
            out = self.new(g)
            self.put((a, y), ("W", na), (b, y), ("W", nb), (a + 1, y), ("R", "W"),
                     (m, y), ("P", {out}), (b - 1, y), ("R", "E"))
            self.setmark(y, a + 1, m, b - 1)
            start = y + 1
        else:
            y = self.need(y, cols2=(a + 1, b - 1), cols3=(m,))
            while not all(self.upok(j, y, [y]) for j in (i, i + 2) if j in FIXED):
                y += 1
            na, nb = self.net_at(i, y), self.net_at(i + 2, y)
            out = self.new(g)
            self.put((a, y), ("W", na), (b, y), ("W", nb), (a + 1, y), ("W", na), (b - 1, y), ("W", nb),
                     (m, y), ("R", "WE"), (m, y - 1), ("P", set()), (m, y + 1), ("P", {out}))
            self.setmark(y + 1, a + 1, m, b - 1)
            start = y + 2
        self.st = apply_gate(self.st, g, i)
        self.lane[i + 1] = dict(net=out, start=start, last=start, sig=g)
        self.finish_dead(None)
        return y

    def slide(self, kind, i, k):
        d = 1 if k > 0 else -1
        a, cc = 2 * i, 2 * (i + k)
        cols = list(range(a + d, cc + d, d))
        y = self.need(self.ready(i), cols2=cols, cols1=(cc + d,))
        while i in FIXED and not self.upok(i, y, [y]):
            y += 1
        na = self.net_at(i, y)
        self.put((a, y), ("W", na), *[v for x in cols for v in ((x, y), ("W", na))])
        self.setmark(y, *cols[:-1])
        self.lane[i + k] = dict(net=na, start=y, last=y, sig=self.st.lanes[i])
        if kind == "move":
            self.lane[i]["last"] = max(self.lane[i]["last"], y)
        self.apply((kind, i, k))
        return y

    def apply(self, op):
        for o, ns in moves(self.st, self.n, True):
            if o == op:
                self.st = ns
                self.finish_dead(None)
                return
        raise ValueError("op %s impossible at %s" % (op, show(self.st)))

    def cross(self, kind, i, d):
        a = 2 * i
        p, m, pw, cc = a + d, a + 2 * d, a + 3 * d, a + 4 * d
        mi = (i + d) % self.n
        up = mi in FIXED
        y = self.ready(i)
        if not up:
            y = max(y, self.lane[mi]["start"] + 1)
        y = self.need(y, cols2=(p, pw, cc), cols1=(cc + d,))
        if up:
            while not self.upok(mi, y, [y - 1, y, y + 1]) or any(r in (y, y - 1) for r in self.upreads[mi]):
                y += 1
        while i in FIXED and not self.upok(i, y, [y]):
            y += 1
        na = self.net_at(i, y)
        sig = self.st.lanes[i]
        before = self.st
        self.apply((kind, i, d))
        newsig = self.st.lanes[(i + 2 * d) % self.n]
        out = self.new(newsig)
        side = "W" if d > 0 else "E"
        if up:
            self.up[mi].append(y)
            self.put((a, y), ("W", na), (p, y), ("W", na), (m, y), ("R", side + "S"),
                     (pw, y), ("P", {out}), (cc, y), ("W", out))
            self.upreads[mi].append(y + 1)
        else:
            L = self.lane[mi]
            old = L["net"]
            L["last"] = max(L["last"], y - 1)
            self.segs.append((m % self.W, old, L["start"], y - 1))
            nb = self.new(L["sig"])
            self.put((a, y), ("W", na), (p, y), ("W", na), (m, y), ("R", side + "N"),
                     (pw, y), ("P", {out}), (cc, y), ("W", out), (m, y + 1), ("P", {nb}))
            L.update(net=nb, start=y + 2, last=y + 2)
        self.setmark(y + 1, p, pw)
        self.setmark(y, m)
        j = (i + 2 * d) % self.n
        self.lane[j] = dict(net=out, start=y, last=y, sig=newsig)
        if kind == "cross" and i in self.lane:
            pass
        self.finish_dead(None)
        return y

    def dsrc(self):
        y = self.need(3, cols2=(1, 2, 3, 5, 6), cols1=(7,))
        while not self.upok(2, y, [y - 1, y, y + 1]):
            y += 1
        nd = ("UP", 0, y)
        self.upreads[0].append(y)
        self.apply(("dsrc", 0, 3))
        out = self.new("d")
        self.put((1, y), ("W", nd), (2, y), ("W", nd), (3, y), ("W", nd), (4, y), ("R", "WS"),
                 (5, y), ("P", {out}), (6, y), ("W", out))
        self.up[2].append(y)
        self.upreads[2].append(y + 1)
        self.setmark(y + 1, 1, 2, 3, 5)
        self.lane[3] = dict(net=out, start=y, last=y, sig="d")
        return y

    def run(self, prog):
        for op in prog:
            if op[0] == "gate":
                self.gate(op[1], op[2])
            elif op[0] in ("copy", "move"):
                self.slide(op[0], op[1], op[2])
            elif op[0] in ("cross", "xcopy"):
                self.cross(op[0], op[1], op[2])
            elif op[0] == "dsrc":
                self.dsrc()
        return self


if __name__ == "__main__":
    import prog_r as P
    init = [None] * P.N
    for k, v in P.INIT.items():
        init[k] = v
    c = Comp(P.N, init).run(P.PROG)
    print("rows used", max(y for x, y in c.cell), "alive", {i: L["sig"] for i, L in c.lane.items()})


def finish(c):
    """Add the DFF at the bottom, lay the lanes, return a router.Tile."""
    W = c.W
    (ni, L), = c.lane.items()
    x0 = 2 * ni
    cols = range(x0 - 3, x0 + 7)
    k = max(c.mark[c.c(x)] for x in cols) + 6
    k = max(k, L["start"] + 5)
    H = k + 7
    nx = L["net"]
    L["last"] = k - 5
    c.end(ni, k - 5)
    put = c.put
    # DFF: Xp = nx ^ SL; h = Xp & ck; Index(h) -> PQ -> SL (lamp) and S
    put((x0, k - 4), ("R", "N"), (x0, k - 3), ("P", {"Xp"}), (x0 + 1, k - 3), ("R", "E"),
        (x0, k - 2), ("W", "Xp"), (x0, k - 1), ("W", "Xp"),
        (x0, k), ("R", "NS"), (x0 - 1, k), ("P", set()), (x0 + 1, k), ("P", {"h"}),
        (x0 + 2, k), ("W", "h"), (x0 + 2, k - 1), ("N",),
        (x0 + 3, k), ("I", "W"), (x0 + 4, k), ("P", {"SL", "S"}),
        (x0, k + 1), ("W", "ck"), (x0, k + 2), ("P", {"ck"}), (x0 - 1, k + 2), ("B", "W"),
        (x0 - 2, k + 2), ("W", "K"), (x0 - 2, k + 3), ("P", {"K"}))
    for q in ((x0 + 2, k - 3), (x0 + 3, k - 3), (x0 + 4, k - 3), (x0 + 4, k - 2), (x0 + 4, k - 1)):
        put(q, ("W", "SL"))
    init = (x0 + 3, k + 1)
    keep = {(x0 + 3, k + 1), (x0 + 2, k + 1), (x0 + 4, k + 1), (x0 + 3, k + 2)}
    # S: out of PQ, down, along row H-2 to A (column 4), tap at (10, H-1) for the tile below
    srow = H - 2
    for y in range(k, srow + 1):
        put((x0 + 5, y), ("W", "S"))
    for x in range(4, x0 + 6):
        put((x, srow), ("W", "S"))
    put((10, H - 1), ("W", "S"))
    # B: relay at the bottom reads the tile below's (0, 0)
    put((0, H - 1), ("R", "S"), (0, H - 2), ("P", {"B.bot"}))
    # up lanes
    nets = {}
    for i, top, bottom, botnet in ((0, min(c.upreads[0]), H - 3, "B.bot"), (2, 1, srow - 1, "S")):
        x = 2 * i
        cr = sorted(c.up[i])
        bounds = [top - 1] + cr + [bottom + 2]
        segs = []
        for j in range(len(bounds) - 1):
            lo = bounds[j] + 1 if j > 0 else top
            hi = bounds[j + 1] - 2 if j < len(bounds) - 2 else bottom
            name = botnet if j == len(bounds) - 2 else "%s.u%d" % ("BA"[i // 2], j)
            segs.append((lo, hi, name))
            for y in range(lo, hi + 1):
                old = c.cell.get((x, y))
                if old and old[0] == "W" and isinstance(old[1], tuple):
                    del c.cell[(x, y)]
                put((x, y), ("W", name))
            if j < len(bounds) - 2:
                put((x, bounds[j + 1] - 1), ("P", {name}))
        nets[i] = segs
    for (x, y) in ((0, 0), (0, 1), (1, 1), (2, 1), (3, 1)):
        put((x, y), ("W", "A.u0"))

    def upnet(i, y):
        for lo, hi, name in nets[i]:
            if lo <= y <= hi:
                return name
        raise ValueError("up lane %d has no wire at row %d" % (i, y))
    # down lane segments
    for x, net, s, e in c.segs:
        for y in range(s, e + 1):
            put((x, y), ("W", net))
    t = Tile(W, H)
    for (x, y), v in c.cell.items():
        if v[0] == "W":
            net = v[1]
            if isinstance(net, tuple):
                net = upnet(net[1], net[2])
            t.wire[(x, y)] = net
        elif v[0] == "P":
            t.piece[(x, y)] = POWER
            t.feeds[(x, y)] = {upnet(n[1], n[2]) if isinstance(n, tuple) else n for n in v[1]}
        else:
            t.piece[(x, y)] = {"R": RELAY, "N": NULL, "I": INDEX, "B": SENSOR}[v[0]]
    t.fixed["K"] = RED
    t.fixed["SL"] = LAMPC
    t.lamp.add("SL")
    t.nullok.add("h")
    t.keep = keep
    t.init = init
    t.pq = (x0 + 4, k - 1)
    t.watch = {q: v[1] for q, v in c.cell.items() if v[0] in ("R", "I", "B")}
    return t


def audit(t):
    """Each observer's power count must give the sides we meant it to watch."""
    from grid import DIRS
    errs = []
    side = {(1, 0): "E", (-1, 0): "W", (0, 1): "S", (0, -1): "N"}
    for q, want in t.watch.items():
        pw = [side[d] for d in side if t.piece.get(t.w((q[0] + d[0], q[1] + d[1]))) == POWER]
        nul = [side[d] for d in side if t.piece.get(t.w((q[0] + d[0], q[1] + d[1]))) == NULL]
        opp = {"E": "W", "W": "E", "N": "S", "S": "N"}
        if len(pw) == 1:
            got = opp[pw[0]]
        else:
            got = "".join(s for s in "NSEW" if s not in pw)
        if sorted(got) != sorted(want) or (nul and t.piece[q] == RELAY):
            errs.append("observer %s at %s watches %s (powers %s, nulls %s), want %s" % (t.piece[q], q, got, pw, nul, want))
    return errs


def build():
    import prog_r as P
    init = [None] * P.N
    for k, v in P.INIT.items():
        init[k] = v
    c = Comp(P.N, init).run(P.PROG)
    return finish(c)


if __name__ == "__main__":
    t = build()
    print("tile", t.W, "x", t.H)
    print("\n".join(audit(t)) or "audit ok")
    g = t.grid("")
    print("\n".join(g.check()[:30]) or "check ok")


def fill_lamp(t, xmin=25, ymin=28):
    """Grow the lamp SL into the empty space by the DFF: a bigger pixel."""
    from collections import deque
    pq = (t.pq[0], t.pq[1] + 1)
    lamp = {c for c, n in t.wire.items() if n == "SL"}
    q = deque(lamp)
    while q:
        c = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (c[0] + dx, c[1] + dy)
            x, y = p
            if not (xmin <= x <= t.W - 2 and ymin <= y <= t.H - 3) or p in t.wire or p in t.piece or p in t.keep:
                continue
            bad = False
            for ex, ey in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                r = (x + ex, y + ey)
                v = t.piece.get(r)
                if (v == POWER and r != pq) or v == NULL or r in t.keep:
                    bad = True
            if bad:
                continue
            t.wire[p] = "SL"
            q.append(p)
    return t


def build_full():
    return fill_lamp(build())
