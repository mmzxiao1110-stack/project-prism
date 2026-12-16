"""Finds where to put the Life tile's gates: simulated annealing over gate
positions / turns, scored by how well router.py wires them up."""
import copy
import itertools
import math
import random
import sys

from grid import POWER, RELAY, NULL, INDEX, SENSOR, DIRS
import life
from router import Tile

ROT = [lambda d: d, lambda d: (-d[1], d[0]), lambda d: (-d[0], -d[1]), lambda d: (d[1], -d[0])]


def tmpl_and(a, b, o1, o2):
    return [((0, 0), "R", None), ((0, -1), "pin", a), ((0, 1), "pin", b),
            ((-1, 0), "P", o1), ((1, 0), "P", o2)]


def tmpl_xor(a, b, o):
    return [((0, 0), "P", o), ((-1, 0), "R", None), ((-2, 0), "pin", a),
            ((1, 0), "R", None), ((2, 0), "pin", b)]


def tmpl_xor3(a, b, c, o):
    return [((0, 0), "P", o), ((-1, 0), "R", None), ((-2, 0), "pin", a),
            ((1, 0), "R", None), ((2, 0), "pin", b), ((0, 1), "R", None), ((0, 2), "pin", c)]


def tmpl_not(a, o, side):
    return [((0, 0), "R", None), ((0, -1), "pin", a), ((0, 1), "P", o), ((side, 0), "N", None)]


def tmpl_or(a, b, o):
    return [((-2, 0), "R", None), ((-3, 0), "pin", a), ((-1, 0), "P", o), ((0, 0), "wire", o),
            ((1, 0), "P", o), ((2, 0), "R", None), ((3, 0), "pin", b)]


def variants(kind, nets):
    out = []
    if kind == "and":
        base = [tmpl_and(*nets)]
    elif kind == "xor":
        base = [tmpl_xor(*nets)]
    elif kind == "xor3":
        a, b, c, o = nets
        base = [tmpl_xor3(p[0], p[1], p[2], o) for p in itertools.permutations((a, b, c))]
    elif kind == "not":
        base = [tmpl_not(nets[0], nets[1], s) for s in (1, -1)]
    elif kind == "or":
        base = [tmpl_or(*nets)]
    for t in base:
        for rot in ROT:
            out.append([(rot(d), k, n) for d, k, n in t])
    return out


GATES = [
    ("G2", "and", ("u3", "d3", "xb", "x")),
    ("G1", "xor", ("u3", "d3", "w0")),
    ("G4", "and", ("w0", "Sa", "ws", None)),
    ("G5a", "xor", ("l3", "r", "p")),
    ("G6", "and", ("l3", "r", "k1", None)),
    ("G5b", "xor", ("p", "w0", "o")),
    ("G7", "and", ("w0", "p", "k2", None)),
    ("Kor", "or", ("k2", "k1", "k")),
    ("G9", "and", ("s2", "m2", "z9", None)),
    ("G10", "and", ("x", "k", "z10", None)),
    ("Bor", "or", ("z9", "z10", "bad")),
    ("NB", "not", ("bad", "nb")),
    ("G11", "xor3", ("m2", "x", "s2", "e")),
    ("G12", "xor", ("e", "k", "f")),
    ("Oor", "or", ("o", "Sb", "o2")),
    ("G13", "and", ("f", "o2", "g", None)),
    ("G14", "and", ("g", "nb", "nx", None)),
]
VARS = {g: variants(k, n) for g, k, n in GATES}


def base_tile():
    t = Tile(life.W, life.H)
    life.frame(t)
    life.dff(t, 18)
    t.P((10, 8), "y"); t.R((10, 9), S="xb")
    t.P((12, 8), "y"); t.R((12, 9), S="ws")
    life.BUF(t, (life.X - 1, 11), "E", "S0", "Sa")
    life.BUF(t, (life.X - 1, 22), "E", "S0", "Sb")
    X, r = life.X, life.r
    t.P((X - 2, r(22)), "v"); t.R((X - 1, r(22)), E="S4"); t.R((X - 3, r(22)), W="w0")
    # room for the wires coming in from the frame
    t.keep |= {(6, 12), (7, 12), (6, 13), (8, 10), (9, 10), (8, 11), (14, 9), (14, 10),
               (6, r(21)), (6, r(20)), (8, r(23)), (9, r(23)), (X - 2, r(20)), (X - 3, r(20)),
               (X - 3, 11), (X - 3, 22)}
    return t


def unkeep(t):
    """The reserved entry cells are for wires: let the router use them."""
    t.keep = {c for c in t.keep if c not in ENTRY}


BOX = (7, 9, life.X - 1, life.r(26) - 1)
ENTRY = set()


FIRST = ["y", "v", "SL", "h", "ck", "K", "Xp"]
RR = 4
_k = life.X - 5 + 3
KEEP0 = base_tile().keep - {(_k, 19), (_k - 1, 19), (_k + 1, 19), (_k, 20)}
assert len(KEEP0) == 16, KEEP0


def cells_of(g, state):
    (x, y), vi = state
    return [((x + d[0], y + d[1]), k, n) for d, k, n in VARS[g][vi]]


