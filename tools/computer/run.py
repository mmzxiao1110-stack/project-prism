"""Runs a plan through the engine harness; returns {name: [bits...]} and settle counts."""
import json, os, subprocess, tempfile
from grid import save
G = os.environ.get("GODOT", "godot")
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TMP = os.environ.get("COMP_TMP", os.path.join(tempfile.gettempdir(), "teserra-computer"))
os.makedirs(TMP, exist_ok=True)

def run(lvl, origin, steps, tag="t"):
    lp = os.path.join(TMP, tag + "_level.json")
    pp = os.path.join(TMP, tag + "_plan.json")
    save(lvl, lp)
    with open(pp, "w") as f:
        json.dump({"level": lp, "origin": list(origin), "steps": steps}, f)
    out = subprocess.run([G, "--headless", "--path", ROOT, "-s", "res://tools/computer/harness.gd"],
                         env=dict(os.environ, PLAN=pp), capture_output=True, text=True, timeout=int(os.environ.get("RUN_TIMEOUT", 600)))
    reads, settles = [], []
    for line in out.stdout.splitlines():
        if line.startswith("READ "):
            _, n, b = line.split(" ", 2)
            reads.append((n, b))
        elif line.startswith("SETTLE "):
            settles.append(int(line.split()[1]))
        elif line.startswith("PEEK "):
            reads.append(("peek", line[5:]))
        elif line.startswith("POS "):
            reads.append(("pos", tuple(int(v) for v in line.split()[1:])))
    if not reads and not settles:
        print(out.stdout[-3000:], out.stderr[-3000:])
    return reads, settles
