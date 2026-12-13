#!/usr/bin/env python3
"""Map-1 level forge: makes one level at a time for the first map (Aquarium),
and only keeps it if it holds up.

    python3 tools/forge/forge.py gen <theme> [--seed N] [--size WxH] [--iters N] [--out file]
    python3 tools/forge/forge.py check <grid file>
    python3 tools/forge/forge.py write <grid file> <level.json> <name>

The rules are modelled in forge.cpp (built on first use), checked against the
game's own LevelState by replay_check.gd.

What makes a level good here (and what the forge checks):
  - Structure, not clutter: walls are junction lines and pens (never a lone
    junction), glue comes in shapes, the board is roomy.
  - Every movable piece is needed: take any one away and the level can't be
    solved.
  - Every piece is there for its own ability: a grey / slime block swapped for
    a plain box, or a teleport swapped for a plain box, makes it unsolvable.
    A black block is the plain box (pushing is its job); one never starts
    touching a junction (that would just be a wall).
  - One main solution: few fewest-push sequences, one ending.
  - One aha: the obvious first pushes lead to dead ends (lots of dead
    positions), the right one is short once you see it.

Pieces (one char per cell): . empty, # black junction, b black block,
g grey, s green slime, t teleport, * prism, @ the player.
"""
import json
import math
import os
import random
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(os.environ.get("TMPDIR", "/tmp"), "teserra_forge")
MOVABLE = "bgstx*"


def build():
    src = os.path.join(HERE, "forge.cpp")
    if not os.path.exists(BIN) or os.path.getmtime(BIN) < os.path.getmtime(src):
        subprocess.run(["g++", "-O2", "-std=c++17", "-o", BIN, src], check=True)


# ------------------------------------------------------------------ running

def _run_chunk(jobs):
    inp = []
    for name, grid, mode, cap in jobs:
        inp.append("JOB %s %s %d\n%d %d\n%s\n" % (name, mode, cap, len(grid[0]), len(grid), "\n".join(grid)))
    out = subprocess.run([BIN], input="".join(inp), capture_output=True, text=True).stdout
    res = {}
    for line in out.splitlines():
        parts = line.split()
        d = {}
        for kv in parts[1:]:
            k, _, v = kv.partition("=")
            d[k] = v
        for k in ("pushes", "paths", "positions", "alive", "wins", "endings", "moves", "states", "start_choices", "capped"):
            if k in d:
                d[k] = int(d[k])
        res[parts[0]] = d
    return res


_pool = ThreadPoolExecutor(max_workers=os.cpu_count() or 4)


def run(jobs):
    """jobs: [(name, grid, mode, cap)] -> {name: result}"""
    build()
    if not jobs:
        return {}
    n = min(len(jobs), os.cpu_count() or 4)
    chunks = [jobs[i::n] for i in range(n)]
    res = {}
    for r in _pool.map(_run_chunk, chunks):
        res.update(r)
    return res


# ------------------------------------------------------------------ grids

def cells(grid):
    for y, row in enumerate(grid):
        for x, c in enumerate(row):
            yield x, y, c


def put(grid, x, y, c):
    row = grid[y]
    grid[y] = row[:x] + c + row[x + 1:]


def with_cell(grid, x, y, c):
    g = list(grid)
    put(g, x, y, c)
    return g


def neighbours(grid, x, y):
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nx, ny = x + dx, y + dy
        if 0 <= ny < len(grid) and 0 <= nx < len(grid[0]):
            yield nx, ny, grid[ny][nx]


def components(grid, kind):
    seen = set()
    out = []
    for x, y, c in cells(grid):
        if c != kind or (x, y) in seen:
            continue
        comp = []
        stack = [(x, y)]
        seen.add((x, y))
        while stack:
            cx, cy = stack.pop()
            comp.append((cx, cy))
            for nx, ny, nc in neighbours(grid, cx, cy):
                if nc == kind and (nx, ny) not in seen:
                    seen.add((nx, ny))
                    stack.append((nx, ny))
        out.append(comp)
    return out


def starts_bedrock(grid):
    """A black block that starts touching a junction (or joined to one that does)."""
    for comp in components(grid, "b"):
        for x, y in comp:
            if any(c == "#" for _, _, c in neighbours(grid, x, y)):
                return True
    return False


