# Project Prism

A dreamy, colour-cycling block puzzle game with a built-in level editor, made with **Godot 4.7.2**.
Open the folder in Godot and press F5: it opens on the **main menu**: a big **Play** button (the campaign maps), then **Settings** (volume, fullscreen), **Editor** (the level editor, with every developer tool including the map creator) and **Community** (levels made by players).

## The game
- **Main menu:** Play, Settings, Editor, Community, Quit. The editor's **◂ Menu** button (top left) comes back here.
- **Community levels:** levels players made, beat and published. Beat your level in the editor's Play mode, then press **Publish to Community** on the *Solved!* screen (like Geometry Dash, you can only publish a level you've beaten; your moves are saved with it as its solution). For now they're stored on this computer (`user://community`, plus any shipped in `levels/community`); **Paste level** adds a level someone shared as JSON text. An online server comes later (`scripts/community.gd`).
- **Title screen → map → levels.** Each map is a little world you walk around, like Baba Is You: levels are small prisms joined by paths, and a level opens once a level linked to it is solved. Solved levels glow. A gate leads on to the next map once enough of this one is solved.
- **No on-screen UI.** A level shows only its name for its first few seconds. **Esc** opens the menu (resume, restart, back to the map, title).
- **Goal:** reach the Prism and step onto it. It's always lit, a rainbow beacon; every puzzle is about moving it (with pistons) or clearing a way to it. It flares bright as you step in and bursts into bubbles, then the tide carries you back to the map.
- Moves between screens use a slow, wavy "tide" with bubbles and starlight, and each map has its own animated background.
- Progress is saved in `user://progress.cfg`.

| Playing | |
| --- | --- |
| WASD / Arrows | Walk and push (on the map: walk the paths) |
| E / Space | Shift every free block to its next colour (on the map: enter a level) |
| Z | Undo |
| R | Restart |
| Esc | Menu |

