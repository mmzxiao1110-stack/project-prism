"""Apply a hand-written lane program, checking every op against lanes.moves."""
import sys
from lanes import *


def run(n, init, prog, verbose=True):
    st = St(init, set(), set()).clean()
    if verbose:
        print("%-22s %s" % ("start", show(st)))
    out = []
    for op in prog:
        if op[0] == "gate":
            name = op[1]
            i = gate_ready(st, name)
            if i is None or (len(op) > 2 and op[2] != i):
                raise ValueError("gate %s not ready: %s" % (name, show(st)))
            st = apply_gate(st, name, i)
            out.append(("gate", name, i))
        else:
            found = None
            for o, ns in moves(st, n, True):
                if o == tuple(op):
                    found = ns
            if found is None:
                raise ValueError("op %s not possible: %s" % (op, show(st)))
            st = found
            out.append(tuple(op))
        if verbose:
            print("%-22s %s" % (" ".join(map(str, op)), show(st)))
    return st, out
