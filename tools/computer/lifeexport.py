"""Writes the 32x32 Life computer level (levels/machines/life.json)."""
import json, os
import lanecomp, lifeworld
from lifekit import level_of

PULSAR = """
..###...###..
.............
#....#.#....#
#....#.#....#
#....#.#....#
..###...###..
.............
..###...###..
#....#.#....#
#....#.#....#
#....#.#....#
.............
..###...###..
"""
GLIDER = ".#.\n..#\n###"
LWSS = ".#..#\n#....\n#...#\n####."
RPENT = ".##\n##.\n.#."


def stamp(b, pat, x, y):
    for dy, row in enumerate(pat.strip("\n").split("\n")):
        for dx, ch in enumerate(row):
            if ch == "#":
                b[y + dy][x + dx] = 1


def board():
    b = [[0] * 32 for _ in range(32)]
    stamp(b, PULSAR, 2, 2)
    stamp(b, GLIDER, 22, 2)
    stamp(b, LWSS, 2, 24)
    stamp(b, RPENT, 22, 20)
    return b


def compact(lvl):
    """Free-roam levels load with short rows: drop trailing empties and the
    empty layers to keep the file small."""
    rows = []
    for r in lvl["blocks"]:
        n = len(r)
        while n and r[n - 1] == -1:
            n -= 1
        rows.append(r[:n])
    lvl["blocks"] = rows
    lvl["holds"] = []
    lvl.pop("pistons", None)
    return lvl


def write(path, b=None):
    t = lanecomp.build_full()
    b = b or board()
    g = lifeworld.world(t, 32, 32, b)
    lvl, org = level_of(g, "Game of Life 32x32", player=(-2, -2))
    lvl = compact(lvl)
    with open(path, "w") as f:
        json.dump(lvl, f, separators=(",", ":"))
    return t, b, lvl, org


if __name__ == "__main__":
    root = os.path.join(os.path.dirname(__file__), "..", "..")
    t, b, lvl, org = write(os.path.join(root, "levels", "machines", "life.json"))
    print(lvl["width"], "x", lvl["height"], os.path.getsize(os.path.join(root, "levels", "machines", "life.json")) // 1024, "KB")