### The campaign
Every level has **one Prism**, **exactly one solution** (the order of independent moves doesn't count as a different solution; walking never does) and **every piece is essential**: remove any one piece and the level can't be solved, gets a second solution, or is solved differently. All of this is checked by the solver (see *Prism Lab*). Puzzles only use two colours, red and blue.

Maps and their layouts live in `levels/campaign/maps.json`, made with the **map creator** (below). The old generated levels were removed; their JSON is kept in `levels/saved-levels.txt`.

On a map you're the slime. Levels are squares joined by white roads (dotted or dashed, per map). You always travel a whole road at once, from one stop to the next, so you never stop halfway. A level opens once a road joins it to the start or to a solved level, and the end opens the same way and leads on to the next map.

### The map creator
Press **Maps** in the editor's top bar.
- **Tools** (left, a full-height sidebar like vertical browser tabs): the player start, the prism, **Blocks** (grey, red, blue, power, null, black), **Junctions** (the editor's name for holds: black, red, blue, wild), **Devices** (the kill block and the piston), and **Edit** (select and eraser). Left-click or drag to paint; right-click or drag to erase. The arrow button at the top moves the tools to **one row along the bottom** (and back); the editor remembers where.
- **Map** card: name, subtitle, background, road style (**Dotted / Dashed**) and whether names show.
- **Selected** card: the stop's name, which of your saved levels the square opens (Edit this level opens it in the level editor), and for an end, which map it leads to.
- **Level order** card: the squares' numbers; ↑ ↓ reorder them.
- **Test** (Tab): walk the map as the slime with the real unlock rules (or *All stops open*). E on a square plays its level and brings you back to the map; winning marks it solved.
- Top bar: switch, add, delete and reorder maps, Undo / Redo (Ctrl+Z / Y) and **Save** (Ctrl+S). Maps also **save themselves** a second after every change, when you leave Maps and when you quit, with a copy in your user folder (`user://maps.json`) so nothing is lost even in an exported build. Saving copies each chosen level into `levels/campaign/<map id>/` so the game ships with it; save the map again after changing a level to update the copy.

## The editor
- **Tools** (left), in sections: **Level blocks** (player start, prism), **N-blocks** (grey, black, red, blue), **Function blocks** (power, null, sensor, teleport), **Z-blocks** (green, purple, kill block, conveyor belt: only the player, items and junctions overlap them; and the piston), **Junctions**, **Edit** (select, eraser) and **Experimental** (spike, doors, ball, key, coin). Every block is drawn on a 12 × 12 grid (junctions and the prism excepted). Left-click or drag to paint; right-click or drag to erase. The arrow button moves the bar to **one row along the bottom** (and back); it scrolls when it doesn't fit.
- **Board** (top bar) opens the board settings: width 4 to 24, height 3 to 14, **Free roam**, the grid and the background preset. With the grid off, the board sits on frosted glass (not in free roam).
- **Top bar:** level name, **Edit / Play** switch, New, Open, Save, Undo and Redo.
- **Play** (Tab) tests the level with the real rules. All the UI hides and the level is framed like the real game: the longer side has exactly 2 empty cells to the screen edge, and you can't pan or zoom. Esc brings you back to exactly what you built.
- Your work is autosaved, and the last level you had open comes back when you relaunch.
- **Open** shows your levels in **folders**: make folders (and folders inside folders), rename or delete them, move a level to another folder with *Move to…*, and *Save here* to save into the folder you're looking at. **Save** (Ctrl+S) saves into the folder the level came from.
- **Keys** (top bar) lists every shortcut. **Copy JSON** (top bar) copies the level as JSON text; **Export JSON** saves it as a `.json` file anywhere on your computer. *Paste level* in Open loads JSON from the clipboard.
- **Open → Puzzles** lists the puzzles that ship with the game (`levels/`). If a level has a known solution, play mode shows a **Show solution** button that plays it out step by step. Editing a level removes its stored solution, since the solution may no longer work.

### Shortcuts
| Editor | |
| --- | --- |
| P / X / H / N / M / B / O | Player, eraser, wild hold, power block, null block, black block, prism |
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

| Playing (in the editor) | |
| --- | --- |
| WASD / Arrows | Move and push |
| E / Space | Shift every free block to its next colour |
| Z | Undo |
| R | Restart (undoable) |
| Esc | Back to the editor |

The editor is where the app starts. Its **Game** button is hidden while the game menu is off.

**Free roam.** Turn on *Free roam* in the Board card and the board has no edges. Paint anywhere and the level grows to fit. In play, the board grows whenever anything gets near its edge, so you, pistons and pushed blocks can travel forever. Free-roam levels save an `"infinite": true` flag and an `"origin"`, the world position of the top-left cell.

## Rules
- There are two colours, **red and blue**. Pressing E flips every coloured block to the other colour.
- **Grey blocks** never change colour and are **glue**: they stick to everything except black blocks . No hold reacts to them and nothing locks them in place.
- **Black blocks** never change colour and stick **only to other black blocks**. A black blob (every black block joined through black blocks) touching a **black hold** or a **wild hold** becomes bedrock and can't move, not even by pistons, until a piston moves the hold away (pistons can push or pull the hold itself off the wall). A black block touching a black hold also counts as held, so it switches that hold's pistons on. Wild holds lock black blocks but never switch on for them.
- **Only grey sticks when you push.** You push the piece in front of you plus any pieces lined up straight ahead of it. Other stickiness is ignored, except **grey blocks**: everything a grey block in the push sticks to comes along too (and so on through more grey), so grey structures and whatever they hold together move as one, like levers. Coloured blobs, black, power and null blocks don't stick for you. Holds never come along: grey stuck to a hold just comes away from it (only pistons move holds), and a hold sitting straight in the row ahead still blocks the push. You never pull anything.
- **You can't push holds.** To you, every hold is as solid as a wall; a row with a hold in it won't budge. Only pistons can move holds. The exception is the **prism**: you can push it with another block in front of it (walking straight into it still wins).
- **Holds don't change block colours.** They only switch pistons on. A hold holds every powered block it takes that's **joined to it**, around corners too: the whole group of matching blocks touching it, connected up, down, left or right. Held blocks are drawn bright. Coloured holds take their own colour, **wild holds** take any colour, and the **black hold** takes only black blocks. Nothing holds grey blocks or lamps. Blocks keep cycling colour, and a hold **lets go as soon as the block stops matching**.
- **Holds are individual.** Each hold is on while it is holding a block. Holds that touch don't join up, and a piston is only switched on by the single hold directly behind it.
- **On and off look:** a coloured block is drawn a little darker while no hold is holding it, and a hold is drawn a little darker while its wire is off.
- **Stickiness:** grey sticks to almost everything, black only to black, coloured blocks to the same colour. Holds stick to nothing except grey, and a wild hold also sticks to a piston's front face. A piston's sticky side is its **front face** (in front of the head when it's extended): a coloured block, lamp or another piston there sticks to it. That makes arm pistons. Two pistons facing each other head to head never stick.
- **Power blocks** (key N, cream) never change colour. **Red and blue blocks start off** (drawn darker): a same-colour blob (everything joined through the same colour) is only **on** while it touches a power block. Pressing E still flips off blocks' colours, but they do nothing: holds only take powered blocks. A power block glows while it's touching a coloured block.
- **Null blocks** (key M, cream with an X) work like the old lamp: when you press E, every same-colour blob touching one keeps its colour. Power and null blocks stick only to a piston's front face and to grey blocks. Holds never hold them.
- **Kill blocks** (key K, black diagonal stripes sliding right) are **on** while any block of their chain (kill blocks joined up, down, left or right) touches an on hold, exactly like a piston's hold; off they're drawn faint.
  - **Only you** can share a kill block's cell, and only while it's off: you walk over it. Every other piece treats it as solid in both states: it gets pushed (you can push it with another block as a shield), and pistons push and pull a whole chain as one.
  - **On, it pops you** when you'd share its cell: walking into it, a piston shoving you into it, a chain being pushed into you, or it switching on under you. Being next to one is safe. Popped, you can only undo (Z) or restart (R).
  - **Burning:** while it's on, a piece that would share its cell (pushed into it, or a moving chain pushed into the piece) **burns** and disappears; otherwise it's an ordinary push. A kill block that a **piston** pushes or pulls into a piece burns it **even while the kill block is off**. **Burn:** red, blue, grey, black, power and null blocks, pistons and the prism. **Don't burn:** kill blocks and holds. Burning a power block, null block, piston or the prism **also burns the kill block** involved (just that one block). These are fixed for every level.
- **Pistons** face one fixed direction and have no colour. A piston is on while the hold directly behind it is on. An active piston extends its head into the cell in front and **pushes the sticky group** in front of it one cell, plus anything in the way, shoving the player along too. Locked black blocks and the board edge stop it. **Head to head:** two pistons firing against each other in the same tick cancel out. If the group a piston would push contains another piston that faces back against it and is extending at the same moment (at any height), neither moves. A piston that is standing still gets pushed like anything else, from any side, by pistons and by the player. When its wire stops holding, it retracts. **Pistons are sticky:** retracting pulls the sticky group touching the front of the head back with it (the piece right in front always comes back). Pistons can be pushed around, including by their extended head, and the head moves with them.
- **Pistons react instantly.** After every move and every E, pistons settle immediately, all within that one action. They work in rounds until nothing changes: each round, every piston checks its hold (extend if it's holding, retract if not), then they move in reading order. A whole chain of pistons resolves in one action. The animation staggers each round by 0.1 s, so chains look like falling dominoes.
- **E** cycles every block's colour. Holds then let go of blocks that stopped matching and grab any that now match, and pistons settle.
- **Goal: reach the Prism.** Every level has one Prism, a square glass beacon that is always lit (a rainbow face and a beam of light). You win the moment you step onto it; it's drawn over you and flares bright, hiding the overlap. You can't push it (it's a hold), but pistons can, and it never sticks to anything. It holds nothing and doesn't pass signals on. Levels without a prism still use the older goal chain.
- The edge of the board is a wall.

## Experimental pieces
The editor's **EXPERIMENTAL** and **ITEMS** sections hold new pieces still being tried out: the **sensor** (an observer that pulses its power block), **conveyor belts**, the **teleport block**, the **spike block**, **toggle blocks** (green on / amethyst off), **key and coin doors**, and the items: the **ball**, **keys** and **coins** (the prism counts as an item too). Q / E turn the belt brush and change the key / coin / door colour. Every rule is numbered in [`docs/EXPERIMENTAL_RULES.txt`](docs/EXPERIMENTAL_RULES.txt), and `tools/prism_lab/test_experimental.gd` tests them. Their placeholder sprites come from `tools/sprites/make_experimental.py`; replace any PNG with your own art of the same name. The null block has a new look (dark red with the null sign); a power block touching a sensor shows a filled circle.

## Sound

The sound effects are from Tesella Zero-G (the short, dry "snappy" version), in `assets/sfx/`. The combo sounds are left out, and reaching the prism plays the original (first-pack) all clear. `major/` has every sound in A major, and `minor/` has the musical ones again in a minor key. The Farewell map plays the minor versions. `scripts/sfx.gd` plays them:

| Event | Sound |
| --- | --- |
| Walk / push / bump | move / soft-drop landing / rotate 180 |
| Undo / redo | rotate left / rotate right |
| Piston extends / retracts | hard drop / hold |
| A push turns on 1, 2, 3 or 4+ holds | clear single, double, triple, quad (quad back-to-back if it happens twice in a row) |
| E | spin with no lines, or spin single / double / triple for the holds it turns on |
| Reach the prism / finish a level | all clear / finish 40 lines |
| Restart / leave play | top out / forfeit |
| A piston shoves the player / moves the prism | danger alarm / key preview |
| A black wall becomes bedrock / comes loose | garbage incoming 1 / 6 |
| One hold / several holds let go | garbage land 1 / 8 |
| Buttons and menus | menu pick |

## Level files
Levels are JSON. The board is stored as two number matrices, one for blocks and one for holds. `-1` means empty; blocks are numbered `0` grey, `1` red, `2` blue, `7` power, `8` black, `9` null. Holds are `0` black, `1` red, `2` blue, `100` wild and `300` the Prism. Old levels with diodes or gauges (`200`–`213`) load with those pieces removed.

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

Experimental pieces: blocks `11` sensor, `12` ball, `13` teleport, `14` spike, `15` green toggle block, `20`–`23` keys, `24`–`27` coins, `28`–`31` key doors, `32`–`35` coin doors (gold, red, blue, green). An optional `"floor"` matrix holds conveyor belts (their direction `0`–`3`) and `4`, a toggle block that starts off. Published community levels also carry `"author"`, `"published"` and `"id"`.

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

**Logic gates.** The AND, OR and NAND gate levels were removed with the other generated levels; their JSON is in `levels/saved-levels.txt`.

**Pre-simulation check.** `tools/prism_lab/bench_rules.gd` times the game rules on a folder of random levels and records the whole board after every step. Run it before and after changing `level_state.gd`; the two recordings must be identical, so a speed-up can't change any rule.

Two checks keep the lab honest:
- **`tools/prism_lab/fuzz_parity.sh <godot>`** plays random keys on random levels in both the lab and the real game, and compares every board.
- **`godot --headless --path . --script res://tools/prism_lab/verify_solutions.gd`** replays the stored solution of every puzzle in `levels/` through the real game.

### Level design tools
- `tools/prism_lab/solver.gd` (`LevelSolver`): breadth-first solver on the real rules. Walking is free; a move is a push or an E press (from any cell the player can reach, since where they stand can matter: written `E@x,y`); pistons tick until they settle, and the level is won once the player can walk onto the prism. Reports the shortest length, how many different end boards the shortest solutions have (`ends`, 1 = unique), and which pieces are essential.
- `tools/prism_lab/check_ascii.gd`: solve and check levels drawn as text (legend in the file); saves the ones that pass as JSON.
- `tools/prism_lab/polish.gd`: takes a hand-made idea and rearranges its pieces until it has one solution with every piece essential.
- `tools/prism_lab/prism_sim.cpp`: a fast C++ copy of all the puzzle rules (blocks, holds, power and null blocks, black blocks, pistons) with the reach-the-prism goal. `solve < level.txt` solves a level; `back KIND SEED SECONDS MIN_LEN MAX_PIECES [WMIN WMAX HMIN HMAX [CAP]]` generates levels backwards: it starts with the player on the prism, walks time back with pulls (a push of a block undone) and E presses, keeping each step only if the level is still solvable, then reshapes the pieces until the level has one solution, a long one, and every piece is essential (black-block borders are allowed). `prism_parity.gd` checks it agrees with the real rules.
- `tools/prism_lab/prism_art.py`: draws the prism sprite sheets.
- `tools/prism_lab/verify_campaign.gd`: replays every campaign solution the way the game runs and checks each level is won (and not won at the start).

## Code
- `scripts/game.gd`: the game (main scene): main menu, settings, community levels, maps and levels.
- `scripts/editor.gd`: the editor and play-test UI.
- `scripts/community.gd`: community levels (publish, list, paste).
- `scripts/level_state.gd`: the rules. The board is held as number matrices.
- `scripts/level_data.gd`: creating, resizing, saving and loading levels.
- `scripts/board.gd`: draws and animates the board.
- `scripts/pixel_sky.gd` + `shaders/pixel_sky.gdshader`: the animated background, ported from the Tesella background pack, with its 7 colour presets.
- `scripts/ui_theme.gd`: the editor's look.
- `assets/`: block, hold and UI sprites.
