import sys
from computer import *
from run import run
H_ACC, H_PC = 9, 11

def sim(prog, steps):
    acc, pc, out = 0, 0, []
    for _ in range(steps):
        x, n, xz, nz = prog.get(pc, (0, pc, 0, pc))
        if acc == 0: x, n = xz, nz
        acc, pc = (acc + x) % 16, n
        out.append((pc, acc))
    return out

def test(prog, steps=20, gap=None, tag="cpu"):
    g, sx, top = build(prog)
    lvl, org = g.level("Computer")
    acells, pcells = cells(sx, top)
    st = [{"op": "settle"}]
    for t in range(steps):
        st.append({"op": "E"})
        st.append({"op": "rounds", "n": gap} if gap else {"op": "settle"})
        st.append({"op": "read", "name": "s", "cells": acells + pcells})
    reads, settles = run(lvl, org, st, tag)
    want = sim(prog, steps)
    bad = 0
    for (n, b), (wpc, wacc) in zip(reads, want):
        acc = sum(int(c) << k for k, c in enumerate(b[:4])); pc = sum(int(c) << k for k, c in enumerate(b[4:]))
        ok = (acc, pc) == (wacc, wpc); bad += not ok
        print("pc %d acc %2d   want pc %d acc %2d %s" % (pc, acc, wpc, wacc, "" if ok else "BAD"))
    print("settles", settles, "size", lvl["width"], "x", lvl["height"], "BAD", bad)
    return bad

if __name__ == "__main__":
    test(DEMO, 30)
