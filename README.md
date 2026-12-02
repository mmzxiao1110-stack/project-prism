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
- Blocks cycle **off → yellow → green → blue → off …** each time you press E. Every free block changes at once.
- Coloured blocks can be pushed, and a row of them pushes together. **Off** blocks are solid: you can't push them or walk through them.
- **Hold blocks** (smaller, with a riveted frame) never move or change. A block touching a hold (up, down, left or right, not diagonally) takes the hold's colour and stops cycling. So does every block chained to it through other blocks. If two holds reach the same block, the nearest one wins.
- A **wild hold** (four colours) freezes attached blocks at whatever colour they had when they arrived.
- A block pushed out of a chain keeps its colour until the next E.
- **Goal:** the coloured blocks on the board must match the GOAL row exactly. Off blocks never count. The NOW row shows what's on the board right now.
- Walls are off blocks chained to an off hold. Because holds work through chains, **any block pushed against a reinforced wall turns off for good**.

## Making levels
Levels live in `scripts/levels.gd` as rows of characters:

```
.  floor          P  player start     -  void (not part of the board)
#  off block      y g b  yellow / green / blue block
O  off hold       Y G B  yellow / green / blue hold     W  wild hold
```

`"goal": "ygb"` means one yellow, one green and one blue block, with nothing else coloured.

Check that every level can be solved (the solver uses the real game rules and prints the shortest solution):

```bash
godot --headless --path . --script res://tools/solve_levels.gd
```

## Layout
- `scripts/level_state.gd`: the rules. Pure logic, used by the game, undo and the solver.
- `scripts/board.gd`: draws the board and animates it.
- `scripts/main.gd`: input, undo history, HUD, win screen, level select and saved progress.
- `assets/blocks/`: block and hold sprites. `assets/ui/`: grid art.
