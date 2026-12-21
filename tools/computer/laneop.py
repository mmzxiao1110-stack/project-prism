"""Op-level beam search for the lane schedule (gates fire as soon as ready)."""
import sys, time, os, pickle
from lanes import *


def auto(st, n, ops):
    """Fire every ready gate and export macro."""
    changed = True
    while changed:
        changed = False
        for g, k, a, b in GATES:
            if g in st.done:
                continue
            if not all(users_ok(st, x) for x in (a, b)):
                continue
            i = gate_ready(st, g)
            if i is not None:
                st = apply_gate(st, g, i)
                ops.append(("gate", g, i))
                changed = True
        for sig in ("v0", "y"):
            for side in "LR":
                e = sig + ">" + side
                if e in st.exported:
                    continue
                L = st.lanes
                port, seq = (3, [(3, -1), (1, -1)]) if side == "L" else (n - 1, [(n - 1, 1), (1, 1)])
                if L[port] == sig and L[1] is None and L[3 if side == "R" else n - 1] is None:
                    s2 = st
                    ok = True
                    tmp = []
                    for step, (i, dr) in enumerate(seq):
                        cand = [(o, x) for o, x in moves(s2, n, True)
                                if o == ("cross", i, dr) or (step == 0 and o == ("xcopy", i, dr))]
                        pick = next((c for c in cand if c[0][0] == "cross"), cand[0] if cand else None)
                        if pick is None:
                            ok = False
                            break
                        tmp.append(pick[0]); s2 = pick[1]
                    if ok:
                        st = s2
                        ops.extend(tmp)
                        changed = True
    return st


def users_ok(st, x):
    return x in st.lanes or x in ("S", "d")


def h(st, n):
    """Lower-ish estimate of the work left."""
    L = st.lanes
    pos = {}
    for i, s in enumerate(L):
        if s:
            pos.setdefault(s, []).append(i)
    pos.setdefault("S", []).append(2)
    pos.setdefault("d", []).append(0)
    cost = 0
    for g, k, a, b in GATES:
        if g in st.done:
            continue
        cost += 1
        if a in pos and b in pos:
            best = 99
            for i in pos[a]:
                for j in pos[b]:
                    lo, hi = min(i, j), max(i, j)
                    between = sum(1 for q in range(lo + 1, hi) if L[q])
                    best = min(best, abs(abs(i - j) - 2) * 0.3 + between * 1.0)
            cost += best
    for sig in ("v0", "y"):
        for side, port in (("L", 3), ("R", n - 1)):
            if sig + ">" + side in st.exported:
                continue
            cost += 2
            if sig in pos:
                best = 99
                for i in pos[sig]:
                    lo, hi = min(i, port), max(i, port)
                    between = sum(1 for q in range(lo + 1, hi + 1) if L[q] and q != i)
                    best = min(best, between * 1.0 + 0.3)
                cost += best
    alive = sum(1 for i, s in enumerate(L) if s and i not in FIXED)
    return cost + 0.15 * alive


def search(n, init, width, maxdepth=120):
    st0 = auto(St(init, set(), set()).clean(), n, [])
    front = [(h(st0, n), 0, st0, [])]
    seen = {st0.key()}
    for depth in range(maxdepth):
        t0 = time.time()
        nxt = []
        for f, g, st, prog in front:
            for op, ns in moves(st, n):
                ops = [op]
                ns = auto(ns, n, ops)
                k = ns.key()
                if k in seen:
                    continue
                seen.add(k)
                if len(ns.done) == len(GATES) and len(ns.exported) == 4:
                    return prog + ops
                cost = g + sum(1 for o in ops if o[0] != "gate")
                nxt.append((cost + 1.2 * h(ns, n), cost, ns, prog + ops))
        if not nxt:
            return None
        nxt.sort(key=lambda v: v[0])
        front = nxt[:width]
        b = front[0]
        print("d%d %.1f g%d done%d %s  (%d, %.1fs)" % (depth, b[0], b[1], len(b[2].done), show(b[2]), len(nxt), time.time() - t0), flush=True)
    return None


if __name__ == "__main__":
    n = int(sys.argv[1])
    init = [None] * n
    init[0], init[2] = "d", "S"
    for i in map(int, sys.argv[2].split(",")):
        init[i] = "u"
    prog = search(n, init, int(sys.argv[3]))
    if prog:
        tag = os.environ.get("LOGIC", "W")
        pickle.dump((n, init, prog), open("/tmp/claude-0/s/957571154970/scratchpad/prog_%s_%d.pkl" % (tag, n), "wb"))
        print(len(prog), "ops,", sum(1 for o in prog if o[0] in ("cross", "xcopy", "dsrc")), "crossings")
        for o in prog:
            print(o)
