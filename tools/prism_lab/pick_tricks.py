"""Picks one small, clean example level per trick from tricks.gd output.

    python3 tools/prism_lab/pick_tricks.py TAGGED.jsonl OUT_DIR

Prefers few pieces, a short solution and few other tricks mixed in, so each
level shows its one idea clearly.
"""
import json, os, sys

# The tricks worth a level of their own, in teaching order.
TRICKS = [
    ("grey lever (grey drags what it sticks to)", "Grey Lever"),
    ("grey comes away from a hold", "Let Go"),
    ("make a bedrock wall", "Bedrock"),
    ("free a bedrock wall", "Loose Stone"),
    ("power a group on/off", "Power Line"),
    ("a push fires a piston", "Trigger"),
    ("E fires a piston", "Flip Switch"),
    ("switch a hold off", "Let It Fall"),
    ("null block freezes a group", "Still"),
    ("E: where you stand matters", "Stand Here"),
    ("sticky retraction pulls something back", "Undertow"),
    ("a piston moves a hold", "Moving House"),
    ("a piston pushes the prism", "Carried"),
    ("a piston shoves the player", "Shoved"),
    ("push a piston by its head", "Head First"),
    ("chain reaction (pistons set off pistons)", "Domino"),
]

def matrix(m):
    return "[\n" + ",\n".join("\t\t[" + ", ".join("%3d" % v for v in r) + "]" for r in m) + "\n\t]"

def write(level, name, path):
    L = level
    out = '{\n\t"name": %s,\n\t"width": %d,\n\t"height": %d,\n\t"colors": 2,\n\t"player": [%d,%d],\n\t"goal": [],\n\t"solution": %s,\n\t"blocks": %s,\n\t"holds": %s,\n\t"pistons": %s\n}\n' % (
        json.dumps(name), L["width"], L["height"], L["player"][0], L["player"][1], json.dumps(L["solution"]),
        matrix(L["blocks"]), matrix(L["holds"]), matrix(L["pistons"]))
    open(path, "w").write(out)

rows = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
os.makedirs(sys.argv[2], exist_ok=True)
used = set()
n = 0
for key, name in TRICKS:
    best = None
    for d in rows:
        if key not in d["tricks"]:
            continue
        sol = d["level"]["solution"]
        if sol in used:
            continue
        score = d["pieces"] + d["length"] * 0.6 + len(d["tricks"]) * 1.5 + d["level"]["width"] * d["level"]["height"] * 0.08
        if best is None or score < best[0]:
            best = (score, d)
    if best is None:
        print("no level for:", key)
        continue
    n += 1
    d = best[1]
    used.add(d["level"]["solution"])
    fn = os.path.join(sys.argv[2], "%02d-%s.json" % (n, name.lower().replace(" ", "-")))
    write(d["level"], name, fn)
    print("%-44s -> %s  (%d pieces, %d moves)" % (key, fn, d["pieces"], d["length"]))
