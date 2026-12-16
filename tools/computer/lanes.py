"""Abstract lane schedule for the Life tile.

Lanes 0..n-1 (x = 2*lane), signals flow down. Lane 0 = B (d, up), lane 2 =
A (S, up), both alive the whole tile. Lanes are cyclic across tiles: a
signal crossing the right edge becomes the right tile's l*, the left edge
the left tile's r*.
"""
from collections import deque

GATES_W = [
    ("w0", "X", "u", "d"), ("x", "A", "u", "d"),
    ("v0", "X", "w0", "S"), ("ws", "A", "w0", "S"), ("y", "X", "x", "ws"),
    ("p", "X", "l0", "r0"), ("k1", "A", "l0", "r0"),
    ("o", "X", "p", "w0"), ("k2", "A", "p", "w0"), ("k", "X", "k1", "k2"),
    ("q1", "X", "l1", "r1"), ("a1", "A", "l1", "r1"),
    ("q2", "X", "x", "k"), ("a2", "A", "x", "k"),
    ("s0", "X", "q1", "q2"), ("t", "X", "a1", "a2"),
    ("m", "A", "s0", "t"), ("h1", "X", "s0", "m"),
    ("os", "A", "o", "S"), ("o3", "X", "o", "S"), ("o2", "X", "o3", "os"),
    ("nx", "A", "h1", "o2"),
]
GATES_T = [
    ("w0", "X", "u", "d"), ("x", "A", "u", "d"),
    ("v0", "X", "w0", "S"), ("ws", "A", "w0", "S"), ("y", "X", "x", "ws"),
    ("p", "X", "l0", "r0"), ("k1", "A", "l0", "r0"),
    ("o", "X", "p", "v0"), ("k2", "A", "p", "v0"), ("k", "X", "k1", "k2"),
    ("q1", "X", "l1", "r1"), ("a1", "A", "l1", "r1"),
    ("q2", "X", "y", "k"), ("a2", "A", "y", "k"),
    ("h0", "X", "q1", "q2"), ("c", "A", "q1", "q2"), ("t", "X", "a1", "a2"), ("h1", "X", "t", "c"),
    ("e", "X", "h0", "h1"), ("z", "X", "o", "h0"), ("ez", "A", "e", "z"), ("f", "X", "e", "ez"),
    ("os", "A", "o", "S"), ("o3", "X", "o", "S"), ("o2", "X", "o3", "os"),
    ("nx", "A", "f", "o2"),
]
GATES_R = [
    ("w0", "X", "u", "d"), ("x", "A", "u", "d"),
    ("v0", "X", "w0", "S"), ("ws", "A", "w0", "S"), ("y", "X", "x", "ws"),
    ("p", "X", "l0", "v0"), ("k1", "A", "l0", "v0"),
    ("o", "X", "p", "r0"), ("k2", "A", "p", "r0"), ("k", "X", "k1", "k2"),
    ("q1", "X", "l1", "y"), ("a1", "A", "l1", "y"),
    ("q2", "X", "r1", "k"), ("a2", "A", "r1", "k"),
    ("h0", "X", "q1", "q2"), ("c", "A", "q1", "q2"), ("t", "X", "a1", "a2"), ("h1", "X", "t", "c"),
    ("e", "X", "h0", "h1"), ("z", "X", "o", "h0"), ("ez", "A", "e", "z"), ("f", "X", "e", "ez"),
    ("os", "A", "o", "S"), ("o3", "X", "o", "S"), ("o2", "X", "o3", "os"),
    ("nx", "A", "f", "o2"),
]
import os as _os
GATES = GATES_R if _os.environ.get("LOGIC") == "R" else GATES_T if _os.environ.get("LOGIC") == "T" else GATES_W
RENAME_R = {"v0": "l0", "y": "l1"}    # crossing the right edge
RENAME_L = {"v0": "r0", "y": "r1"}    # crossing the left edge
FIXED = {0: "d", 2: "S"}             # up lanes


