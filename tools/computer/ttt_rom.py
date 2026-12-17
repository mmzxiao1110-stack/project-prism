"""Tic-tac-toe that can't be beaten: the machine (O) answers the player (X,
who moves first) with perfect play. The whole game is one ROM keyed by the
board (X bits and O bits of the 9 squares, square k = 3 * row + col):

  player to move   READY, plus E<k> for every empty square
  machine to move  O<k>: where the machine plays (and WIN if that move wins)
  board full       DRAW
  machine has won  WIN

Every row also lights the display: DX<k> / DO<k> = an X / O on square k.
Game over (DRAW or WIN) has no READY, so the player can't move any more.

Only boards reachable when the machine plays this exact strategy get a row.
"""
from functools import lru_cache

LINES = [(0, 1, 2), (3, 4, 5), (6, 7, 8), (0, 3, 6), (1, 4, 7), (2, 5, 8), (0, 4, 8), (2, 4, 6)]
PREF = [4, 0, 2, 6, 8, 1, 3, 5, 7]       # ties: centre, corners, sides
OUTS = ["O%d" % k for k in range(9)] + ["E%d" % k for k in range(9)] + ["READY", "WIN", "DRAW"] + \
    ["DX%d" % k for k in range(9)] + ["DO%d" % k for k in range(9)]


def winner(b):
    for a, c, d in LINES:
        if b[a] != "." and b[a] == b[c] == b[d]:
            return b[a]
    return None


def put(b, i, p):
    return b[:i] + p + b[i + 1:]


@lru_cache(None)
def value(b, turn):
    """+1 the machine wins, 0 draw, -1 the player wins (both play perfectly)."""
    w = winner(b)
    if w:
        return 1 if w == "O" else -1
    if "." not in b:
        return 0
    vs = [value(put(b, i, turn), "O" if turn == "X" else "X") for i in range(9) if b[i] == "."]
    return max(vs) if turn == "O" else min(vs)


def machine_move(b):
    """Win at once if it can, else the best value (ties broken by PREF)."""
    moves = [i for i in PREF if b[i] == "."]
    for i in moves:
        if winner(put(b, i, "O")) == "O":
            return i
    return max(moves, key=lambda i: (value(put(b, i, "O"), "X"), -PREF.index(i)))


def tree():
    """{board: kind} for every reachable board; kind is 'X' (player to move),
    ('O', k) (machine plays k), 'WIN' or 'DRAW'. Also the worst result."""
    out, worst = {}, [1]

    def human(b):
        out[b] = "X"
        for i in range(9):
            if b[i] != ".":
                continue
            b2 = put(b, i, "X")
            if winner(b2) == "X":
                worst[0] = -1
                out[b2] = "LOSS"
                continue
            if "." not in b2:
                out[b2] = "DRAW"
                worst[0] = min(worst[0], 0)
                continue
            m = machine_move(b2)
            out[b2] = ("O", m)
            b3 = put(b2, m, "O")
            if winner(b3) == "O":
                out[b3] = "WIN"
            else:
                human(b3)
    human("." * 9)
    return out, worst[0]


def rom(lit_of):
    """lit_of[('X'|'O', k)] = literal index. Returns (rows_bits, rom, nlits)."""
    states, worst = tree()
    assert worst >= 0, "the machine can lose"
    nl = max(lit_of.values()) + 1
    rows, data = [], []
    for b, kind in sorted(states.items()):
        bits = [0] * nl
        for k in range(9):
            if b[k] != ".":
                bits[lit_of[b[k], k]] = 1
        out = [0] * len(OUTS)
        if kind == "X":
            out[OUTS.index("READY")] = 1
            for k in range(9):
                if b[k] == ".":
                    out[OUTS.index("E%d" % k)] = 1
        elif kind in ("DRAW", "WIN"):
            out[OUTS.index(kind)] = 1
        else:
            out[OUTS.index("O%d" % kind[1])] = 1
        for k in range(9):
            if b[k] != ".":
                out[OUTS.index("D%s%d" % (b[k], k))] = 1
        rows.append(bits)
        data.append(out)
    return rows, data, nl


if __name__ == "__main__":
    s, worst = tree()
    from collections import Counter
    print(Counter(k if isinstance(k, str) else "O" for k in s.values()), "worst", worst)
