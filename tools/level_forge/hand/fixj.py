"""Puts a black junction in every wall island that can come loose: reads the
"loose black" lines of ./sim check and rewrites the set.  python3 fixj.py <set.txt>"""
import re, subprocess, sys
f = sys.argv[1]; L = open(f).read().split("\n")
ids = {l.split()[1]: n for n, l in enumerate(L) if l.startswith("= ")}
for l_id, n in ids.items():
    try: o = open("/tmp/sim_%s.txt" % l_id).read()
    except OSError: continue
    m = re.search(r"changes nothing:(.*)", o)
    if not m: continue
    pts = {tuple(map(int, p.split(","))) for p in m[1].split()}
    r0 = n + 1
    while L[r0].startswith("|"): r0 += 1
    while pts:
        st = [min(pts)]; isl = set()
        while st:
            p = st.pop()
            if p in pts:
                pts.discard(p); isl.add(p); st += [(p[0]+1,p[1]),(p[0]-1,p[1]),(p[0],p[1]+1),(p[0],p[1]-1)]
        x, y = min(isl); r = L[r0 + y]
        if r[x] == "k": L[r0 + y] = r[:x] + "J" + r[x+1:]; print(l_id, "J at", x, y)
open(f, "w").write("\n".join(L))
