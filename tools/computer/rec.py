import json, os, subprocess, sys
sys.path.insert(0, "/home/user/project-prism/tools/computer")
import lifeexport
root = "/home/user/project-prism"
path = os.path.join(root, "levels/machines/life.json")
t, b, lvl, org = lifeexport.write(path)
G = int(sys.argv[1])
out = "/tmp/claude-0/s/957571154970/scratchpad/lifeframes"
os.makedirs(out, exist_ok=True)
W, H = 32 * t.W, 32 * t.H
steps = [{"op": "settle", "max": 3000}, {"op": "shot", "path": out + "/f000.png", "rect": [0, 0, W, H]}]
for k in range(G):
    steps += [{"op": "E"}, {"op": "settle", "max": 3000}, {"op": "shot", "path": out + "/f%03d.png" % (k + 1), "rect": [0, 0, W, H]}]
pp = "/tmp/claude-0/s/957571154970/scratchpad/rec_plan.json"
json.dump({"level": path, "origin": list(org), "steps": steps}, open(pp, "w"))
o = subprocess.run([os.environ["GODOT"], "--headless", "--path", root, "-s", "res://tools/computer/render.gd"],
                   env=dict(os.environ, PLAN=pp), capture_output=True, text=True, timeout=3000)
print(o.stdout[-600:], o.stderr[-1500:])
