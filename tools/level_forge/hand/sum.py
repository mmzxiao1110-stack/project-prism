"""One line per level from /tmp/sim_<id>.txt (after show1.sh): what to look at.
python3 sum.py <set.txt>"""
import re, sys
for l in open(sys.argv[1]):
    if not l.startswith("= "): continue
    i = l.split()[1]; o = open("/tmp/sim_%s.txt" % i).read()
    m = re.search(r"(\d+) actions \((\d+) E\), (\d+) steps, (\d+) push sets", o)
    if not m: print(i.ljust(8), "NO SOLUTION" if "NO SOL" in o else "TIMEOUT/BIG"); continue
    path = o.split("\n")[1].strip() if "\n" in o else ""
    easy = []
    for n, big, what, v in re.findall(r"still solvable \((-?\d+)( big)?\) with (.+?)(?: as (box|black|junction))?:", o):
        if v in ("black", "junction") or big or n == "-1": continue
        if what[0] in "goktsn*" and v: continue
        easy.append(what.replace(" at ", "@") + "=" + n)
    print(i.ljust(8), "act %s E %s steps %s ways %s" % m.groups(), path[:60], "| removable:" if easy else "", " ".join(easy), "| LOOSE" if "loose" in o else "")
