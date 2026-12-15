"""A tiny layout kit for no-piston machines built from observers.

Cells hold one piece. Wires are labelled with a net name; the kit gives each
net a colour (red / blue) so neighbouring nets never share one, checks what
every power block touches, and writes a free-roam level (JSON).
"""
import json

RED, BLUE, POWER, NULL, INDEX, RELAY, SENSOR, GREY, LAMP = 1, 2, 7, 9, 18, 51, 11, 0, 52
DIRS = [(1, 0), (-1, 0), (0, 1), (0, -1)]
OBSERVERS = {INDEX, RELAY, SENSOR}


class Grid:
    def __init__(self):
        self.cell = {}      # (x, y) -> code (wire cells: 'net:<name>')
        self.net = {}       # (x, y) -> net name, for wire cells
        self.fixed = {}     # net -> colour forced (e.g. the clock block)
        self.feeds = {}     # (x, y) of a power block -> set of nets it may touch
        self.notes = {}     # name -> (x, y)

    # ---------------------------------------------------------------- placing
    def _put(self, c, code):
        c = tuple(c)
        if c in self.cell and self.cell[c] != code:
            raise ValueError("cell %s taken (%s), wanted %s" % (c, self.cell[c], code))
        self.cell[c] = code

    def wire(self, net, *cells):
        for c in cells:
            c = tuple(c)
            if c in self.net and self.net[c] != net:
                raise ValueError("cell %s is wire %s, wanted %s" % (c, self.net[c], net))
            self._put(c, "w")
            self.net[c] = net

    def path(self, net, a, b):
        """An L-shaped wire from a to b (x first, then y)."""
        (x0, y0), (x1, y1) = a, b
        sx = 1 if x1 >= x0 else -1
        for x in range(x0, x1 + sx, sx):
            self.wire(net, (x, y0))
        sy = 1 if y1 >= y0 else -1
        for y in range(y0, y1 + sy, sy):
            self.wire(net, (x1, y))

    def power(self, c, *nets):
        self._put(c, POWER)
        self.feeds[tuple(c)] = set(nets)

    def put(self, c, code):
        self._put(c, code)

    def relay(self, c):
        self._put(c, RELAY)

    def null(self, c):
        self._put(c, NULL)

    def shift(self, dx, dy):
        g = Grid()
        g.cell = {(x + dx, y + dy): v for (x, y), v in self.cell.items()}
        g.net = {(x + dx, y + dy): v for (x, y), v in self.net.items()}
        g.feeds = {(x + dx, y + dy): v for (x, y), v in self.feeds.items()}
        g.fixed = dict(self.fixed)
        g.notes = {k: (x + dx, y + dy) for k, (x, y) in self.notes.items()}
        return g

    def paste(self, other, dx=0, dy=0, prefix=""):
        """Copies `other` in at (dx, dy); its nets get `prefix` unless they start with '='."""
        def rn(n):
            return n[1:] if n.startswith("=") else prefix + n
        for (x, y), v in other.cell.items():
            c = (x + dx, y + dy)
            if (x, y) in other.net:
                self.wire(rn(other.net[(x, y)]), c)
            elif (x, y) in other.feeds:
                self.power(c, *[rn(n) for n in other.feeds[(x, y)]])
            else:
                self._put(c, v)
        for n, col in other.fixed.items():
            self.fixed[rn(n)] = col
        for k, (x, y) in other.notes.items():
            self.notes[prefix + k] = (x + dx, y + dy)

    # --------------------------------------------------------------- checking
    def nbrs(self, c):
        x, y = c
        for dx, dy in DIRS:
            yield (x + dx, y + dy)

    def frozen_nets(self):
        out = set()
        for c, v in self.cell.items():
            if v == NULL:
                for n in self.nbrs(c):
                    if n in self.net:
                        out.add(self.net[n])
        return out

    def colours(self):
        """2-colours the nets: touching nets get different colours."""
        adj = {}
        for c, n in self.net.items():
            adj.setdefault(n, set())
            for m in self.nbrs(c):
                if m in self.net and self.net[m] != n:
                    adj[n].add(self.net[m])
        col = {}
        for start in sorted(adj, key=lambda n: (n not in self.fixed, n)):
            if start in col:
                continue
            col[start] = self.fixed.get(start, RED)
            stack = [start]
            while stack:
                n = stack.pop()
                for m in adj[n]:
                    want = BLUE if col[n] == RED else RED
                    if m not in col:
                        if m in self.fixed and self.fixed[m] != want:
                            raise ValueError("net %s must be %s but touches %s" % (m, self.fixed[m], n))
                        col[m] = want
                        stack.append(m)
                    elif col[m] == col[n]:
                        raise ValueError("nets %s and %s touch and can't get different colours" % (n, m))
        return col, adj

    def check(self):
        errs = []
        frozen = self.frozen_nets()
        col, adj = self.colours()
        # touching nets must both change colour on E or both stay
        for n, ms in adj.items():
            for m in ms:
                if (n in frozen) != (m in frozen):
                    errs.append("nets %s and %s touch but only one is frozen" % (n, m))
        # each net is one connected blob
        cells_of = {}
        for c, n in self.net.items():
            cells_of.setdefault(n, []).append(c)
        for n, cs in cells_of.items():
            seen = {cs[0]}
            stack = [cs[0]]
            while stack:
                c = stack.pop()
                for m in self.nbrs(c):
                    if m in self.net and self.net[m] == n and m not in seen:
                        seen.add(m)
                        stack.append(m)
            if len(seen) != len(cs):
                errs.append("net %s is in %d pieces" % (n, len(cs) - len(seen) + 1))
        # a power block touches only its own nets
        for c, v in self.cell.items():
            if v != POWER:
                continue
            for m in self.nbrs(c):
                if m in self.net and self.net[m] not in self.feeds.get(c, set()):
                    errs.append("power %s touches net %s" % (c, self.net[m]))
        return errs

    # ----------------------------------------------------------------- export
    def bounds(self):
        xs = [x for x, _ in self.cell]
        ys = [y for _, y in self.cell]
        return min(xs), min(ys), max(xs), max(ys)

    def level(self, name, player=None, infinite=True, margin=0):
        errs = self.check()
        if errs:
            raise ValueError("layout errors:\n  " + "\n  ".join(errs[:40]))
        col, _ = self.colours()
        x0, y0, x1, y1 = self.bounds()
        if player is None:
            player = (x0 - 1, y0 - 1)
        x0 = min(x0, player[0]) - margin
        y0 = min(y0, player[1]) - margin
        x1 = max(x1, player[0]) + margin
        y1 = max(y1, player[1]) + margin
        w, h = x1 - x0 + 1, y1 - y0 + 1
        blocks = [[-1] * w for _ in range(h)]
        for (x, y), v in self.cell.items():
            blocks[y - y0][x - x0] = col[self.net[(x, y)]] if (x, y) in self.net else v
        empty = [[-1] * w for _ in range(h)]
        lvl = {"name": name, "width": w, "height": h, "colors": 2,
               "players": [[player[0] - x0, player[1] - y0]], "goal": [],
               "blocks": blocks, "holds": empty, "pistons": [r[:] for r in empty]}
        if infinite:
            lvl["infinite"] = True
        return lvl, (x0, y0)

    def ascii(self):
        col, _ = self.colours()
        x0, y0, x1, y1 = self.bounds()
        ch = {POWER: "P", NULL: "N", INDEX: "I", RELAY: "Z", SENSOR: "O", GREY: "g", LAMP: "#"}
        out = []
        for y in range(y0, y1 + 1):
            row = ""
            for x in range(x0, x1 + 1):
                c = (x, y)
                if c in self.net:
                    row += "r" if col[self.net[c]] == RED else "b"
                elif c in self.cell:
                    row += ch.get(self.cell[c], "?")
                else:
                    row += "."
            out.append(row)
        return "\n".join(out)


def save(lvl, path):
    with open(path, "w") as f:
        json.dump(lvl, f)
