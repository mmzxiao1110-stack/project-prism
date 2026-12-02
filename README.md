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

### Shortcuts
| Editor | |
| --- | --- |
| P / X / H | Player, eraser, wild hold |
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
- A **hold** never changes colour. It reaches out in straight lines, **like a rook in chess**: in each of the 4 directions, the unbroken row of blocks starting right next to it takes the hold's colour and stops cycling. Lines never turn corners. If two holds reach the same block, the closer one wins.
- A **wild hold** freezes the blocks in its lines at whatever colour they had when they arrived.
- A block pushed out of a hold's line keeps its colour until the next E.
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
	"holds":  [[ -1, -1, 100, ...], ...]
}
```

They're saved in Godot's user folder (`user://levels`). The Open dialog shows the full path.

## Code
- `scripts/editor.gd`: the editor and play-test UI (main scene).
- `scripts/level_state.gd`: the rules. The board is held as number matrices.
- `scripts/level_data.gd`: creating, resizing, saving and loading levels.
- `scripts/board.gd`: draws and animates the board.
- `scripts/pixel_sky.gd` + `shaders/pixel_sky.gdshader`: the animated background, ported from the Tesella background pack, with its 7 colour presets.
- `scripts/ui_theme.gd`: the editor's look.
- `assets/`: block, hold and UI sprites.
