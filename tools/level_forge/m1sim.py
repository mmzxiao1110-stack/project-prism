"""Fast map-1 rules (Aquarium pieces only), for searching level layouts.

The game's own rules live in scripts/level_state.gd; this is a copy of the
part map 1 uses, cross-checked against it (tools/level_forge/crosscheck.py).
Final answers always come from the game itself (forge.gd).

Board: a tuple of strings, one per row.
  .  empty   @  Nano   *  prism   J  black junction (a wall)
  k  black   g  grey   s  green slime   t  teleport
  n  (tests only) a plain box: pushable, sticks to nothing, never bedrock
"""

DIRS = {"U": (0, -1), "D": (0, 1), "L": (-1, 0), "R": (1, 0)}
GLUE = "gs"


class Board:
    __slots__ = ("w", "h", "g", "p", "ids")

    def __init__(self, rows):
        self.h = len(rows)
        self.w = len(rows[0])
        self.g = []
        self.p = None
        for y, r in enumerate(rows):
            for x, c in enumerate(r):
                if c == "@":
                    self.p = (x, y)
                    c = "."
                self.g.append(c)
        self.ids = None   # piece identities (track_ids turns them on)

    def track_ids(self):
        self.ids = [i if c not in ".J" else None for i, c in enumerate(self.g)]

    def copy(self):
        b = Board.__new__(Board)
        b.w, b.h, b.g, b.p = self.w, self.h, self.g[:], self.p
        b.ids = self.ids[:] if self.ids is not None else None
        return b

    def at(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.g[y * self.w + x]
        return None

    def rows(self):
        out = []
        for y in range(self.h):
            r = self.g[y * self.w:(y + 1) * self.w]
            if self.p and self.p[1] == y:
                r = r[:]
                r[self.p[0]] = "@"
            out.append("".join(r))
        return tuple(out)

    def blob(self, x, y, kind):
        seen = {(x, y)}
        st = [(x, y)]
        while st:
            cx, cy = st.pop()
            for dx, dy in DIRS.values():
                n = (cx + dx, cy + dy)
                if n not in seen and self.at(*n) == kind:
                    seen.add(n)
                    st.append(n)
        return seen

    def bedrock(self, x, y):
        """A black block joined (through black) to a junction."""
        if self.at(x, y) != "k":
            return False
        for c in self.blob(x, y, "k"):
            for dx, dy in DIRS.values():
                if self.at(c[0] + dx, c[1] + dy) == "J":
                    return True
        return False

    def push(self, x, y, d):
        """Push the piece at (x, y) one cell along d (with everything it
        drags or shoves). Returns True if it moved (and moves it)."""
        dx, dy = DIRS[d]
        S = set()
        todo = [(x, y)]
        while todo:
            c = todo.pop()
            if c in S:
                continue
            k = self.at(*c)
            if k == "k" and self.bedrock(*c):
                return False
            if k in GLUE:
                group = self.blob(c[0], c[1], k)
            else:
                group = {c}
            for q in group:
                if q in S:
                    continue
                S.add(q)
                n = (q[0] + dx, q[1] + dy)
                kn = self.at(*n)
                if kn is None or kn == "J":
                    return False
                if self.p == n and n not in S:
                    return False
                if kn != "." and n not in S:
                    todo.append(n)
        moved = {}
        mid = {}
        for q in S:
            j = q[1] * self.w + q[0]
            moved[(q[0] + dx, q[1] + dy)] = self.g[j]
            self.g[j] = "."
            if self.ids is not None:
                mid[(q[0] + dx, q[1] + dy)] = self.ids[j]
                self.ids[j] = None
        for (qx, qy), k in moved.items():
            self.g[qy * self.w + qx] = k
            if self.ids is not None:
                self.ids[qy * self.w + qx] = mid[(qx, qy)]
        # teleports that were pushed zoom on until something is in the way
        # (the one pushed first, at the back, goes first)
        tps = sorted((q for q in moved if moved[q] == "t"),
                     key=lambda q: q[0] * dx + q[1] * dy)
        for q in tps:
            cx, cy = q
            while True:
                n = (cx + dx, cy + dy)
                if self.at(*n) != "." or self.p == n:
                    break
                j = cy * self.w + cx
                self.g[j] = "."
                cx, cy = n
                self.g[cy * self.w + cx] = "t"
                if self.ids is not None:
                    self.ids[cy * self.w + cx] = self.ids[j]
                    self.ids[j] = None
        return True

    def move(self, d):
        """The player steps (pushing). Returns 'win', True (moved) or False."""
        dx, dy = DIRS[d]
        nx, ny = self.p[0] + dx, self.p[1] + dy
        k = self.at(nx, ny)
        if k is None or k == "J":
            return False
        if k == "*":
            # stepping onto the prism wins (a push never happens from the player)
            self.p = (nx, ny)
            return "win"
        if k != ".":
            # the player's own push: the player follows into the freed cell
            self.p = (nx, ny)   # the player moves with the push (out of its old cell)
            if not self.push(nx, ny, d):
                self.p = (nx - dx, ny - dy)
                return False
        self.p = (nx, ny)
        return True


def region(b):
    """Cells the player can walk to."""
    seen = {b.p}
    st = [b.p]
    while st:
        x, y = st.pop()
        for dx, dy in DIRS.values():
            n = (x + dx, y + dy)
            if n not in seen and b.at(*n) == ".":
                seen.add(n)
                st.append(n)
    return seen


def key(b, reg):
    return ("".join(b.g), min(reg, key=lambda c: (c[1], c[0])))


def won(b, reg):
    for i, c in enumerate(b.g):
        if c == "*":
            px, py = i % b.w, i // b.w
            return any((px + dx, py + dy) in reg for dx, dy in DIRS.values())
    return False


def solve(rows, cap=200000, slack=0):
    """Breadth-first over pushes. Returns dict or None:
    pushes, states, solutions (distinct push multisets among the fewest-push
    solutions, up to +slack pushes), path (list of (cell, dir))."""
    b = Board(rows)
    reg = region(b)
    k0 = key(b, reg)
    nodes = [(b, -1, None, 0, reg)]
    index = {k0: 0}
    if won(b, reg):
        return {"pushes": 0, "states": 1, "solutions": 1, "path": []}
    best = None
    wins = []
    edges = {}
    head = 0
    while head < len(nodes):
        b, par, mv, depth, reg = nodes[head]
        nid = head
        head += 1
        if best is not None and depth >= best + slack:
            break
        kids = []
        for c in reg:
            for d, (dx, dy) in DIRS.items():
                t = (c[0] + dx, c[1] + dy)
                kt = b.at(*t)
                if kt in (None, ".", "J", "*"):
                    continue
                nb = b.copy()
                nb.p = c
                if nb.move(d) is not True:
                    continue
                r2 = region(nb)
                k = key(nb, r2)
                cid = index.get(k)
                if cid is None:
                    cid = len(nodes)
                    index[k] = cid
                    nodes.append((nb, nid, (c, d, kt), depth + 1, r2))
                    if won(nb, r2):
                        wins.append(cid)
                        if best is None:
                            best = depth + 1
                if all(k[0] != cid for k in kids):
                    # a push is named by what it changes (the same push from
                    # another handle cell is the same push)
                    ch = frozenset(i for i in range(len(b.g)) if b.g[i] != nb.g[i])
                    kids.append((cid, (d, ch)))
        edges[nid] = kids
        if len(nodes) > cap:
            return {"pushes": None, "states": len(nodes)}
    if best is None:
        return None
    path = []
    c = wins[0]
    while c > 0:
        path.append(nodes[c][2])
        c = nodes[c][1]
    path.reverse()
    return {"pushes": best, "states": len(nodes), "path": path,
            "solutions": count_solutions(nodes, edges, wins, best + slack)}


def count_solutions(nodes, edges, wins, maxd, cap=64):
    """Distinct winning push sets (orderings of the same pushes count once):
    each push is (pushed piece's start cell in its own frame..). We use the
    multiset of (piece kind, push dir, pushed cell) along the path."""
    sets = {0: {frozenset()}}
    order = sorted(range(len(nodes)), key=lambda i: nodes[i][3])
    for i in order:
        if i not in sets or nodes[i][3] >= maxd:
            continue
        for cid, mv in edges.get(i, []):
            if nodes[cid][3] != nodes[i][3] + 1:
                continue
            tgt = sets.setdefault(cid, set())
            if len(tgt) >= cap:
                continue
            for s in sets[i]:
                tgt.add(_add(s, mv))
                if len(tgt) >= cap:
                    break
    out = set()
    for w in wins:
        out |= sets.get(w, set())
    global last_sets
    last_sets = out
    return len(out)


def _add(s, mv):
    # a multiset as a frozenset of (item, n)
    n = 1
    while (mv, n) in s:
        n += 1
    return s | {(mv, n)}


def moved_cells(rows, path):
    """Start cells of the pieces that move at some point along a push path."""
    b = Board(rows)
    b.track_ids()
    moved = set()
    for (c, d, kt) in path:
        b.p = c
        b.move(d)
        for i, pid in enumerate(b.ids):
            if pid is not None and pid != i:
                moved.add((pid % b.w, pid // b.w))
    return moved
