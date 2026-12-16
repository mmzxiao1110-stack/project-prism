N = 16
INIT = {0: "d", 2: "S", 5: "u"}
STAGE1 = [('dsrc', 0, 3), ('gate', 'x', 3), ('cross', 4, 1), ('gate', 'w0', 3), ('gate', 'ws', 2),
          ('cross', 3, 1), ('move', 6, 1), ('gate', 'y', 5), ('gate', 'v0', 2)]
EXPORT = [
    ("xcopy", 3, -1), ("cross", 1, -1),          # v0 -> r0 at 15
    ("move", 15, -4),                             # r0 to 11
    ("move", 3, 1),                               # v0 to 4
    ("copy", 6, -1), ("cross", 5, -1),            # y copy to 3 across v0
    ("cross", 3, -1), ("cross", 1, -1),           # y -> r1 at 15
    ("move", 15, -2),                             # r1 to 13
    ("move", 6, 2), ("move", 4, 2),               # y to 8, v0 to 6
    ("copy", 6, 1), ("cross", 7, 1), ("move", 9, 1), ("cross", 10, 1), ("cross", 12, 1), ("move", 14, 1),
    ("cross", 15, 1), ("cross", 1, 1), ("move", 3, 1),          # l0 at 4
    ("copy", 8, 2), ("cross", 10, 1), ("cross", 12, 1), ("move", 14, 1),
    ("cross", 15, 1), ("cross", 1, 1),                          # l1 at 3
]
STAGE2 = [('gate', 'p', 4), ('cross', 5, 1), ('gate', 'k1', 4), ('copy', 3, 1), ('cross', 4, 1), ('cross', 7, 1), ('gate', 'q1', 6), ('move', 5, -1), ('cross', 7, -1), ('gate', 'a1', 6), ('gate', 'o', 9), ('cross', 10, 1), ('gate', 'k2', 9), ('cross', 4, 1), ('cross', 6, 1), ('gate', 'k', 8), ('cross', 13, -1), ('gate', 'q2', 9), ('cross', 10, -1), ('gate', 'a2', 9), ('copy', 5, 1), ('cross', 7, 1), ('gate', 'h0', 6), ('move', 5, -1), ('cross', 7, -1), ('gate', 'c', 6), ('move', 9, -1), ('gate', 't', 8), ('gate', 'h1', 7), ('copy', 5, 1), ('gate', 'e', 6), ('cross', 6, 1), ('copy', 8, 2), ('gate', 'z', 10), ('copy', 7, 2), ('gate', 'ez', 9), ('move', 9, -1), ('gate', 'f', 8), ('copy', 2, 6), ('cross', 8, 1), ('gate', 'os', 10), ('cross', 11, 1), ('gate', 'o3', 10), ('gate', 'o2', 11), ('copy', 9, 1), ('gate', 'nx', 10)]
PROG = STAGE1 + EXPORT + STAGE2
