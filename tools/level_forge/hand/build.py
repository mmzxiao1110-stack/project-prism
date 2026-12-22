"""A level set -> levels/campaign/<map>/<id>.json with solutions, each one
replayed in the real game.  python3 build.py <godot> <set.txt> <map>
(levels2.txt dream, levels3.txt forest, levels4.txt mono, levels5.txt farewell, levels6.txt summit, levels7.txt together, levels8.txt abyss, levels9.txt haven)
Map 8 is too deep for sim: deep solves it, 4 levels at a time (the fewest keys; the fewest pushes where that takes too long)."""
import json, os, re, subprocess, sys, tempfile
import lv
here = os.path.dirname(os.path.abspath(__file__)); root = here + "/../../.."
if sys.argv[3] == "abyss":
    from concurrent.futures import ThreadPoolExecutor
    def one(i):
        for how in (["--cap", "3000000"], ["--acts", "--cap", "300000"]):
            o = subprocess.run([here + "/deep", sys.argv[2], i, "--jobs", "1"] + how, capture_output=True, text=True).stdout
            if re.search(r"\n   [UDLRE]+\n", o) and "BREAKS" not in o: return o
        return ""
    with ThreadPoolExecutor(4) as ex: out = "".join(ex.map(one, [v["id"] for v in lv.read(sys.argv[2])]))
else:
    out = subprocess.run([here + "/sim", "check", sys.argv[2], "--quick", "--cap", "4000000"], capture_output=True, text=True).stdout
sol = dict(re.findall(r"^== (\w+) .*\n   ([UDLRE]+)$", out, re.M))
cases = []
for v in lv.read(sys.argv[2]):
    l = lv.level(v); l["solution"] = " ".join(sol[v["id"]]); cases.append((v["id"], l, sol[v["id"]]))
t = tempfile.mkdtemp(); json.dump([{"level": l, "moves": m} for _, l, m in cases], open(t + "/i.json", "w"))
subprocess.run([sys.argv[1], "--headless", "--path", root, "-s", here + "/play.gd", "--", t + "/i.json", t + "/o.txt"], capture_output=True)
runs = open(t + "/o.txt").read().split("= ")[1:]
for (i, l, m), r in zip(cases, runs):
    ls = r.strip().split("\n")
    inside = 0   # Nano standing inside a belt that stood up (a game oddity): never in a solution
    for k in ls:
        k = k.split()[0]; n = 2 * l["width"] * l["height"]; np = int(k[n:n + 2], 16)
        for q in range(np):
            p = int(k[n + 2 + 4 * q:n + 4 + 4 * q], 16) + 256 * int(k[n + 4 + 4 * q:n + 6 + 4 * q], 16); inside += (int(k[2 * p:2 * p + 2], 16) // 6) in (10, 11, 12, 13, 18)
    ok = ls[-1].endswith("W") and len(ls) == len(m) + 1 and not inside
    print(i, l["name"], len(m), "steps", "WINS IN GAME" if ok else "FAILED")
    if ok: open(f"{root}/levels/campaign/{sys.argv[3]}/{i}.json", "w").write(json.dumps(l, indent="\t") + "\n")
