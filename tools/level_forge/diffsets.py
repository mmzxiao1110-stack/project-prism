"""Show how the different push sets of a level differ.  python3 diffsets.py <set.txt> <id>"""
import sys
import m1sim
import batch_check as bc
lv = [l for l in bc.load(sys.argv[1]) if l["id"] == sys.argv[2]][0]
rows = lv["rows"]
r = m1sim.solve(rows, cap=150000)
sets = list(m1sim.last_sets)
W = len(rows[0])
f = lambda s: sorted((m[0][0], sorted((i % W, i // W) for i in m[0][1])) for m in s)
for i in range(1, len(sets)):
    print("--- set 0 vs set %d" % i)
    for x in f(sets[0] - sets[i]): print("  only 0:", x)
    for x in f(sets[i] - sets[0]): print("  only %d:" % i, x)
