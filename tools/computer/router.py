"""A small wire router for one repeating tile (a torus: what leaves the right
edge is next to the left edge of the next tile).

You place the pieces (relays, power blocks, nulls, Index, Blinker) and say
which net each relay reads and which nets each power block feeds; route()
lays the wires:
  - a wire never touches another net's wire, a power block that doesn't feed
    it, a null, or a cell an observer reads (unless that's its pin);
  - every pin (a cell an observer reads) becomes a wire of its net;
  - every net touches each power block that feeds it.
When a net can't get through, it may cross a straight run of another net with
a crossing Relay:
          . b .            b : the other net, flowing down
          a R P a'         a : this net, flowing right
          . P .            R watches a and b; P (east) carries a on as a',
            b'             P (south) carries b on as b'.
Each crossing splits both nets: the part past it is a new net ("name~k")
fed by the crossing's power block. A net fed by more than one power block
(a wired OR) never crosses and is never crossed.
"""
from collections import deque
from grid import RELAY, POWER, NULL, INDEX, SENSOR, RED, DIRS
from lifekit import LifeGrid, LAMPC

OBS = (RELAY, INDEX, SENSOR)
SIDE = {"E": (1, 0), "W": (-1, 0), "S": (0, 1), "N": (0, -1)}


def add(a, b, k=1):
    return (a[0] + k * b[0], a[1] + k * b[1])


