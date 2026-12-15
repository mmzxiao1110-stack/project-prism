"""The plan for maps 2-6: 15 levels each, every one built round its own mix
of pieces (each listed piece must be in the level and needed).

  python3 maps_plan.py <work dir> [map ...]     writes one gen.gd config per level

Each map can use its own pieces and everything from the maps before it.
"""
import json
import os
import sys

# piece weights in the random fill (""= empty). Walls (k, J) give structure.
BASE = {"": 16, "k": 7, "J": 2}
DREAM = {"r": 4, "b": 3, "P": 2, "1": 2, "2": 1, "w": 1, "K": 3}
FOREST = {"}": 2, "{": 1, "!": 1, "~": 1, "f": 3, "o": 2}
MONO = {">": 1, "<": 1, "v": 1, "^": 1}
FAREWELL = {"O": 1, "S": 1, "I": 1, "N": 2}

MAPS = {
    # Dream: power -> red / blue -> junction -> kill block, and E swapping colours
    "dream": {"order": 2, "pieces": [DREAM], "focus": [
        ("Live Wire", ["K", "1"]), ("Blue Line", ["K", "2"]), ("Any Colour", ["K", "w"]),
        ("Flip Switch", ["K", "r", "b"]), ("Both Keys", ["K", "1", "2"]), ("Breakthrough", ["K", "T"]),
        ("Grey Fuse", ["K", "g"]), ("Ooze Fuse", ["K", "L"]), ("Wild Dash", ["K", "T", "w"]),
        ("Blue Dash", ["K", "T", "2"]), ("Sticky Wire", ["K", "g", "1"]), ("Slime Line", ["K", "L", "2"]),
        ("Dash and Glue", ["K", "T", "g"]), ("Wild Glue", ["K", "w", "g"]), ("Daydream", ["K", "T", "L", "1"]),
    ]},
    # Forest: belts (run by power), toggle doors (lit junction), the small block
    "forest": {"order": 3, "pieces": [DREAM, FOREST], "focus": [
        ("Current", ["}", "P"]), ("Gate", ["f", "1"]), ("Pebble", ["o", "}"]), ("Blue Gate", ["f", "2"]),
        ("Wild Gate", ["f", "w"]), ("Thorn Gate", ["f", "K"]), ("Burn", ["o", "K"]), ("Rapids", ["}", "T"]),
        ("Gate Dash", ["f", "T"]), ("Moss", ["f", "g"]), ("Stepping Stone", ["f", "o"]),
        ("Thorn River", ["}", "K"]), ("Crosscurrent", ["}", "{", "o"]), ("Wildfire", ["}", "K", "T"]),
        ("Undergrowth", ["f", "}", "o"]),
    ]},
    # Mono: pistons (lit by the junction behind them)
    "mono": {"order": 4, "pieces": [DREAM, FOREST, MONO], "focus": [
        ("Plunger", [">", "1"]), ("Lift", ["^", "2"]), ("Wild Press", ["v", "w"]), ("Ram", [">", "K"]),
        ("Grey Arm", [">", "g"]), ("Shove Gate", ["<", "f"]), ("Launcher", [">", "T"]),
        ("Chip", ["^", "o"]), ("Slime Press", ["^", "L"]), ("Assembly", [">", "}"]),
        ("Two Arms", [">", "<"]), ("Firing Line", [">", "K", "T"]), ("Press Gate", ["v", "f", "o"]),
        ("Grey Ram", [">", "g", "K"]), ("Machine", [">", "^", "K"]),
    ]},
    # Farewell: the observers (Blinker, Switch, Index) and the null block
    "farewell": {"order": 5, "pieces": [DREAM, FOREST, MONO, FAREWELL], "focus": [
        ("Blink", ["O", "K"]), ("Hold", ["S", "K"]), ("Count", ["I", "K"]), ("Freeze", ["N", "K"]),
        ("Flash", ["O", "T"]), ("Weight", ["S", "o"]), ("Latch", ["I", "f"]), ("Invert", ["N", "O"]),
        ("Trigger", ["S", ">"]), ("Watcher", ["O", "}"]), ("Pause", ["N", "}"]), ("Toll", ["I", ">"]),
        ("Tripwire", ["S", "K", "T"]), ("Afterglow", ["O", "N", "K"]), ("Farewell", ["I", "S", ">"]),
    ]},
    # Summit: mixes of three or four from every map
    "summit": {"order": 6, "pieces": [DREAM, FOREST, MONO, FAREWELL], "focus": [
        ("Ascent", ["K", "T", ">"]), ("Cold Door", ["N", "f", "1"]), ("Spark", ["O", ">", "o"]),
        ("Switchback", ["S", "}", "T"]), ("Ridge", ["I", "K", "g"]), ("Glacier", ["L", "g", ">"]),
        ("Frost", ["N", "K", "w"]), ("Avalanche", ["T", "o", "}"]), ("Rockfall", ["f", ">", "K"]),
        ("Beacon", ["O", "S", "K"]), ("Cairn", ["I", "T", "K"]), ("Pass", ["g", "<", "f"]),
        ("Thin Air", ["N", "S", "}"]), ("Overhang", ["K", "T", "o", ">"]), ("Summit", ["O", "I", "N", "K"]),
    ]},
}

# support pieces a focus needs to do anything at all
SUPPORT = {
    "K": {"1": 2, "r": 3, "P": 2}, "f": {"1": 2, "r": 3, "P": 2},
    ">": {"1": 2, "r": 3, "P": 2}, "<": {"1": 2, "r": 3, "P": 2},
    "v": {"1": 2, "r": 3, "P": 2}, "^": {"1": 2, "r": 3, "P": 2},
    "}": {"P": 2}, "{": {"P": 2}, "!": {"P": 2}, "~": {"P": 2},
    "O": {"P": 2, "r": 2, "1": 1}, "S": {"P": 2, "r": 2, "1": 1}, "I": {"P": 2, "r": 2, "1": 1},
    "N": {"r": 3, "b": 2, "P": 2},
}


def configs(work, only=()):
    out = []
    for m, spec in MAPS.items():
        if only and m not in only:
            continue
        os.makedirs(os.path.join(work, m), exist_ok=True)
        for i, (name, req) in enumerate(spec["focus"]):
            bag = dict(BASE)
            # this map's own pieces (light), plus the focus pieces and their support
            for p in spec["pieces"][-1:]:
                for k, v in p.items():
                    bag[k] = bag.get(k, 0) + max(1, v // 2)
            for ch in req:
                bag[ch] = max(bag.get(ch, 0), 2)
            for ch in req:
                for k, v in SUPPORT.get(ch, {}).items():
                    bag[k] = bag.get(k, 0) + v
            w, h = (6, 6) if len(req) < 3 else (7, 6)
            cfg = {"w": w, "h": h, "secs": 600, "cap": 2500, "seed": 100 + i, "req": req, "bag": bag,
                   "name": name, "out": os.path.join(work, m, "g%02d.json" % (i + 1)), "theme": m}
            path = os.path.join(work, m, "g%02d.cfg.json" % (i + 1))
            json.dump(cfg, open(path, "w"), indent=1)
            out.append(path)
    return out


if __name__ == "__main__":
    for p in configs(sys.argv[1], sys.argv[2:]):
        print(p)