def place(t, states):
    """Puts every gate in; returns a penalty (0 = clean)."""
    bad = 0
    own = {}            # cell -> gate
    for g, st in states.items():
        for c, k, n in cells_of(g, st):
            x0, y0, x1, y1 = BOX
            if not (x0 <= c[0] <= x1 and y0 <= c[1] <= y1):
                bad += 1
                continue
            if c in t.piece or c in t.wire or c in t.keep or (c in t.pin and k != "pin") \
                    or (c in t.pin and t.pin[c] != n) or c in own:
                bad += 1
                continue
            own[c] = g
            if k == "R":
                t.piece[c] = RELAY
            elif k == "P":
                t.piece[c] = POWER
                t.feeds[c] = {n} if n else set()
            elif k == "N":
                t.piece[c] = NULL
            elif k == "pin":
                t.pin[c] = n
            elif k == "wire":
                t.wire[c] = n
    if bad:
        return bad * 10
    # observers and power blocks only touch their own gate's
    for c, v in t.piece.items():
        if c not in own:
            continue
        for q, wrap in t.nbw(c):
            p = t.piece.get(q)
            if p is None or own.get(q) == own[c]:
                continue
            if (v == POWER and p in (RELAY, INDEX, SENSOR)) or (v in (RELAY, INDEX, SENSOR) and p in (POWER, NULL)) \
                    or (v == NULL and p in (RELAY, INDEX, SENSOR)):
                bad += 1
    for c, n in t.pin.items():
        for q, wrap in t.nbw(c):
            if t.piece.get(q) == POWER and n not in t.feeds[q] and own.get(q) != own.get(c):
                bad += 1
    return bad * 5


def score(states, order=None, detail=False):
    t = base_tile()
    t.col = dict(states["_col"])
    pen = place(t, {g: v for g, v in states.items() if g != "_col"})
    if pen:
        return 10000 + pen, None
    errs = life.validate(t)
    if errs:
        return 9000 + 10 * len(errs), None
    t.keep -= KEEP0
    nets = {t.b(n) for n in t.pin.values()} | {t.b(n) for ns in t.feeds.values() for n in ns}
    def span(n):
        cs = [c for c, m in t.pin.items() if m == n] + [c for c, ns in t.feeds.items() if n in ns]
        xs = [c[0] for c in cs]; ys = [c[1] for c in cs]
        return (max(xs) - min(xs) + max(ys) - min(ys)) if cs else 0
    first = [n for n in FIRST if n in nets]
    order = order or first + sorted(nets - set(first), key=lambda n: -span(n))
    t0 = t
    best = None
    for it in range(RR):
        t = copy.deepcopy(t0)
        failed = []
        for n in order:
            try:
                t.route(n)
            except ValueError as e:
                failed.append(n)
                if detail:
                    print("  ", e)
        sc = len(failed) * 300 + len(t.crossings) * 8 + len(t.wire) * 0.5
        if best is None or sc < best[0]:
            best = (sc, t)
        if not failed:
            break
        order = first + failed + [n for n in order if n not in failed and n not in first]
    return best


def random_state(g, rng):
    x0, y0, x1, y1 = BOX
    return ((rng.randint(x0, x1), rng.randint(y0, y1)), rng.randrange(len(VARS[g])))


def legal(states):
    t = base_tile()
    return place(t, {g: v for g, v in states.items() if g != "_col"}) == 0 and not life.validate(t)


def all_nets():
    t = base_tile()
    nets = {t.b(n) for n in t.pin.values()} | {t.b(n) for ns in t.feeds.values() for n in ns} \
        | {t.b(n) for n in t.wire.values()}
    for g, k, ns in GATES:
        nets |= {n for n in ns if n}
    return sorted(nets)


NETS = all_nets()


def greedy(rng):
    st = {}
    for g, _, _ in GATES:
        for _ in range(5000):
            st[g] = random_state(g, rng)
            if legal(st):
                break
        else:
            return None
    return st


DUMP = None


def anneal(seed=1, iters=4000, init=None, T0=60.0):
    rng = random.Random(seed)
    names = [g for g, _, _ in GATES]
    st = dict(init) if init else None
    while st is None:
        st = greedy(rng)
    if "_col" not in st:
        st["_col"] = {n: rng.randrange(2) for n in NETS}
        st["_col"]["K"] = 0
    cur, _ = score(st)
    best, bst = cur, dict(st)
    for i in range(iters):
        T = T0 * (1 - i / iters) + 0.5
        if rng.random() < 0.25:
            n = rng.choice(NETS)
            if n == "K":
                continue
            st["_col"][n] ^= 1
            s, _ = score(st)
            if s <= cur or rng.random() < math.exp((cur - s) / T):
                cur = s
                if s < best:
                    best, bst = s, {**st, "_col": dict(st["_col"])}
                    print("iter %d best %.1f" % (i, best), flush=True)
            else:
                st["_col"][n] ^= 1
            continue
        g = rng.choice(names)
        old = st[g]
        (x, y), vi = old
        m = rng.random()
        if m < 0.4:
            new = ((x + rng.randint(-2, 2), y + rng.randint(-2, 2)), vi)
        elif m < 0.7:
            new = ((x, y), rng.randrange(len(VARS[g])))
        else:
            new = random_state(g, rng)
        st[g] = new
        if not legal(st):
            st[g] = old
            continue
        s, _ = score(st)
        if s <= cur or rng.random() < math.exp((cur - s) / T):
            cur = s
            if s < best:
                best, bst = s, {**st, "_col": dict(st["_col"])}
                print("iter %d best %.1f" % (i, best), flush=True)
                if DUMP:
                    open(DUMP, "w").write(repr(bst))
        else:
            st[g] = old
    return best, bst


if __name__ == "__main__":
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    iters = int(sys.argv[2]) if len(sys.argv) > 2 else 3000
    init = None
    if len(sys.argv) > 3:
        import ast
        init = ast.literal_eval(open(sys.argv[3]).read())
    DUMP = "/tmp/claude-0/s/957571154970/scratchpad/best_%d.txt" % seed
    best, st = anneal(seed, iters, init=init)
    print("BEST", best)
    print(repr(st))
    s, t = score(st, detail=True)
    if t:
        life.show(t)
