import sys
from lanes import *


def tasks_left(st):
    t = []
    for g, k, a, b in GATES:
        if g not in st.done:
            t.append(("gate", g))
    for s in ("v0", "y"):
        for side in "RL":
            if s + ">" + side not in st.exported:
                t.append(("exp", s + ">" + side))
    return t


def avail(st, sig):
    return sig in st.lanes or sig in ("S", "d")


def plan(n, init, order=None, limit=4):
    st = St(init, set(), set()).clean()
    prog = []
    print(show(st))
    while True:
        tl = tasks_left(st)
        if not tl:
            break
        best = None
        for kind, name in tl:
            if kind == "gate":
                _, k, a, b = next(x for x in GATES if x[0] == name)
                if not (avail(st, a) and avail(st, b)):
                    continue
                goal = lambda s, g=name: gate_ready(s, g) is not None
            else:
                sig = name.split(">")[0]
                if sig not in st.lanes:
                    continue
                goal = lambda s, e=name: e in s.exported
            if order and kind == "gate" and name != next((g for g in order if g not in st.done), name):
                continue
            path, ns = bfs(st, n, goal, limit=limit)
            if path is None:
                continue
            if best is None or len(path) < len(best[1]):
                best = (kind, path, ns, name)
        if best is None:
            print("STUCK", tl)
            return None
        kind, path, ns, name = best
        for op in path:
            prog.append(op)
        st = ns
        if kind == "gate":
            i = gate_ready(st, name)
            prog.append(("gate", name, i))
            st = apply_gate(st, name, i)
        print("%-28s %s" % (" ".join("%s%d%+d" % ({"copy":"c","move":"m","cross":"X","xcopy":"Y"}[o[0]], o[1], o[2]) for o in path) + " " + name, show(st)))
    return prog


if __name__ == "__main__":
    n = int(sys.argv[1])
    init = [None] * n
    init[0], init[2] = "d", "S"
    for i in map(int, sys.argv[2].split(",")):
        init[i] = "u"
    prog = plan(n, init)
    if prog:
        print(len(prog), "ops,", sum(1 for o in prog if o[0] in ("cross", "xcopy")), "crossings")
