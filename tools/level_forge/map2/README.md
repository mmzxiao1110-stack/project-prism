# Map 2 level tools

`levels.txt` holds the 15 hand-made side levels (h01-h15), each drawn around one idea.

- `m2.cpp`: map-2 rules (belts, power, small blocks, plus map 1's pieces) in C++: shortest
  solution, how many different push sets solve it, and whether each piece is needed.
  `g++ -O2 -std=c++17 -o m2 m2.cpp && ./m2 check levels.txt [id] [--show]`
- `crosscheck.py <godot> <n> [seed]`: random boards through `m2` and the game; must print 0 mismatches.
- `build.py <godot>`: writes the level files, only if the solution wins in the game.

"still solvable with P / belts as box" on a level whose gate IS that battery and belt is
expected (h04, h05, h08, h10): the running belt is the obstacle there.