class Tile:
    def __init__(self, W, H):
        self.W, self.H = W, H
        self.piece = {}     # (x, y) -> RELAY / POWER / NULL / INDEX / SENSOR
        self.feeds = {}     # power cell -> set of nets (segments)
        self.pin = {}       # cell -> net (segment) that must be a wire there
        self.wire = {}      # cell -> net (segment)
        self.fixed = {}     # base net -> colour (RED clock block, LAMPC lamp)
        self.keep = set()   # cells that must stay empty
        self.lamp = set()   # base nets drawn as lamps (they may touch other wires)
        self.nullok = set() # base nets allowed next to a null (frozen on purpose)
        self.nocross = set()  # base nets that must not be crossed
        self.base = {}      # segment -> base net
        self.col = {}       # base net -> 0 / 1 (red / blue): nets of different
                            # colours may touch (they stay separate blobs)
        self.ncross = 0
        self.crossings = []

    def b(self, seg):
        return self.base.get(seg, seg)

    # ------------------------------------------------------------ placing
    def w(self, c):
        return (c[0] % self.W, c[1] % self.H)

    def _put(self, c, v):
        c = self.w(c)
        if c in self.piece or c in self.wire:
            raise ValueError("cell %s taken" % (c,))
        self.piece[c] = v

    def P(self, c, *nets):
        self._put(c, POWER)
        self.feeds[self.w(c)] = set(nets)

    def R(self, c, **watch):
        """Relay at c. watch: side -> net, side in N S E W (the cells it reads)."""
        self._put(c, RELAY)
        for side, net in watch.items():
            self.setpin(add(c, SIDE[side]), net)

    def I(self, c, side, net):
        self._put(c, INDEX)
        self.setpin(add(c, SIDE[side]), net)

    def B(self, c, side, net):
        self._put(c, SENSOR)
        self.setpin(add(c, SIDE[side]), net)

    def N(self, c):
        self._put(c, NULL)

    def setpin(self, c, net):
        c = self.w(c)
        if self.pin.get(c, net) != net:
            raise ValueError("pin %s is %s and %s" % (c, self.pin[c], net))
        self.pin[c] = net

    def lay(self, net, *cells):
        for c in cells:
            c = self.w(c)
            if c in self.piece or self.wire.get(c, net) != net:
                raise ValueError("cell %s taken (laying %s)" % (c, net))
            self.wire[c] = net

    # ------------------------------------------------------------ routing
    def nbw(self, c):
        """Neighbours, and whether each is in the next tile (wrapped)."""
        x, y = c
        for dx, dy in DIRS:
            q = (x + dx, y + dy)
            yield (q[0] % self.W, q[1] % self.H), not (0 <= q[0] < self.W and 0 <= q[1] < self.H)

    def inside(self, c):
        return 0 <= c[0] < self.W and 0 <= c[1] < self.H

    def drivers(self, seg):
        return [c for c, ns in self.feeds.items() if seg in ns]

    def ok(self, c, net, ignore=None):
        """May segment `net` lay a wire on c? (ignore: a neighbour not to look at)"""
        if c in self.piece or c in self.keep:
            return False
        if c in self.wire:
            return self.wire[c] == net
        if c in self.pin and self.b(self.pin[c]) != self.b(net):
            return False
        bn = self.b(net)
        for q, wrap in self.nbw(c):
            if q == ignore and not wrap:
                continue
            p = self.piece.get(q)
            if p == POWER and (wrap or net not in self.feeds[q]):
                return False
            if p == NULL and bn not in self.nullok:
                return False
            for d in (self.wire, self.pin):
                if q in d and (wrap or d[q] != net):
                    if q in self.pin and q not in self.wire and not wrap and self.b(self.pin[q]) == bn:
                        continue
                    if wrap:
                        return False
                    if not self.may_touch(bn, self.b(d[q])):
                        return False
        return True

    def may_touch(self, a, b):
        if a in self.lamp or b in self.lamp:
            return not (a in self.lamp and b in self.lamp)
        if a == b or a in self.nullok or b in self.nullok:
            return False
        ca, cb = self.col.get(a), self.col.get(b)
        return ca is not None and cb is not None and ca != cb

    def empty(self, c):
        return self.inside(c) and c not in self.piece and c not in self.wire \
            and c not in self.pin and c not in self.keep

    def seg_cells(self, seg, start, without):
        seen, st = {start}, [start]
        while st:
            c = st.pop()
            for dx, dy in DIRS:
                q = (c[0] + dx, c[1] + dy)
                if q not in seen and q not in without and self.wire.get(q) == seg:
                    seen.add(q)
                    st.append(q)
        return seen

    def touches_driver(self, seg, cells):
        for c in cells:
            for q, wrap in self.nbw(c):
                if not wrap and self.piece.get(q) == POWER and seg in self.feeds[q]:
                    return True
        return False

    def cross_ok(self, p, u, newseg):
        """From our cell p, can we cross the net on c = p + u? Returns v (the
        way the other net flows) or None."""
        c = add(p, u)
        if not self.inside(c) or c not in self.wire or c in self.pin:
            return None
        other = self.wire[c]
        if self.b(other) in self.nocross or self.b(other) in self.lamp:
            return None
        for v in ((u[1], u[0]), (-u[1], -u[0])):
            cells = [add(c, v, k) for k in (-1, 0, 1, 2)]
            if not all(self.inside(q) and self.wire.get(q) == other for q in cells):
                continue
            if add(c, v) in self.pin:
                continue
            # straight: c and c+v have no other neighbours of `other`
            bad = False
            for q in (add(c, v, -1), c, add(c, v)):
                for dx, dy in DIRS:
                    r = (q[0] + dx, q[1] + dy)
                    if self.wire.get(r) == other and r not in cells:
                        bad = True
            if bad:
                continue
            # the other net's driver must be on the -v side
            up = self.seg_cells(other, add(c, v, -1), {c})
            down = self.seg_cells(other, add(c, v, 2), {c, add(c, v)})
            if up & down or not self.touches_driver(other, up) or self.touches_driver(other, down):
                continue
            # the corners of c are empty, the east power cell free
            if not all(self.empty(add(add(c, u, a), v, bb)) for a in (-1, 1) for bb in (-1, 1)):
                continue
            pu = add(c, u)
            if not self.empty(pu):
                continue
            land = add(c, u, 2)
            if not self.inside(land) or not self.ok(land, newseg):
                continue
            # p becomes the relay's pin: nothing else may read it
            if add(c, v, -1) in self.pin and self.b(self.pin[add(c, v, -1)]) != self.b(other):
                continue
            return v
        return None

    def _apply_cross(self, p, u, v, ours, newseg):
        c = add(p, u)
        other = self.wire[c]
        self.ncross += 1
        newother = "%s~%d" % (self.b(other), self.ncross)
        self.base[newother] = self.b(other)
        down = self.seg_cells(other, add(c, v, 2), {c, add(c, v)})
        for q in down:
            self.wire[q] = newother
            if self.pin.get(q) == other:
                self.pin[q] = newother
        for q in (c, add(c, v)):
            del self.wire[q]
        self.piece[c] = RELAY
        self.piece[add(c, u)] = POWER
        self.feeds[add(c, u)] = {newseg}
        self.piece[add(c, v)] = POWER
        self.feeds[add(c, v)] = {newother}
        self.pin[p] = ours
        self.pin[add(c, v, -1)] = other
        self.crossings.append((c, self.b(ours), self.b(other)))

    def terminals(self, net):
        """Groups the net must reach: each a set of cells (any one will do)."""
        groups = [{c} for c, n in self.pin.items() if self.b(n) == net and c not in self.wire]
        for c, ns in self.feeds.items():
            if net in ns:
                groups.append({q for q, wrap in self.nbw(c) if not wrap})
        return groups

    def route(self, net, cross=True):
        segs_of = lambda: {c: s for c, s in self.wire.items() if self.b(s) == net}
        multi = False
        tree = segs_of()
        seeds = []
        if not tree:
            for d in self.drivers(net):
                for q, wrap in self.nbw(d):
                    if not wrap and self.ok(q, net) and q not in seeds:
                        seeds.append(q)
            if not seeds:
                pins = [c for c, n in self.pin.items() if self.b(n) == net]
                if pins and self.ok(pins[0], net):
                    seeds = [pins[0]]
            if not seeds:
                raise ValueError("net %s: nowhere to start" % net)
        drvgroups = [{q for q, wrap in self.nbw(d) if not wrap} for d in self.drivers(net)]
        todo = [g for g in self.terminals(net) if not (g & set(tree))]
        if seeds:
            rest = [g for g in todo if g not in drvgroups]
            if rest:
                todo = rest
        tmp = 0
        while todo:
            want = {}
            for i, g in enumerate(todo):
                for c in g:
                    want.setdefault(c, i)
            prev = {c: None for c in tree}
            seg = dict(tree)
            for q in seeds:
                prev[q] = None
                seg[q] = net
            dq = deque(list(tree) + seeds)
            hit = None
            while dq:
                c = dq.popleft()
                if c in want and c not in tree:
                    hit = c
                    break
                if c in seeds and len(seeds) > 0 and not tree and c in want:
                    hit = c
                    break
                for d in DIRS:
                    q = add(c, d)
                    if not self.inside(q) or q in prev:
                        continue
                    if self.ok(q, seg[c]):
                        prev[q] = (c, None)
                        seg[q] = seg[c]
                        dq.append(q)
                    elif cross and not multi and q not in self.wire and q not in self.piece \
                            and add(q, d) in self.wire and self.b(self.wire[add(q, d)]) != net \
                            and self.ok(q, seg[c], ignore=add(q, d)):
                        tmp += 1
                        ns = "%s?%d" % (net, tmp)
                        self.base[ns] = net
                        v = self.cross_ok(q, d, ns)
                        if v is None:
                            continue
                        land = add(q, d, 3)
                        if land in prev:
                            continue
                        prev[land] = (c, (d, v, ns, q))
                        seg[land] = ns
                        dq.append(land)
            if hit is None:
                left = [sorted(g)[:3] for g in todo]
                raise ValueError("net %s: can't reach %s" % (net, left))
            path = []
            c = hit
            while c not in tree and prev[c] is not None:
                pc, x = prev[c]
                path.append((c, pc, x))
                c = pc
            if c not in tree:           # a seed: the net starts here
                self.wire[c] = net
                if c in self.pin:
                    self.pin[c] = net
                tree[c] = net
                seeds = []
            path.reverse()
            rename = {}
            for c, pc, x in path:
                s = seg[pc]
                s = rename.get(s, s)
                if x is None:
                    self.wire[c] = s
                    if c in self.pin:
                        self.pin[c] = s
                    tree[c] = s
                else:
                    d, v, ns, q = x
                    self.wire[q] = s
                    if self.cross_ok(q, d, ns) != v:
                        raise ValueError("net %s: crossing at %s no longer fits" % (net, add(q, d)))
                    self.ncross += 1
                    real = "%s~%d" % (net, self.ncross)
                    self.base[real] = net
                    rename[seg[c]] = real
                    self._apply_cross(q, d, v, s, real)
                    self.wire[c] = real
                    if c in self.pin:
                        self.pin[c] = real
                    tree[c] = real
            todo = [g for g in self.terminals(net) if not (g & set(tree))]
        return tree

    # ------------------------------------------------------------- output
    def grid(self, prefix=""):
        g = LifeGrid()
        for c, n in self.wire.items():
            g.wire(prefix + n, c)
        for c, v in self.piece.items():
            if v == POWER:
                g.power(c, *[prefix + n for n in self.feeds[c] if any(
                    self.wire.get(q) == n for q, wrap in self.nbw(c) if not wrap)])
            else:
                g.put(c, v)
        segs = set(self.wire.values())
        for n, col in self.fixed.items():
            for s in segs:
                if self.b(s) == n:
                    g.fixed[prefix + s] = col
        return g

    def ascii(self, letters=None):
        letters = letters or {}
        ch = {RELAY: "R", POWER: "P", NULL: "N", INDEX: "I", SENSOR: "B"}
        out = []
        for y in range(self.H):
            row = ""
            for x in range(self.W):
                c = (x, y)
                if c in self.piece:
                    row += ch[self.piece[c]]
                elif c in self.wire:
                    n = self.b(self.wire[c])
                    row += letters.get(n, "L" if self.fixed.get(n) == LAMPC else n[0])
                elif c in self.pin:
                    row += "?"
                else:
                    row += "."
            out.append(row)
        return "\n".join(out)
