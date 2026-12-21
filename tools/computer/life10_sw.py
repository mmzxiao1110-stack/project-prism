"""The 10x10 Life machine without Relays: every Relay becomes a Switch, and
every wire a Switch (or Index) reads is frozen by a null so E never swaps its
colour. Switches pass signals on in the same round, so the board settles much
faster than the Relay build. Writes levels/machines/life10.json and checks it
in the engine against a plain Game of Life.
    python3 life10_sw.py [generations]"""
import json, os, sys
import lifeworld, square
from grid import NULL, POWER, RELAY, INDEX, SENSOR, DIRS
from lifekit import level_of, life_step
from lifeexport import compact
from run import run

SWITCH = 17
OBS = (SWITCH, INDEX, SENSOR, RELAY)
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def to_switches(g):
    for c, v in list(g.cell.items()):
        if v == RELAY:
            g.cell[c] = SWITCH


def freeze(g):
    """A null on every red / blue net but the clocks' (which must swap on E).
    A null never goes next to an observer (it would invert it) or a clock."""
    col, _ = g.colours()
    keep = {n for n, c in col.items() if c not in (1, 2) or n.split("_")[-1] == "K"}
    cells_of = {}
    for c, n in g.net.items():
        cells_of.setdefault(n, []).append(c)
    clock_cells = {c for n in keep for c in cells_of.get(n, [])}

    def free(p):
        if p in g.cell or p in g.net:
            return False
        for dx, dy in DIRS:
            q = (p[0] + dx, p[1] + dy)
            if g.cell.get(q) in OBS or q in clock_cells:
                return False
        return True

    frozen = g.frozen_nets()
    added, stuck = 0, []

    def mark(q):   # the nets a new null at q freezes
        for dx, dy in DIRS:
            r = (q[0] + dx, q[1] + dy)
            if r in g.net:
                frozen.add(g.net[r])
    for n, cs in sorted(cells_of.items()):
        if n in keep or n in frozen:
            continue
        spot = None
        for c in cs:
            for dx, dy in DIRS:
                p = (c[0] + dx, c[1] + dy)
                if free(p):
                    spot = p
                    break
            if spot:
                break
        if spot is None:
            spot = grow(g, n, cs, free)
        if spot is None:
            pair = paired(g, cs, clock_cells)
            if pair:
                for q in pair:
                    g.null(q)
                    mark(q)
                added += 2
                continue
        if spot is None:
            stuck.append(n)
            continue
        g.null(spot)
        mark(spot)
        added += 1
    return added, stuck, keep


def watched(g, c):
    """The sides observer c watches, as the engine works them out."""
    pw = [d for d, (dx, dy) in enumerate(DIRS) if g.cell.get((c[0] + dx, c[1] + dy)) == POWER]
    if len(pw) == 1:
        return {pw[0] ^ 1}
    if len(pw) in (2, 3):
        return {d for d in range(4) if d not in pw}
    return set()


def grow(g, n, cs, free):
    """No room for a null next to net n: add one wire cell to it, on a cell
    that touches no other net, no power block and no watched side, and put
    the null next to that."""
    for c in cs:
        for dx, dy in DIRS:
            q = (c[0] + dx, c[1] + dy)
            if q in g.cell or q in g.net:
                continue
            ok = True
            for d, (ex, ey) in enumerate(DIRS):
                r = (q[0] + ex, q[1] + ey)
                if r in g.net and g.net[r] != n:
                    ok = False
                v = g.cell.get(r)
                if v == POWER or v == NULL:
                    ok = False
                if v in OBS and (d ^ 1) in watched(g, r):
                    ok = False
            if not ok:
                continue
            for ex, ey in DIRS:
                p = (q[0] + ex, q[1] + ey)
                if p != c and free(p) and not any(
                        (p[0] + fx, p[1] + fy) in g.net and g.net[(p[0] + fx, p[1] + fy)] != n
                        and False for fx, fy in DIRS):
                    g.wire(n, q)
                    return p
    return None


