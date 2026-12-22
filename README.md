# TESERRA

A dreamy, colour-cycling block puzzle game with a built-in level editor, made with **Godot 4.7.2**.
Open the folder in Godot and press F5: it opens on the **main menu**: a big **Play** button (the campaign maps), **Editor** (the level editor, with every developer tool including the map creator) and **Online** (levels made by players; coming soon, so a dead button for now) below it, and **Quit** and **Settings** (volume, fullscreen) at the bottom. The menu's background is the map you're on.

## The game
- **Main menu:** the TESERRA title (standing still), then Play; Editor, Online (a dead button for now: *coming soon*); Quit, Settings (buttons in the black block's tile style). The editor's **◂ Menu** button (top left) comes back here.
- **Online levels** (*coming soon*: the main menu's Online button is disabled for now, though the code is all here): levels players made, beat and published. Beat your level in the editor's Play mode, then press **Publish Online** on the *Solved!* screen (like Geometry Dash, you can only publish a level you've beaten; your moves are saved with it as its solution). For now they're stored on this computer (`user://community`, plus any shipped in `levels/community`); **Paste level** adds a level someone shared as JSON text. An online server comes later (`scripts/community.gd`).
- **Title screen → map → levels.** Each map is a little world you walk around, like Baba Is You: levels are small prisms joined by paths, and a level opens once a level linked to it is solved. Solved levels glow. Each map's **start** and **end** spots join the maps up: the end leads on to the next map (arriving at its start) once the way to it is solved, and the start leads back to the map before (arriving at its end).
- **No on-screen UI.** A level shows only its name for its first few seconds. **Esc** goes back to the map (from a level's preview it zooms back out to it), and Esc on the map goes to the main menu (**R** restarts, **Z** undoes).
- **Goal:** reach the Prism and step onto it. It's always lit, a rainbow beacon; every puzzle is about moving it (with pistons) or clearing a way to it. As you reach it, it swells with light, dithering to pure white while light spills over its edges (hiding you stepping in), then goes supernova: a squircle core, a squircle shock ring and rainbow sparks, all in whole art pixels, and it's gone. Then the tide carries you back to the map (or, if you played it from its preview, the level zooms back out into the preview).
- Every screen change is a quick **tide** (`scripts/wave_transition.gd`, about 0.6 s): the background's own sky (same colours, pixels and animation) floods up over the whole screen in wavy dithered pools, as if the UI sank into the sea, then draws back as the next screen surfaces. Each map has its own animated background; the **Background** button (bottom right on every screen: the main menu, maps and levels; or **B** anywhere) turns it off everywhere for a flat dark grey, and the choice is saved.
- **The map is its level previews:** a map opens straight onto the level the cat is on, with its name top left and the edges of the screen softly blurred (the blur fades in and out with every zoom). Every level of the map is laid out like the map, as a matrix: the one you're on is in the middle and its neighbours peek in around it, just as they look in play. **WASD** travels the roads and the view glides (eased in and out) to that level (at most five steps a second however fast you press or hold it; a step mid-glide carries on smoothly from where the view is), and **E / Space** zooms into it and plays it; finishing it zooms back out to its preview. Levels you can't play yet have a white line across their way in (the side facing the level that leads to them), tapering off at both ends; when you beat a level, the line by each level it unlocked shortens away as you come back. A **minimap** in the top right corner (`scripts/minimap.gd`) shows the whole map like the traces on a chip: white dots for solved levels and hollow rings for the rest, an open ring for the start, a filled dot for the end, solid and dotted lines for the roads, and locked parts faint. A ring marks where you are: as you travel it shrinks away at the level you left and grows at the one you're going to. In map edit mode (**Tab**), **E / Space** on a preview opens that level in the editor (making it if the spot is empty), and the editor's back button returns to the same preview; **F** (or the **Layout** button) shows the map's layout to edit it, and **F** again (or Tab to stop editing) goes back to the previews.
- **Start and end gates** (`scripts/map_gate.gd`): on the previews, a map's end spot shows where it leads: the next map's name (also top left, with **E  on to …**), its layout drawn like the minimap with the start you'll arrive at ringed and pulsing, how many of its levels are solved, and the route of every map with dashes running from this one to the next. The start spot shows the map before the same way, its end ringed, with **E  back to …** (on the first map it shows the map you're on). A locked end is drawn faint.
- **Crystals:** each level's prism is a crystal, collected by solving it. On the previews each level has a bar under it, tapering off at both ends like the white lines: **green** once solved, **blue** until then. Under a green bar, in white, on the level you're on only (fading in as you arrive and out as you leave), your record for that level: **best moves** (the fewest inputs that did something; undo takes one back), **attempts** (times started from the beginning, restarts included), **resets**, **undos** and **inputs** (every move and E). A solved level's prism is just a **dotted rainbow outline** on a 12 x 12 grid, its dots gliding round counter-clockwise (in the level too, if you play it again: it still works as the goal). Left of the minimap, level with the title, a big prism with `x collected/total` under it counts every crystal you've collected across all maps. Solving plays a quick run of glass notes (`tools/sfx/make_glass.py` synthesises it). Records are saved with your progress.
- **Code names:** every level has a code name, `map.level` (like 2.16), shown first in its subtitles on the previews and in the level. Levels are numbered in play order: walking the roads out from the map's start, ties in the map file's order.
- Progress is saved in `user://progress.cfg`.

| Playing | |
| --- | --- |
| WASD / Arrows | Walk and push (on the map: walk the paths; in a preview: go to the next level) |
| E / Space | Shift every free block to its next colour (on the map or a preview: enter a level) |
| F | In map edit mode: the map's layout (and back to the previews) |
| B | On the map: background on / off |
| Z | Undo |
| R | Restart |
| Esc | In a level: back to the map. On the map: main menu |

### The campaign
Nine maps, in order: **Aquarium, Dream, Forest, Mono, Farewell, Summit, Together, Abyss, Haven** (each with its own background and title; Farewell has its own purple sky and plays every sound in a minor key; every Together level has several Nanos; Abyss is 50 long, hard levels with every block; Haven is 23 small ones, each a different mix of parts). Each map is its own file in `levels/campaign/maps/` (e.g. `1-aquarium.json`), and its levels live in `levels/campaign/<map>/`.

A map is an invisible 22 × 22 grid; levels sit on every other square. You start on the small white square (the start) and walk the roads as the cat, stop to stop. The other small white square (the end) takes you to the next map.
- **Main** levels make the main route from start to end, joined by **solid** roads.
- **Side** levels branch off it, joined by **dotted** roads.
- **Hard** levels have no road (the link isn't drawn): link one to the end of a branch, and once that level is done you can jump to it.
- **Merges:** a level with two or more roads drawn *into* it (road tool: from the other level to it) opens only once every level those roads come from is done. A branch hanging off a merge stays glass until the merge opens.
- Looks: completed **green**; playable (a road joins it to the start or a completed level) **blue**; hard **red** once open; locked main **dark**; locked side **glass**, or **light grey** once its branch has opened; locked hard **glass**.

### Editing a map
On a map, press **Tab** (you're the only player). Mouse wheel zooms, right or middle drag pans. The grid shows, with a grey mark on every square a level can go, and a bar at the top: the map's **title**, then **Main / Side / Hard** (click a square, then **New** to make the level in the editor, where **◂ Back to map** brings you back, or **Select** to pick one of your saved levels), **Start**, **End**, **Solid road / Dotted road** (click one level, then the next; click the same pair again to remove a road; link a hard level the same way), **Panel** (drag out a see-through rounded backdrop rectangle, on or off the grid), **Erase** (a level, or a panel where there's no level), **Copy / Paste** (the map's layout as JSON text, to move it between maps or share it), **Download** (save the layout as a .json file), **Move** (drag a level to another spot; its roads follow), **Undo / Redo** (Ctrl+Z / Ctrl+Y), and **Done**. The second row picks the map: **◂ ▸** to go through them, **New map** (an empty one after this one), **Delete map** (click twice; its level files stay), **Move ◂ / Move ▸** (change the order) and **Theme** (the background). Everything saves as you go.

## The editor
- **Tools** (left), in sections: **Level blocks** (player start, prism), **N-blocks** (grey, green slime, black, red, blue, small block, teleport), **Function blocks** (power, null, Blinker, Switch, Index), **Z-blocks** (kill block, conveyor belt, toggle block, piston: only the player, items and junctions overlap them), **Junctions** and **Edit** (select, eraser). Every block is drawn on a 12 × 12 grid (junctions and the prism excepted). Left-click or drag to paint; right-click or drag to erase. The arrow button moves the bar to **one row along the bottom** (and back); it scrolls when it doesn't fit.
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
- **Grey blocks** never change colour and are **glue**: they stick to everything except black blocks and green slime. **Green slime** is glue too; grey and green slime never stick to each other, they slide past. No hold reacts to them and nothing locks them in place.
- **Black blocks** never change colour and stick **only to other black blocks**. A black blob (every black block joined through black blocks) touching a **black hold** or a **wild hold** becomes bedrock and can't move, not even by pistons, until a piston moves the hold away (pistons can push or pull the hold itself off the wall). Black and wild holds lock black blocks but never switch on for them: a black hold powers nothing.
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
  - **Burning:** while it's on, a piece that would share its cell (pushed into it, or a moving chain pushed into the piece) **burns** and disappears; otherwise it's an ordinary push. An off kill block never burns anything: a piston that drives one into a piece just pushes that piece along. **Burn:** red, blue, grey, black, power and null blocks, pistons and the prism. **Don't burn:** kill blocks and holds. Burning a power block, null block, piston or the prism **also burns the kill block** involved (just that one block). These are fixed for every level.
- **Pistons** face one fixed direction and have no colour. A piston is on while the hold directly behind it is on. An active piston extends its head into the cell in front and **pushes the sticky group** in front of it one cell, plus anything in the way, shoving the player along too. Locked black blocks and the board edge stop it. **Head to head:** two pistons firing against each other in the same tick cancel out. If the group a piston would push contains another piston that faces back against it and is extending at the same moment (at any height), neither moves. A piston that is standing still gets pushed like anything else, from any side, by pistons and by the player. When its wire stops holding, it retracts. **Pistons are sticky:** retracting pulls the sticky group touching the front of the head back with it (the piece right in front always comes back). Pistons can be pushed around, including by their extended head, and the head moves with them.
- **Pistons react instantly.** After every move and every E, pistons settle immediately, all within that one action. They work in rounds until nothing changes: each round, every piston checks its hold (extend if it's holding, retract if not), then they move in reading order. A whole chain of pistons resolves in one action. The animation staggers each round by 0.1 s, so chains look like falling dominoes.
- **E** cycles every block's colour. Holds then let go of blocks that stopped matching and grab any that now match, and pistons settle.
- **Goal: reach the Prism.** Every level has one Prism, a square glass block that is always lit (a rainbow face, no glow). You win the moment you step onto it; it's drawn over you and flares bright, hiding the overlap. You can't push it (it's a hold), but pistons can, and it never sticks to anything. It holds nothing and doesn't pass signals on. Levels without a prism still use the older goal chain.
- The edge of the board is a wall.

## Experimental pieces
The newer pieces are still being tried out: three observers that drive their power blocks — the **Blinker** (dark blue: pulses for one round when a watched side changes, or when it's moved up against something), the **Switch** (dark red: holds its power block on while a watched side is occupied) and the **Index** (lavender: a T flip-flop that flips its power block each time a watched side becomes occupied) — any of which can share one power block, each flipping it; two power blocks on one observer make it a gate, an OR side by side and an AND opposite each other — plus the **green slime** (glue like grey, but grey and green never stick together), the **teleport block** (zooms until it touches something, leaving a white trail), the **toggle block** (a door: a dark green floor tile while off, a green block while it touches an on junction; it sticks only to toggles and only pistons move it), **conveyor belts** (they light up the power block running them) and the **small block** (junction-sized, pushable, sticks to nothing). In play, pistons run one round every 0.1 s. Every rule is numbered in [`docs/EXPERIMENTAL_RULES.txt`](docs/EXPERIMENTAL_RULES.txt), and `tools/prism_lab/test_experimental.gd` tests them. Sprites come from `tools/sprites/make_experimental.py`; replace any PNG with your own art of the same name.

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
	"players": [[8, 5], [3, 2]],
	"goal": [1, 2, 3],
	"blocks": [[ -1,  0,  2, ...], ...],
	"holds":  [[ -1, -1, 100, ...], ...],
	"pistons": [[ -1,  0,  -1, ...], ...]
}
```

In the pistons matrix, a piston's number is its direction: `0` right, `1` left, `2` down, `3` up. Levels made before pistons existed still load.

Newer pieces: blocks `11` Blinker (old `16` AND Blinkers load as `11`: two power blocks opposite each other make any observer an AND gate, side by side an OR), `12` small block, `13` teleport, `17` Switch, `18` Index, `19` green slime. An optional `"floor"` matrix holds conveyor belts (their direction `0`–`3`) and toggle blocks (`5`, placed off; `44` in blocks is one that's on). Removed pieces (`14` spike, `15` and floor `4` the old E-switched green / purple toggle blocks, `20`–`35` keys, coins and doors) load as empty. Published community levels also carry `"author"`, `"published"` and `"id"`.

They're saved in Godot's user folder (`user://levels`). The Open dialog shows the full path.

## Tools
`tools/prism_lab/` keeps a few small scripts: the experimental rule tests (`test_experimental.gd`), solution replay and checks (`replay.gd`, `verify_solutions.gd`), and benchmarks. The solver, the C++ simulator and the level generator were removed.

## Code
- `scripts/game.gd`: the game (main scene): main menu, settings, community levels, maps and levels.
- `scripts/editor.gd`: the editor and play-test UI.
- `scripts/community.gd`: community levels (publish, list, paste).
- `scripts/level_state.gd`: the rules. The board is held as number matrices.
- `scripts/level_data.gd`: creating, resizing, saving and loading levels.
- `scripts/board.gd`: draws and animates the board.
- `scripts/pixel_sky.gd` + `shaders/pixel_sky.gdshader`: the animated background, ported from the Tesella background pack, with its colour presets (aquarium, dream, summit, together, abyss, haven, forest, mono, and flat black and dark grey; old files naming a removed preset get dark grey).
- `scripts/ui_theme.gd`: the editor's look.
- `assets/`: block, hold and UI sprites.
