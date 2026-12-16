"""Tiles a routed Life cell into an nx x ny machine, writes the level, and
checks it in the engine against a plain Game of Life."""
import json
import sys

from grid import NULL, POWER, RELAY, save
from lifekit import LifeGrid, level_of, life_step
from run import run


def world(t, nx, ny, alive):
    """alive[ty][tx] -> starting state. Returns the LifeGrid."""
    g = LifeGrid()
    for ty in range(ny):
        for tx in range(nx):
            part = t.grid("c%d_%d_" % (tx, ty))
            g.paste(part, tx * t.W, ty * t.H)
            if alive[ty][tx]:
                g.null((tx * t.W + t.init[0], ty * t.H + t.init[1]))
        # past the right edge: the relays that would hold this column's
        # left-going power blocks (unheld, they would be on)
        for (x, y), v in t.piece.items():
            if x == 0 and v == RELAY:
                g.relay((nx * t.W, ty * t.H + y))
    return g


def lamp_cell(t):
    """A cell of the lamp net (reads the state)."""
    return t.pq


def check(t, board, gens, tag="life", verbose=True):
    ny, nx = len(board), len(board[0])
    g = world(t, nx, ny, board)
    errs = g.check()
    if errs:
        raise ValueError("\n".join(errs[:20]))
    lvl, org = level_of(g, "life test", player=(-2, -2))
    cells = [[tx * t.W + t.pq[0], ty * t.H + t.pq[1]] for ty in range(ny) for tx in range(nx)]
    steps = [{"op": "settle", "max": 2000}, {"op": "read", "name": "g0", "cells": cells}]
    for k in range(gens):
        steps += [{"op": "E"}, {"op": "settle", "max": 2000},
                  {"op": "read", "name": "g%d" % (k + 1), "cells": cells}]
    reads, settles = run(lvl, org, steps, tag)
    want = [r[:] for r in board]
    ok = True
    for k, (name, bits) in enumerate(reads):
        got = [[int(bits[ty * nx + tx]) for tx in range(nx)] for ty in range(ny)]
        good = got == want
        ok &= good
        if verbose:
            print(name, "ok" if good else "WRONG", "settle", settles[k] if k < len(settles) else "?")
            if not good:
                for a, b in zip(got, want):
                    print("   got", "".join(".#"[v] for v in a), " want", "".join(".#"[v] for v in b))
        want = life_step(want)
    return ok, settles