def count(grid, kinds):
    return sum(1 for _, _, c in cells(grid) if c in kinds)


# ------------------------------------------------------------------ checks

THEMES = {
    # name: (pieces it may use, the ability that must matter)
    "walk":     ("b", None),
    "push":     ("b", None),
    "prism":    ("b", "P"),      # P: the prism has to be shoved
    "bedrock":  ("b", "B"),      # B: black freezing on junctions has to matter
    "teleport": ("bt", "t"),
    "grey":     ("bg", "g"),
    "slime":    ("bgs", "gs"),
    "mix":      ("bgst", "gst"),
}


MIN_PUSHES = {"walk": 0, "push": 2}


def variants(grid, theme):
    """The level with each movable piece taken away, and with each piece that
    has an ability swapped for a plain box (x). Each must be unsolvable."""
    out = []
    for x, y, c in cells(grid):
        if c in "bgst":
            out.append(("rm_%s_%d_%d" % (c, x, y), with_cell(grid, x, y, ".")))
        if c in "gst":
            out.append(("box_%s_%d_%d" % (c, x, y), with_cell(grid, x, y, "x")))
    need = THEMES[theme][1] or ""
    if "s" in need and count(grid, "g") and count(grid, "s"):
        # grey and slime sliding past each other must matter: all slime as grey
        out.append(("slime_as_grey", [r.replace("s", "g") for r in grid]))
    if "B" in need:
        out.append(("no_bedrock", [r.replace("b", "x") for r in grid]))
    return out


def verdict(name, r, main):
    """Why a check variant fails the level, or None.
    rm_*  (a piece taken away): fine if that can't be solved, or is clearly
          easier (the piece was the obstacle); the same puzzle without it
          means it was clutter.
    box_* (a piece swapped for a plain box): its own ability must matter:
          unsolvable, or a clearly different number of pushes.
    no_bedrock / slime_as_grey: the rule must change the solution."""
    p = main["pushes"]
    q = r.get("pushes", -1)
    if r.get("capped"):
        return None
    if q < 0:
        return None
    if name.startswith("rm_"):
        if q <= p - max(2, p * 0.3):
            return None
        return "not needed: " + name
    if name.startswith("box_"):
        if abs(q - p) >= 2:
            return None
        return "ability unused: " + name
    if q != p:
        return None
    return "rule doesn't matter: " + name


def evaluate(grid, theme, cap=150000, full=True):
    """Metrics and the reasons it fails (an empty list: it passes)."""
    fails = []
    main = run([("main", grid, "push", cap)])["main"]
    if main.get("capped"):
        fails.append("too big to search")
    if main.get("pushes", -1) < 0:
        return main, ["unsolvable"]
    if not full:
        return main, fails
    if starts_bedrock(grid):
        fails.append("a black block starts as bedrock")
    for k in (THEMES[theme][1] or ""):
        if k in "gst" and not count(grid, k):
            fails.append("no " + k)
    if main["pushes"] < MIN_PUSHES.get(theme, 2):
        fails.append("too easy")
    for comp in components(grid, "#"):
        if len(comp) == 1:
            fails.append("a lone junction")
            break
    vs = variants(grid, theme)
    res = run([(n, g, "push", cap) for n, g in vs])
    for n, _ in vs:
        v = verdict(n, res[n], main)
        if v:
            fails.append(v)
    need = THEMES[theme][1]
    if need and "P" in need and not prism_moves(grid, cap):
        fails.append("the prism never has to move")
    main["variants"] = len(vs)
    return main, fails


def prism_moves(grid, cap):
    """Shoving the prism has to matter: with a prism that can't be shoved the
    level can't be solved (or takes clearly more pushes)."""
    r = run([("a", grid, "push", cap), ("b", grid, "pushfix", cap)])
    p, q = r["a"].get("pushes", -1), r["b"].get("pushes", -1)
    return p >= 0 and (q < 0 or q >= p + 2)


def replay(grid, moves):
    build()
    inp = "JOB r replay 0\n%d %d\n%s\n%s\n" % (len(grid[0]), len(grid), "\n".join(grid), moves or "-")
    out = subprocess.run([BIN], input=inp, capture_output=True, text=True).stdout.split()
    if len(out) < 2 or not out[1].startswith("grid="):
        return None
    g = out[1][5:]
    w = len(grid[0])
    return [g[i:i + w] for i in range(0, len(g), w)]