def paired(g, cs, clock_cells):
    """Two nulls next to the net that each invert one observer of the same
    power block (an XOR's two halves): the two inversions cancel out."""
    cand = []
    for c in cs:
        for dx, dy in DIRS:
            p = (c[0] + dx, c[1] + dy)
            if p in g.cell or p in g.net or p in clock_cells:
                continue
            pws, ok = [], True
            for d, (ex, ey) in enumerate(DIRS):
                o = (p[0] + ex, p[1] + ey)
                if o in clock_cells:
                    ok = False
                if g.cell.get(o) in OBS:
                    pw = [(o[0] + fx, o[1] + fy) for fx, fy in DIRS if g.cell.get((o[0] + fx, o[1] + fy)) == POWER]
                    if len(pw) != 1 or (d ^ 1) in watched(g, o):
                        ok = False
                    else:
                        pws.append(pw[0])
            if ok and pws:
                cand.append((p, pws))
    for i in range(len(cand)):
        for j in range(i + 1, len(cand)):
            a = cand[i][1] + cand[j][1]
            if all(a.count(x) % 2 == 0 for x in a):
                return [cand[i][0], cand[j][0]]
    return None


def build(board):
    t = square.build()
    g = lifeworld.world(t, len(board[0]), len(board), board)
    to_switches(g)
    added, stuck, keep = freeze(g)
    return t, g, added, stuck, keep


def check(t, g, board, gens, tag="life10sw", name="Game of Life 10x10"):
    ny, nx = len(board), len(board[0])
    lvl, org = level_of(g, name, player=(-2, -2))
    cells = [[tx * t.W + t.pq[0], ty * t.H + t.pq[1]] for ty in range(ny) for tx in range(nx)]
    steps = [{"op": "settle", "max": 3000}, {"op": "read", "name": "g0", "cells": cells}]
    for k in range(gens):
        steps += [{"op": "E"}, {"op": "settle", "max": 3000},
                  {"op": "read", "name": "g%d" % (k + 1), "cells": cells}]
    reads, settles = run(lvl, org, steps, tag)
    want, ok = [r[:] for r in board], True
    for k, (name, bits) in enumerate(reads):
        got = [[int(bits[ty * nx + tx]) for tx in range(nx)] for ty in range(ny)]
        good = got == want
        ok &= good
        print(name, "ok" if good else "WRONG", "settle", settles[k] if k < len(settles) else "?")
        if not good:
            for a, b in zip(got, want):
                print("   got", "".join(".#"[v] for v in a), " want", "".join(".#"[v] for v in b))
        want = life_step(want)
    return ok, lvl


if __name__ == "__main__":
    gens = int(sys.argv[1]) if len(sys.argv) > 1 else 6
    board, name, out = square.board10(), "Game of Life 10x10", "life10.json"
    if "--small" in sys.argv:
        board = [r[:4] for r in board[:4]]
    if "--32" in sys.argv:  # the 32x32 board of life.json, with square cells
        from lifeexport import board as board32
        board, name, out = board32(), "Game of Life 32x32", "life32.json"
    if "--5" in sys.argv:   # a blinker in the middle of a 5x5 board
        board = [[0] * 5 for _ in range(5)]
        board[2][1:4] = [1, 1, 1]
        name, out = "Game of Life 5x5", "life5.json"
    t, g, added, stuck, keep = build(board)
    print("nulls added", added, "unfreezable nets", len(stuck), stuck[:8], "clock nets", len(keep))
    ok, lvl = check(t, g, board, gens, name=name)
    print("ALL OK" if ok else "FAILED")
    if ok and "--write" in sys.argv:
        path = os.path.join(ROOT, "levels", "machines", out)
        with open(path, "w") as f:
            json.dump(compact(lvl), f, separators=(",", ":"))
        print("wrote", path)
