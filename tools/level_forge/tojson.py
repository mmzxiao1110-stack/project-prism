"""Write a level file (with its full move list) from an ASCII level.
  python3 tojson.py <level.txt> <out.json> <name>"""
import json, sys
from collections import deque
import m1sim

CODES = {".": (-1, -1), "k": (8, -1), "#": (8, -1), "J": (-1, 0), "t": (13, -1), "g": (0, -1),
         "s": (19, -1), "*": (-1, 300), "@": (-1, -1)}


def walk(b, to):
    prev = {b.p: None}
    q = deque([b.p])
    while q:
        c = q.popleft()
        if c == to:
            break
        for d, (dx, dy) in m1sim.DIRS.items():
            n = (c[0] + dx, c[1] + dy)
            if n not in prev and b.at(*n) == ".":
                prev[n] = (c, d)
                q.append(n)
    out = []
    c = to
    while prev[c] is not None:
        c, d = prev[c]
        out.append(d)
    out.reverse()
    for d in out:
        b.move(d)
    return out


def main():
    rows = [l.rstrip("\n") for l in open(sys.argv[1]) if l.strip()]
    w = max(map(len, rows))
    rows = [r.ljust(w, ".") for r in rows]
    sim = [r.replace("#", "k") for r in rows]
    r = m1sim.solve(sim)
    b = m1sim.Board(sim)
    moves = []
    for (c, d, kt) in r["path"]:
        moves += walk(b, c)
        b.move(d)
        moves.append(d)
    pi = b.g.index("*")
    px, py = pi % b.w, pi // b.w
    reg = m1sim.region(b)
    for d, (dx, dy) in m1sim.DIRS.items():
        if (px - dx, py - dy) in reg:
            moves += walk(b, (px - dx, py - dy))
            assert b.move(d) == "win"
            moves.append(d)
            break
    lv = {"name": sys.argv[3], "width": w, "height": len(rows), "colors": 2, "goal": [],
          "players": [[x, y] for y, row in enumerate(rows) for x, ch in enumerate(row) if ch == "@"],
          "blocks": [[CODES[ch][0] for ch in row] for row in rows],
          "holds": [[CODES[ch][1] for ch in row] for row in rows],
          "pistons": [[-1] * w for _ in rows], "solution": " ".join(moves)}
    open(sys.argv[2], "w").write(json.dumps(lv, indent="\t"))
    print("wrote", sys.argv[2], r["pushes"], "pushes", len(moves), "steps")


main()
