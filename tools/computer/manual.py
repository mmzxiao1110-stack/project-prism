"""Hand placement of the Life tile's gates (36 x 38 tile)."""
import copy, sys
import life
from life import AND, XOR, BUF, OR
import place


def gates(t):
    # left: x = u & d (xb up to the y head, x on), w0 = u ^ d
    AND(t, (9, 20), "v", "u3", "d3", "xb", "x")
    XOR(t, (13, 20), "v", "u3", "d3", "w0")
    # top: l1 & r1, parity, w0 & S
    AND(t, (14, 13), "v", "s2", "m2", None, "z9")
    t.P((18, 12), "e"); t.R((17, 12), W="m2"); t.R((19, 12), E="x"); t.R((18, 13), S="s2")
    AND(t, (24, 10), "h", "w0", "Sa", "ws", None)
    # middle
    AND(t, (17, 22), "v", "x", "k", None, "z10")
    OR(t, (18, 17), "z9", "z10", "bad")
    BUF(t, (18, 19), "N", "bad", "nb", invert=(17, 19))
    XOR(t, (22, 13), "v", "e", "k", "f")
    OR(t, (22, 24), "o", "Sb", "o2")
    AND(t, (23, 19), "h", "f", "o2", "g", None)
    AND(t, (23, 16), "h", "nb", "g", "nx", None)
    # bottom: o, k
    XOR(t, (12, 30), "h", "l3", "r", "p")
    AND(t, (16, 31), "h", "l3", "r", "k1", None)
    XOR(t, (17, 27), "h", "p", "w0", "o")
    AND(t, (22, 28), "v", "w0", "p", "k2", None)
    OR(t, (13, 25), "k1", "k2", "k")


def build():
    t = place.base_tile()
    gates(t)
    t.keep -= place.KEEP0
    return t


def colours(t, seed=0):
    import random
    rng = random.Random(seed)
    nets = {t.b(n) for n in t.pin.values()} | {t.b(n) for ns in t.feeds.values() for n in ns} \
        | {t.b(n) for n in t.wire.values()}
    t.col = {n: rng.randrange(2) for n in nets}
    t.col["K"] = 0


def route(t, rr=6, verbose=True):
    nets = {t.b(n) for n in t.pin.values()} | {t.b(n) for ns in t.feeds.values() for n in ns}
    first = [n for n in place.FIRST if n in nets]

    def span(n):
        cs = [c for c, m in t.pin.items() if m == n] + [c for c, ns in t.feeds.items() if n in ns]
        xs = [c[0] for c in cs]; ys = [c[1] for c in cs]
        return (max(xs) - min(xs) + max(ys) - min(ys)) if cs else 0
    order = first + sorted(nets - set(first), key=lambda n: -span(n))
    best = None
    for it in range(rr):
        u = copy.deepcopy(t)
        failed = []
        for n in order:
            try:
                u.route(n)
            except ValueError as e:
                failed.append((n, str(e)))
        if best is None or len(failed) < len(best[1]):
            best = (u, failed)
        if not failed:
            break
        fn = [n for n, _ in failed]
        order = first + fn + [n for n in order if n not in fn and n not in first]
    return best


if __name__ == "__main__":
    t = build()
    errs = life.validate(t)
    print("\n".join(errs) or "placement ok")
    best = None
    for seed in range(int(sys.argv[1]) if len(sys.argv) > 1 else 5):
        colours(t, seed)
        u, failed = route(t)
        print("seed", seed, "failed", [n for n, _ in failed], "crossings", len(u.crossings))
        if best is None or len(failed) < len(best[1]):
            best = (u, failed)
    for n, e in best[1]:
        print("  ", e)
    life.show(best[0])
