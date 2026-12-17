import sys, time
from badapple import *
from run import run
fr = load_frames()
(lvl, org), pix = level()
cells = [list(pix[y][x]) for y in range(H) for x in range(W)]
n = int(sys.argv[1]) if len(sys.argv) > 1 else R + 2
st = [{"op": "settle", "max": 2000}, {"op": "read", "name": "0", "cells": cells}]
for t in range(1, n):
    st += [{"op": "E"}, {"op": "settle", "max": 2000}, {"op": "read", "name": str(t), "cells": cells}]
t0 = time.time()
reads, settles = run(lvl, org, st, "badapple")
bad = 0
for (name, b), s in zip(reads, settles):
    want = "".join(str(v) for row in fr[int(name) % R] for v in row)
    wrong = sum(x != y for x, y in zip(b, want)); bad += wrong > 0
    print(name, s, "ok" if not wrong else "BAD %d px" % wrong)
print("size", lvl["width"], "x", lvl["height"], "BAD", bad, "secs", round(time.time() - t0, 1))
