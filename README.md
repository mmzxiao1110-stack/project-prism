# Project Prism

A colour-cycling block puzzle in the style of Baba Is You. Built with **Godot 4.7.2**.
Open the folder in Godot and press F5 to play.

## Controls
| Key | Action |
| --- | --- |
| WASD / Arrow keys | Move (and push blocks) |
| E / Space | Shift every free block to its next colour |
| Z / Backspace | Undo (hold to repeat). There's also a button. |
| R | Restart. You can undo a restart. |
| Esc | Level select |
| Enter | Next level (after solving) |

## Rules
- Every level fills the whole screen with grid, and the edge of the screen is the border.
- Blocks cycle **off → yellow → green → blue → off …** each time you press E. Every free block changes at once.
- Coloured blocks can be pushed, and a row of them pushes together. **Off** blocks are solid: you can't push them or walk through them.
- **Hold blocks** (smaller, with a riveted frame) never move or change. A hold reaches out in straight lines, **like a rook in chess**: in each of the 4 directions, the unbroken row of blocks starting right next to it takes the hold's colour and stops cycling. Lines never turn corners. If two holds reach the same block, the nearest one wins.
- A **wild hold** (four colours) freezes the blocks in its lines at whatever colour they had when they arrived.
- A block pushed out of a hold's line keeps its colour until the next E.
- **Goal:** the GOAL chain at the top of the screen must be built on the board: blocks side by side, reading left to right along a row or top to bottom down a column.
- **Walls** are off blocks lined up with an off hold (put the hold at the end, or in the middle for a T). Blocks can touch walls freely, but a block pushed onto the end of a wall's line becomes part of the wall.

## Making levels
Levels live in `scripts/levels.gd`. Each one is a 16 × 10 grid of characters:

```
.  floor          P  player start     -  void (not part of the board)
#  off block      y g b  yellow / green / blue block
O  off hold       Y G B  yellow / green / blue hold     W  wild hold
```

`"goal": "ygb"` means a yellow, green and blue block in that order. `"solution"` is a known solution (`U D L R` = move, `E` = interact).

Inside the game the board is stored as number matrices (`scripts/level_state.gd`). Each grid cell has a hidden number per layer: floor or void, hold colour, block colour, block id and lock state.

Check that every level still works. This replays each stored solution through the real game rules, and searches for a solution when none is stored:

```bash
godot --headless --path . --script res://tools/solve_levels.gd
```

## Layout
- `scripts/level_state.gd`: the rules. Pure logic, used by the game, undo and the solver.
- `scripts/board.gd`: draws the board and animates it.
- `scripts/main.gd`: input, undo history, HUD, win screen, level select and saved progress.
- `shaders/dream_waves.gdshader`: the slow animated background.
- `assets/blocks/`: block and hold sprites. `assets/ui/`: grid art.
