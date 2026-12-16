"""Builds a Game of Life machine from one ASCII tile (one Life cell).

Tile characters:
  .  empty            R  Relay           P  power block      N  null block
  I  Index            B  Blinker         L  Lamp (a wire that's white when on)
  K  the clock's red block (kept red)    ?  null if the cell starts alive, else empty
  a-z  wires: one net per connected run of the same letter inside one tile
Power blocks feed whatever wires / lamps touch them. Tiles touch only through
Relays reading the next tile's edge wires.
"""
from grid import *

LAMPC = 52


class LifeGrid(Grid):
    """Grid that knows lamp nets: they keep their own colour and never touch
    each other; the red / blue 2-colouring ignores them."""

    def colours(self):
        adj, lamp = {}, {n for n, c in self.fixed.items() if c == LAMPC}
        for c, n in self.net.items():
            adj.setdefault(n, set())
            for m in self.nbrs(c):
                if m in self.net and self.net[m] != n:
                    o = self.net[m]
                    if n in lamp and o in lamp:
                        raise ValueError("lamp nets %s and %s touch" % (n, o))
                    if n in lamp or o in lamp:
                        continue
                    adj[n].add(o)
        col = {n: LAMPC for n in lamp}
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


def parse(tile):
    rows = [r for r in tile.strip("\n").split("\n")]
    w = max(len(r) for r in rows)
    rows = [r.ljust(w, ".") for r in rows]
    return rows, w, len(rows)


def world(tile, nx, ny, alive=lambda tx, ty: False):
    """The nx x ny machine. alive(tx, ty): the cell's starting state."""
    rows, W, H = parse(tile)
    g = LifeGrid()
    cells = {}
    for ty in range(ny):
        for tx in range(nx):
            for y in range(H):
                for x in range(W):
                    ch = rows[y][x]
                    if ch == ".":
                        continue
                    if ch == "?":
                        if not alive(tx, ty):
                            continue
                        ch = "N"
                    cells[(tx * W + x, ty * H + y)] = (ch, tx, ty)
    # nets: runs of one letter (or L / K) inside one tile
    seen = {}
    for c, (ch, tx, ty) in cells.items():
        if not (ch.islower() or ch in "LK") or c in seen:
            continue
        name = "t%d_%d_%s%d_%d" % (tx, ty, ch, c[0] - tx * W, c[1] - ty * H)
        stack = [c]
        seen[c] = name
        while stack:
            p = stack.pop()
            for q in g.nbrs(p):
                if q in cells and q not in seen and cells[q][0] == ch:
                    if cells[q][1:] != (tx, ty):
                        continue
                    seen[q] = name
                    stack.append(q)
        if ch == "L":
            g.fixed[name] = LAMPC
        elif ch == "K":
            g.fixed[name] = RED
    code = {"R": RELAY, "N": NULL, "I": INDEX, "B": SENSOR}
    for c, (ch, tx, ty) in cells.items():
        if c in seen:
            g.wire(seen[c], c)
        elif ch == "P":
            g.power(c, *sorted({seen[q] for q in g.nbrs(c) if q in seen}))
        elif ch in code:
            g.put(c, code[ch])
        else:
            raise ValueError("unknown tile char %r" % ch)
    return g, W, H


def level_of(g, name, player=None):
    """Like Grid.level, but writes lamp nets as Lamp blocks."""
    errs = g.check()
    if errs:
        raise ValueError("layout errors:\n  " + "\n  ".join(errs[:40]))
    col, _ = g.colours()
    x0, y0, x1, y1 = g.bounds()
    if player is None:
        player = (x0 - 1, y0 - 1)
    x0, y0 = min(x0, player[0]), min(y0, player[1])
    x1, y1 = max(x1, player[0]), max(y1, player[1])
    w, h = x1 - x0 + 1, y1 - y0 + 1
    blocks = [[-1] * w for _ in range(h)]
    for (x, y), v in g.cell.items():
        blocks[y - y0][x - x0] = col[g.net[(x, y)]] if (x, y) in g.net else v
    empty = [[-1] * w for _ in range(h)]
    lvl = {"name": name, "width": w, "height": h, "colors": 2, "infinite": True,
           "players": [[player[0] - x0, player[1] - y0]], "goal": [],
           "blocks": blocks, "holds": empty, "pistons": [r[:] for r in empty]}
    return lvl, (x0, y0)


NAMES = ["E", "W", "S", "N"]


def audit(g, box):
    """Each observer inside box (x0, y0, x1, y1): its power blocks and what its
    watched sides touch. Returns lines."""
    out = []
    x0, y0, x1, y1 = box
    for (x, y), v in sorted(g.cell.items(), key=lambda kv: (kv[0][1], kv[0][0])):
        if v not in (RELAY, INDEX, SENSOR) or not (x0 <= x <= x1 and y0 <= y <= y1):
            continue
        pw = [d for d, (dx, dy) in enumerate(DIRS) if g.cell.get((x + dx, y + dy)) == POWER]
        nul = any(g.cell.get((x + dx, y + dy)) == NULL for dx, dy in DIRS)
        if len(pw) == 1:
            watch = [pw[0] ^ 1]
            kind = "buf"
        elif len(pw) == 2 and (pw[0] ^ 1) == pw[1]:
            watch = [d for d in range(4) if d not in pw]
            kind = "AND"
        elif len(pw) == 2:
            watch = [d for d in range(4) if d not in pw]
            kind = "cross"
        else:
            watch, kind = [], "DEAD(%d powers)" % len(pw)
        if nul:
            kind = "NOT-" + kind
        seen = []
        for d in watch:
            q = (x + DIRS[d][0], y + DIRS[d][1])
            seen.append("%s:%s" % (NAMES[d], g.net.get(q, g.cell.get(q, "-"))))
        nm = {RELAY: "R", INDEX: "I", SENSOR: "B"}[v]
        out.append("%s(%d,%d) %s %s" % (nm, x, y, kind, " ".join(seen)))
    return out


def life_step(b):
    h, w = len(b), len(b[0])
    nb = [[0] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            n = sum(b[y + dy][x + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                    if (dx or dy) and 0 <= y + dy < h and 0 <= x + dx < w)
            nb[y][x] = int(n == 3 or (b[y][x] and n == 2))
    return nb
