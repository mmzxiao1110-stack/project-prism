import random
from grid import *; from parts import *; from run import run
g = Grid()
for i in range(4):
    g.paste(acc_cell(i, i == 0, i == 3), 10 * i, 0, "s%d_" % i)
    g.power((10 * i + 4, -1), "X%d" % i)
print(g.ascii())
lvl, org = g.level("acc2")
random.seed(3)
st = []; acc = 0; want = []
for t in range(16):
    x = random.randint(0, 15)
    for i in range(4):
        st.append({"op": "drive", "at": [10 * i + 4, -1], "on": bool((x >> i) & 1)})
    st += [{"op": "rounds", "n": 3}, {"op": "E"}, {"op": "settle"},
           {"op": "read", "name": str(x), "cells": [[10 * i, 3] for i in range(4)] + [[0, 7]]}]
    acc = (acc + x) % 16; want.append(acc)
reads, settles = run(lvl, org, st, "acc2")
for (n, b), w, s in zip(reads, want, settles):
    got = sum(int(c) << k for k, c in enumerate(b[:4]))
    print("+%2s -> %2d want %2d nz %s %s settle %d" % (n, got, w, b[4], "ok" if got == w and int(b[4]) == (w != 0) else "BAD", s))
