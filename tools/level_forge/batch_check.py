"""Check every level in a set file at once (compact report).
  python3 batch_check.py <set.txt> [name ...]
The set file: blocks of rows, each starting with a line '= id Name'.
Lines after the rows starting with '>' are notes (ignored)."""
import sys
import m1sim
from check import blobs, swap

CAP = 150000


def load(path):
    out = []
    cur = None
    for line in open(path):
        line = line.rstrip("\n")
        if line.startswith("= "):
            p = line[2:].split(" ", 1)
            cur = {"id": p[0], "name": p[1] if len(p) > 1 else p[0], "rows": []}
            out.append(cur)
        elif cur is not None and line.strip() and not line.startswith(">"):
            cur["rows"].append(line)
    for lv in out:
        w = max(map(len, lv["rows"]))
        lv["rows"] = [r.ljust(w, ".").replace("#", "k") for r in lv["rows"]]
    return out


def check(rows, verbose=False):
    r = m1sim.solve(rows, cap=CAP, slack=0)
    if not r or r["pushes"] is None:
        return False, "NO SOLUTION" if not r else "TOO BIG"
    r2 = m1sim.solve(rows, cap=40000, slack=2)
    probs = []
    if r["solutions"] != 1:
        probs.append("%d push sets" % r["solutions"])
    both = any("g" in r for r in rows) and any("s" in r for r in rows)
    for k, cells in blobs(rows):
        # swapping grey <-> slime only matters when both are in the level
        tests = "nk" + (("s" if k == "g" else "g" if k == "s" else "") if both else "")
        if k == "t":
            tests = "k"   # a teleport must beat a black block (which welds to walls)
        for ch in tests:
            a = m1sim.solve(swap(rows, cells, ch), cap=CAP)
            if a is not None:
                probs.append("%s%s as %s %s" % (k, cells[0], ch, "solvable" if a["pushes"] is not None else "unknown"))
    moved = m1sim.moved_cells(rows, r["path"])
    b = m1sim.Board(rows)
    for y in range(b.h):
        for x in range(b.w):
            if b.at(x, y) == "k" and not b.bedrock(x, y) and (x, y) not in moved:
                probs.append("k(%d,%d) idle" % (x, y))
    info = "%d pushes, %d states, +2: %s sets" % (r["pushes"], r["states"],
                                                r2["solutions"] if r2 and r2["pushes"] is not None else "?")
    return not probs, info + ("" if not probs else "  PROBLEMS: " + "; ".join(probs)), r


if __name__ == "__main__":
    lvs = load(sys.argv[1])
    only = sys.argv[2:]
    for lv in lvs:
        if only and lv["id"] not in only:
            continue
        res = check(lv["rows"])
        print("%-4s %-14s %s %s" % (lv["id"], lv["name"], "OK  " if res[0] else "FAIL", res[1]))
        if "-v" in only or (only and not res[0]):
            print("\n".join("     " + r for r in lv["rows"]))
            if len(res) > 2:
                b = m1sim.Board(lv["rows"])
                for (c, d, kt) in res[2]["path"]:
                    print("     push %s from %s" % (d, c))
