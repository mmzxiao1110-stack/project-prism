# Project Prism

A colour-cycling block puzzle game with a built-in level editor, made with **Godot 4.7.2**.
Open the folder in Godot and press F5. The game opens straight into the editor.

## The editor
- **Left panel:** your brushes. The player start, a block for each colour (including OFF), a hold for each colour, the wild hold and the eraser. Left-click or drag to paint; right-click or drag to erase.
- **Right panel:**
  - **Colours:** how many colours blocks cycle through, from 1 to 6, with a preview of the cycle.
  - **Goal chain:** the order players must line blocks up in.
  - **Board size:** width 4 to 24, height 3 to 14.
  - **View:** grid on/off and the background preset.
- **Top bar:** level name, **Edit / Play** switch, New, Open, Save, Undo and Redo.
- **Play** (Tab) tests the level with the real rules. Stop (Esc) brings you back to exactly what you built.
- Your work is autosaved, and the last level you had open comes back when you relaunch. Saved levels are listed under **Open**, where you can also copy a level to the clipboard as text or paste one in.
- **Open → Puzzles** lists the puzzles that ship with the game (`levels/`). If a level has a known solution, play mode shows a **Show solution** button that plays it out step by step. Editing a level removes its stored solution, since the solution may no longer work.

### Shortcuts
| Editor | |
| --- | --- |
| P / X / H | Player, eraser, wild hold |
| I | Piston (press again to turn it) |
| 1–7 / Shift+1–7 | Blocks / holds (1 = OFF) |
| [ ] | Previous / next brush |
| Ctrl+Z, Ctrl+Y | Undo, redo |
| Ctrl+S, Ctrl+O, Ctrl+N | Save, open, new |
| Tab | Play / stop |
| G | Grid on / off |

| Playing | |
| --- | --- |
| WASD / Arrows | Move and push |
| E / Space | Shift every free block to its next colour |
| Z | Undo |
| R | Restart (undoable) |
| Esc | Back to the editor |

## Rules
- Blocks cycle **off → colour 1 → … → colour N → off** each time you press E (N = 1 to 6, set per level). Colours come in this order: yellow, green, blue, purple, pink, orange. Every free block changes at once.
- Coloured blocks **and holds** can be pushed, and a row of them pushes together. **Off** blocks are solid.
- **Holds don't change block colours.** They only switch pistons on. A hold reaches out in straight lines, **like a rook in chess**, and grabs blocks of **its own colour**. In each of the 4 directions, the unbroken row of matching blocks starting right next to it is held. A block of another colour isn't held and ends the line. A **wild hold** holds any colour. Blocks keep cycling colour, and a hold **lets go as soon as the block stops matching**, which switches its piston off.
- **Holding is sticky.** A held block stays with its hold for as long as it's in an unbroken line with it. Another hold touching it changes nothing: it can't take the block over, and its line stops there. Only free blocks can be claimed. If two holds reach the same free block at once, the closer one wins.
- A **wild hold** freezes the blocks in its lines at whatever colour they had when they arrived.
- **Pistons** face one fixed direction and have no colour. A piston is active while the hold **directly behind it** is holding at least one block (wild holds work for any colour). An active piston extends its head into the cell in front, pushing whatever is there, including the player. OFF blocks and the board edge stop it. When its hold stops holding, because the block was moved out of its line, it retracts. **Pistons are sticky:** retracting pulls back the unbroken row of blocks, holds and pistons in front of the head. OFF blocks never move, and anything the player has pushed away isn't touching the head any more, so it stays. Pistons can be pushed around, including by their extended head, and the head moves with them.
- **Pushing triggers pistons straight away.** When you push something, pistons react on that same move. Push a block into a hold's line and its piston fires immediately. Anything that piston sets off still waits for the next action. Walking without pushing doesn't advance pistons.
- **E is the clock tick.** Time only passes when you press E. Each tick:
  1. Every block cycles colour.
  2. Holds let go of blocks that stopped matching and grab any that now match.
  3. Pistons react: extend if their hold is holding, retract if not.

  A piston changes on the same E as its hold, and whatever it sets off waits for the next action, so chains fall like dominoes.
- **Goal:** build the goal chain from blocks side by side, reading left to right along a row or top to bottom down a column.
- The edge of the board is a wall.

## Level files
Levels are JSON. The board is stored as two number matrices, one for blocks and one for holds. `-1` means empty; colours are numbered `0` off, `1` yellow, `2` green, `3` blue, `4` purple, `5` pink, `6` orange; `100` is the wild hold.

```json
{
	"name": "My level", "width": 16, "height": 10, "colors": 3,
	"player": [8, 5],
	"goal": [1, 2, 3],
	"blocks": [[ -1,  0,  2, ...], ...],
	"holds":  [[ -1, -1, 100, ...], ...],
	"pistons": [[ -1,  0,  -1, ...], ...]
}
```

In the pistons matrix, a piston's number is its direction: `0` right, `1` left, `2` down, `3` up. Levels made before pistons existed still load.

They're saved in Godot's user folder (`user://levels`). The Open dialog shows the full path.

## Prism Lab (simulations)
`tools/prism_lab/` is a fast C++ copy of the game rules for designing puzzles:

```bash
g++ -O2 -std=c++17 -o prism_lab tools/prism_lab/prism_lab.cpp
```

```bash
./prism_lab solve levels/some-level.json
```

```bash
./prism_lab generate out.json 1 600 10 10 3
```

```bash
./prism_lab improve out.json better.json 2 600 1500000
```

- **solve** finds the optimal solution: the fewest pushes and colour shifts. It prints the keys to press, how many separate decisions the solution needs, and how many board positions it searched.
- **generate** runs a simulated-annealing search that builds random levels with walls (OFF holds braced by OFF blocks on every side, so they can't move). It solves each candidate, mutates the hardest, and keeps going for the given number of seconds. Arguments: output file, seed, seconds, width, height, colours. Difficulty is scored mainly by decisions: one long push of the same block counts once. Using colour shifts and pushing holds earns a bonus.

  Every candidate also gets a **necessity test**: each piece is removed in turn and the level re-solved. If the puzzle is still solvable and no shorter without a piece, that piece is useless and costs heavy score. A final pass strips any that remain, so every piece in a generated puzzle is needed.
- **improve** keeps refining an existing level the same way.

**Logic gates.** `levels/gates/` has AND, OR and NAND gates built from pistons and wild holds, each showing all four input cases. Wild holds keep a signal on while its block is in place. An input is 1 if its block is placed next to the input hold. Open them under **Open → Logic gates**, press Play, then Show solution to tick the clock. `godot --headless --path . --script res://tools/prism_lab/test_gates.gd` checks them against their truth tables.

Two checks keep the lab honest:
- **`tools/prism_lab/fuzz_parity.sh <godot>`** plays random keys on random levels in both the lab and the real game, and compares every board.
- **`godot --headless --path . --script res://tools/prism_lab/verify_solutions.gd`** replays the stored solution of every puzzle in `levels/` through the real game.

## Code
- `scripts/editor.gd`: the editor and play-test UI (main scene).
- `scripts/level_state.gd`: the rules. The board is held as number matrices.
- `scripts/level_data.gd`: creating, resizing, saving and loading levels.
- `scripts/board.gd`: draws and animates the board.
- `scripts/pixel_sky.gd` + `shaders/pixel_sky.gdshader`: the animated background, ported from the Tesella background pack, with its 7 colour presets.
- `scripts/ui_theme.gd`: the editor's look.
- `assets/`: block, hold and UI sprites.
