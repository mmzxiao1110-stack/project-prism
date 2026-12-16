import json, os, subprocess, sys, time
sys.path.insert(0, "/home/user/project-prism/tools/computer")
import square
from lifekit import life_step
root = "/home/user/project-prism"
path = os.path.join(root, "levels/machines/life10.json")
t, b, lvl, org = square.write10(path)
G = int(sys.argv[1])
out = "/tmp/claude-0/s/957571154970/scratchpad/life10frames"
os.makedirs(out, exist_ok=True)
W, H = 10 * t.W, 10 * t.H
cells = [[tx * t.W + t.pq[0], ty * t.H + t.pq[1]] for ty in range(10) for tx in range(10)]
sq = [[tx * t.W + 60, ty * t.H + 60] for ty in range(10) for tx in range(10)]
def grab(k):
    return [{"op": "settle", "max": 3000}, {"op": "read", "name": "g%d" % k, "cells": cells},
            {"op": "read", "name": "s%d" % k, "cells": sq},
            {"op": "shot", "path": out + "/f%03d.png" % k, "rect": [0, 0, W, H]}]
steps = grab(0)
for k in range(G):
    steps += [{"op": "E"}] + grab(k + 1)
pp = "/tmp/claude-0/s/957571154970/scratchpad/rec10_plan.json"
json.dump({"level": path, "origin": list(org), "steps": steps}, open(pp, "w"))
t0 = time.time()
o = subprocess.run([os.environ["GODOT"], "--headless", "--path", root, "-s", "res://tools/computer/render.gd"],
                   env=dict(os.environ, PLAN=pp), capture_output=True, text=True, timeout=3000)
want = {"g": b, "s": b}
bad = 0
for line in o.stdout.splitlines():
    if line.startswith("READ"):
        _, n, bits = line.split()
        got = [[int(bits[y * 10 + x]) for x in range(10)] for y in range(10)]
        if got != want[n[0]]:
            bad += 1; print(n, "WRONG")
        want[n[0]] = life_step(want[n[0]])
    elif line.startswith("SETTLE") and "max" in line:
        print(line)
print("wrong", bad, "time", round(time.time() - t0, 1))
if bad or "READ" not in o.stdout:
    print(o.stdout[-800:], o.stderr[-1500:])
