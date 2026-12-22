"""Random boards and moves through sim and through the game: every board after
every move must match.  python3 crosscheck.py <godot> <n> [seed]"""
import random, subprocess, sys, os, json, tempfile
import lv
godot, n = sys.argv[1], int(sys.argv[2]); random.seed(int(sys.argv[3]) if len(sys.argv) > 3 else 1)
here = os.path.dirname(os.path.abspath(__file__)); cs = []
for i in range(n):
    w, h = random.randint(4, 8), random.randint(3, 6)
    nn = random.choice([1, 2, 2, 3, 4])   # Nanos
    bag = random.choice(["......kkJgsto>>v<^PPo", "....>>>>vv<<^^PPooJkt", "........oo>v<^PPJkkgsPt", "....>v<^>v<^PoooJJ",
                     "....rrbbPP1122ffffffog", "...rbP12fffffJo><t", "....rrbbPP12fffffgs>v",
                     "....rrbbPPWW12RLDURLDUgkoX", "...rbPWRLDURLDUkkJgsXK", "...rrPPWWRLDUKKKKkgtoXb", "..rbPWRLDUffoK>v<tJX", "....rrPPWWRRLLDDUUbgg", "...rbPPWRLDUKK>v<^ooXWJ", "...rrbPPW12RLDUfffok",
                     "....BPBPrrbW1RLDUko", "....SPSPrrbW1RLDUkoX", "....IPIPrrbW1RLDUkoX", "...BSIPPPrrb12Wfo><v", "..BSIPPPXrrbWRLDUKtg", "...SSPPrrbbW1RLf", "...BPPo>>v<^IJtr1f"])
    g = [random.choice(bag) for _ in range(w * h)]
    if random.random() < .4:   # a powered ring of belts
        for y in range(3):
            for x in range(3): g[y * w + x] = [">>v", "^P" "v", "^<<"][y][x] if y < h else "."
    a, b = random.sample(range(w * h), 2); g[a] = "@"
    if random.random() < .7: g[b] = "*"
    for j in random.sample(range(w * h), nn - 1):
        if g[j] not in '@*': g[j] = '@'
    under = []
    for j, c in enumerate(g):
        if c in "oJ12W*@" and random.random() < .5: under.append((j % w, j // w, random.choice("><v^ff")))
    cs.append({"id": str(i), "name": "x", "rows": ["".join(g[y * w:y * w + w]) for y in range(h)], "under": under,
               "moves": "".join(random.choice("UDLREE") for _ in range(25))})
txt = "".join("= %s x\n%s\n%s! %s\n" % (c["id"], "\n".join(c["rows"]), "".join("& %d %d %s\n" % u for u in c["under"]), c["moves"]) for c in cs).replace("! ", "!")
mine = subprocess.run([here + "/sim", "trace"], input=txt, capture_output=True, text=True).stdout.split("\n")
t = tempfile.mkdtemp(); json.dump([{"level": lv.level(c), "moves": c["moves"]} for c in cs], open(t + "/i.json", "w"))
r = subprocess.run([godot, "--headless", "--path", here + "/../../..", "-s", here + "/play.gd", "--", t + "/i.json", t + "/o.txt"], capture_output=True, text=True)
def split(ls, f):
    o = []
    for l in ls:
        if not l: continue
        if f(l): o.append([l.split()[1]])
        else: o[-1].append(l.split()[0])
    return o
A = split(mine, lambda l: " " in l); B = split(open(t + "/o.txt").read().split("\n"), lambda l: l[0] == "=")
bad = q = steps = 0
for c, a, b in zip(cs, A, B):
    if a[-1] == "Q": q += 1; a = a[:-1]; b = b[:len(a)]
    steps += len(a)
    m = next((i for i in range(min(len(a), len(b))) if a[i] != b[i]), None)
    if m is None and len(a) == len(b): continue
    bad += 1
    if bad < 5: print("MISMATCH", c["rows"], c["under"], c["moves"][:m], "\n me  ", a[m or -1], "\n game", b[m or -1])
print("boards", len(A), len(B), "steps", steps, "mismatches", bad, "stopped at the push-onto-Nano case", q)
