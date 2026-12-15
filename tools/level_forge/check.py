"""Check one hand-made map-1 level with the fast rules.
  python3 check.py <level.txt> [--show]
Prints the shortest solution (pushes), how many different push sets solve it,
and the ablation: every grey / slime blob and teleport swapped for plain boxes
(n: no glue, no zoom, never bedrock) and for black blocks must be unsolvable;
every loose black block must move in the solution."""
import sys
import m1sim
CAP = int(sys.argv[sys.argv.index("--cap") + 1]) if "--cap" in sys.argv else 150000

def blobs(rows):
    b = m1sim.Board(rows)
    seen = set()
    out = []
    for y in range(b.h):
        for x in range(b.w):
            k = b.at(x, y)
            if (x, y) in seen or k not in "gst":
                continue
            cells = b.blob(x, y, k) if k in "gs" else {(x, y)}
            seen |= cells
            out.append((k, sorted(cells)))
    return out

def swap(rows, cells, ch):
    g = [list(r) for r in rows]
    for x, y in cells:
        g[y][x] = ch
    return ["".join(r) for r in g]

def main():
    rows = [l.rstrip("\n") for l in open(sys.argv[1]) if l.strip() and not l.startswith(";")]
    w = max(map(len, rows)); rows = [r.ljust(w, ".").replace("#", "k") for r in rows]
    print("\n".join("  " + r for r in rows))
    r = m1sim.solve(rows, cap=CAP, slack=0)
    if not r or r["pushes"] is None:
        print("NO SOLUTION", r and r["states"]); return
    r2 = m1sim.solve(rows, cap=CAP, slack=2)
    print("pushes %d  states %d  push sets %d (within +2: %d)" % (r["pushes"], r["states"], r["solutions"], r2["solutions"]))
    ok = True
    for k, cells in blobs(rows):
        for ch in "nk" + ("s" if k == "g" else "g" if k == "s" else ""):
            a = m1sim.solve(swap(rows, cells, ch), cap=CAP)
            if a is not None and a["pushes"] is not None and "--why" in sys.argv:
                bb = m1sim.Board(swap(rows, cells, ch))
                print("    %s as %s solved by:" % (k, ch))
                for (c0, d0, kt0) in a["path"]:
                    bb.p = c0; bb.move(d0)
                    print("      " + d0 + " from " + str(c0) + "\n" + "\n".join("        " + x for x in bb.rows()))
            bad = a is not None and a["pushes"] is not None
            ok &= not bad
            unk = a is not None and a["pushes"] is None
            ok &= not unk
            print("  %s blob %s as %s: %s" % (k, cells[0], {"n": "boxes", "k": "black", "g": "grey", "s": "slime"}[ch],
                  "SOLVABLE (bad)" if bad else "UNKNOWN (search too big)" if unk else "needed"))
    moved = m1sim.moved_cells(rows, r["path"])
    b = m1sim.Board(rows)
    for y in range(b.h):
        for x in range(b.w):
            if b.at(x, y) == "k" and not b.bedrock(x, y) and (x, y) not in moved:
                ok = False
                print("  loose black (%d,%d) never moves (make it bedrock)" % (x, y))
    print("ALL GOOD" if ok and r["solutions"] == 1 else "NOT YET")
    if "--show" in sys.argv:
        b = m1sim.Board(rows)
        for i, (c, d, kt) in enumerate(r["path"]):
            b.p = c; b.move(d)
            print("push %d: %s from %s" % (i + 1, d, c))
            print("\n".join("    " + x for x in b.rows()))

if __name__ == "__main__":
    main()
