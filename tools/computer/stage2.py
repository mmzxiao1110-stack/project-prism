import sys, os
from lanes import *
from lanehand import run
import prog_r as P

ORDER = sys.argv[1].split(",") if len(sys.argv) > 1 else None
init = [None] * P.N
for k, v in P.INIT.items():
    init[k] = v
st, _ = run(P.N, init, P.STAGE1 + P.EXPORT, verbose=False)
print(show(st))
prog = []
LIM = int(os.environ.get("LIM", 5))
while len(st.done) < len(GATES):
    best = None
    for g, k, a, b in GATES:
        if g in st.done or not all(x in st.lanes or x in ("S", "d") for x in (a, b)):
            continue
        if ORDER:
            nxt = next(x for x in ORDER if x not in st.done)
            if g != nxt:
                continue
        path, ns = bfs(st, P.N, lambda s, g=g: gate_ready(s, g) is not None, limit=LIM, maxnodes=300000)
        if path is None:
            continue
        if best is None or len(path) < len(best[0]):
            best = (path, ns, g)
    if best is None:
        print("STUCK", show(st), sorted(set(x[0] for x in GATES) - st.done))
        break
    path, ns, g = best
    i = gate_ready(ns, g)
    st = apply_gate(ns, g, i)
    prog += list(path) + [("gate", g, i)]
    print("%-40s %s" % (" ".join("%s%d%+d" % (o[0][:2], o[1], o[2]) for o in path) + " " + g, show(st)), flush=True)
print(prog)
