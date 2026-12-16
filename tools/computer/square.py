"""Square-cell version of the Life tile: the 32x108 tile is widened to
108x108 (the cross-tile signals are carried over the new gap) and the lamp
becomes one 75x75 square, so the board reads as square pixels."""
from collections import deque
import copy
import lanecomp
from grid import POWER, RELAY, NULL

P = 108                       # cell pitch, both ways
SQ = (31, 31, 105, 105)       # lamp square x0, y0, x1, y1 (inclusive)


def widen(t):
    W = t.W
    n = copy.deepcopy(t)
    n.W = P
    for y in range(t.H):
        a, b = t.piece.get((W - 1, y)), t.piece.get((0, y))
        if a == POWER and b == RELAY:
            # power at the right edge held by the next tile's relay: turn it
            # into wire and put the power at the end of the gap
            seg = t.wire[(W - 2, y)]
            del n.piece[(W - 1, y)]
            for x in range(W - 1, P - 1):
                n.wire[(x, y)] = seg
            n.piece[(P - 1, y)] = POWER
            n.feeds[(P - 1, y)] = n.feeds.pop((W - 1, y))
        elif (W - 1, y) in t.wire and b == RELAY:
            # the next tile's relay watches this wire: carry it over the gap
            seg = t.wire[(W - 1, y)]
            for x in range(W, P):
                n.wire[(x, y)] = seg
    return n


def lamp(t):
    """Keep only the lamp's own cells, a shortest lamp path to the square,
    and the square itself."""
    x0, y0, x1, y1 = SQ
    sq = {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}
    pq = t.pq

    def ok(p):
        x, y = p
        if not (0 <= x < t.W and 0 <= y < t.H) or p in t.piece or p in t.keep:
            return False
        if p in t.wire and t.wire[p] != "SL":
            return False
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            r = (x + dx, y + dy)
            v = t.piece.get(r)
            if (v == POWER and r != pq) or v == NULL or r in t.keep:
                return False
            if t.wire.get(r) == "SL" or r in sq:
                continue
        return True

    bad = [c for c in sq if not ok(c)]
    if bad:
        raise ValueError("square not free: %s" % bad[:5])
    own = {c for c, s in t.wire.items() if s == "SL"}
    prev = {c: None for c in own}
    q = deque(own)
    end = None
    while q:
        c = q.popleft()
        if c in sq:
            end = c
            break
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (c[0] + dx, c[1] + dy)
            if p not in prev and ok(p):
                prev[p] = c
                q.append(p)
    if end is None:
        raise ValueError("no lamp path to the square")
    while end is not None:
        t.wire[end] = "SL"
        end = prev[end]
    for c in sq:
        t.wire[c] = "SL"
    return t


def build():
    return lamp(widen(lanecomp.build()))


if __name__ == "__main__":
    t = build()
    print(t.W, t.H, sum(1 for s in t.wire.values() if s == "SL"))
    for y in range(t.H):
        print("%3d " % y + "".join(
            "L" if t.wire.get((x, y)) == "SL" else
            ("#" if (x, y) in t.piece else ("-" if (x, y) in t.wire else "."))
            for x in range(0, t.W, 1)))


def board10():
    from lifeexport import stamp, GLIDER
    b = [[0] * 10 for _ in range(10)]
    stamp(b, GLIDER, 0, 0)
    stamp(b, "###", 6, 7)
    return b


def write10(path):
    import json, lifeworld
    from lifeexport import compact
    from lifekit import level_of
    t, b = build(), board10()
    g = lifeworld.world(t, 10, 10, b)
    lvl, org = level_of(g, "Game of Life 10x10", player=(-2, -2))
    lvl = compact(lvl)
    with open(path, "w") as f:
        json.dump(lvl, f, separators=(",", ":"))
    return t, b, lvl, org