def score(m, grid, theme, target):
    """Higher is better. Rewards a fewest-push count near the target, one
    main line (few sequences, one ending), and lots of dead ends."""
    p = m["pushes"]
    if p < 0:
        return -1e9
    dead = 1.0 - m["alive"] / max(1, m["positions"])
    s = 0.0
    s -= abs(p - target) * 1.5
    s += 6.0 * dead
    s += 1.2 * math.log(max(1, m["positions"]))
    s -= 2.0 * math.log(max(1, m["paths"]))
    s -= 1.5 * max(0, m["endings"] - 1)
    s -= 0.4 * count(grid, "bgst")          # fewer pieces
    s -= 0.3 * max(0, count(grid, "#") - 12)  # not a maze
    s -= 8.0 * (1.0 - openness(grid))        # roomy: few one-wide corridors
    s += 1.5 * (1.0 / max(1, m["start_choices"]))  # few right first moves
    return s


def openness(grid):
    """The share of empty cells that aren't in a one-wide corridor."""
    free = 0
    ok = 0
    for x, y, c in cells(grid):
        if c in "#":
            continue
        free += 1
        walls = [(nx, ny) for nx, ny, nc in neighbours(grid, x, y) if nc == "#"]
        edges = 4 - sum(1 for _ in neighbours(grid, x, y))
        if len(walls) + edges < 2:
            ok += 1
        else:
            # two walls opposite each other: a corridor
            l = (x - 1, y) in walls or x == 0
            r = (x + 1, y) in walls or x == len(grid[0]) - 1
            u = (x, y - 1) in walls or y == 0
            d = (x, y + 1) in walls or y == len(grid) - 1
            if not ((l and r) or (u and d)):
                ok += 1
    return ok / max(1, free)


# ------------------------------------------------------------------ building

SHAPES = {
    "dom":  [(0, 0), (1, 0)],
    "line3": [(0, 0), (1, 0), (2, 0)],
    "L":    [(0, 0), (0, 1), (1, 1)],
    "sq":   [(0, 0), (1, 0), (0, 1), (1, 1)],
    "T":    [(0, 0), (1, 0), (2, 0), (1, 1)],
    "S":    [(0, 0), (1, 0), (1, 1), (2, 1)],
}
WALLS = {
    "bar2": [(0, 0), (1, 0)],
    "bar3": [(0, 0), (1, 0), (2, 0)],
    "bar4": [(0, 0), (1, 0), (2, 0), (3, 0)],
    "bar5": [(0, 0), (1, 0), (2, 0), (3, 0), (4, 0)],
    "L3":   [(0, 0), (0, 1), (1, 1), (2, 1)],
    "pen":  [(0, 0), (0, 1), (1, 1), (2, 1), (2, 0)],          # a U: a cup to put things in
    "room": [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2), (1, 2), (2, 2)],  # three sides
}


def rot(shape, r):
    s = shape
    for _ in range(r):
        s = [(-y, x) for x, y in s]
    mx = min(x for x, _ in s)
    my = min(y for _, y in s)
    return [(x - mx, y - my) for x, y in s]


