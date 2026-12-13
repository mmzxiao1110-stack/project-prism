"""Random boards and moves through m1sim and through the game (batch.gd);
prints every mismatch.  python3 crosscheck.py <godot> tools/level_forge/batch.gd <n> [seed]"""
import random, subprocess, sys, os, tempfile
sys.path.insert(0, os.path.dirname(__file__))
import m1sim
godot, batch, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
random.seed(int(sys.argv[4]) if len(sys.argv) > 4 else 1)
cases = []
for _ in range(n):
    w, h = random.randint(4, 7), random.randint(3, 6)
    g = [random.choice("......kkJgggssst*" if random.random() < .5 else "........kgsgst") for _ in range(w * h)]
    g[random.randrange(w * h)] = "@"
    rows = ["".join(g[y * w:(y + 1) * w]) for y in range(h)]
    moves = [random.choice("UDLR") for _ in range(12)]
    cases.append((rows, moves))
tmp = tempfile.mkdtemp()
fi, fo = os.path.join(tmp, "in.txt"), os.path.join(tmp, "out.txt")
open(fi, "w").write("\n".join("|".join(r) + ";" + " ".join(m) for r, m in cases) + "\n")
subprocess.run([godot, "--headless", "--path", "/home/user/project-prism", "-s", batch, "--", fi, fo],
               capture_output=True)
got = open(fo).read().split("\n")
bad = 0
for (rows, moves), line in zip(cases, got):
    b = m1sim.Board(rows)
    exp = line.split(";")
    for i, m in enumerate(moves):
        if b.p is None:
            break
        r = b.move(m)
        mine = "|".join(b.rows()) + "|" + ("W" if r == "win" else "")
        if r == "win":
            break
        if mine.rstrip("|") != exp[i].rstrip("|").rstrip("W").rstrip("|") or exp[i].endswith("W"):
            bad += 1
            if bad <= 6:
                print("MISMATCH start", "|".join(rows), "moves", " ".join(moves[:i + 1]))
                print("  sim ", mine)
                print("  game", exp[i])
            break
print("cases", n, "mismatches", bad)
