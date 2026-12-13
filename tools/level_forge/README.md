# Level forge (map 1)

Tools for making ONE map-1 level at a time to a high bar, the way Baba Is You's
levels were made: design the level backwards from its single aha by hand, then
let the tools prove it.

Map-1 pieces only: Nano `@`, prism `*`, black `k`, black junction `J`,
grey `g`, green slime `s`, teleport `t` (`#` = bedrock black in templates).

- `m1sim.py`: the map-1 rules in Python (about 200x faster than the game), for
  searching. Cross-checked against the game by `crosscheck.py` (thousands of
  random boards and moves, 0 mismatches).
- `check.py <level.txt>`: the quality bar. Shortest solution (in pushes),
  how many different push sets solve it (one main solution = 1; the same
  pushes in another order count once), and the ablations: every grey / slime
  blob and teleport swapped for plain boxes, for black, and for the other
  glue must make the level unsolvable (so each is used for its own ability,
  not as a push box), and every loose black block must move (one that never
  moves should be bedrock). `--show` prints the solution push by push,
  `--why` shows how an ablated version is solved.
- `forge.gd <level.txt> [out.json] [name]`: the same checks with the game's own
  rules (LevelState), and writes the level file with its solution.

What we learned: random or annealed placement never finds deep levels here
(a player push shoves a whole line, so open rooms are always easy). Depth
comes from a designed idea; the tools check it.