def users(sig, done, exported):
    """Is sig still needed?"""
    if sig in ("S", "d") and False:
        return True
    for g, k, a, b in GATES:
        if g not in done and sig in (a, b):
            return True
    if sig in RENAME_R and (sig + ">R") not in exported:
        return True
    if sig in RENAME_L and (sig + ">L") not in exported:
        return True
    return sig == "nx"


class St:
    def __init__(self, lanes, done, exported):
        self.lanes = tuple(lanes)
        self.done = frozenset(done)
        self.exported = frozenset(exported)

    def key(self):
        return (self.lanes, self.done, self.exported)

    def lost(self, before):
        """A needed signal vanished?"""
        for s in set(before.lanes):
            if s and s not in ("S", "d") and s not in self.lanes and users(s, self.done, self.exported):
                return True
        return False

    def clean(self):
        ln = list(self.lanes)
        for i, s in enumerate(ln):
            if s and i not in FIXED and not users(s, self.done, self.exported):
                ln[i] = None
        return St(ln, self.done, self.exported)


def users_any(st):
    return {s for s in ("d", "S") if users(s, st.done, st.exported)}


def moves(st, n, allow1=False):
    """Yield (op, newstate). Ops: ('copy'|'move', i, dir), ('cross'|'xcopy', i, dir)."""
    L = st.lanes
    if L[1] is None and L[3] is None and "d" in users_any(st):
        ln = list(L); ln[3] = "d"
        yield ("dsrc", 0, 3), St(ln, st.done, st.exported).clean()
    for i in range(n):
        s = L[i]
        if s is None:
            continue
        if s == "d" and i == 0:
            continue
        for dr in (1, -1):
            j = i + dr
            # copy / move (slide) along dead lanes, inside the tile only
            j = i + dr
            while 0 <= j < n and L[j] is None:
                if j not in FIXED and (j != 1 or allow1):
                    for kind in ("copy", "move"):
                        if kind == "move" and i in FIXED:
                            continue
                        ln = list(L); ln[j] = s
                        if kind == "move":
                            ln[i] = None
                        yield (kind, i, j - i), St(ln, st.done, st.exported).clean()
                j += dr
            # cross over lane i+dr into i+2dr (may wrap: renames)
            m, j = i + dr, i + 2 * dr
            mw, jw = m % n, j % n
            if L[mw] is None or L[jw] is not None or jw in FIXED or (jw == 1 and not allow1):
                continue
            ex = set(st.exported)
            sig = s
            if j >= n or m >= n:
                if s not in RENAME_R or (s + ">R") in st.exported:
                    continue
                sig = RENAME_R[s]; ex.add(s + ">R")
            elif j < 0 or m < 0:
                if s not in RENAME_L or (s + ">L") in st.exported:
                    continue
                sig = RENAME_L[s]; ex.add(s + ">L")
            for kind in ("cross", "xcopy"):
                if kind == "cross" and i in FIXED:
                    continue
                ln = list(L); ln[jw] = sig
                if kind == "cross":
                    ln[i] = None
                ns = St(ln, st.done, ex).clean()
                if not ns.lost(st):
                    yield (kind, i, dr), ns


def gate_ready(st, g):
    _, k, a, b = next(x for x in GATES if x[0] == g)
    L = st.lanes
    for i in range(len(L) - 2):
        if L[i + 1] is None and (i + 1) not in FIXED and {L[i], L[i + 2]} == {a, b}:
            return i
    return None


def apply_gate(st, g, i):
    ln = list(st.lanes); ln[i + 1] = g
    return St(ln, st.done | {g}, st.exported).clean()


def bfs(st, n, goal, limit=4, maxnodes=400000):
    """Shortest op list from st to a state where goal(state) is true."""
    if goal(st):
        return [], st
    seen = {st.key()}
    q = deque([(st, [])])
    nodes = 0
    while q:
        s, path = q.popleft()
        if len(path) >= limit:
            continue
        for op, ns in moves(s, n):
            k = ns.key()
            if k in seen:
                continue
            seen.add(k)
            nodes += 1
            if goal(ns):
                return path + [op], ns
            if nodes > maxnodes:
                return None, None
            q.append((ns, path + [op]))
    return None, None


def show(st):
    return " ".join("%-3s" % (s or ".") for s in st.lanes)
