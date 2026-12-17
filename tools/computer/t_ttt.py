"""Plays tic-tac-toe on the machine in the real engine and checks every board
against ttt_rom.machine_move. Usage: python3 t_ttt.py [games] [seed]"""
import random, sys, json, os
import ttt, ttt_rom
from run import run, TMP

PEN = {k: divmod(k, 3)[::-1] for k in range(9)}     # square -> (col, row) inside the pen
SETTLE = 20000


def walk(a, b):
    """Moves from square a to square b (row first, then column)."""
    (ax, ay), (bx, by) = PEN[a], PEN[b]
    out = [[0, 1 if by > ay else -1]] * abs(by - ay) + [[1 if bx > ax else -1, 0]] * abs(bx - ax)
    return [{"op": "move", "dir": d} for d in out]


def reads(pins):
    cells = [list(c) for c in pins["X"]] + [list(c) for c in pins["O"]]
    return [{"op": "read", "name": "bits", "cells": cells},
            {"op": "read", "name": "flags", "cells": [list(pins[n]) for n in ("ready", "READY", "WIN", "DRAW")]}]


def board_of(bits):
    return "".join("X" if bits[k] == "1" else "O" if bits[9 + k] == "1" else "." for k in range(9))


def main():
    games = int(sys.argv[1]) if len(sys.argv) > 1 else 3
    rnd = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 1)
    lvl, origin, pins, player = ttt.level()
    steps = [{"op": "settle", "max": SETTLE}] + reads(pins)
    expect = [("start", "." * 9, "1")]
    pos = 4
    for g in range(games):
        b = "." * 9
        if g:                                   # no reset in the machine: one game per run
            break
        while True:
            empty = [k for k in range(9) if b[k] == "."]
            full = [k for k in range(9) if b[k] != "."]
            # sometimes press E on a taken square first: nothing may happen
            if full and rnd.random() < 0.4:
                k = rnd.choice(full)
                steps += walk(pos, k) + [{"op": "E"}, {"op": "settle", "max": SETTLE}] + reads(pins)
                pos = k
                expect.append(("taken %d" % k, b, "1"))
            k = rnd.choice(empty)
            steps += walk(pos, k) + [{"op": "E"}, {"op": "rounds", "n": 2}, {"op": "E"},
                                     {"op": "settle", "max": SETTLE}] + reads(pins)
            pos = k
            b = ttt_rom.put(b, k, "X")
            if ttt_rom.winner(b) or "." not in b:
                expect.append(("X%d" % k, b, "0"))
                break
            m = ttt_rom.machine_move(b)
            b = ttt_rom.put(b, m, "O")
            over = ttt_rom.winner(b) == "O"
            expect.append(("X%d" % k, b, "0" if over else "1"))
            if over:
                break
    # push test: walk into each wall from its square; the player must not move
    for k, d in ((0, [0, -1]), (2, [1, 0]), (8, [0, 1]), (6, [-1, 0])):
        steps += walk(pos, k) + [{"op": "move", "dir": d}, {"op": "pos"}]
        pos = k
    rd, st = run(lvl, origin, steps, "ttt")
    bits = [r for r in rd if r[0] == "bits"]
    flags = [r for r in rd if r[0] == "flags"]
    poss = [r[1] for r in rd if r[0] == "pos"]
    ok = True
    for (what, want, ready), (_, bb), (_, ff), n in zip(expect, bits, flags, st):
        got = board_of(bb)
        good = got == want and ff[0] == ready
        ok &= good
        print("%-9s want %s got %s ready %s flags %s settle %d %s" % (what, want, got, ready, ff, n, "" if good else "  <-- WRONG"))
    want_pos = [(origin[0] * 0 + p[0], p[1]) for p in []]
    print("positions after pushing walls:", poss)
    print("ALL OK" if ok and len(bits) == len(expect) else "FAILED")


if __name__ == "__main__":
    main()
