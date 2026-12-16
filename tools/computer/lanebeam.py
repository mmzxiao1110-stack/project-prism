import sys, time
from lanes import *
from lanesearch import tasks_left, avail


def expand(st, n, limit):
    out = []
    allexp = len(st.exported) == 4
    for kind, name in tasks_left(st):
        if kind == "gate":
            _, k, a, b = next(x for x in GATES if x[0] == name)
            if not allexp and {a, b} & {"l0", "l1", "r0", "r1"}:
                continue
            if not (avail(st, a) and avail(st, b)):
                continue
            goal = lambda s, g=name: gate_ready(s, g) is not None
        else:
            sig, side = name.split(">")
            if sig not in st.lanes:
                continue
            if side == "L":
                # a copy at lane 3, lanes 1 and n-1 free: cross A, then B
                goal = lambda s, g=sig: s.lanes[3] == g and s.lanes[1] is None and s.lanes[n - 1] is None
            else:
                goal = lambda s, g=sig: s.lanes[n - 1] == g and s.lanes[1] is None and s.lanes[3] is None
        path, ns = bfs(st, n, goal, limit=limit, maxnodes=150000)
        if path is None:
            continue
        ops = list(path)
        if kind == "exp":
            sig, side = name.split(">")
            seq = [(3, -1), (1, -1)] if side == "L" else [(n - 1, 1), (1, 1)]
            okk = True
            for step, (i, dr) in enumerate(seq):
                nxt = [(op, s2) for op, s2 in moves(ns, n, True) if op == ("cross", i, dr) or (step == 0 and op == ("xcopy", i, dr))]
                pick = None
                for op, s2 in nxt:
                    if op[0] == "cross":
                        pick = (op, s2)
                if pick is None and nxt:
                    pick = nxt[0]
                if pick is None:
                    okk = False
                    break
                ops.append(pick[0]); ns = pick[1]
            if not okk:
                continue
        if kind == "gate":
            i = gate_ready(ns, name)
            ops.append(("gate", name, i))
            ns = apply_gate(ns, name, i)
        out.append((ops, ns))
    return out


def beam(n, init, width=12, limit=4):
    st = St(init, set(), set()).clean()
    front = [(0, st, [])]
    total = len(tasks_left(st))
    for depth in range(total):
        t0 = time.time()
        cand = {}
        for cost, s, prog in front:
            for ops, ns in expand(s, n, limit):
                c = cost + len(ops)
                k = ns.key()
                if k not in cand or cand[k][0] > c:
                    cand[k] = (c, ns, prog + ops)
        if not cand:
            print("dead at depth", depth)
            return None
        def score(v):
            c, s, p = v
            alive = sum(1 for x in s.lanes if x) - 2
            return c + 0.5 * alive
        front = sorted(cand.values(), key=score)[:width]
        print("depth %d: %d cand, best %d ops (%.1fs)" % (depth, len(cand), front[0][0], time.time() - t0), flush=True)
    return front[0]


if __name__ == "__main__":
    n = int(sys.argv[1])
    init = [None] * n
    init[0], init[2] = "d", "S"
    for i in map(int, sys.argv[2].split(",")):
        init[i] = "u"
    w = int(sys.argv[3]) if len(sys.argv) > 3 else 12
    res = beam(n, init, w)
    if res:
        c, s, prog = res
        st = St(init, set(), set()).clean()
        print(show(st))
        import pickle
        pickle.dump((n, init, prog), open("/tmp/claude-0/s/957571154970/scratchpad/prog_%d.pkl" % n, "wb"))
        for op in prog:
            print(op)
        print(c, "ops", sum(1 for o in prog if o[0] in ("cross", "xcopy")), "crossings")
