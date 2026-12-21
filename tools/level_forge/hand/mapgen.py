"""Writes a map's nodes and roads from a short plan and checks it: no road runs
over a level, and every neighbour can be reached with an arrow key."""
import json
def write(root, file, folder, main, side, hard, roads, ifs={}):
    N = []
    def nd(i, k, s, **e):
        d = {"id": i, "kind": k, "slot": list(s)}
        if k not in ("start", "end"): d["file"] = "res://levels/campaign/%s/%s.json" % (folder, i)
        d.update(e); N.append(dict(sorted(d.items())))
    for i, x, y in main: nd(i, i if i in ("start", "end") else "main", (x, y))
    for i in sorted(side): nd(i, "side", side[i])
    for i in sorted(hard): nd(i, "hard", hard[i], **({"if": ifs[i]} if i in ifs else {}))
    R = [{"a": a[0], "b": b[0], "style": "solid"} for a, b in zip(main, main[1:])]
    R += [{"a": p.split()[0], "b": p.split()[1], "style": "dotted"} for p in roads.split(",")]
    p = {n["id"]: n["slot"] for n in N}; bad = 0
    if len({tuple(v) for v in p.values()}) != len(p): print("two levels share a spot"); bad = 1
    for i in p:
        nb = [r["b"] if r["a"] == i else r["a"] for r in R if i in (r["a"], r["b"])]; got = set()
        for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            b = .35; w = None
            for j in nb:
                v = (p[j][0] - p[i][0], p[j][1] - p[i][1]); l = (v[0] ** 2 + v[1] ** 2) ** .5; t = (v[0] * d[0] + v[1] * d[1]) / l
                if t > b: b = t; w = j
            got.add(w)
        if set(nb) - got: print("unreachable from", i, set(nb) - got); bad = 1
    for r in R:
        if r["b"] in hard: continue
        a, b = p[r["a"]], p[r["b"]]
        c = {(x, a[1]) for x in range(min(a[0], b[0]), max(a[0], b[0]) + 1)} | {(b[0], y) for y in range(min(a[1], b[1]), max(a[1], b[1]) + 1)}
        for i, s in p.items():
            if tuple(s) in c and i not in (r["a"], r["b"]): print("road", r["a"], r["b"], "runs over", i); bad = 1
    if bad: raise SystemExit("map not written")
    f = root + "/levels/campaign/maps/" + file; m = json.load(open(f)); m["nodes"] = N; m["roads"] = R
    open(f, "w").write(json.dumps(m, indent="\t") + "\n"); print(file, len(N), "nodes", len(R), "roads")
