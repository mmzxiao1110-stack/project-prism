# Hand-made level tools (maps 2 to 8)

`levels2.txt` holds the 15 map 2 side levels (h01-h15), `levels3.txt` the 30 map 3
levels (r01-r30), `levels4.txt` map 4 (p01-p30), `levels5.txt` map 5 (q01-q30), `levels6.txt`
map 6 (u01-u40), `levels7.txt` map 7 (v01-v40, several Nanos) `levels8.txt` map 8 (w01-w50) and `levels9.txt` map 9 (x01-x23), each drawn around one idea (the `|` line under its name).

- `sim.cpp`: the rules for maps 1-7 in C++ (every campaign block, any number of Nanos): shortest solution, how many different
  push sets solve it, and whether each piece (and each Nano) is needed.
  `g++ -O2 -std=c++17 -o sim sim.cpp && ./sim check levels3.txt [id] [--show]`
- `deep.cpp`: the same rules, for long levels: 4 threads and far less memory. `--full` says how much of the level is lost
  ground (states you can't win from), `--pieces` tries it without each piece, `--acts` finds the fewest pushes instead of the fewest keys.
- `feel.cpp`: how hard a level is to find your way through (a straight push counts as one decision), and which parts never do their own
  job. `--vary` tries pieces in the slots a drawing leaves open (`: x y ABC`), `--trim` takes out everything a level doesn't need.
- `tune.cpp`: starts from a drawn level and nudges pieces and doorways to make it longer, keeping the walls close to the
  drawing and no fuller than needed. Map 8 went through it after being drawn.
- `mk.sh` builds all three.
- `show1.sh <set.txt>`: checks a whole set, 4 levels at a time.
- `fixj.py <set.txt>`: locks every loose wall with a black junction (write `#` for a wall that must stay loose).
- `sum.py <set.txt>`: after `show1.sh`, one line per level.
- `mapgen.py`: writes a map's nodes and roads, and checks them.
- `crosscheck.py <godot> <n> [seed]`: random boards through `sim` and the game; must print 0 mismatches.
- `build.py <godot> <set.txt> <map>`: writes the level files, only if the solution wins in the game.

"still solvable with P / r / belts as box" means that piece only makes the level
harder or does two jobs at once (one push both cuts the wire and starts the belt).
