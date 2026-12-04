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
| P / X / H / N / B / D / K / O | Player, eraser, wild hold, lamp, black block, diode, gauge, prism |
| Q / E | Rotate the selection, the piston brush, or the piston under the mouse (anticlockwise / clockwise) |
| Mouse wheel / middle-drag | Zoom / pan (edit and play) |
| F | Fit the view to the board |
| I | Piston tool |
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

**Free roam.** Turn on *Free roam (no edges)* in the Rules card and the board has no edges. Paint anywhere and the level grows to fit. In play, the board grows whenever anything gets near its edge, so you, pistons and pushed blocks can travel forever. Free-roam levels save an `"infinite": true` flag and an `"origin"`, the world position of the top-left cell.

## Rules
- Coloured blocks cycle **colour 1 → … → colour N → colour 1** each time you press E (N = 1 to 6, set per level). Colours come in this order: **red, blue, yellow, green, purple, orange**.
- **Grey blocks** never change colour and are **glue**: they stick to everything except black blocks (and lamps, unless the level's *Lamps stick to grey* rule is on). No hold reacts to them and nothing locks them in place.
- **Black blocks** never change colour and stick **only to other black blocks**. A black blob (every black block joined through black blocks) touching a **black hold** or a **wild hold** becomes bedrock and can't move, until the hold is moved away. A black block touching a black hold also counts as held, so it switches that hold's pistons on. Wild holds lock black blocks but never switch on for them.
- **You ignore stickiness**: you push the piece in front of you on its own, plus any pieces lined up straight ahead of it, even if other pieces are stuck to it. You never pull anything.
- **Holds don't change block colours.** They only switch pistons on. A hold reaches out in straight lines, **like a rook in chess**: in each of the 4 directions, the unbroken row of blocks it takes, starting right next to it, is held. Coloured holds take their own colour, **wild holds** take any colour, and the **black hold** takes only black blocks. Nothing holds grey blocks or lamps. Blocks keep cycling colour, and a hold **lets go as soon as the block stops matching**.
- **Hold wires:** holds that touch (up, down, left or right), of any colours and in any shape, form one wire. While any hold in a wire is holding a block, **every piston whose back touches the wire** is on. Stack a red and a blue hold behind a piston and either colour switches it on; run a wire round corners to reach further; drive several pistons from one wire.
- **Diodes** pass a hold wire's signal **one way**, in the same tick. A diode's back is its input and its front is its output: while the piece at its back is on (a hold in an on wire, or a diode pointing into it), the wire at its front turns on too, and so does a piston straight in front of it. Nothing flows backwards, and its two sides connect to nothing, so wires can run past it. Diodes chain (→→→) and hold nothing. The tile is tinted a little darker than the colour of the hold feeding it (brighter while on), with a grey arrow. Push them like holds; rotate with Q / E.
- **Gauges** compare numbers. A wire's **strength** is how many blocks its holds are holding in total (each block counted once). A gauge reads the wire at its **back** (A) and the wires at its two **sides** added together (B); a wire touching both sides counts once. While **A is strictly more than B**, it turns on whatever is at its front, exactly like a diode: a wire, a diode pointing onwards, or a piston straight ahead. It also **passes its number forward**: the wire at its front is at least A strong, so gauges chain (a gauge with nothing at its sides works like a diode that carries the number). Diodes pass on/off but no number: a wire switched on only through a diode has strength 0. Gauges are grey (brighter while on), hold nothing, push like holds and rotate with Q / E (key K).
- **On and off look:** a coloured block is drawn a little darker while no hold is holding it, and a hold is drawn a little darker while its wire is off.
- **Stickiness:** grey sticks to almost everything, black only to black, coloured blocks to the same colour. Holds stick to nothing except grey, and a wild hold also sticks to a piston's front face. A piston's sticky side is its **front face** (in front of the head when it's extended): a coloured block, lamp or another piston there sticks to it. That makes arm pistons. Two pistons facing each other head to head never stick.
- **Lamps (null blocks)** never change colour, and stop the blocks touching them from changing too. When you press E, every same-colour blob touching a lamp keeps its colour: the blob is everything joined to that block through blocks of the **same** colour (up, down, left or right). A different colour, grey, black, holds and pistons all stop the blob, so a red blob touching a frozen blue blob still changes. A lamp glows bright cream while it's freezing something and is dark cream otherwise. The player and pistons can push lamps. Lamps stick only to a piston's front face, and to grey blocks while the level's **Lamps stick to grey** rule is on. Holds never hold lamps.
- **Pistons** face one fixed direction and have no colour. A piston is on while the hold wire touching its back is holding something. An active piston extends its head into the cell in front and **pushes the sticky group** in front of it one cell, plus anything in the way, shoving the player along too. Locked black blocks and the board edge stop it. **Head to head:** two pistons firing against each other in the same tick cancel out. If the group a piston would push contains another piston that faces back against it and is extending at the same moment (at any height), neither moves. A piston that is standing still gets pushed like anything else, from any side, by pistons and by the player. When its wire stops holding, it retracts. **Pistons are sticky:** retracting pulls the sticky group touching the front of the head back with it (the piece right in front always comes back). Pistons can be pushed around, including by their extended head, and the head moves with them.
- **Pistons react instantly.** After every move and every E, pistons settle immediately, all within that one action. They work in rounds until nothing changes: each round, every piston checks its hold (extend if it's holding, retract if not), then they move in reading order. A whole chain of pistons resolves in one action. The animation staggers each round by 0.1 s, so chains look like falling dominoes.
- **E** cycles every block's colour. Holds then let go of blocks that stopped matching and grab any that now match, and pistons settle.
- **Goal: light the Prism.** The Prism is a square glass beacon. It lights up (rainbow, glowing, with a beam of light going up) while a **hold** touching it is on: its wire is holding something, or is fed by a diode or gauge. Diodes and gauges pointing straight at a prism don't light it; only holds do. A level with prisms is won when **every** prism is lit. Prisms don't carry signals between wires, hold nothing, and push like holds (key O). Levels without a prism still use the older goal chain: blocks side by side in the goal's colour order, along a row or down a column.
- The edge of the board is a wall.

## Level files
Levels are JSON. The board is stored as two number matrices, one for blocks and one for holds. `-1` means empty; colours are numbered `0` grey, `1` red, `2` blue, `3` yellow, `4` green, `5` purple, `6` orange, `7` lamp, `8` black. Holds use the same numbers, with `0` the black hold, `100` the wild hold and `200`–`203` diodes and `210`–`213` gauges, facing right, left, down and up, and `300` is the Prism.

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

**Logic gates.** `levels/gates/` has AND, OR and NAND gates built from pistons and wild holds, each showing all four input cases. Wild holds keep a signal on while its block is in place, and the gates settle the moment the level loads. An input is 1 if its block is placed next to the input hold. Open them under **Open → Logic gates**, press Play, then Show solution to tick the clock. `godot --headless --path . --script res://tools/prism_lab/test_gates.gd` checks them against their truth tables.

**Pre-simulation check.** `tools/prism_lab/bench_rules.gd` times the game rules on a folder of random levels and records the whole board after every step. Run it before and after changing `level_state.gd`; the two recordings must be identical, so a speed-up can't change any rule.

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
