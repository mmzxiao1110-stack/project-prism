"""Shared helpers: read a level set, turn a level into the game's JSON."""
CODES = {"k": 8, "#": 8, "g": 0, "s": 19, "t": 13, "P": 7, "o": 12, "r": 1, "b": 2, "X": 9, "K": 10, "B": 11, "S": 17, "I": 18}
PIST = "RLDU"
BELT = {">": 0, "<": 1, "v": 2, "^": 3, "f": 5}

def read(path):
    out = []
    for l in open(path):
        l = l.rstrip()
        if not l or l[0] in "|;~":
            continue
        if l.startswith("= "):
            a = l[2:].split(" ", 1)
            out.append({"id": a[0], "name": a[1] if len(a) > 1 else a[0], "rows": [], "under": []})
        elif l[0] == "&":
            x, y, d = l[1:].split()
            out[-1]["under"].append((int(x), int(y), d))
        else:
            out[-1]["rows"].append(l)
    for v in out:
        w = max(map(len, v["rows"]))
        v["rows"] = [r.ljust(w, ".") for r in v["rows"]]
    return out

def level(v):
    rows = v["rows"]; w, h = len(rows[0]), len(rows)
    E = lambda: [[-1] * w for _ in range(h)]
    b, hd, p, f = E(), E(), E(), E()
    pl = []
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            if c in CODES: b[y][x] = CODES[c]
            elif c in BELT: f[y][x] = BELT[c]
            elif c in "J12": hd[y][x] = "J12".index(c)
            elif c == "W": hd[y][x] = 100
            elif c in PIST: p[y][x] = PIST.index(c)
            elif c == "*": hd[y][x] = 300
            elif c == "@": pl.append([x, y])
    for x, y, d in v["under"]: f[y][x] = BELT[d]
    return {"name": v["name"], "width": w, "height": h, "colors": 2, "players": pl, "goal": [],
            "blocks": b, "holds": hd, "pistons": p, "floor": f}
