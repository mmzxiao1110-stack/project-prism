# Hand-made level tools (maps 2 and 3)

`levels2.txt` holds the 15 map 2 side levels (h01-h15), `levels3.txt` the 30 map 3
levels (r01-r30), each drawn around one idea (the `|` line under its name).

- `sim.cpp`: the rules for maps 1-3 in C++: shortest solution, how many different
  push sets solve it, and whether each piece is needed.
  `g++ -O2 -std=c++17 -o sim sim.cpp && ./sim check levels3.txt [id] [--show]`
- `show1.sh <set.txt>`: checks a whole set, 4 levels at a time.
- `crosscheck.py <godot> <n> [seed]`: random boards through `sim` and the game; must print 0 mismatches.
- `build.py <godot> <set.txt> <map>`: writes the level files, only if the solution wins in the game.

"still solvable with P / r / belts as box" means that piece only makes the level
harder or does two jobs at once (one push both cuts the wire and starts the belt).
