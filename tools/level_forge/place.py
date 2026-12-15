"""Put generated levels on a campaign map.

  python3 place.py <map.json> <level dir> <prefix> <file1.json> ... <file15.json> [--replace]

The level files are copied into levels/campaign/<map id>/<prefix>NN.json.
A map with no levels yet gets them as its whole map: the first ones on the
main road from start to end, the last few (the bigger mixes) on a side
branch. A map that already has levels keeps its layout untouched; the new
levels go on a dotted side chain on free slots, branching off its last
main level.
"""
import json
import shutil
import sys

DIRS = [(1, 0), (0, -1), (0, 1), (-1, 0)]
SLOTS = 8   # the map grid's size (Campaign.SLOTS)


def free_path(taken, start, n):
    """A path of n free slots from a free neighbour of `start`, each next to
    the one before, not touching any other taken slot."""
    best = None

    def ok(c, path):
        if c in taken or c in path or not (0 <= c[0] < SLOTS and 0 <= c[1] < SLOTS):
            return False   # (the map grid is SLOTS x SLOTS: campaign.gd)
        # don't sit next to slots that aren't our own previous one
        for dx, dy in DIRS:
            n2 = (c[0] + dx, c[1] + dy)
            if n2 in taken and n2 != start:
                return False
            if n2 in path and n2 != path[-1]:
                return False
        return True

    def dfs(path):
        nonlocal best
        if len(path) == n:
            best = list(path)
            return True
        last = path[-1]
        for dx, dy in DIRS:
            c = (last[0] + dx, last[1] + dy)
            if ok(c, path):
                path.append(c)
                if dfs(path):
                    return True
                path.pop()
        return False

    for dx, dy in DIRS:
        c = (start[0] + dx, start[1] + dy)
        if ok(c, []) and dfs([c]):
            return best
    return None


def main():
    map_path, level_dir, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
    files = [f for f in sys.argv[4:] if not f.startswith("--")]
    m = json.load(open(map_path))
    ids = []
    for i, f in enumerate(files):
        nid = "%s%02d" % (prefix, i + 1)
        shutil.copy(f, "%s/%s.json" % (level_dir, nid))
        ids.append(nid)
    res = "res://" + level_dir.rstrip("/") + "/%s.json"
    has_levels = any(n.get("file") for n in m["nodes"])
    if "--replace" in sys.argv:
        has_levels = False   # the new levels become the whole map
    if not has_levels:
        n_main = len(ids) - 4
        # the main road: a snake of rows of 5 (y = 4, 3, 2, ...), each row
        # running back the other way, joined at its ends
        m["nodes"] = [{"id": "start", "kind": "start", "slot": [0, 4]}]
        m["roads"] = []
        cells = []
        for r in range(0, n_main, 5):
            row = ids[r:min(r + 5, n_main)]
            xs = list(range(1, 1 + len(row)))
            if (r // 5) % 2:
                xs.reverse()
            for nid, xx in zip(row, xs):
                cells.append((nid, [xx, 4 - r // 5]))
        for nid, slot in cells:
            m["nodes"].append({"file": res % nid, "id": nid, "kind": "main", "slot": slot})
        chain = ["start"] + [c[0] for c in cells]
        for a2, b2 in zip(chain, chain[1:]):
            m["roads"].append({"a": a2, "b": b2, "style": "solid"})
        last = cells[-1][1]
        rows = (n_main + 4) // 5
        end_slot = [last[0] + (1 if rows % 2 else -1), last[1]]
        m["nodes"].append({"id": "end", "kind": "end", "slot": end_slot})
        m["roads"].append({"a": cells[-1][0], "b": "end", "style": "solid"})
        # the last few (the bigger mixes) on a dotted side branch
        side = ids[n_main:]
        taken = {tuple(n["slot"]) for n in m["nodes"]}
        path, anchor = None, None
        for nid, slot in reversed(cells):
            path = free_path(taken, tuple(slot), len(side))
            if path:
                anchor = nid
                break
        prev = anchor
        for nid, s2 in zip(side, path):
            m["nodes"].append({"file": res % nid, "id": nid, "kind": "side", "slot": list(s2)})
            m["roads"].append({"a": prev, "b": nid, "style": "dotted"})
            prev = nid
    else:
        taken = {tuple(n["slot"]) for n in m["nodes"]}
        mains = [n for n in m["nodes"] if n.get("kind") == "main"]
        path = None
        for anchor in reversed(mains):
            path = free_path(taken, tuple(anchor["slot"]), len(ids))
            if path:
                break
        if not path:
            sys.exit("no room for a chain of %d" % len(ids))
        prev = anchor["id"]
        for nid, s in zip(ids, path):
            m["nodes"].append({"file": res % nid, "id": nid, "kind": "side", "slot": list(s)})
            m["roads"].append({"a": prev, "b": nid, "style": "dotted"})
            prev = nid
    open(map_path, "w").write(json.dumps(m, indent="\t") + "\n")
    print("placed", len(ids), "levels on", map_path)


if __name__ == "__main__":
    main()