class Plan:
    """A level as a list of parts (so mutations keep structures whole)."""

    def __init__(self, w, h, theme, rng):
        self.w, self.h, self.theme, self.rng = w, h, theme, rng
        self.parts = []   # (kind char, [(x, y)])
        self.fixed = 0    # the first parts (the frame: player, prism, divider, pen) are never taken away

    def copy(self):
        p = Plan(self.w, self.h, self.theme, self.rng)
        p.parts = [(k, list(c)) for k, c in self.parts]
        p.fixed = self.fixed
        return p

    def grid(self):
        g = [["."] * self.w for _ in range(self.h)]
        for k, cs in self.parts:
            for x, y in cs:
                if not (0 <= x < self.w and 0 <= y < self.h) or g[y][x] != ".":
                    return None
                g[y][x] = k
        if sum(r.count("@") for r in g) != 1 or sum(r.count("*") for r in g) != 1:
            return None
        return ["".join(r) for r in g]

    def rand_part(self, kind=None):
        rng = self.rng
        pieces = THEMES[self.theme][0]
        if kind is None:
            kind = rng.choice("##" + pieces)
        if kind == "#":
            shape = rot(WALLS[rng.choice(list(WALLS))], rng.randrange(4))
        elif kind in "gs":
            shape = rot(SHAPES[rng.choice(list(SHAPES))], rng.randrange(4))
            if rng.random() < 0.1:
                shape = [(0, 0)]
        elif kind == "b":
            shape = [(0, 0)] if rng.random() < 0.75 else rot([(0, 0), (1, 0)], rng.randrange(2))
        else:
            shape = [(0, 0)]
        mw = max(x for x, _ in shape) + 1
        mh = max(y for _, y in shape) + 1
        ox = rng.randrange(0, max(1, self.w - mw + 1))
        oy = rng.randrange(0, max(1, self.h - mh + 1))
        return (kind, [(x + ox, y + oy) for x, y in shape])

    def mutate(self):
        rng = self.rng
        p = self.copy()
        op = rng.random()
        movable = [i for i, (k, _) in enumerate(p.parts)]
        if op < 0.35 and movable:
            # move a part one or two cells
            i = rng.choice(movable)
            k, cs = p.parts[i]
            dx, dy = rng.choice([(1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (0, 2), (-2, 0), (0, -2)])
            p.parts[i] = (k, [(x + dx, y + dy) for x, y in cs])
        elif op < 0.55:
            p.parts.append(p.rand_part())
        elif op < 0.75:
            cand = list(range(p.fixed, len(p.parts)))
            if cand:
                p.parts.pop(rng.choice(cand))
        elif op < 0.9:
            # reshape: rotate a part in place
            cand = [i for i, (k, cs) in enumerate(p.parts) if len(cs) > 1]
            if cand:
                i = rng.choice(cand)
                k, cs = p.parts[i]
                ox = min(x for x, _ in cs)
                oy = min(y for _, y in cs)
                p.parts[i] = (k, [(x + ox, y + oy) for x, y in rot([(x - ox, y - oy) for x, y in cs], 1)])
        else:
            # move the player or the prism anywhere
            i = rng.choice([j for j, (k, _) in enumerate(p.parts) if k in "@*"])
            k, _ = p.parts[i]
            p.parts[i] = (k, [(rng.randrange(p.w), rng.randrange(p.h))])
        return p


def seed_plan(w, h, theme, rng):
    """A frame to build in: a junction wall splitting the room, with one or
    two doorways; the player on one side, the prism on the other in a pen
    (a cup of junctions) that opens one way. Then pieces round the doorways."""
    p = Plan(w, h, theme, rng)
    vertical = rng.random() < 0.6
    if vertical:
        at = rng.randint(w // 3, w - w // 3 - 1)
        gaps = set(rng.sample(range(h), rng.randint(1, 2)))
        wall = [(at, y) for y in range(h) if y not in gaps]
        player = (rng.randrange(0, at), rng.randrange(h))
        side = (at + 1, w)
        prism = (rng.randrange(side[0] + 1, max(side[0] + 2, side[1] - 1)), rng.randrange(1, h - 1))
    else:
        at = rng.randint(h // 3, h - h // 3 - 1)
        gaps = set(rng.sample(range(w), rng.randint(1, 2)))
        wall = [(x, at) for x in range(w) if x not in gaps]
        player = (rng.randrange(w), rng.randrange(0, at))
        side = (at + 1, h)
        prism = (rng.randrange(1, w - 1), rng.randrange(side[0] + 1, max(side[0] + 2, side[1] - 1)))
    p.parts.append(("@", [player]))
    p.parts.append(("*", [prism]))
    # split the wall into runs (so each run is its own part)
    run_ = []
    for c in wall + [None]:
        if c is not None and (not run_ or abs(c[0] - run_[-1][0]) + abs(c[1] - run_[-1][1]) == 1):
            run_.append(c)
        else:
            if len(run_) >= 2:
                p.parts.append(("#", run_))
            run_ = [c] if c is not None else []
    # the pen round the prism: junctions on three of its sides
    open_side = rng.randrange(4)
    pen = []
    for k, (dx, dy) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
        if k != open_side:
            pen.append((prism[0] + dx, prism[1] + dy))
    # corners so the pen is one piece
    ds = [(1, 0), (-1, 0), (0, 1), (0, -1)]
    od = ds[open_side]
    back = (-od[0], -od[1])
    side_ds = [d for d in ds if d != od and d != back]
    for sd in side_ds:
        pen.append((prism[0] + sd[0] + back[0], prism[1] + sd[1] + back[1]))
    pen = [c for c in pen if 0 <= c[0] < w and 0 <= c[1] < h and c not in wall]
    if len(pen) >= 2:
        p.parts.append(("#", pen))
    p.fixed = len(p.parts)
    for k in THEMES[theme][0]:
        for _ in range(rng.randint(1, 2)):
            part = p.rand_part(k)
            # most of them by a doorway
            if gaps and rng.random() < 0.7:
                g = rng.choice(sorted(gaps))
                gx, gy = (at, g) if vertical else (g, at)
                ox = min(x for x, _ in part[1])
                oy = min(y for _, y in part[1])
                jx, jy = gx + rng.randint(-2, 1), gy + rng.randint(-2, 1)
                part = (part[0], [(x - ox + jx, y - oy + jy) for x, y in part[1]])
            p.parts.append(part)
    return p


def assess(grids, theme, target, cap=150000):
    """Scores many levels at once (each with all its check variants, in one
    batch). Returns [(score, metrics, fails)] in order."""
    jobs = []
    vlists = []
    for i, g in enumerate(grids):
        jobs.append(("m%d" % i, g, "push", cap))
        vs = variants(g, theme)
        vlists.append(vs)
        for n, vg in vs:
            jobs.append(("v%d_%s" % (i, n), vg, "push", cap))
    res = run(jobs)
    out = []
    for i, g in enumerate(grids):
        m = res["m%d" % i]
        if m.get("pushes", -1) < 0 or m.get("capped"):
            out.append((-1e9, m, ["unsolvable"]))
            continue
        fails = []
        if starts_bedrock(g):
            fails.append("bedrock at start")
        if any(len(c) == 1 for c in components(g, "#")):
            fails.append("lone junction")
        for k in (THEMES[theme][1] or ""):
            if k in "gst" and not count(g, k):
                fails.append("no " + k)
        if m["pushes"] < MIN_PUSHES.get(theme, 3):
            fails.append("too easy")
        if "P" in (THEMES[theme][1] or "") and not fails and not prism_moves(g, cap):
            fails.append("the prism never has to move")
        for n, _ in vlists[i]:
            v = verdict(n, res["v%d_%s" % (i, n)], m)
            if v:
                fails.append(v)
        sc = score(m, g, theme, target) - 5.0 * len(fails)
        out.append((sc, m, fails))
    return out


def search(theme, w, h, seed, target, gens=40, pop=240, keep=12, kids=24, cap=150000, log=True, start=None):
    """Seeds a crowd of framed levels, keeps the best few, mutates them, and
    so on: the best level that passes every check (or the best one seen)."""
    rng = random.Random(seed)
    plans = list(start or [])
    while len(plans) < pop:
        p = seed_plan(w, h, theme, rng)
        # a few extra pieces to start from
        for _ in range(rng.randint(0, 3)):
            p.parts.append(p.rand_part())
        if p.grid() is not None:
            plans.append(p)
    pool = []
    seen = set()
    best_pass = None
    passed = []
    search.passed = passed
    for gen in range(gens):
        grids = []
        cand = []
        for p in plans:
            g = p.grid()
            if g is None:
                continue
            k = "".join(g)
            if k in seen:
                continue
            seen.add(k)
            grids.append(g)
            cand.append(p)
        scored = assess(grids, theme, target, cap)
        for p, g, (sc, m, f) in zip(cand, grids, scored):
            if sc > -1e8:
                pool.append((sc, p, g, m, f))
                if not f:
                    passed.append((sc, g, m))
                    if best_pass is None or sc > best_pass[0]:
                        best_pass = (sc, p, g, m, f)
        pool.sort(key=lambda t: -t[0])
        pool = pool[:keep]
        if log and pool:
            t = pool[0]
            print("gen %d: best %.2f pushes %d paths %d pos %d fails %d | pass %s" % (
                gen, t[0], t[3]["pushes"], t[3]["paths"], t[3]["positions"], len(t[4]),
                "%.2f" % best_pass[0] if best_pass else "-"), file=sys.stderr)
        plans = []
        for sc, p, g, m, f in pool:
            for _ in range(kids):
                q = p
                for _ in range(rng.randint(1, 3)):
                    q = q.mutate()
                plans.append(q)
        # fresh blood
        for _ in range(pop // 6):
            q = seed_plan(w, h, theme, rng)
            if q.grid() is not None:
                plans.append(q)
    return best_pass, pool[0] if pool else None


def free_plan(w, h, theme, rng):
    """No frame: a few wall shapes, the theme's pieces, player and prism anywhere."""
    p = Plan(w, h, theme, rng)
    p.parts.append(("@", [(rng.randrange(w), rng.randrange(h))]))
    p.parts.append(("*", [(rng.randrange(w), rng.randrange(h))]))
    p.fixed = 2
    for _ in range(rng.randint(1, 4)):
        p.parts.append(p.rand_part("#"))
    need = THEMES[theme][1] or ""
    for k in THEMES[theme][0]:
        n = rng.randint(1, 2) if k in need else rng.randint(0, 2)
        for _ in range(n):
            p.parts.append(p.rand_part(k))
    return p


def sample(theme, w, h, seed, target, n=12000, top=60, cap=20000, log=True):
    """Throws n random rooms at the solver (main metrics only), and returns
    the best `top` plans by score."""
    rng = random.Random(seed)
    plans, grids = [], []
    seen = set()
    while len(plans) < n:
        p = seed_plan(w, h, theme, rng) if rng.random() < 0.4 else free_plan(w, h, theme, rng)
        g = p.grid()
        if g is None:
            continue
        k = "".join(g)
        if k in seen:
            continue
        seen.add(k)
        plans.append(p)
        grids.append(g)
    res = run([("k%d" % i, g, "push", cap) for i, g in enumerate(grids)])
    ranked = []
    lo = MIN_PUSHES.get(theme, 3)
    need = THEMES[theme][1] or ""
    for i, g in enumerate(grids):
        m = res["k%d" % i]
        if m.get("pushes", -1) < lo or m.get("capped"):
            continue
        if any(k in "gst" and not count(g, k) for k in need):
            continue
        ranked.append((score(m, g, theme, target), plans[i], g, m))
    ranked.sort(key=lambda t: -t[0])
    if log:
        print("sampled %d, %d solvable and hard enough" % (n, len(ranked)), file=sys.stderr)
    return ranked[:top]


def forge(theme, w, h, seed, target, gens=40, log=True):
    seeds = sample(theme, w, h, seed, target, log=log)
    best, top = search(theme, w, h, seed, target, gens=gens, log=log, start=[t[1] for t in seeds])
    if log and top:
        print("best seen:\n  %s\n  %s %s" % ("\n  ".join(top[2]), {k: top[3].get(k) for k in ("pushes", "paths", "positions", "alive", "endings")}, top[4]), file=sys.stderr)
    if best:
        return best[2], best[3]
    return None, None


# ------------------------------------------------------------------ the game's format

TO_BLOCK = {"b": 8, "g": 0, "s": 19, "t": 13, "x": 12}
TO_HOLD = {"#": 0, "*": 300}


def to_level(grid, name):
    h, w = len(grid), len(grid[0])
    lvl = {"name": name, "width": w, "height": h, "colors": 2, "players": [], "goal": [],
           "blocks": [[-1] * w for _ in range(h)], "holds": [[-1] * w for _ in range(h)],
           "pistons": [[-1] * w for _ in range(h)], "floor": [[-1] * w for _ in range(h)]}
    for x, y, c in cells(grid):
        if c in TO_BLOCK:
            lvl["blocks"][y][x] = TO_BLOCK[c]
        elif c in TO_HOLD:
            lvl["holds"][y][x] = TO_HOLD[c]
        elif c == "@":
            lvl["players"].append([x, y])
    sol = run([("s", grid, "solve", 3000000)])["s"].get("sol", "-")
    if sol not in ("-", "?CAP"):
        lvl["solution"] = sol
    return lvl


def dump_level(lvl):
    """Like the game's own files: one row per line."""
    out = ["{"]
    keys = list(lvl.keys())
    for i, k in enumerate(keys):
        v = lvl[k]
        comma = "," if i < len(keys) - 1 else ""
        if k in ("blocks", "holds", "pistons", "floor"):
            rows = ["\t\t[" + ", ".join("%3d" % c for c in r) + "]" for r in v]
            out.append('\t"%s": [\n%s\n\t]%s' % (k, ",\n".join(rows), comma))
        else:
            out.append('\t"%s": %s%s' % (k, json.dumps(v, separators=(",", ":")), comma))
    out.append("}")
    return "\n".join(out) + "\n"


def show(g):
    r = run([("s", g, "solve", 3000000)])["s"]
    sol = r.get("sol", "-")
    if sol in ("-", "?CAP"):
        return "no solution"
    out = ["solution (%d steps): %s" % (len(sol), sol)]
    pics = [g]
    prev = "".join(g).replace("@", ".")
    for i in range(1, len(sol)):
        e = replay(g, sol[:i])
        key = "".join(e).replace("@", ".")
        if key != prev:
            pics.append(e)
            prev = key
    rows = []
    for k in range(0, len(pics), 6):
        chunk = pics[k:k + 6]
        for y in range(len(g)):
            rows.append("   ".join(p[y] for p in chunk))
        rows.append("")
    return "\n".join(out + rows)


def place(template, pieces, theme, target, limit=60000, top=8, cap=60000, seed=1):
    """Finishes a designed level: the walls, prism and any fixed pieces are
    drawn in the template, '?' marks the cells free to take the given pieces
    (e.g. "bb@": two black blocks and the player). Tries the placements (all
    of them, or `limit` at random), and returns the best that pass every
    check, best first: [(score, grid, metrics)]."""
    import itertools
    free = [(x, y) for x, y, c in cells(template) if c == "?"]
    base = [r.replace("?", ".") for r in template]
    kinds = sorted(set(pieces))
    rng = random.Random(seed)

    def combos():
        # distinct placements of a multiset of pieces into the free cells
        def rec(i, avail):
            if i == len(kinds):
                yield []
                return
            k = kinds[i]
            n = pieces.count(k)
            for cs in itertools.combinations(avail, n):
                rest = [c for c in avail if c not in cs]
                for tail in rec(i + 1, rest):
                    yield [(k, c) for c in cs] + tail
        return rec(0, free)

    total = 1
    for k in kinds:
        total *= math.comb(len(free), pieces.count(k))
    if total <= limit:
        chosen = list(combos())
    else:
        chosen = []
        seen = set()
        while len(chosen) < limit:
            cs = rng.sample(free, len(pieces))
            pl = tuple(sorted(zip(pieces, cs)))
            if pl in seen:
                continue
            seen.add(pl)
            chosen.append(list(pl))
    grids = []
    for pl in chosen:
        g = list(base)
        for k, (x, y) in pl:
            put(g, x, y, k)
        if starts_bedrock(g):
            continue
        grids.append(g)
    res = run([("c%d" % i, g, "push", cap) for i, g in enumerate(grids)])
    lo = MIN_PUSHES.get(theme, 3)
    ranked = []
    for i, g in enumerate(grids):
        m = res["c%d" % i]
        if m.get("pushes", -1) < lo or m.get("capped"):
            continue
        ranked.append((score(m, g, theme, target), g, m))
    ranked.sort(key=lambda t: -t[0])
    out = []
    for k in range(0, min(len(ranked), 400), 40):
        batch = ranked[k:k + 40]
        sc = assess([g for _, g, _ in batch], theme, target, cap)
        for (s0, g, m), (s1, m1, f) in zip(batch, sc):
            if not f:
                out.append((s1, g, m1))
        if len(out) >= top:
            break
    out.sort(key=lambda t: -t[0])
    return out[:top], len(grids), len(ranked)


def place_shapes(template, items, theme, target, limit=40000, top=8, cap=80000, seed=1):
    """Like place(), but each item is a whole shape: "g:sq" (a 2x2 grey),
    "s:L", "g:dom", "b" (one black block), "@", "*", "t"... Shapes may be
    turned. Placements are sampled; returns the best passing levels."""
    rng = random.Random(seed)
    free = set((x, y) for x, y, c in cells(template) if c == "?")
    base = [r.replace("?", ".") for r in template]
    specs = []
    for it in items:
        k, _, sh = it.partition(":")
        specs.append((k, SHAPES[sh] if sh else [(0, 0)]))
    grids = []
    seen = set()
    tries = 0
    while len(grids) < limit and tries < limit * 20:
        tries += 1
        g = list(base)
        used = set()
        ok = True
        for k, sh in specs:
            shape = rot(sh, rng.randrange(4))
            anchor = rng.choice(sorted(free))
            cs = [(anchor[0] + x, anchor[1] + y) for x, y in shape]
            if any(c not in free or c in used for c in cs):
                ok = False
                break
            for x, y in cs:
                put(g, x, y, k)
                used.add((x, y))
        if not ok or starts_bedrock(g):
            continue
        key = "".join(g)
        if key in seen:
            continue
        seen.add(key)
        grids.append(g)
    res = run([("c%d" % i, g, "push", cap) for i, g in enumerate(grids)])
    lo = MIN_PUSHES.get(theme, 3)
    ranked = []
    for i, g in enumerate(grids):
        m = res["c%d" % i]
        if m.get("pushes", -1) < lo or m.get("capped"):
            continue
        ranked.append((score(m, g, theme, target), g, m))
    ranked.sort(key=lambda t: -t[0])
    out = []
    for k in range(0, min(len(ranked), 600), 40):
        batch = ranked[k:k + 40]
        sc = assess([g for _, g, _ in batch], theme, target, cap)
        for (s0, g, m), (s1, m1, f) in zip(batch, sc):
            if not f:
                out.append((s1, g, m1))
        if len(out) >= top:
            break
    out.sort(key=lambda t: -t[0])
    return out[:top], len(grids), len(ranked)


def read_grid(path):
    return [l.rstrip("\n") for l in open(path) if l.strip() and not l.startswith(";")]


def main(argv):
    if not argv:
        print(__doc__)
        return
    cmd = argv[0]
    if cmd == "gen":
        theme = argv[1]
        opts = dict(a.split("=", 1) for a in argv[2:] if "=" in a)
        w, h = map(int, opts.get("--size", "9x7").split("x"))
        g, m = forge(theme, w, h, int(opts.get("--seed", "1")), int(opts.get("--target", "8")),
                     int(opts.get("--gens", "40")))
        if g:
            print("\n".join(g))
            if "--out" in opts:
                open(opts["--out"], "w").write("\n".join(g) + "\n")
    elif cmd == "lib":
        # forge levels for a theme over several seeds; every level that passes
        # goes into a library (JSON lines) to pick from
        theme = argv[1]
        opts = dict(a.split("=", 1) for a in argv[2:] if "=" in a)
        w, h = map(int, opts.get("--size", "9x7").split("x"))
        out = opts.get("--out", "library.jsonl")
        for sd in range(int(opts.get("--seed", "1")), int(opts.get("--seed", "1")) + int(opts.get("--runs", "3"))):
            forge(theme, w, h, sd, int(opts.get("--target", "8")), int(opts.get("--gens", "30")), log=False)
            with open(out, "a") as f:
                for sc, g, m in sorted(search.passed, key=lambda t: -t[0])[:15]:
                    f.write(json.dumps({"theme": theme, "size": "%dx%d" % (w, h), "seed": sd, "score": round(sc, 2),
                                        "grid": g, "m": {k: m.get(k) for k in ("pushes", "paths", "positions", "alive", "endings", "start_choices")}}) + "\n")
            print("%s seed %d: %d passed" % (theme, sd, len(search.passed)), file=sys.stderr, flush=True)
    elif cmd == "show":
        # the fewest-step solution, one picture per push
        g = read_grid(argv[1]) if os.path.exists(argv[1]) else argv[1].split("/")
        theme = argv[2] if len(argv) > 2 else "mix"
        m, f = evaluate(g, theme)
        print({k: m.get(k) for k in ("pushes", "paths", "positions", "alive", "endings", "start_choices")}, f or "PASS")
        print(show(g))
    elif cmd == "check":
        g = read_grid(argv[1])
        theme = argv[2] if len(argv) > 2 else "mix"
        m, f = evaluate(g, theme)
        print(m, f or "PASS")
    elif cmd == "write":
        g = read_grid(argv[1])
        open(argv[2], "w").write(dump_level(to_level(g, argv[3])))


if __name__ == "__main__":
    main(sys.argv[1:])
