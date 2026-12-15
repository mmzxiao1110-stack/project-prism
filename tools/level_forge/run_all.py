"""Run gen.gd over every level config, a few at a time, with retries.

  python3 run_all.py <godot> <work dir> [jobs] [map ...]

A level whose output file exists is skipped. One that finds nothing is tried
again with another seed (up to 3 times). Logs go next to each config."""
import glob
import json
import os
import subprocess
import sys
import time

godot, work = sys.argv[1], sys.argv[2]
jobs = int(sys.argv[3]) if len(sys.argv) > 3 else 4
maps = sys.argv[4:]
todo = []
for cfg in sorted(glob.glob(os.path.join(work, "*", "g*.cfg.json"))):
    if maps and cfg.split(os.sep)[-2] not in maps:
        continue
    todo.append([cfg, 0])
running = []


def start(item):
    cfg, attempt = item
    c = json.load(open(cfg))
    if attempt:
        c["seed"] = c["seed"] + 1000 * attempt
        cfg2 = cfg.replace(".cfg.json", ".try%d.json" % attempt)
        json.dump(c, open(cfg2, "w"))
    else:
        cfg2 = cfg
    log = open(cfg.replace(".cfg.json", ".log"), "a")
    p = subprocess.Popen([godot, "--headless", "--path", ".", "-s", "tools/level_forge/gen.gd", "--", cfg2],
                         stdout=log, stderr=subprocess.DEVNULL)
    return (p, item, c["out"])


while todo or running:
    while todo and len(running) < jobs:
        item = todo.pop(0)
        out = json.load(open(item[0]))["out"]
        if os.path.exists(out):
            continue
        running.append(start(item))
    time.sleep(5)
    for r in list(running):
        p, item, out = r
        if p.poll() is None:
            continue
        running.remove(r)
        ok = os.path.exists(out)
        print("%s %s (attempt %d)" % ("DONE" if ok else "none", item[0], item[1] + 1), flush=True)
        if not ok and item[1] < 2:
            todo.append([item[0], item[1] + 1])
print("ALL FINISHED", flush=True)
