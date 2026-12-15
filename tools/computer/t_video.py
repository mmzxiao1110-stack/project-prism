import sys, time
from video import *
from run import run
fr = frames()
g, pix = build(fr)
lvl, org = g.level("Video")
n = int(sys.argv[1]) if len(sys.argv) > 1 else 18
st = [{"op": "settle", "max": 600}, {"op": "read", "name": "0", "cells": pix}]
for t in range(1, n):
    st += [{"op": "E"}, {"op": "settle", "max": 600}, {"op": "read", "name": str(t), "cells": pix}]
t0 = time.time()
reads, settles = run(lvl, org, st, "video")
bad = 0
for (name, b), s in zip(reads, settles):
    want = "".join(str(v) for row in fr[int(name) % R] for v in row)
    ok = b == want; bad += not ok
    print(name, s, "ok" if ok else "BAD\n" + "\n".join(b[i:i+8] + "  " + want[i:i+8] for i in range(0, 64, 8)))
print("size", lvl["width"], "x", lvl["height"], "BAD", bad, "secs", round(time.time() - t0, 1))
