"""Locks every loose wall: each group of black blocks (k) that touches no black
junction gets one (J) in its best-buried cell.  python3 fixj.py <set.txt>
Write a wall that must stay loose with # instead of k."""
import sys
f = sys.argv[1]; L = open(f).read().split("\n"); r0 = None
def lock(a, b):
    g = [list(l) for l in L[a:b]]; seen = set()
    at = lambda x, y: g[y][x] if 0 <= y < len(g) and 0 <= x < len(g[y]) else ""
    nb = lambda x, y: [(x+1, y), (x-1, y), (x, y+1), (x, y-1)]
    for y in range(len(g)):
        for x in range(len(g[y])):
            if g[y][x] != "k" or (x, y) in seen: continue
            st = [(x, y)]; isl = {(x, y)}; ok = False
            while st:
                for p in nb(*st.pop()):
                    c = at(*p)
                    if c in ("J", "W"): ok = True
                    if c == "k" and p not in isl: isl.add(p); st.append(p)
            seen |= isl
            if not ok:
                bx, by = max(sorted(isl), key=lambda p: sum(at(*q) in ("k", "") for q in nb(*p)))
                g[by][bx] = "J"
    for i, r in enumerate(g): L[a + i] = "".join(r)
n = 0
while n < len(L):
    if L[n].startswith("= "):
        a = n + 1
        while a < len(L) and L[a].startswith("|"): a += 1
        n = a
        while n < len(L) and L[n] and L[n][0] not in "=&|;~": n += 1
        lock(a, n)
    else: n += 1
open(f, "w").write("\n".join(L))
