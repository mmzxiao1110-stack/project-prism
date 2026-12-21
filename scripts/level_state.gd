class_name LevelState
extends RefCounted
## Pure game rules for one TESERRA puzzle. No rendering lives here, so the
## same code drives play mode, undo (snapshots) and the editor preview.
##
## The board is stored as matrices: every grid cell has a hidden number in each
## layer (flat arrays indexed by  i = y * width + x):
##   color_map   EMPTY, or the colour of the block on that cell
##   hold_map    EMPTY, or the colour of the hold on that cell (or HOLD_WILD)
##   piston_map  EMPTY, or the direction (DIRS index) of the piston based here
##   head_map    EMPTY, or the direction of the extended piston head on this cell
##   id_map      EMPTY, or the id of the block/hold/piston there (only used so
##               the renderer can animate things sliding around)
##   lock_map    NO_LOCK, or the colour of a hold currently holding that block
##   lock_mask   4-bit mask of directions (1 << d) from which holds are currently
##               holding this block (0 = unlocked). Multiple holds can hold the
##               same block simultaneously from different directions.
##   lock_dir    first set direction in lock_mask (DIRS index), or NO_LOCK.
##
## POWER (7) and NULL_BLOCK (9) are stored in color_map and never change
## colour. Coloured blocks are off until their same-colour blob touches a power
## block; holds only take powered blocks. Every same-colour blob touching a
## null block skips the colour change on E. Both are "lit" while touching a
## coloured block.

enum { OFF, RED, BLUE, YELLOW, GREEN, PURPLE, ORANGE }  # OFF = the grey block
const MAX_COLORS := 6
const LAMP := 7   # the power block (was the lamp), stored in color_map
const POWER := 7  # same as LAMP: powers the red/blue blobs touching it
const NULL_BLOCK := 9  # the null block: stops touching blobs changing colour on E
const BLACK := 8  # black block: sticks only to black, locked by black and wild holds
## Kill block: on while any block of its chain (kill blocks joined up, down,
## left, right) touches an on hold. Only the player can share its cell, and
## only while it's off; on, it pops the player. Every other piece treats it as
## solid in both states (it gets pushed, and pistons push and pull whole
## chains). While it's on, a piece and a kill block that would end up in the
## same cell "contest" it: the piece burns (is removed) if the level's burn
## list says so, otherwise it just pushes / gets pushed as usual.
const KILL := 10
# ---- Experimental pieces (rules: docs/EXPERIMENTAL_RULES.txt). Everything from
# SENSOR up is "special": it never changes colour, holds never take it, and it
# doesn't power or get powered like red / blue blocks do.
## The observers: the Blinker, the Switch and the Index. All three use the
## sensor layout (power blocks touching them are their outputs; they watch the
## other sides) and the same null-block rules. They differ in what they do
## with what they see:
##   Blinker  a change on a watched side pulses its output for one round
##   Switch   its output is held on while a watched side is occupied
##   Index    a watched side going empty -> occupied flips a held bit (0 <-> 1)
const SENSOR := 11    # the Blinker: watches its sides, pulses its power block
const SENSOR_AND := 16  # old: a Blinker toggled to AND. Levels load it as a Blinker (the layout decides now)
const SWITCH := 17    # holds its power block on while a watched side is occupied
const SWITCH_PASSES := 256   # most Switch / power passes in one update (update_locks)
const INDEX := 18     # a T flip-flop: flips its power block on every rising edge
const SLIME := 19     # green slime: glue like grey, but grey and green never stick together
const SMALL := 12     # the small block: junction-sized, pushable, sticks to nothing, inert
const TELEPORT := 13  # zooms on until it touches something when pushed
const BELT_BLOCK := 40  # 40..43: a conveyor belt that's off, as a pushable block (direction = code - 40)
## The toggle block: a door. Off (how it's placed) it's a dark green floor
## tile (in floor_map); while its chain touches an on junction it's on: a
## bright green solid block (in color_map).
const TOGGLE := 44        # a toggle block that's on: bright green, solid
## Misc blocks (editor only, behind the "Misc blocks" switch): experiments,
## not part of the game's rules or the campaign.
## The Life block: Conway's Game of Life, one generation per E. It only sees
## other Life blocks (8 neighbours, diagonals too): one with 2 or 3 survives,
## any other count dies; an empty cell with exactly 3 gets a new one (only an
## empty cell: anything else there blocks the birth). Pushable, sticks to
## nothing, burns.
const LIFE := 50
## The Relay (misc): an observer laid out like the others (S1, S2, S2b, S2c),
## but it watches for POWERED WIRES: a watched side is on while a powered red
## or blue blob (any colour) touches it there. It reads what it saw at the end
## of the last round, so every Relay adds one round of delay. It never reads
## a power block directly (power blocks touching it are its outputs).
## One power block: the side opposite it. Two side by side: two channels
## (a crossing). Two opposite: an AND gate. A null next to it inverts it.
const RELAY := 51
## The Lamp (misc): a block that's ON (white) while its blob touches a working
## power block, exactly like a red / blue block, and OFF (very dark) otherwise.
## E doesn't change it. Lamps join into blobs with each other (a big pixel),
## stick to each other, and no junction holds them.
const LAMP_BLOCK := 52
const FLOOR_TOGGLE := 5   # a toggle block that's off: dark green floor
## Removed pieces: 14 (spike), 15 (the old E-switched green toggle block),
## 20..35 (keys, coins, doors) and the old purple floor tile (floor 4). Old
## levels load with them gone (LevelData.from_json).
## Floor layer (floor_map): conveyor belts, as their direction (DIRS index
## 0..3), and toggle blocks that are off (FLOOR_TOGGLE).
const BURN_KINDS := ["red", "blue", "grey", "black", "power", "null", "kill", "piston", "hold", "prism",
	"sensor", "small", "teleport", "belt", "toggle"]
## What a live kill block burns (fixed for every level).
const BURN_DEFAULT := {"red": true, "blue": true, "grey": true, "black": true, "power": true,
	"null": true, "kill": false, "piston": true, "hold": false, "prism": true,
	"sensor": true, "small": true, "teleport": true, "belt": true, "toggle": true}
## Burning these also burns the kill block that did it (just that one block).
const KILL_DIES := {"power": true, "null": true, "piston": true, "prism": true, "sensor": true}
const HOLD_WILD := 100
## The Prism (hold_map value PRISM) is the goal: step onto it to win.
const PRISM := 300
const EMPTY := -1
const NO_LOCK := -1
const PLAYER := -2  # (old: a single player in a push group; see ptok())
## A character in a push group is the token ptok(k) = -10 - k, k = its index
## in `players`.
const PTOK := -10
const NO_SKIP := -99  # "no piston to leave out" for _push_cluster
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const COLOR_NAMES := ["Grey", "Red", "Blue", "Yellow", "Green", "Purple", "Orange", "Lamp", "Black"]
const DIR_NAMES := ["right", "left", "down", "up"]
const MAX_SETTLE_ROUNDS := 64
const DX: Array[int] = [1, -1, 0, 0]  # DIRS as plain ints, for the hot loops
const DY: Array[int] = [0, 0, 1, -1]

var width := 0
var height := 0
var num_colors := 3
## Free roam: the board has no edges. The arrays only cover a window of the
## world, and that window grows (see ensure_margin) whenever anything gets
## close to its edge. `origin` is the world cell of array cell (0, 0), so
## world positions never change when the window grows.
var infinite := false
var origin := Vector2i.ZERO
const ROAM_MARGIN := 2   # keep at least this many empty cells around everything
const ROAM_GROW := 8     # grow by this many cells at a time
## When true (tools, tests, puzzle checks), pistons settle instantly after every
## action. Play mode sets it to false and runs pistons on a clock instead, one
## round per tick (see step_round), so loops and machines keep running.
var auto_settle := true
var burns: Dictionary = BURN_DEFAULT
var kill_dies: Dictionary = KILL_DIES
var dead := false                    # the player popped on a kill block
var burned_cells: Array[Vector2i] = []  # pieces burned by the last action / round (for the board)
var _kill_on := PackedByteArray()
var _burn_movers := {}   # pieces that burn instead of moving (they moved into a live kill block)
var _burn_targets := {}  # pieces a live kill block moves into, burned before the move
var _kill_player := false
var _by_piston := false  # the move being worked out is a piston's (push or pull)
var color_map := PackedInt32Array()
var floor_map := PackedInt32Array()  # EMPTY, or a conveyor belt (its direction)
var floor_id := PackedInt32Array()   # entity id of a belt lying on the floor, kept for when it stands up
var hold_map := PackedInt32Array()
var piston_map := PackedInt32Array()
var head_map := PackedInt32Array()
var id_map := PackedInt32Array()
var lock_map := PackedInt32Array()
var lock_from := PackedInt32Array()  # cell index of a hold holding each block
var lock_dir := PackedInt32Array()   # primary direction (DIRS index) towards a hold, or NO_LOCK
var lock_mask := PackedInt32Array()  # bitmask (1 << d) of all directions holding this block
var entity_count := 0
## Every character (the player can control many: one input moves them all,
## each on its own). player_ids are stable ids for the board's animation.
var players: Array[Vector2i] = []
var player_ids: Array[int] = []
var popped_cells: Array[Vector2i] = []   # characters that popped in the last action (for the board)
var _had_players := false
## The character being moved right now while walking (try_move sets it).
var player := Vector2i(-1, -1)
var _cur := 0
var _cur_id := 0   # the id of the character _step is moving
var facing := Vector2i.DOWN
var goal: Array[int] = []
var chain_cells: Array[Vector2i] = []  # where the goal chain was found (when solved)
## Observer pulses: power-block ids that are on for the coming piston round.
var _pulsing := {}
var _passed := {}                     # cells a zooming teleport block went through this step
var zoom_trails: Array = []           # [from cell, to cell] of each teleport zoom (the board draws them)
var _linked := PackedByteArray()      # power blocks touching an observer (off unless pulsing or held)
var _inverted := PackedByteArray()    # an observer's power blocks that are inverted by a null block
var _held := PackedByteArray()        # power blocks a Switch or an Index holds on right now
## Index bits that are 1: Vector2i(index id, power block id) -> true.
var _index_bits := {}
var _switch_flips := {}   # Vector2i(Switch id, side) -> true: an odd number of colour changes seen there
var _relay := {}   # Relay id -> the watched sides (bitmask) it saw powered last round
var _sensor_sides := PackedInt32Array() # per sensor cell: bitmask (1 << d) of the sides it watches
var _belt_on := PackedByteArray()     # conveyor cells whose chain is powered
var _belt_frozen := PackedByteArray() # powered belts paused by a null block
var _belt_contact := {}               # small block id -> sensor id it's resting against (one pulse per contact)
var _watch := {}                      # observer id -> [cell, watched sides, what it saw]
## For the board: effects from the last action or round.
var belt_ticks := 0                 # counts E presses that ran the belts (for their animation)


static func _filled(n: int, val: int = EMPTY) -> PackedInt32Array:
	var arr := PackedInt32Array()
	arr.resize(n)
	arr.fill(val)
	return arr


## Builds a state from an editor level (see LevelData for the format).
## Pass settle_initial = false for the editor preview so pistons stay retracted at t = 0.
static func from_level(level: Dictionary, settle_initial := true) -> LevelState:
	var s := LevelState.new()
	s.width = int(level["width"])
	s.height = int(level["height"])
	s.num_colors = clampi(int(level.get("colors", 3)), 1, MAX_COLORS)
	s.infinite = bool(level.get("infinite", false))
	var org: Array = level.get("origin", [0, 0])
	s.origin = Vector2i(int(org[0]), int(org[1]))
	var n := s.width * s.height
	s.color_map = _filled(n)
	s.hold_map = _filled(n)
	s.piston_map = _filled(n)
	s.head_map = _filled(n)
	s.id_map = _filled(n)
	s.lock_map = _filled(n)
	s.lock_from = _filled(n)
	s.lock_dir = _filled(n)
	s.lock_mask = _filled(n, 0)
	var blocks: Array = level["blocks"]
	var holds: Array = level["holds"]
	var pistons: Array = level.get("pistons", [])
	var wd := s.width
	for y in s.height:
		# rows at once (native) where a row has blocks only; cell by cell
		# where holds or pistons share it
		var brow := PackedInt32Array(blocks[y])
		var hrow := PackedInt32Array(holds[y])
		var prow := PackedInt32Array(pistons[y]) if y < pistons.size() else PackedInt32Array()
		var simple := brow.size() >= wd and hrow.count(EMPTY) == hrow.size() and prow.count(EMPTY) == prow.size()
		var base := y * wd
		if simple:
			if brow.count(EMPTY) == brow.size():
				continue
			for x in wd:
				var b := brow[x]
				if b != EMPTY:
					s.color_map[base + x] = b
					s.id_map[base + x] = s.entity_count
					s.entity_count += 1
			continue
		for x in wd:
			var i := base + x
			var b := int(blocks[y][x])
			var h := int(holds[y][x])
			var p := int(pistons[y][x]) if y < pistons.size() else EMPTY
			if b != EMPTY:
				s.color_map[i] = b
			elif h != EMPTY:
				s.hold_map[i] = h
			elif p != EMPTY:
				s.piston_map[i] = p
			else:
				continue
			s.id_map[i] = s.entity_count
			s.entity_count += 1
	s.floor_map = _filled(n)
	s.floor_id = _filled(n)
	var floors: Array = level.get("floor", [])
	for y in mini(s.height, floors.size()):
		for x in mini(s.width, floors[y].size()):
			var f := int(floors[y][x])
			if f < 0 or (f > 3 and f != FLOOR_TOGGLE):
				continue  # belts and toggle blocks (off)
			var i := y * s.width + x
			s.floor_map[i] = f
			s.floor_id[i] = s.entity_count   # belts keep an id
			s.entity_count += 1
	for pl in LevelData.players_of(level):
		var c := Vector2i(int(pl[0]), int(pl[1]))
		if s.in_bounds(c) and not s.players.has(c):
			s.players.append(c)
			s.player_ids.append(s.player_ids.size())
	s._had_players = not s.players.is_empty()
	s.player = s.players[0] if s._had_players else Vector2i(-1, -1)
	for c in level.get("goal", []):
		s.goal.append(int(c))
	s.update_locks()
	if settle_initial:
		s.settle()
	s.anim_stage.clear()
	return s


# -------------------------------------------------------------------- lamps

## Power blocks and null blocks look alike and share every rule except what
## they do: they never change colour, holds never take them, and they stick
## only to a piston's front face (and to grey).
## The Blinker (normal or AND).
static func is_sensor(c: int) -> bool:
	return c == SENSOR or c == SENSOR_AND


## Any observer: a Blinker, a Switch or an Index.
static func is_observer(c: int) -> bool:
	return is_sensor(c) or c == SWITCH or c == INDEX or c == RELAY


## Glue: grey. Sticks to everything but black.
static func is_glue(c: int) -> bool:
	return c == OFF or c == SLIME


static func is_belt_block(c: int) -> bool:
	return c >= BELT_BLOCK and c < BELT_BLOCK + 4


static func is_toggle(c: int) -> bool:
	return c == TOGGLE


## A toggle block that's off (dark green, on the floor) on cell i?
func is_off_tile(i: int) -> bool:
	return i >= 0 and i < floor_map.size() and floor_map[i] == FLOOR_TOGGLE


## An off toggle block with nothing on it: pistons can move it like a piece
## (its cell index stands for it in a push group).
func _off_tile_free(i: int) -> bool:
	return is_off_tile(i) and not occupied(i) and char_at(cell(i)) == -1


## Is the piece anchored at a a toggle block (on, or off and free)?
func _tog_piece(a: int) -> bool:
	return a >= 0 and a < color_map.size() and (is_toggle(color_map[a]) or _off_tile_free(a))


## anchor(), but a free off toggle block counts as a piece (for pistons).
func _panchor(i: int) -> int:
	var o := anchor(i)
	if o == EMPTY and _off_tile_free(i):
		return i
	return o


static func is_lamp_like(c: int) -> bool:
	return c == POWER or c == NULL_BLOCK


## Is a coloured (red, blue, ...) block on cell i?
func _coloured(i: int) -> bool:
	var c := color_map[i]
	return c == LAMP_BLOCK or (c != EMPTY and c != OFF and c != BLACK and c != KILL and c < SENSOR and not is_lamp_like(c))


## Is there a power or null block on cell i?
func lamp_works(i: int) -> bool:
	return is_lamp_like(color_map[i])


## Is the power or null block on cell i lit: touching at least one coloured block?
func lamp_lit(i: int) -> bool:
	if not lamp_works(i):
		return false
	if power_linked(i):
		return power_working(i)  # a sensor's power block: on only during a pulse (inverted: off only during one)
	var c := cell(i)
	for d in 4:
		var nb := c + DIRS[d]
		if not in_bounds(nb):
			continue
		var j := idx(nb)
		if _coloured(j):
			return true
		# A belt that's on lights the power block powering it, and a null
		# block pausing it.
		if belt_on(j):
			return true
	return false


## Cells of every block that skips the next colour change: each same-colour
## blob touching a null block. Grey, black, lamps, holds, pistons and other colours
## all stop a blob from spreading.
## frozen_cells for the current layout, worked out once per layout (E on a
## big machine keeps the layout, so the next E reuses it), with the pairs
## (frozen cell, neighbour that changes colour on E) _flip_fast has to check.
var _frz := {}
var _frz_gen := -1
var _frz_edge := PackedInt32Array()
func _frozen_now() -> Dictionary:
	_layout_fresh()
	if _frz_gen == _lay_gen:
		return _frz
	_frz = frozen_cells()
	_frz_gen = _lay_gen
	_frz_edge = PackedInt32Array()
	var w := width
	for f in _frz:
		var x := int(f) % w
		var y := int(f) / w
		for d in 4:
			var nx := x + DX[d]
			var ny := y + DY[d]
			if nx < 0 or ny < 0 or nx >= w or ny >= height:
				continue
			var j := ny * w + nx
			if _frz.has(j):
				continue
			var c := color_map[j]
			if c != EMPTY and next_color(c) != c:
				_frz_edge.append(f)
				_frz_edge.append(j)
	return _frz


func frozen_cells() -> Dictionary:
	var frozen := {}
	var stack: Array[int] = []
	for i in color_map.size():
		if color_map[i] != NULL_BLOCK:
			continue
		var c := cell(i)
		for d in 4:
			var nb := c + DIRS[d]
			if in_bounds(nb) and _coloured(idx(nb)) and not frozen.has(idx(nb)):
				frozen[idx(nb)] = true
				stack.append(idx(nb))
	while not stack.is_empty():
		var j: int = stack.pop_back()
		var col := color_map[j]
		var cj := cell(j)
		for d in 4:
			var nb := cj + DIRS[d]
			if not in_bounds(nb):
				continue
			var k := idx(nb)
			if color_map[k] == col and not frozen.has(k):
				frozen[k] = true
				stack.append(k)
	return frozen


# ------------------------------------------------------------------ queries

func idx(c: Vector2i) -> int:
	return c.y * width + c.x


func cell(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func has_hold(c: Vector2i) -> bool:
	return in_bounds(c) and hold_map[idx(c)] != EMPTY


func has_block(c: Vector2i) -> bool:
	return in_bounds(c) and color_map[idx(c)] != EMPTY


func has_player() -> bool:
	return not players.is_empty()


static func ptok(k: int) -> int:
	return PTOK - k


static func is_ptok(a: int) -> bool:
	return a <= PTOK


static func ptok_k(a: int) -> int:
	return PTOK - a


## Index of the character on cell c, or -1.
func char_at(c: Vector2i) -> int:
	return players.find(c)


## Characters standing on a live kill block pop (they're removed). Once every
## character has popped, only undo or restart are left.
func _check_pops() -> void:
	var any := false
	var k := players.size() - 1
	while k >= 0:
		var c := players[k]
		if in_bounds(c) and kill_live(idx(c)):
			popped_cells.append(c)
			players.remove_at(k)
			player_ids.remove_at(k)
			_burn(idx(c))   # the kill block that popped a Nano goes too
			any = true
		k -= 1
	if any:
		update_locks()
	if _had_players and players.is_empty():
		dead = true


## Is anything (block, hold, piston or piston head) on this cell?
func occupied(i: int) -> bool:
	return color_map[i] != EMPTY or hold_map[i] != EMPTY or piston_map[i] != EMPTY or head_map[i] != EMPTY


## The cell that stands for the piece covering cell i (a piston head maps to
## its piston), or EMPTY.
func anchor(i: int) -> int:
	if head_map[i] != EMPTY:
		return idx(cell(i) - DIRS[head_map[i]])
	return i if occupied(i) else EMPTY


func is_extended(base: int) -> bool:
	var h := cell(base) + DIRS[piston_map[base]]
	return in_bounds(h) and head_map[idx(h)] == piston_map[base]


## The colour after `c` in the cycle (OFF -> 1 -> ... -> num_colors -> OFF).
func next_color(c: int) -> int:
	if c == OFF or c == BLACK or c == KILL or c >= SENSOR or is_lamp_like(c):
		return c  # grey, black, power, null, kill and experimental pieces never change
	return (c % num_colors) + 1


# ------------------------------------------------------------------ actions

## Tries to move (and push) one step. Returns true if anything moved.
## Standing on a powered conveyor belt pointing your way carries you a second
## step; you can't walk against a powered belt (on it or onto it).
func try_move(dir: Vector2i) -> bool:
	if dead or players.is_empty():
		return false
	ensure_margin()
	if not _carry:
		_begin_step()   # else keep the look from before the last update: a change it made isn't lost (O2)
	_carry = false
	anim_stage.clear()
	_stage = 0
	burned_cells.clear()
	popped_cells.clear()
	facing = dir
	# Every character moves at the same time, each on its own: the front-most
	# goes first, so a line of them walks like cars following each other.
	var order: Array = range(players.size())
	order.sort_custom(func(x, y): return players[x].x * dir.x + players[x].y * dir.y > players[y].x * dir.x + players[y].y * dir.y)
	# By id: a character can pop during another one's move (a kill block goes
	# live), which shifts everyone after it in the list.
	var ids: Array = order.map(func(x): return player_ids[x])
	var any := false
	for id in ids:
		var k := player_ids.find(id)
		if k == -1:
			continue  # it popped earlier in this move
		_cur = k
		_cur_id = id
		player = players[k]
		if _step(dir):
			any = true
		k = player_ids.find(id)
		if k != -1:
			players[k] = player
	if any:
		update_locks()  # e.g. an off belt someone just stepped off stands back up
		_check_pops()
		_end_step()
		if auto_settle:
			settle()
		_check_pops()
	return any


## One step of the character `player` (index _cur).
func _step(dir: Vector2i) -> bool:
	var target := player + dir
	if not in_bounds(target) or char_at(target) != -1:
		return false  # the edge, or another character in the way
	var d := DIRS.find(dir)
	var ti := idx(target)
	# Powered belts are one way: no walking against them, on them or onto them.
	if in_bounds(player) and belt_running(idx(player)) and floor_map[idx(player)] == (d ^ 1):
		return false
	if belt_running(ti) and floor_map[ti] == (d ^ 1):
		return false
	if hold_map[ti] == PRISM:
		player = target  # step onto the prism: that's the goal
		anim_stage["p%d" % _cur_id] = _stage
		return true
	if color_map[ti] == KILL:
		# You walk over a kill block that's off; one that's on pops you.
		player = target
		anim_stage["p%d" % _cur_id] = _stage
		return true
	var pushed := occupied(ti)
	var left_off_tile := in_bounds(player) and is_off_tile(idx(player))
	if pushed:
		# The player ignores stickiness: it pushes the piece in front of it,
		# plus any pieces lined up straight ahead of that one.
		var group := _push_group(ti, d, false)
		if group.is_empty():
			return false
		_move_group(group, d)
	player = target
	anim_stage["p%d" % _cur_id] = _stage
	if pushed or left_off_tile:
		update_locks()  # holds only depend on where pieces are (and an off toggle waits for you to step off)
	return true


## The interact button, one tick of time: every block advances one colour,
## holds let go of blocks that no longer match and grab ones that now do,
## powered conveyor belts carry what's on them one cell, and then the pistons
## settle.
func interact() -> void:
	if dead:
		return
	if not _carry:
		_begin_step()   # else keep the look from before the last update: a change it made isn't lost (O2)
	_carry = false
	burned_cells.clear()
	anim_stage.clear()
	_stage = 0
	var frozen := _frozen_now()
	if not _flip_fast(frozen):
		for i in color_map.size():
			if color_map[i] != EMPTY and not frozen.has(i):
				color_map[i] = next_color(color_map[i])
	_life_step()
	update_locks()
	var ticks := belt_ticks
	_run_belts()
	if belt_ticks != ticks:
		update_locks()   # only if belts ran (they may have moved things)
	_end_step()
	if auto_settle:
		settle()


## E on a big board: every red / blue / yellow block not frozen moves one
## colour on. Two neighbours that both move stay equal (or not) as before, so
## the blobs only change where a frozen blob touches a block that moves (they
## could become one colour). If none does, the layout stays good: move the
## colours blob by blob (cheap) and keep it, instead of rebuilding it all.
## Returns false (nothing done) when the slow way is needed.
static var flip_fast := true      # (tests switch it off to compare)
static var flip_fast_hits := 0
func _flip_fast(frozen: Dictionary) -> bool:
	if not flip_fast or color_map.size() < 4096:
		return false   # small boards: the plain loop is quick
	_layout_fresh()   # (rebuilt if it wasn't good: good now)
	if frozen != _frz or _frz_gen != _lay_gen:
		_frozen_now()
		if frozen != _frz:
			return false
	for t in range(0, _frz_edge.size(), 2):
		if next_color(color_map[_frz_edge[t + 1]]) == color_map[_frz_edge[t]]:
			return false
	var flipped := PackedInt32Array()
	for b in _blob_start.size() - 1:
		var a := _blob_start[b]
		var e := _blob_start[b + 1]
		var first := _blob_cells[a]
		var c := color_map[first]
		var nc := next_color(c)
		if nc == c or frozen.has(first):
			continue
		var cells := _blob_cells.slice(a, e)
		for i in cells:
			color_map[i] = nc
		flipped.append_array(cells)
	_lay_color = color_map.duplicate()
	if not look_all:
		look_cells.append_array(flipped)
	flip_fast_hits += 1
	return true


## One Game of Life generation for the Life blocks (see LIFE).
func _life_step() -> void:
	if not color_map.has(LIFE):
		return
	ensure_margin()   # free roam: room for births past the edge
	var alive: Array[int] = []
	for i in color_map.size():
		if color_map[i] == LIFE:
			alive.append(i)
	if alive.is_empty():
		return
	var count := {}   # cell -> Life neighbours
	for i in alive:
		var c := cell(i)
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var n := c + Vector2i(dx, dy)
				if in_bounds(n):
					var j := idx(n)
					count[j] = int(count.get(j, 0)) + 1
	var dies: Array[int] = []
	for i in alive:
		var k := int(count.get(i, 0))
		if k != 2 and k != 3:
			dies.append(i)
	var born: Array[int] = []
	for j in count:
		if int(count[j]) == 3 and _life_room(j):
			born.append(j)
	for i in dies:
		color_map[i] = EMPTY
		id_map[i] = EMPTY
		lock_mask[i] = 0
		lock_dir[i] = NO_LOCK
	for j in born:
		color_map[j] = LIFE
		id_map[j] = _new_id()


## Can a Life block be born on cell j? Only on a truly empty cell.
func _life_room(j: int) -> bool:
	return color_map[j] == EMPTY and hold_map[j] == EMPTY and piston_map[j] == EMPTY \
		and head_map[j] == EMPTY and floor_map[j] == EMPTY and char_at(cell(j)) == -1


## Everything that moves if the piece on cell `start` (or the player, when
## start is PLAYER) is pushed in direction d. The player pushes the row ahead,
## plus everything stuck to a grey block in it (grey is the only block that
## stays sticky for the player), as a list of anchor cells, with
## PLAYER standing for the player. Empty if the push is blocked by a locked black block
## or the board edge.
func _push_group(start: int, d: int, push_player: bool) -> Array[int]:
	_reset_contest()
	_by_piston = false
	var group: Array[int] = [start if is_ptok(start) else anchor(start)]
	var k := 0
	while k < group.size():
		var a := group[k]
		k += 1
		var cells: Array[Vector2i] = []
		if is_ptok(a):
			cells.append(players[ptok_k(a)])
		else:
			if is_immovable(a):
				return []  # black blocks locked by a black or wild hold can't move
			if is_toggle(color_map[a]):
				return []  # only pistons move toggle blocks
			if not push_player and hold_map[a] != EMPTY and hold_map[a] != PRISM:
				return []  # the player can't push holds: only pistons can
			# The prism can be pushed with another block (walking straight into
			# it is the win, handled in try_move, so it's never first in line).
			if not push_player and is_glue(color_map[a]):
				# Grey blocks are the only blocks that stay sticky when the
				# player pushes: whatever they stick to comes along.
				for sd in 4:
					var nb := cell(a) + DIRS[sd]
					if not in_bounds(nb):
						continue
					var o := anchor(idx(nb))
					# Holds stay put: the player can't move them, so grey just
					# comes away from them instead of locking up.
					if o != EMPTY and not group.has(o) and hold_map[o] == EMPTY and _pieces_stick(a, o):
						group.append(o)
			cells.append(cell(a))
			if piston_map[a] != EMPTY and is_extended(a):
				cells.append(cell(a) + DIRS[piston_map[a]])
		for c in cells:
			var nxt := c + DIRS[d]
			if not in_bounds(nxt):
				return []
			if not _floor_lets(a, nxt):
				return []  # only items and the player go onto conveyor belts
			var ck := char_at(nxt)
			if not push_player and ck != -1 and not (ck == _cur and nxt == player and d == DIRS.find(facing)):
				# A character in the way. The pusher's own cell is fine: it
				# steps forward in this same move, so a piece pushed up behind
				# it (e.g. from the bottom of a sticky group) takes its place.
				return []
			if push_player and ck != -1:
				if not is_ptok(a) and _passes_player(a):
					pass  # a kill block never shoves a character: it slides under them
				elif not group.has(ptok(ck)):
					group.append(ptok(ck))
			var other := anchor(idx(nxt))
			if other == EMPTY or other == a or group.has(other):
				continue
			if is_ptok(a):
				if _passes_player(other):
					continue  # a character can be on a kill block
				group.append(other)
				continue
			if not _resolve_contest(a, other):
				group.append(other)
	return group


var _moved_into := {}  # cells that something moved onto during this round
## Which settle round each piece last moved in during the current action (by
## entity id, plus "player"). Only used to stagger the animation; every round
## happens within the same action.
var anim_stage := {}
var _stage := 0


## Moves every piece in `group` one cell in direction d.
func _move_group(group: Array[int], d: int) -> void:
	for o in _burn_targets:
		if not group.has(o):
			_burn(o)  # a live kill block is moving into it
	var saved := []
	for a in group:
		if is_ptok(a):
			continue
		var head := EMPTY
		if piston_map[a] != EMPTY and is_extended(a):
			head = idx(cell(a) + DIRS[piston_map[a]])
		var fl := [EMPTY, EMPTY]
		if color_map[a] == EMPTY and hold_map[a] == EMPTY and piston_map[a] == EMPTY and is_off_tile(a):
			fl = [floor_map[a], floor_id[a]]   # an off toggle block slides along
			floor_map[a] = EMPTY
			floor_id[a] = EMPTY
		saved.append([a, color_map[a], hold_map[a], piston_map[a], id_map[a], lock_mask[a], head, _burn_movers.has(a), fl])
		color_map[a] = EMPTY
		hold_map[a] = EMPTY
		piston_map[a] = EMPTY
		id_map[a] = EMPTY
		lock_mask[a] = 0
		lock_dir[a] = NO_LOCK
		if head != EMPTY:
			head_map[head] = EMPTY
	for item in saved:
		var to := idx(cell(item[0]) + DIRS[d])
		if item[7]:
			burned_cells.append(cell(to))  # it moved into a live kill block and burned
			continue
		_moved_into[to] = true
		if item[4] != EMPTY:
			anim_stage[item[4]] = _stage
		color_map[to] = item[1]
		hold_map[to] = item[2]
		piston_map[to] = item[3]
		id_map[to] = item[4]
		lock_mask[to] = item[5]
		if item[6] != EMPTY:
			head_map[idx(cell(item[6]) + DIRS[d])] = item[3]
		if item[8][0] != EMPTY:
			floor_map[to] = item[8][0]
			floor_id[to] = item[8][1]
			if item[8][1] != EMPTY:
				anim_stage[item[8][1]] = _stage
	for a in group:
		if is_ptok(a):
			var k := ptok_k(a)
			players[k] += DIRS[d]
			anim_stage["p%d" % player_ids[k]] = _stage
	# Teleport blocks that were just pushed zoom on (after everything else has
	# landed, so they stop against it).
	for item in saved:
		if item[1] == TELEPORT and not item[7]:
			var to := idx(cell(item[0]) + DIRS[d])
			if color_map[to] == TELEPORT:
				_zoom(to, d)
	_reset_contest()


## A teleport block that was just pushed onto cell `at` zooms on in direction
## d until the next cell holds anything (a piece, a character, a belt) or the
## board ends. It never pushes what it stops against. A kill block doesn't
## stop it: the two break each other.
func _zoom(at: int, d: int) -> void:
	var c := cell(at)
	var start := c
	while true:
		var nxt := c + DIRS[d]
		if not in_bounds(nxt) or char_at(nxt) != -1:
			break
		var ni := idx(nxt)
		if color_map[ni] == KILL:
			if kill_live(ni):
				# Dashing into a live kill block breaks both.
				if c != start:
					zoom_trails.append([start, c])
				_burn(ni)
				_burn(idx(c))
				_update_kill()
				return
			# An off kill block is stepped over: the zoom goes on past it (and
			# past a row of them), or stops in front if the cell beyond is taken.
			var over := nxt
			while in_bounds(over) and color_map[idx(over)] == KILL and not kill_live(idx(over)):
				over += DIRS[d]
			if not in_bounds(over) or char_at(over) != -1 or occupied(idx(over)) or is_z_floor(idx(over)):
				break
			_move_piece(idx(c), idx(over))
			_passed[idx(over)] = true
			c = over
			continue
		if occupied(ni) or is_z_floor(ni):
			break
		_move_piece(idx(c), ni)
		_passed[ni] = true
		c = nxt
	if c != start:
		zoom_trails.append([start, c])


# ------------------------------------------------------- experimental pieces
# Full rules for every piece here: docs/EXPERIMENTAL_RULES.txt.

## Items: the small block and the prism. Items stick to nothing. Items,
## holds and the player are the only things that go onto conveyor belts.
func is_item(a: int) -> bool:
	if a < 0:
		return false
	var c := color_map[a]
	return c == SMALL or hold_map[a] == PRISM


## Can piece `a` share a cell with a conveyor belt? Only items, holds
## (junctions) and the player can.
func is_rider(a: int) -> bool:
	return a == PLAYER or is_item(a) or (a >= 0 and hold_map[a] != EMPTY)


## A conveyor belt: a Z-floor tile nothing else goes onto.
func is_z_floor(i: int) -> bool:
	return i >= 0 and i < floor_map.size() and floor_map[i] != EMPTY


func is_belt(i: int) -> bool:
	return i >= 0 and i < floor_map.size() and floor_map[i] >= 0 and floor_map[i] < 4


## Is the conveyor belt on cell i powered?
func belt_on(i: int) -> bool:
	return is_belt(i) and i < _belt_on.size() and _belt_on[i] == 1


## Can piece `a` (an anchor cell, or PLAYER) go onto cell `to`?
func _floor_lets(a: int, to: Vector2i) -> bool:
	return not is_z_floor(idx(to)) or is_rider(a)


## Pieces the player can share a cell with: an off kill block slides under them,
## and a live kill block moved onto them pops them.
func _passes_player(a: int) -> bool:
	return color_map[a] == KILL


func _pops_player(a: int) -> bool:
	return kill_live(a)


## Is the power block on cell i touching an observer (so its state comes from
## the observers: off unless something turns it on)?
func power_linked(i: int) -> bool:
	return i >= 0 and i < _linked.size() and _linked[i] == 1


func power_pulsing(i: int) -> bool:
	return id_map[i] != EMPTY and _pulsing.has(id_map[i])


## Is the power block on cell i inverted by a null block next to its
## observer (on, and off during a pulse)?
func power_inverted(i: int) -> bool:
	return i >= 0 and i < _inverted.size() and _inverted[i] == 1


## Is the power block on cell i flipped on by its Switches and Index blocks
## (an odd number of them holding it)?
func power_held(i: int) -> bool:
	return i >= 0 and i < _held.size() and _held[i] == 1


## The state an observer's power block rests in between Blinker pulses: every
## null inversion and every Switch / Index holding it flips it (two cancel
## out). A Blinker sharing that power block shows this: green
## indicator when it rests on, red when it rests off.
func power_resting(i: int) -> bool:
	return power_inverted(i) != power_held(i)


## Does the power block on cell i power things right now? An observer's power
## block is in its resting state (see power_resting), and a Blinker's pulse
## flips it for one round.
func power_working(i: int) -> bool:
	return color_map[i] == POWER and (not power_linked(i) or (power_resting(i) != power_pulsing(i)))


## The sides (DIRS indexes) the observer on cell i watches: every side without
## a power block, as long as it touches 1 to 3 power blocks (none or 4: none).
func sensor_sides(i: int) -> Array[int]:
	var out: Array[int] = []
	if i < _sensor_sides.size():
		for d in 4:
			if _sensor_sides[i] & (1 << d):
				out.append(d)
	return out


## The power blocks touching the sensor on cell i (its outputs).
func sensor_powers(i: int) -> Array[int]:
	var out: Array[int] = []
	for d in 4:
		var nb := cell(i) + DIRS[d]
		if in_bounds(nb) and color_map[idx(nb)] == POWER:
			out.append(idx(nb))
	return out


# ------------------------------------------------------------ layout cache

## What only depends on where the pieces are (the colour, hold, piston, head
## and floor maps): lists of the cells that matter and the red / blue blobs.
## It's rebuilt only when one of those maps changes, so a round in which only
## power changes (nearly every round of a machine) works on the machinery,
## not on every cell of the board.
var _lay_color := PackedInt32Array()
var _lay_hold := PackedInt32Array()
var _lay_piston := PackedInt32Array()
var _lay_head := PackedInt32Array()
var _lay_floor := PackedInt32Array()
var _lay_w := -1
var _lay_gen := 0                   # bumps on every rebuild
var _obs_cells: Array[int] = []     # every observer, in board order
var _watch_cells: Array[int] = []   # Blinkers, Index blocks and Switches
var _sensor_cells: Array[int] = []  # Blinkers
var _index_cells: Array[int] = []
var _switch_cells: Array[int] = []
var _hold_cells: Array[int] = []
var _piston_cells: Array[int] = []
var _kill_any := false
var _belt_any := false
var _power_cells := PackedInt32Array()
var _pw_blob_start := PackedInt32Array()  # power k touches _pw_blobs[start[k] .. start[k + 1]]
var _pw_blobs := PackedInt32Array()
var _blob_start := PackedInt32Array()     # blob b is _blob_cells[start[b] .. start[b + 1]]
var _blob_cells := PackedInt32Array()
var _blob_pw_start := PackedInt32Array()  # blob b touches powers _blob_pws[start[b] .. start[b + 1]]
var _blob_pws := PackedInt32Array()
var _pw_work := PackedByteArray()   # was power k working at the last _update_power
var _blob_on := PackedByteArray()   # was blob b powered at the last _update_power
var _power_gen := -1                # the layout _powered was built for
var _sensor_gen := -1               # the layout the observer sides were worked out for
var _trig_memo := {}                # (cell << 4 | sides) -> power blocks _sensor_triggered gives
var _margin_gen := -1
var _margin_players: Array[Vector2i] = []
var _margin_w := -1
var _rw_start := PackedInt32Array()  # Relay r watches _rw_cell[start[r] .. start[r + 1]]
var _rw_cell := PackedInt32Array()   # a red / blue cell on a watched side
var _rw_bit := PackedInt32Array()    # which side it is (1 << d)
var _lay_id := PackedInt32Array()
var _blob_of := PackedInt32Array()   # cell -> its red / blue blob, or -1
var _pw_k := PackedInt32Array()      # cell -> its index in _power_cells, or -1
var _pw_by_id := {}                  # power block id -> its index in _power_cells
var _blob_rel_start := PackedInt32Array()  # Relays watching blob b: _blob_rels[start[b] .. start[b + 1]]
var _blob_rels := PackedInt32Array()
# Event-driven rounds: a Relay is only looked at again when a blob it watches
# switched, and a power block only when something that drives it changed.
var _held_relay := PackedByteArray() # the Relays' share of _held
var _rel_gen := -1                   # the sides _held_relay was built for
var _rel_scan_all := true            # look at every Relay next time
var _rel_dirty: Array[int] = []      # Relays to look at next time
var _rel_mark := PackedByteArray()
var _pw_full := true                 # look at every power block next time
var _pw_cand: Array[int] = []        # power blocks (indexes) whose drive may have changed
var _blob_changed: Array[int] = []    # blobs that turned on / off in the last _update_power
var _sw_out := {}                     # Switch cell -> the power blocks it flips right now
var _blob_sw := {}                    # blob -> the Switch cells watching it
var _sw_blob_gen := -1                # the layout _blob_sw was built for
var _sw_full_gen := -1                # the layout the Switches were last worked out in full for
var _sw_players: Array[Vector2i] = [] # where the players were then
var _sw_dirty := {}                   # Switch cells to look at again (a colour flip, W4)
var _last_pulse: Array = []          # the pulsing ids at the last _update_power
var _toggle_any := false
var _switch_any := false
var _quiet_gen := -1
## For the board: cells whose look may have changed since it last asked
## (power switched, a blob lit up), or everything (look_all).
var look_all := true
var look_cells: Array[int] = []                 # the layout whose (empty) holds, belts and kill blocks are worked out


## The cells with a hold (or the prism), in board order.
func hold_cells() -> Array[int]:
	_layout_fresh()
	return _hold_cells


## Rebuilds the layout cache if a map changed since. Returns true if it was
## still good.
func _layout_fresh() -> bool:
	if _lay_w == width and color_map == _lay_color and hold_map == _lay_hold \
			and piston_map == _lay_piston and head_map == _lay_head and floor_map == _lay_floor \
			and id_map == _lay_id:
		return true
	_lay_w = width
	_lay_id = id_map.duplicate()
	_lay_color = color_map.duplicate()
	_lay_hold = hold_map.duplicate()
	_lay_piston = piston_map.duplicate()
	_lay_head = head_map.duplicate()
	_lay_floor = floor_map.duplicate()
	_lay_gen += 1
	look_all = true
	_rebuild_layout()
	return false


func _rebuild_layout() -> void:
	var n := color_map.size()
	var w := width
	var h := height
	_obs_cells.clear()
	_watch_cells.clear()
	_sensor_cells.clear()
	_index_cells.clear()
	_switch_cells.clear()
	_hold_cells.clear()
	_piston_cells.clear()
	_kill_any = color_map.has(KILL)
	_toggle_any = color_map.has(TOGGLE) or floor_map.has(FLOOR_TOGGLE)
	_switch_any = color_map.has(SWITCH)
	_belt_any = false
	for k in 4:
		if floor_map.has(k) or color_map.has(BELT_BLOCK + k):
			_belt_any = true
	var pw: Array[int] = []
	var blob_of := PackedInt32Array()
	blob_of.resize(n)
	blob_of.fill(-1)
	var bstart: Array[int] = []
	var bcells: Array[int] = []
	for i in n:
		var c := color_map[i]
		if c >= SENSOR:
			if is_observer(c):
				_obs_cells.append(i)
				if is_sensor(c) or c == INDEX or c == SWITCH:
					_watch_cells.append(i)
				if is_sensor(c):
					_sensor_cells.append(i)
				elif c == INDEX:
					_index_cells.append(i)
				elif c == SWITCH:
					_switch_cells.append(i)
		elif c == POWER:
			pw.append(i)
		if hold_map[i] != EMPTY:
			_hold_cells.append(i)
		if piston_map[i] != EMPTY:
			_piston_cells.append(i)
		if blob_of[i] == -1 and _coloured(i):
			# a new red / blue blob: every same-colour block joined to it
			var b := bstart.size()
			bstart.append(bcells.size())
			blob_of[i] = b
			bcells.append(i)
			var k := bcells.size() - 1
			while k < bcells.size():
				var j: int = bcells[k]
				k += 1
				var x := j % w
				var y := j / w
				for d in 4:
					var nx := x + DX[d]
					var ny := y + DY[d]
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var ni := ny * w + nx
					if blob_of[ni] == -1 and color_map[ni] == c:
						blob_of[ni] = b
						bcells.append(ni)
	var nb := bstart.size()
	bstart.append(bcells.size())
	_blob_of = blob_of
	_pw_k.resize(n)
	_pw_k.fill(-1)
	_pw_by_id.clear()
	for k in pw.size():
		_pw_k[pw[k]] = k
		if id_map[pw[k]] != EMPTY:
			_pw_by_id[id_map[pw[k]]] = k
	_blob_start = PackedInt32Array(bstart)
	_blob_cells = PackedInt32Array(bcells)
	_power_cells = PackedInt32Array(pw)
	var pstart: Array[int] = []
	var pblobs: Array[int] = []
	var per_blob := []
	per_blob.resize(nb)
	for b in nb:
		per_blob[b] = []
	for k in pw.size():
		pstart.append(pblobs.size())
		var x := pw[k] % w
		var y := pw[k] / w
		var mine: Array[int] = []
		for d in 4:
			var nx := x + DX[d]
			var ny := y + DY[d]
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var b := blob_of[ny * w + nx]
			if b != -1 and not mine.has(b):
				mine.append(b)
				pblobs.append(b)
				per_blob[b].append(k)
	pstart.append(pblobs.size())
	_pw_blob_start = PackedInt32Array(pstart)
	_pw_blobs = PackedInt32Array(pblobs)
	var qstart: Array[int] = []
	var qpws: Array[int] = []
	for b in nb:
		qstart.append(qpws.size())
		qpws.append_array(per_blob[b])
	qstart.append(qpws.size())
	_blob_pw_start = PackedInt32Array(qstart)
	_blob_pws = PackedInt32Array(qpws)


## sensor_powers, remembered per layout.
func _powers_of(i: int) -> PackedInt32Array:
	var key := -1 - i
	var got = _trig_memo.get(key)
	if got != null:
		return got
	var out := PackedInt32Array(sensor_powers(i))
	_trig_memo[key] = out
	return out


## _sensor_triggered, remembered per layout (it only depends on the layout).
func _triggered(i: int, sides: int) -> PackedInt32Array:
	var key := (i << 4) | sides
	var got = _trig_memo.get(key)
	if got != null:
		return got
	var hits: Array[int] = []
	for d in 4:
		if sides & (1 << d):
			hits.append(d)
	var out := PackedInt32Array(_sensor_triggered(i, hits))
	_trig_memo[key] = out
	return out


## Which power blocks belong to observers, which sides each observer watches,
## and which power blocks a Switch or an Index holds on.
## 1 power block: the opposite side. 2 (side by side or opposite): the other
## two sides. 3: the last side. 4: nothing.
var _relays: Array[int] = []   # cells with a Relay (misc), for _relay_step
func _update_sensors() -> void:
	var n := color_map.size()
	_layout_fresh()
	if _sensor_gen != _lay_gen or _sensor_sides.size() != n:
		_sensor_gen = _lay_gen
		_trig_memo.clear()
		_update_sensor_sides()
	if _rel_gen != _sensor_gen or _held_relay.size() != n:
		# the Relays' share of _held, from scratch
		_rel_gen = _sensor_gen
		_held_relay.resize(n)
		_held_relay.fill(0)
		for i in _relays:
			var seen := int(_relay.get(id_map[i], 0)) & _sensor_sides[i]
			if seen != 0:
				for p in _triggered(i, seen):
					_held_relay[p] ^= 1
		_rel_scan_all = true
		_rel_dirty.clear()
		_rel_mark.resize(_relays.size())
		_rel_mark.fill(0)
		_pw_full = true
	_held = _held_relay.duplicate()
	# Switches flip their power blocks while a watched side is occupied; an
	# Index flips them while its bit for them is 1. Several observers can share
	# one power block: each flips it, so any one of them changing flips it
	# (like a staircase light switch).
	if _sw_full_gen == _sensor_gen and _sensor_gen == _lay_gen and _sw_players == players:
		# Nothing moved since the Switches were last worked out in full: keep
		# what each one holds; update_locks rechecks the ones whose wire changed.
		for i in _sw_out:
			for p in _sw_out[i]:
				_held[p] ^= 1
	else:
		_sw_out.clear()
		for i in _switch_cells:
			var outp := _sensor_triggered(i, switch_sides(i))
			_sw_out[i] = outp
			for p in outp:
				_held[p] ^= 1
		_sw_full_gen = _sensor_gen
		_sw_players = players.duplicate()
		_sw_dirty.clear()
	if not _index_bits.is_empty():
		for i in _index_cells:
			for p in _powers_of(i):
				if _index_bits.has(Vector2i(id_map[i], id_map[p])):
					_held[p] ^= 1


## The layout half of _update_sensors: which power blocks belong to observers,
## the sides each observer watches, and the null inversions.
func _update_sensor_sides() -> void:
	var n := color_map.size()
	_relays.clear()
	_linked.resize(n)
	_linked.fill(0)
	_sensor_sides.resize(n)
	_sensor_sides.fill(0)
	_inverted.resize(n)
	_inverted.fill(0)
	for i in _obs_cells:
		if color_map[i] == RELAY:
			_relays.append(i)
		var powered := 0
		var nulled := false
		var ix := i % width
		var iy := i / width
		for d in 4:
			var nx := ix + DX[d]
			var ny := iy + DY[d]
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var nc := color_map[ny * width + nx]
			if nc == POWER:
				_linked[ny * width + nx] = 1
				powered |= 1 << d
			elif nc == NULL_BLOCK:
				nulled = true
		var count := 0
		for d in 4:
			if powered & (1 << d):
				count += 1
		# Inverting: a null block on any side of the sensor inverts it. Two
		# opposite power blocks (an AND gate) are inverted together. Otherwise
		# each power block's axis is inverted, except an axis whose far side IS
		# the null block (that one stays normal, watching the null).
		var gate := powered == 3 or powered == 12
		if nulled:
			for d in 4:
				if powered & (1 << d):
					var far := cell(i) + DIRS[d ^ 1]
					if gate or not (in_bounds(far) and color_map[idx(far)] == NULL_BLOCK):
						_inverted[idx(cell(i) + DIRS[d])] ^= 1
		if count == 1:
			for d in 4:
				if powered & (1 << d):
					_sensor_sides[i] = 1 << (d ^ 1)
		elif count == 2 or count == 3:
			_sensor_sides[i] = 15 & ~powered
	# What each Relay watches: the red / blue cells on its watched sides.
	_rw_start.resize(_relays.size() + 1)
	var cells: Array[int] = []
	var bits: Array[int] = []
	for r in _relays.size():
		_rw_start[r] = cells.size()
		var i := _relays[r]
		var x := i % width
		var y := i / width
		for d in 4:
			if _sensor_sides[i] & (1 << d):
				var nx := x + DX[d]
				var ny := y + DY[d]
				if nx >= 0 and ny >= 0 and nx < width and ny < height and _coloured(ny * width + nx):
					cells.append(ny * width + nx)
					bits.append(1 << d)
	_rw_start[_relays.size()] = cells.size()
	_rw_cell = PackedInt32Array(cells)
	_rw_bit = PackedInt32Array(bits)
	# and the other way round: the Relays watching each blob
	var nb := _blob_start.size() - 1
	var per := []
	per.resize(nb)
	for b in nb:
		per[b] = []
	for r in _relays.size():
		for t in range(_rw_start[r], _rw_start[r + 1]):
			var b := _blob_of[_rw_cell[t]]
			if b != -1 and not per[b].has(r):
				per[b].append(r)
	var bs: Array[int] = []
	var br: Array[int] = []
	for b in nb:
		bs.append(br.size())
		br.append_array(per[b])
	bs.append(br.size())
	_blob_rel_start = PackedInt32Array(bs)
	_blob_rels = PackedInt32Array(br)


## Is anything on cell c: a block, item, junction, piston, piston head or a
## character? (What a Switch or an Index counts as occupied. Belts don't count:
## they're the floor.)
func cell_occupied(c: Vector2i) -> bool:
	if not in_bounds(c):
		return false
	var i := idx(c)
	if char_at(c) != -1:
		return true
	if _unseen(i):
		return hold_map[i] != EMPTY or piston_map[i] != EMPTY or head_map[i] != EMPTY
	return occupied(i)


## The watched sides of the observer on cell i that are occupied.
func occupied_sides(i: int) -> Array[int]:
	var out: Array[int] = []
	for d in sensor_sides(i):
		if cell_occupied(cell(i) + DIRS[d]):
			out.append(d)
	return out


## The watched sides of Switch i that are "on": occupied, and flipped once
## more for every colour change an ON red / blue block made there (W4). An
## empty side is always off and forgets its flips, so a Switch with nothing
## in front never holds anything (W5).
func switch_sides(i: int) -> Array[int]:
	var out: Array[int] = []
	for d in sensor_sides(i):
		var key := Vector2i(id_map[i], d)
		if not cell_occupied(cell(i) + DIRS[d]):
			# an empty side is always off, and keeps no flip behind (W5)
			_switch_flips.erase(key)
		elif not _switch_flips.has(key):
			out.append(d)
	return out


## Switches: an ON red / blue block on a watched side changing colour since
## _begin_step flips that side (W4). Returns true if any side flipped.
func _switch_edges() -> bool:
	var flipped := false
	if _watch.is_empty():
		return false
	_layout_fresh()
	for i in _switch_cells:
		if not _watch.has(id_map[i]) or _sensor_sides[i] == 0:
			continue
		var w: Array = _watch[id_map[i]]
		if _sensor_sides[i] != w[1] or cell(i) != w[0]:
			continue
		for d in sensor_sides(i):
			if _recoloured(w[2][d], _sig(cell(i) + DIRS[d])):
				var key := Vector2i(id_map[i], d)
				if _switch_flips.has(key):
					_switch_flips.erase(key)
				else:
					_switch_flips[key] = true
				_sw_dirty[i] = true
				flipped = true
	return flipped


## The Index bit for the power block on cell p, as set by the Index on cell
## i: true is 1.
func index_bit(i: int, p: int) -> bool:
	return _index_bits.has(Vector2i(id_map[i], id_map[p]))


## Conveyor belts joined up, down, left or right form a chain. A chain is on
## while a working power block touches one of its belts from the side (not at
## the belt's input or output end).
func _update_belts() -> void:
	var n := floor_map.size()
	_belt_on.resize(n)
	_belt_on.fill(0)
	_belt_frozen.resize(n)
	_belt_frozen.fill(0)
	if not _belt_any:
		return   # no belts (the layout cache knows)
	# Every belt, on the floor or as a block (an off one), with its direction.
	var dir := PackedInt32Array()
	dir.resize(n)
	dir.fill(EMPTY)
	var any := false
	for i in n:
		var f := floor_map[i]
		if f >= 0 and f < 4:
			dir[i] = f
			any = true
		else:
			var c := color_map[i]
			if c >= BELT_BLOCK and c < BELT_BLOCK + 4:
				dir[i] = c - BELT_BLOCK
				any = true
	if not any:
		return   # no belts: nothing to do (the common case)
	var w := width
	var stack: Array[int] = []
	for i in n:
		if dir[i] == EMPTY:
			continue
		var x := i % w
		var y := i / w
		for d in 4:
			if d == dir[i] or d == (dir[i] ^ 1):
				continue  # the ends of a belt don't take power
			var nx := x + DX[d]
			var ny := y + DY[d]
			if nx >= 0 and ny >= 0 and nx < w and ny < height and power_working(ny * w + nx):
				_belt_on[i] = 1
				stack.append(i)
				break
	while not stack.is_empty():
		var j: int = stack.pop_back()
		var x := j % w
		var y := j / w
		for d in 4:
			var nx := x + DX[d]
			var ny := y + DY[d]
			if nx < 0 or ny < 0 or nx >= w or ny >= height:
				continue
			var ni := ny * w + nx
			if dir[ni] != EMPTY and _belt_on[ni] == 0:
				_belt_on[ni] = 1
				stack.append(ni)
	# On belts lie on the floor; off ones stand up as pushable blocks (once
	# nothing is on them).
	for i in n:
		if dir[i] == EMPTY:
			continue
		if _belt_on[i] == 1 and is_belt_block(color_map[i]):
			floor_map[i] = dir[i]
			floor_id[i] = id_map[i]
			color_map[i] = EMPTY
			id_map[i] = EMPTY
		elif _belt_on[i] == 0 and is_belt(i) and not occupied(i) and char_at(cell(i)) == -1:
			color_map[i] = BELT_BLOCK + dir[i]
			if floor_id[i] == EMPTY:
				floor_id[i] = _new_id()
			id_map[i] = floor_id[i]
			floor_id[i] = EMPTY
			floor_map[i] = EMPTY
	# A null block touching a chain of on belts pauses it: still on, but E
	# carries nothing and you walk on it freely.
	var seen := PackedByteArray()
	seen.resize(n)
	for i in n:
		if _belt_on[i] == 0 or seen[i] == 1 or floor_map[i] < 0 or floor_map[i] > 3:
			continue
		var chain: Array[int] = [i]
		seen[i] = 1
		var nulled := false
		var k := 0
		while k < chain.size():
			var j := chain[k]
			k += 1
			var jx := j % w
			var jy := j / w
			for d in 4:
				var nx := jx + DX[d]
				var ny := jy + DY[d]
				if nx < 0 or ny < 0 or nx >= w or ny >= height:
					continue
				var ni := ny * w + nx
				if color_map[ni] == NULL_BLOCK:
					nulled = true
				if _belt_on[ni] == 1 and seen[ni] == 0 and floor_map[ni] >= 0 and floor_map[ni] < 4:
					seen[ni] = 1
					chain.append(ni)
		if nulled:
			for j in chain:
				_belt_frozen[j] = 1


## An id for a piece that comes into being in play (an off belt standing up).
## Board arrays are sized by entity_count, so ids come from a reserved pool.
func _new_id() -> int:
	var id := entity_count
	entity_count += 1
	return id


## Is the belt on cell i on, but paused by a null block?
func belt_paused(i: int) -> bool:
	return i < _belt_frozen.size() and _belt_frozen[i] == 1


## Does the belt on cell i run (on and not paused)? Only running belts carry
## things on E and make one-way paths.
func belt_running(i: int) -> bool:
	return belt_on(i) and not belt_paused(i)


## What an observer sees on cell c.
func _sig(c: Vector2i) -> Array:
	if not in_bounds(c):
		return []
	var i := idx(c)
	if _unseen(i):
		# an off red / blue block: the observer sees an empty cell
		return [EMPTY, hold_map[i], piston_map[i], head_map[i], floor_map[i], EMPTY, char_at(c) != -1, kill_live(i)]
	return [color_map[i], hold_map[i], piston_map[i], head_map[i], floor_map[i], id_map[i], char_at(c) != -1, kill_live(i)]


## Is the block on cell i an OFF coloured block (red / blue that no power
## block powers)? The Blinker, the Switch and the Index don't see it: only ON
## coloured blocks trigger them (O1). The Relay reads power, not blocks.
func _unseen(i: int) -> bool:
	return _coloured(i) and (i >= _powered.size() or _powered[i] == 0)


## What's in front of a Blinker that moved, to tell whether it moved with the
## Blinker: _sig without the floor (sliding over belts isn't a change).
static func _front(sig: Array) -> Array:
	if sig.is_empty():
		return []
	return [sig[0], sig[1], sig[2], sig[3], sig[5], sig[6], sig[7]]


## Did the same piece stay on a cell (signatures `before` and `now`) but
## change colour, like a red block turning blue on E?
static func _recoloured(before: Array, now: Array) -> bool:
	if before.is_empty() or now.is_empty():
		return false
	return before[5] != EMPTY and before[5] == now[5] and before[0] != now[0]


## Was anything (a piece or a character) on the cell that `sig` describes?
static func _sig_occupied(sig: Array) -> bool:
	if sig.is_empty():
		return false
	return sig[0] != EMPTY or sig[1] != EMPTY or sig[2] != EMPTY or sig[3] != EMPTY or sig[6]


## Starts an action or a piston round: remembers what every observer sees.
## The observers _begin_step must remember, for this layout: all of them but
## the Switches whose watched cells can never change colour (not red / blue,
## or frozen by a null). Such a Switch only follows what's there (W1), which
## update_locks works out; its colour flips (W4) can't happen.
var _wl := PackedInt32Array()
var _wl_gen := -1
func _watch_list() -> PackedInt32Array:
	if _wl_gen == _lay_gen:
		return _wl
	_wl_gen = _lay_gen
	_wl = PackedInt32Array()
	var frz := {}
	if not _switch_cells.is_empty() and color_map.has(NULL_BLOCK):
		frz = _frozen_now()
	for i in _watch_cells:
		if color_map[i] == SWITCH:
			var fixed := true
			for d in sensor_sides(i):
				var c := cell(i) + DIRS[d]
				if not in_bounds(c):
					continue
				var j := idx(c)
				var cj := color_map[j]
				if cj != EMPTY and next_color(cj) != cj and not frz.has(j):
					fixed = false
			if fixed:
				continue
		_wl.append(i)
	return _wl


func _begin_step() -> void:
	_watch.clear()
	_passed.clear()
	if not color_map.has(SENSOR) and not color_map.has(SENSOR_AND) and not color_map.has(INDEX) and not color_map.has(SWITCH):
		return   # no Blinker, Index or Switch: nothing needs watching
	_layout_fresh()
	for i in _watch_list():
		if i < _sensor_sides.size() and _sensor_sides[i] != 0:
			var sigs := {}
			for d in sensor_sides(i):
				sigs[d] = _sig(cell(i) + DIRS[d])
			_watch[id_map[i]] = [cell(i), _sensor_sides[i], sigs]


## Blinkers that saw a change since _begin_step. Returns the power-block ids
## they pulse.
## - Standing still, a Blinker fires when what's on a cell it watches changed
##   (a piece or a character came or went, a block changed colour, a piston
##   head came out, a kill block switched...).
## - Moved (pushed or pulled, any way), it fires when what's in front of a
##   watched side didn't move with it: it slid up to something, or away from
##   something. Something that moved with it (a block it pushes ahead, a
##   character pushing it from that side) is no change, and neither is empty
##   floor before and after.
## A Blinker whose power blocks changed during the step starts afresh: no pulse.
func _sensor_pulses() -> Dictionary:
	var out := {}
	if _watch.is_empty():
		return out
	_layout_fresh()
	for i in _sensor_cells:
		if not _watch.has(id_map[i]) or _sensor_sides[i] == 0:
			continue
		var w: Array = _watch[id_map[i]]
		if _sensor_sides[i] != w[1]:
			continue
		var moved: bool = cell(i) != w[0]
		var hits: Array[int] = []
		for d in sensor_sides(i):
			var now := _sig(cell(i) + DIRS[d])
			var before: Array = w[2][d]
			var seen := cell(i) + DIRS[d]
			var passed := in_bounds(seen) and _passed.has(idx(seen))  # a teleport block zoomed through it
			if (_front(now) != _front(before) or passed) if moved else (now != before or passed):
				hits.append(d)
		if hits.is_empty():
			continue
		for p in _sensor_triggered(i, hits):
			if id_map[p] != EMPTY:
				out[id_map[p]] = true
	return out


## Index blocks: a watched side that went from empty to occupied since
## _begin_step (a rising edge), or whose block changed colour (red <-> blue on
## E, like a Blinker sees), flips the Index's bit for the power block(s) that
## side drives (the same ones a Blinker would pulse). Something leaving is no
## edge. Its bit stays put until the next edge. Returns true if any bit flipped.
func _index_edges() -> bool:
	var flipped := false
	if _watch.is_empty():
		return false
	_layout_fresh()
	for i in _index_cells:
		if not _watch.has(id_map[i]) or _sensor_sides[i] == 0:
			continue
		var w: Array = _watch[id_map[i]]
		if _sensor_sides[i] != w[1]:
			continue
		var rising: Array[int] = []
		var recoloured := false
		for d in sensor_sides(i):
			var c := cell(i) + DIRS[d]
			if not _sig_occupied(w[2][d]) and cell_occupied(c):
				rising.append(d)
			elif _recoloured(w[2][d], _sig(c)):
				rising.append(d)
				recoloured = true
		if sensor_and(i):
			# AND gate: flips when its watched sides become all occupied, or
			# when they're all occupied and one of them changes colour.
			var before := true
			var now := true
			for d in sensor_sides(i):
				before = before and _sig_occupied(w[2][d])
				now = now and cell_occupied(cell(i) + DIRS[d])
			rising.clear()
			if now and (not before or recoloured):
				rising.append_array(sensor_sides(i))
		if rising.is_empty():
			continue
		for p in _sensor_triggered(i, rising):
			if id_map[p] == EMPTY:
				continue
			var key := Vector2i(id_map[i], id_map[p])
			if _index_bits.has(key):
				_index_bits.erase(key)
			else:
				_index_bits[key] = true
			flipped = true
	return flipped


## The power blocks of observer i that a change on `hits` (sides) drives. A
## power block's axis is it and the side opposite it: a change there drives
## it, and only it. Two power blocks opposite each other make an AND gate
## that drives both (both watched sides: for a Blinker both change in the
## same step, for a Switch both are occupied). Two side by side are no gate:
## each is driven only by the side opposite it.
func _sensor_triggered(i: int, hits: Array[int]) -> Array[int]:
	var out: Array[int] = []
	var pair := sensor_pair(i)
	if not pair.is_empty():
		var need := 2 if sensor_and(i) else 1
		if need == 2 and is_sensor(color_map[i]):
			# A watched side that is a null block never changes: one is enough.
			for d in sensor_sides(i):
				var nb := cell(i) + DIRS[d]
				if in_bounds(nb) and color_map[idx(nb)] == NULL_BLOCK:
					need = 1
		if hits.size() >= need:
			out.append_array(pair)
		return out
	for d in hits:
		var p := sensor_opposite_power(i, d)
		if p != EMPTY:
			out.append(p)
	return out


## The two power blocks of an observer whose two power blocks are opposite
## each other (an AND gate: it watches the other two sides), or [].
func sensor_pair(i: int) -> Array[int]:
	if not sensor_and(i):
		return []
	return sensor_powers(i)


## Is observer i an AND gate (power on exactly two opposite sides)? Two power
## blocks side by side are no gate: each follows its own opposite side.
func sensor_and(i: int) -> bool:
	var ps := sensor_powers(i)
	if ps.size() != 2:
		return false
	var a := cell(ps[0])
	var b := cell(ps[1])
	return a.x == b.x or a.y == b.y


## The power block on the side of observer i opposite side d, or EMPTY.
func sensor_opposite_power(i: int, d: int) -> int:
	var c := cell(i) - DIRS[d]
	if in_bounds(c) and color_map[idx(c)] == POWER:
		return idx(c)
	return EMPTY


## Ends an action: Blinkers that saw a change pulse their power block for the
## next piston round, and Index blocks that saw a rising edge flip.
func _end_step() -> void:
	var pulses := _sensor_pulses()
	var flipped := _index_edges()
	flipped = _switch_edges() or flipped
	if pulses.is_empty() and not flipped:
		return
	_pulsing.merge(pulses)
	_look_before_update()
	update_locks()


## Remember what the observers see BEFORE an update that observers caused
## (a pulse, an Index or Switch flip, a Relay): the power it switches turns
## wires on and off, and the next round compares against this, so an
## observer watching such a wire sees it change (O2).
var _carry := false
func _look_before_update() -> void:
	_begin_step()
	_carry = true


## Powered conveyor belts carry the items and the player on them one cell in
## their direction. Nothing gets pushed: a rider only moves into a free cell
## (or one a rider ahead just left).
func _run_belts() -> void:
	# A contact ends once that small block no longer touches that sensor.
	for rid in _belt_contact.keys():
		var at := id_map.find(rid)
		var still := false
		if at != -1:
			for dd in 4:
				var nb := cell(at) + DIRS[dd]
				if in_bounds(nb) and id_map[idx(nb)] == _belt_contact[rid]:
					still = true
		if not still:
			_belt_contact.erase(rid)
	if not _belt_on.has(1):
		return   # no running belts
	var riders: Array[int] = []
	var any := false
	for i in floor_map.size():
		if not belt_running(i):
			continue
		any = true
		if is_item(i) or hold_map[i] != EMPTY or char_at(cell(i)) != -1:
			riders.append(i)
	if any:
		belt_ticks += 1
	var moved := {}
	var progress := true
	while progress:
		progress = false
		for i in riders:
			if moved.has(i):
				continue
			var ck := char_at(cell(i))
			var is_player := ck != -1 and not is_item(i) and hold_map[i] == EMPTY
			var d := floor_map[i]
			var to := cell(i) + DIRS[d]
			if not in_bounds(to) or char_at(to) != -1:
				continue
			var t := idx(to)
			if is_player:
				if hold_map[t] == PRISM or not occupied(t) or color_map[t] == KILL:
					players[ck] = to
				else:
					continue
				anim_stage["p%d" % player_ids[ck]] = _stage
			else:
				if occupied(t):
					if hold_map[i] != EMPTY and hold_map[i] != PRISM:
						# A junction on a belt pushes what's in its way (the
						# row ahead, like you would) and follows; a teleport
						# block it pushes zooms off. A row that can't move
						# (pinned: bedrock, a wall, the edge) stops it.
						if color_map[t] == TELEPORT:
							var beyond := cell(t) + DIRS[d]
							if in_bounds(beyond) and not occupied(idx(beyond)) and not is_z_floor(idx(beyond)) and char_at(beyond) == -1:
								var b := idx(beyond)
								_move_piece(t, b)
								_zoom(b, d)
								_move_piece(i, t)
								moved[i] = true
								progress = true
						elif not belt_running(t):
							var group := _push_group(t, d, false)
							if not group.is_empty():
								_move_group(group, d)
								if not occupied(t):
									_move_piece(i, t)
									moved[i] = true
									progress = true
						continue
					if color_map[i] == SMALL and color_map[t] != KILL and color_map[t] != TELEPORT and not belt_running(t):
						# A small block on a belt pushes the row ahead of it, as
						# you would (power, null, observers, red, blue, black,
						# dark purple...), and follows.
						var row := _push_group(t, d, false)
						if not row.is_empty():
							_move_group(row, d)
							if not occupied(t):
								_move_piece(i, t)
								moved[i] = true
								progress = true
								continue
					if color_map[i] == SMALL and _small_hits(i, t, d):
						moved[i] = true
						progress = true
					continue
				_move_piece(i, t)
				_belt_contact.erase(id_map[t])
			moved[i] = true
			progress = true
	# Riders still stuck may be waiting on each other round a loop: a ring of
	# 3 or more riders, each heading into the next one's cell. The whole ring
	# moves together, so a full loop keeps turning. (Two riders heading
	# straight into each other just block.)
	var stuck := {}
	for i in riders:
		if not moved.has(i):
			stuck[i] = true
	for start in stuck.keys():
		if moved.has(start):
			continue
		var ring: Array[int] = [start]
		var cur: int = start
		var closed := false
		while true:
			var to := cell(cur) + DIRS[floor_map[cur]]
			if not in_bounds(to):
				break
			var t := idx(to)
			if t == start:
				closed = ring.size() >= 3
				break
			if not stuck.has(t) or moved.has(t) or ring.has(t) or not is_belt(t):
				break
			ring.append(t)
			cur = t
		if closed:
			_turn_ring(ring)
			for r in ring:
				moved[r] = true


## A small (white) block a belt carries into something:
## - a kill block that's on: both are destroyed (an off one stops it);
## - a teleport block: it's pushed (and zooms), the small block follows;
## - a Blinker: its power blocks pulse, once per contact (it stays put).
## Returns true if the small block moved or was destroyed.
func _small_hits(i: int, t: int, d: int) -> bool:
	var c := color_map[t]
	if c == KILL:
		if not kill_live(t):
			return false  # an off kill block just stops it (for now)
		_burn(t)
		_burn(i)
		return true
	if c == TELEPORT:
		# It's pushed (and zooms off); the small block follows.
		var beyond := cell(t) + DIRS[d]
		if in_bounds(beyond) and not occupied(idx(beyond)) and not is_z_floor(idx(beyond)) and char_at(beyond) == -1:
			var b := idx(beyond)
			_move_piece(t, b)
			_zoom(b, d)
			_move_piece(i, t)
			return true
		return false
	if is_sensor(c):
		var rid := id_map[i]
		if _belt_contact.get(rid, EMPTY) != id_map[t]:
			_belt_contact[rid] = id_map[t]
			# The small block touches the sensor on side d ^ 1: that's a
			# change on that side.
			var side: Array[int] = [d ^ 1]
			for q in _sensor_triggered(t, side):
				if id_map[q] != EMPTY:
					_pulsing[id_map[q]] = true
		return false
	return false


## Moves every rider in `ring` (cells, each heading into the next) one step
## along its belt, all at once.
func _turn_ring(ring: Array[int]) -> void:
	var saved := []
	for r in ring:
		var ck := char_at(cell(r))
		var is_player := ck != -1 and color_map[r] == EMPTY and hold_map[r] == EMPTY
		saved.append([r, color_map[r], hold_map[r], id_map[r], ck if is_player else -1])
		color_map[r] = EMPTY
		hold_map[r] = EMPTY
		id_map[r] = EMPTY
		lock_mask[r] = 0
		lock_dir[r] = NO_LOCK
	for item in saved:
		var to := cell(item[0]) + DIRS[floor_map[item[0]]]
		if item[4] != -1:
			players[item[4]] = to
			anim_stage["p%d" % player_ids[item[4]]] = _stage
			continue
		var t := idx(to)
		color_map[t] = item[1]
		hold_map[t] = item[2]
		id_map[t] = item[3]
		if item[3] != EMPTY:
			anim_stage[item[3]] = _stage


## Moves the single piece on cell a to cell b (which must be empty).
func _move_piece(a: int, b: int) -> void:
	color_map[b] = color_map[a]
	hold_map[b] = hold_map[a]
	id_map[b] = id_map[a]
	if id_map[b] != EMPTY:
		anim_stage[id_map[b]] = _stage
	color_map[a] = EMPTY
	hold_map[a] = EMPTY
	id_map[a] = EMPTY
	lock_mask[a] = 0
	lock_dir[a] = NO_LOCK


## Takes the piece on cell a off the board quietly (no burn puff).
func _remove(a: int) -> void:
	color_map[a] = EMPTY
	hold_map[a] = EMPTY
	piston_map[a] = EMPTY
	id_map[a] = EMPTY
	lock_mask[a] = 0
	lock_dir[a] = NO_LOCK


# ------------------------------------------------------------ kill blocks

const CONTEST_NONE := 0
const CONTEST_BURN_MOVER := 1
const CONTEST_BURN_TARGET := 2


func _reset_contest() -> void:
	_burn_movers.clear()
	_burn_targets.clear()
	_kill_player = false


## Piece `a` is about to move into the cell of piece `o`. While a kill block is
## on, that's a contest: whichever of them isn't the kill block burns, if the
## burn table says so. A kill block a piston drives into a piece burns it even
## while the kill block is off. Otherwise it's an ordinary push.
func _contest(a: int, o: int) -> int:
	if kill_live(o) and burns_piece(a):
		return CONTEST_BURN_MOVER
	# A kill block a piston drives into a piece burns it even while it's off.
	if color_map[a] == KILL and (kill_live(a) or _by_piston) and burns_piece(o):
		return CONTEST_BURN_TARGET
	return CONTEST_NONE


## Settles a contest between moving piece `a` and piece `o` in its way.
## Returns true if something burned (so `o` isn't pushed), false for an
## ordinary push. With the level's "kill dies" setting for the burned piece,
## the kill block involved burns too.
func _resolve_contest(a: int, o: int) -> bool:
	match _contest(a, o):
		CONTEST_BURN_MOVER:   # a moved into a live kill block (o)
			_burn_movers[a] = true
			if kill_dies.get(burn_kind(a), false):
				_burn_targets[o] = true
			return true
		CONTEST_BURN_TARGET:  # a live kill block (a) moved into o
			_burn_targets[o] = true
			if kill_dies.get(burn_kind(o), false):
				_burn_movers[a] = true
			return true
	return false


func kill_live(i: int) -> bool:
	return i >= 0 and i < color_map.size() and color_map[i] == KILL and i < _kill_on.size() and _kill_on[i] == 1


## The burn-list name of the piece on cell a.
func burn_kind(a: int) -> String:
	if piston_map[a] != EMPTY:
		return "piston"
	if hold_map[a] == PRISM:
		return "prism"
	if hold_map[a] != EMPTY:
		return "hold"
	match color_map[a]:
		OFF, SLIME: return "grey"
		RED: return "red"
		BLUE: return "blue"
		BLACK: return "black"
		POWER: return "power"
		NULL_BLOCK: return "null"
		KILL: return "kill"
		SENSOR, SENSOR_AND, SWITCH, INDEX, RELAY: return "sensor"
		SMALL, LIFE: return "small"
		TELEPORT: return "teleport"
		TOGGLE: return "toggle"
	if is_belt_block(color_map[a]):
		return "belt"
	return "red"  # other colours burn like red


func burns_piece(a: int) -> bool:
	return bool(burns.get(burn_kind(a), false))


## Removes the piece on cell a (it burned).
func _burn(a: int) -> void:
	burned_cells.append(cell(a))
	if piston_map[a] != EMPTY and is_extended(a):
		head_map[idx(cell(a) + DIRS[piston_map[a]])] = EMPTY
	color_map[a] = EMPTY
	hold_map[a] = EMPTY
	piston_map[a] = EMPTY
	id_map[a] = EMPTY
	lock_mask[a] = 0
	lock_dir[a] = NO_LOCK


## A kill chain is on while any of its blocks touches an on hold. The player
## standing on one that's on pops.
func _update_kill() -> void:
	var n := color_map.size()
	_kill_on.resize(n)
	_kill_on.fill(0)
	if not _kill_any:
		_check_pops()
		return
	var seen := PackedByteArray()
	seen.resize(n)
	for i in n:
		if color_map[i] != KILL or seen[i] == 1:
			continue
		var chain: Array[int] = [i]
		seen[i] = 1
		var on := false
		var k := 0
		while k < chain.size():
			var j := chain[k]
			k += 1
			for dd in 4:
				var nb := cell(j) + DIRS[dd]
				if not in_bounds(nb):
					continue
				var ni := idx(nb)
				if hold_on(ni):
					on = true
				if color_map[ni] == KILL and seen[ni] == 0:
					seen[ni] = 1
					chain.append(ni)
		if on:
			for j in chain:
				_kill_on[j] = 1
	_check_pops()


## Recomputes which blocks are held, supporting multiple holds per block.
## Every hold floods out from its 4 sides through every block it can take
## (see hold_takes) that is joined to it, around corners too, even blocks other
## holds also hold. Each block reached sets bit (1 << back) in its lock_mask,
## where `back` points to the piece it was reached from (the grout drawn
## between held blocks follows these links). Holding only depends on where the
## pieces are and their colours, so this always gives the same answer for the
## same board. lock_dir / lock_from / lock_map describe the hold in the lowest
## set direction. _held_count[h] is how many blocks hold h holds.
var _held_count := PackedInt32Array()
## Coloured blocks are off unless their blob (joined through the same colour)
## touches a power block. Holds only take powered blocks.
var _powered := PackedByteArray()
func _update_power(all_observers := true) -> void:
	var n := color_map.size()
	_layout_fresh()
	if _power_gen != _lay_gen or _powered.size() != n:
		_power_gen = _lay_gen
		_powered.resize(n)
		_powered.fill(0)
		_pw_work.resize(_power_cells.size())
		_pw_work.fill(0)
		_blob_on.resize(_blob_start.size() - 1)
		_blob_on.fill(0)
		_pw_full = true
		_rel_scan_all = true
		look_all = true
	# Only power blocks whose drive may have changed, and only blobs next to
	# a power block that switched.
	var cand: Array[int] = []
	if _pw_full or _sensor_gen != _lay_gen:
		_pw_full = false
		cand.assign(range(_power_cells.size()))
	else:
		cand = _pw_cand
		if all_observers:
			for i in _switch_cells:
				for p in _powers_of(i):
					cand.append(_pw_k[p])
		for i in _index_cells:
			for p in _powers_of(i):
				cand.append(_pw_k[p])
		for id in _last_pulse:
			cand.append(int(_pw_by_id.get(id, -1)))
		for id in _pulsing:
			cand.append(int(_pw_by_id.get(id, -1)))
	_pw_cand = []
	_last_pulse = _pulsing.keys()
	var dirty: Array[int] = []
	var track := _rel_gen == _sensor_gen and _sensor_gen == _lay_gen and not _rel_scan_all
	for k in cand:
		if k < 0:
			continue
		var p := _power_cells[k]
		var on := 1
		if _linked[p] == 1:
			var resting := _inverted[p] != _held[p]
			var pulsing := id_map[p] != EMPTY and _pulsing.has(id_map[p])
			on = 1 if resting != pulsing else 0
		if on != _pw_work[k]:
			_pw_work[k] = on
			if not look_all:
				look_cells.append(p)   # the power block, and the observers around it
				var px := p % width
				var py := p / width
				for d in 4:
					var nx := px + DX[d]
					var ny := py + DY[d]
					if nx >= 0 and ny >= 0 and nx < width and ny < height:
						look_cells.append(ny * width + nx)
			for t in range(_pw_blob_start[k], _pw_blob_start[k + 1]):
				dirty.append(_pw_blobs[t])
	for b in dirty:
		var on := 0
		for t in range(_blob_pw_start[b], _blob_pw_start[b + 1]):
			if _pw_work[_blob_pws[t]] == 1:
				on = 1
				break
		if on != _blob_on[b]:
			_blob_on[b] = on
			_blob_changed.append(b)
			for t in range(_blob_start[b], _blob_start[b + 1]):
				_powered[_blob_cells[t]] = on
			if not look_all:
				look_cells.append_array(_blob_cells.slice(_blob_start[b], _blob_start[b + 1]))
			if track:
				for t in range(_blob_rel_start[b], _blob_rel_start[b + 1]):
					var r := _blob_rels[t]
					if _rel_mark[r] == 0:
						_rel_mark[r] = 1
						_rel_dirty.append(r)
	if not track:
		_rel_scan_all = true


## The whole-board version of _update_power (what it must always agree with).
func _update_power_full() -> void:
	var n := color_map.size()
	_powered.resize(n)
	_powered.fill(0)
	var stack: Array[int] = []
	var w := width
	var h := height
	for i in n:
		if color_map[i] != POWER or not power_working(i):
			continue
		var x := i % w
		var y := i / w
		for d in 4:
			var nx := x + DX[d]
			var ny := y + DY[d]
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if _powered[ni] == 0 and _coloured(ni):
				_powered[ni] = 1
				stack.append(ni)
	while not stack.is_empty():
		var j: int = stack.pop_back()
		var cj := color_map[j]
		var x := j % w
		var y := j / w
		for d in 4:
			var nx := x + DX[d]
			var ny := y + DY[d]
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if _powered[ni] == 0 and color_map[ni] == cj:
				_powered[ni] = 1
				stack.append(ni)


## Is the coloured block on cell i powered (on)?
func block_powered(i: int) -> bool:
	return i < _powered.size() and _powered[i] == 1


## Which Switches watch each red / blue blob (for update_locks).
func _switch_blob_map() -> void:
	if _sw_blob_gen == _sensor_gen and _sensor_gen == _lay_gen:
		return
	_sw_blob_gen = _sensor_gen
	_blob_sw.clear()
	for i in _switch_cells:
		for d in sensor_sides(i):
			var c := cell(i) + DIRS[d]
			if not in_bounds(c):
				continue
			var b := _blob_of[idx(c)]
			if b == -1:
				continue
			if not _blob_sw.has(b):
				_blob_sw[b] = []
			_blob_sw[b].append(i)


## Works out again what the Switches in `cands` hold on; true if any changed.
func _switch_pass(cands: Array) -> bool:
	var changed := false
	for i in cands:
		var outp := _sensor_triggered(i, switch_sides(i))
		var old: Array = _sw_out.get(i, [])
		if outp == old:
			continue
		for p in old:
			_held[p] ^= 1
			_pw_cand.append(_pw_k[p])
		for p in outp:
			_held[p] ^= 1
			_pw_cand.append(_pw_k[p])
		_sw_out[i] = outp
		changed = true
	return changed


func update_locks() -> void:
	_update_sensors()
	_update_power()
	# Holds, belts and kill blocks the layout doesn't have were already
	# worked out (all off) for this layout: no need to clear them again.
	var g := _lay_gen
	var quiet := _quiet_gen == g
	if _switch_any:
		# A Switch only sees ON red / blue blocks, and what it holds on can
		# power them: settle the two together, pass after pass, so a chain of
		# Switches passes a signal all the way along at once. A loop that
		# never settles (an odd ring of inverting Switches) stops at the cap.
		# Only the Switches watching a wire that just turned on or off are
		# looked at again.
		_switch_blob_map()
		for k in SWITCH_PASSES:
			if _blob_changed.is_empty() and _sw_dirty.is_empty():
				break
			var cands := _sw_dirty
			_sw_dirty = {}
			for b in _blob_changed:
				for i in _blob_sw.get(b, []):
					cands[i] = true
			_blob_changed.clear()
			if not _switch_pass(cands.keys()):
				break
			_update_power(false)
	if not (quiet and not _belt_any):
		_update_belts()
	if not _hold_cells.is_empty() and not look_all:
		look_cells.append_array(_hold_cells)
	if quiet and _hold_cells.is_empty() and not _toggle_any and not _kill_any:
		_check_pops()
		return
	_quiet_gen = g if not _toggle_any else -1
	var n := color_map.size()
	var w := width
	var mask := _filled(n, 0)
	_held_count = _filled(n, 0)
	lock_map.fill(NO_LOCK)
	lock_from.fill(EMPTY)
	lock_dir.fill(NO_LOCK)
	var seen := PackedInt32Array()
	seen.resize(n)
	seen.fill(-1)
	for h in _hold_cells:
		var hc := hold_map[h]
		if hc == EMPTY or hc == PRISM:
			continue
		var stack: Array[int] = [h]
		var count := 0
		while not stack.is_empty():
			var j: int = stack.pop_back()
			var jx := j % w
			var jy := j / w
			for d in 4:
				var x := jx + int(DX[d])
				var y := jy + int(DY[d])
				if x < 0 or y < 0 or x >= w or y >= height:
					continue
				var i := y * w + x
				if seen[i] == h:
					continue
				var col := color_map[i]
				if col == EMPTY or not hold_takes(hc, col):
					continue
				if col != BLACK and _powered[i] == 0:
					continue  # an unpowered block is off: holds don't take it
				seen[i] = h
				count += 1
				var back := d ^ 1
				mask[i] |= 1 << back
				if lock_dir[i] == NO_LOCK or back < lock_dir[i]:
					lock_dir[i] = back
					lock_from[i] = h
					lock_map[i] = hc
				stack.append(i)
		_held_count[h] = count
	lock_mask = mask
	_update_bedrock()
	_update_networks()
	_update_toggles()
	_update_kill()


## Black blobs touching a black hold or a wild hold can't move. The blob is
## every black block joined to that one through black blocks.
var _bedrock := PackedByteArray()
func _update_bedrock() -> void:
	var n := color_map.size()
	_bedrock.resize(n)
	_bedrock.fill(0)
	var stack: Array[int] = []
	for h in _hold_cells:
		if hold_map[h] != OFF and hold_map[h] != HOLD_WILD:
			continue
		var c := cell(h)
		for d in 4:
			var nb := c + DIRS[d]
			if in_bounds(nb) and color_map[idx(nb)] == BLACK and _bedrock[idx(nb)] == 0:
				_bedrock[idx(nb)] = 1
				stack.append(idx(nb))
	while not stack.is_empty():
		var j: int = stack.pop_back()
		var cj := cell(j)
		for d in 4:
			var nb := cj + DIRS[d]
			if in_bounds(nb) and color_map[idx(nb)] == BLACK and _bedrock[idx(nb)] == 0:
				_bedrock[idx(nb)] = 1
				stack.append(idx(nb))


## Each hold is its own "wire": it's on while it's holding a block (touching
## holds don't join up). Black holds (hold_map == OFF) lock black blocks as
## bedrock, but never power pistons or kill blocks.
var _net_on := PackedByteArray()


func is_prism(i: int) -> bool:
	return hold_map[i] == PRISM


## A real hold (coloured, wild or black), not the prism.
func _plain_hold(i: int) -> bool:
	return hold_map[i] != EMPTY and hold_map[i] != PRISM


## Is the prism on cell i lit? It always is: the goal is to reach it.
func prism_lit(i: int) -> bool:
	return is_prism(i)


## Toggle blocks: a chain of them (on or off, joined up, down, left or right)
## is on while any of them touches an on junction (or one stands on an off
## one), like kill blocks. On, each is a bright green solid block; off, a dark
## green floor tile. An off one only turns on once nothing is on it.
## Toggle chains are wires: power comes in from an on junction touching the
## chain and runs along it, tile by tile. A tile with something on it (an
## off toggle you, a small block, the prism or a junction stand on) stays off
## and cuts the wire: tiles past it, away from every powered end, stay off
## too. Each tile is on while it's joined to an on junction through tiles
## with nothing on them.
func _update_toggles() -> void:
	if not color_map.has(TOGGLE) and not floor_map.has(FLOOR_TOGGLE):
		return
	var n := color_map.size()
	var seen := PackedByteArray()
	seen.resize(n)
	for i in n:
		if seen[i] == 1 or not (is_toggle(color_map[i]) or is_off_tile(i)):
			continue
		var chain: Array[int] = [i]
		seen[i] = 1
		var k := 0
		while k < chain.size():
			var j := chain[k]
			k += 1
			for dd in 4:
				var nb := cell(j) + DIRS[dd]
				if not in_bounds(nb):
					continue
				var ni := idx(nb)
				if seen[ni] == 0 and (is_toggle(color_map[ni]) or is_off_tile(ni)):
					seen[ni] = 1
					chain.append(ni)
		# power runs in from on junctions and along tiles that carry it
		var powered := {}
		var queue: Array[int] = []
		for j in chain:
			if not _toggle_carries(j):
				continue
			var fed := false
			for dd in 4:
				var nb := cell(j) + DIRS[dd]
				if in_bounds(nb) and hold_on(idx(nb)):
					fed = true
			if fed:
				powered[j] = true
				queue.append(j)
		var q := 0
		while q < queue.size():
			var j := queue[q]
			q += 1
			for dd in 4:
				var nb := cell(j) + DIRS[dd]
				if not in_bounds(nb):
					continue
				var ni := idx(nb)
				if not powered.has(ni) and (is_toggle(color_map[ni]) or is_off_tile(ni)) and _toggle_carries(ni):
					powered[ni] = true
					queue.append(ni)
		for j in chain:
			if is_toggle(color_map[j]) and not powered.has(j):
				floor_map[j] = FLOOR_TOGGLE
				floor_id[j] = id_map[j]
				color_map[j] = EMPTY
				id_map[j] = EMPTY
				lock_mask[j] = 0
				lock_dir[j] = NO_LOCK
			elif is_off_tile(j) and powered.has(j):
				color_map[j] = TOGGLE
				if floor_id[j] == EMPTY:
					floor_id[j] = _new_id()
				id_map[j] = floor_id[j]
				floor_id[j] = EMPTY
				floor_map[j] = EMPTY


## Does toggle tile i carry power along its chain? An on toggle does; an off
## one only with nothing on it.
func _toggle_carries(i: int) -> bool:
	return is_toggle(color_map[i]) or _off_tile_free(i)


func _update_networks() -> void:
	var n := hold_map.size()
	_net_on.resize(n)
	_net_on.fill(0)
	for h in _hold_cells:
		var hc := hold_map[h]
		if hc == EMPTY or hc == PRISM or hc == OFF:
			continue
		if hold_is_holding(h):
			_net_on[h] = 1


## Is the hold on cell i on (holding something)?
func hold_on(i: int) -> bool:
	return _plain_hold(i) and i < _net_on.size() and _net_on[i] == 1


## Is the coloured block on cell i being held by a hold?
func block_held(i: int) -> bool:
	return lock_mask[i] != 0


## Black blocks locked by a black or wild hold (see _update_bedrock) can't move.
func is_immovable(a: int) -> bool:
	return a >= 0 and a < _bedrock.size() and _bedrock[a] == 1


## Can a hold of colour `hold` hold a block of colour `block`? Coloured holds
## take their own colour, wild holds take any colour, and the black hold (hold
## colour OFF) takes only black blocks. Nothing holds grey blocks or lamps.
static func hold_takes(hold: int, block: int) -> bool:
	if hold == PRISM:
		return false  # the prism holds nothing
	if hold == OFF:
		return block == BLACK
	if is_glue(block) or block == BLACK or block == KILL or is_lamp_like(block) or is_toggle(block) or block == LAMP_BLOCK:
		return false
	if hold == HOLD_WILD:
		return true
	return hold == block


## Is the hold on cell h holding at least one block?
func hold_is_holding(h: int) -> bool:
	if hold_map[h] == EMPTY or hold_map[h] == PRISM:
		return false
	return h < _held_count.size() and _held_count[h] > 0


func piston_active(base: int) -> bool:
	var back := cell(base) - DIRS[piston_map[base]]
	if not in_bounds(back):
		return false
	var b := idx(back)
	return b < _net_on.size() and _net_on[b] == 1


## Settles the pistons straight away, within the current action: round after
## round until nothing changes. Each round, every piston decides from how
## things stood at the start of the round, then they move in reading order.
## Rounds only exist to stagger the animation, like falling dominoes.
func settle() -> void:
	for round in MAX_SETTLE_ROUNDS:
		ensure_margin()
		_stage = round + 1
		if not _round():
			return


## One piston round: pistons move, the Blinker pulses that powered this round
## end, Blinkers that saw a change start new ones for the next round, and
## Index blocks that saw a rising edge flip.
## Returns true if anything changed.
func _round() -> bool:
	if not _carry:
		_begin_step()
	_carry = false
	var changed := _tick_pistons()
	var had_pulse := not _pulsing.is_empty()
	_pulsing.clear()
	_pulsing.merge(_sensor_pulses())
	var flipped := _index_edges()
	flipped = _switch_edges() or flipped
	var sensed := _relay_step()
	if changed or had_pulse or flipped or sensed or not _pulsing.is_empty():
		_look_before_update()
		update_locks()
		return true
	return false


## Relays look at their watched sides: which ones have a powered wire on
## them now. What they see drives their power blocks from the next update on
## (one round of delay). Returns true if any Relay saw something new.
func _relay_step() -> bool:
	if _relays.is_empty():
		return false
	if _layout_fresh() and _sensor_gen == _lay_gen:
		return _relay_step_fast()
	_rel_gen = -1
	var changed := false
	var w := width
	for i in _relays:
		if color_map[i] != RELAY:
			continue
		var sides := _sensor_sides[i]
		var seen := 0
		if sides != 0:
			var x := i % w
			var y := i / w
			for d in 4:
				if sides & (1 << d):
					var nx := x + DX[d]
					var ny := y + DY[d]
					if nx >= 0 and ny >= 0 and nx < w and ny < height:
						var j := ny * w + nx
						if _powered[j] == 1 and _coloured(j):
							seen |= 1 << d
		var id := id_map[i]
		if int(_relay.get(id, 0)) != seen:
			changed = true
			if seen == 0:
				_relay.erase(id)
			else:
				_relay[id] = seen
	return changed


## _relay_step with the watch lists (nothing moved since they were made).
func _relay_step_fast() -> bool:
	var changed := false
	var track := _rel_gen == _sensor_gen and _held_relay.size() == color_map.size()
	var list: Array[int] = []
	if _rel_scan_all or not track:
		list.assign(range(_relays.size()))
	else:
		list = _rel_dirty
	for r in list:
		var seen := 0
		for t in range(_rw_start[r], _rw_start[r + 1]):
			if _powered[_rw_cell[t]] == 1:
				seen |= _rw_bit[t]
		var i := _relays[r]
		var id := id_map[i]
		var old := int(_relay.get(id, 0))
		if old != seen:
			changed = true
			if seen == 0:
				_relay.erase(id)
			else:
				_relay[id] = seen
			if track:
				var sides := _sensor_sides[i]
				if old & sides:
					for p in _triggered(i, old & sides):
						_held_relay[p] ^= 1
						_pw_cand.append(_pw_k[p])
				if seen & sides:
					for p in _triggered(i, seen & sides):
						_held_relay[p] ^= 1
						_pw_cand.append(_pw_k[p])
	for r in _rel_dirty:
		_rel_mark[r] = 0
	_rel_dirty = []
	_rel_scan_all = not track
	if not track:
		_rel_gen = -1
	return changed


## One clock tick of piston time: a single settle round. Returns true if any
## piston extended or retracted. Play mode calls this 10 times a second.
func step_round() -> bool:
	burned_cells.clear()
	ensure_margin()
	anim_stage.clear()
	_stage = 0
	zoom_trails.clear()
	return _round()


## One settle round. A piston that something moved onto, or that was pushed
## away earlier in the round, skips it. Returns true if any piston changed.
var _extending_now := {}  # pistons extending this tick (see head to head)
func _tick_pistons() -> bool:
	var changed := false
	var plans := []
	_extending_now.clear()
	_layout_fresh()
	for i in _piston_cells:
		if piston_map[i] != EMPTY:
			var on := piston_active(i)
			plans.append([i, on])
			if on and not is_extended(i):
				_extending_now[i] = true
	_moved_into.clear()
	_find_contested(plans)
	for plan in plans:
		var base: int = plan[0]
		if piston_map[base] == EMPTY or _moved_into.has(base):
			continue
		var d := piston_map[base]
		var ext := is_extended(base)
		if plan[1] and not ext:
			var front := cell(base) + DIRS[d]
			if not in_bounds(front):
				continue
			var fi := idx(front)
			if is_z_floor(fi) and not _off_tile_free(fi):
				continue  # a piston head can't go onto a belt (or an off toggle block with something on it)
			if _off_tile_free(fi):
				var og := _push_cluster(fi, d, base)
				if og.is_empty():
					continue
				_move_group(og, d)
			elif char_at(front) != -1 and not occupied(fi):
				var pg := _push_group(ptok(char_at(front)), d, true)
				if pg.is_empty() or pg.has(base):
					continue
				_move_group(pg, d)
			elif occupied(fi):
				var group := _push_cluster(fi, d, base)
				if group.is_empty() and _push_saw_small:
					group = _push_cluster(fi, d, base, true)
				if group.is_empty():
					continue
				_move_group(group, d)
			head_map[fi] = d
			anim_stage[id_map[base]] = _stage
			changed = true
		elif ext and not plan[1]:
			var head := cell(base) + DIRS[d]
			head_map[idx(head)] = EMPTY
			anim_stage[id_map[base]] = _stage
			# Pistons are sticky: what's stuck to the head comes back with it.
			var stuck := head + DIRS[d]
			if in_bounds(stuck) and occupied(idx(stuck)) and not is_toggle(color_map[anchor(idx(stuck))]):
				var group := _cluster(idx(stuck), base)
				if not group.is_empty() and _cluster_can_move(group, d ^ 1, base, head, false):
					_move_group(group, d ^ 1)
				else:
					# The whole chain can't come back: a coloured block on the
					# face lets go of its chain and comes back on its own.
					var a := anchor(idx(stuck))
					var c := color_map[a]
					if c >= RED and c <= ORANGE and not _contested.has(id_map[a]):
						var solo: Array[int] = [a]
						if _cluster_can_move(solo, d ^ 1, base, head, false):
							_move_group(solo, d ^ 1)
			changed = true
	_extending_now.clear()
	_contested.clear()
	return changed


## Pieces two or more pistons act on in the same round (pushing or pulling,
## any directions) aren't sticky that round: each piston only moves its own
## row, so it's clear where everything lands. By entity id.
var _contested := {}
func _find_contested(plans: Array) -> void:
	_contested.clear()
	var seen := {}   # entity id -> how many pistons act on it
	for plan in plans:
		var base: int = plan[0]
		var d := piston_map[base]
		var ext := is_extended(base)
		var group: Array[int] = []
		if plan[1] and not ext:
			var front := cell(base) + DIRS[d]
			if in_bounds(front) and occupied(idx(front)) and not is_z_floor(idx(front)):
				group = _reach(idx(front), d, base, true)
		elif ext and not plan[1]:
			var stuck := cell(base) + DIRS[d] * 2
			if in_bounds(stuck) and occupied(idx(stuck)):
				group = _reach(idx(stuck), d, base, false)
		var mine := {}
		for a in group:
			if is_ptok(a) or a == base or piston_map[a] != EMPTY and _acts(plans, a):
				continue
			mine[id_map[a]] = true
		for e in mine:
			seen[e] = int(seen.get(e, 0)) + 1
	for e in seen:
		if seen[e] >= 2:
			_contested[e] = true


## Every piece a piston would act on from `start` (its sticky cluster, plus
## with `ahead` whatever is lined up in front), whether or not it could move.
func _reach(start: int, d: int, skip: int, ahead: bool) -> Array[int]:
	var group: Array[int] = [anchor(start)]
	var k := 0
	while k < group.size():
		var a := group[k]
		k += 1
		for c in _piece_cells(a):
			var around: Array[Vector2i] = []
			for sd in 4:
				around.append(c + DIRS[sd])
			for nb in around:
				if not in_bounds(nb):
					continue
				var o := _panchor(idx(nb))
				if o == EMPTY or o == skip or group.has(o):
					continue
				if _pieces_stick(a, o) or (ahead and nb == c + DIRS[d]):
					group.append(o)
	return group


## Does the piston on cell a extend or retract this round?
func _acts(plans: Array, a: int) -> bool:
	for plan in plans:
		if plan[0] == a:
			return (plan[1] and not is_extended(a)) or (is_extended(a) and not plan[1])
	return false


## Cells covered by the piece anchored at a (2 for an extended piston).
func _piece_cells(a: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [cell(a)]
	if piston_map[a] != EMPTY and is_extended(a):
		cells.append(cell(a) + DIRS[piston_map[a]])
	return cells


## Effective stickiness colour of piece `a`: block/hold colour, or HOLD_WILD
## for pistons (meaning they stick to any piece except holds).
func _stick_color(a: int) -> int:
	if color_map[a] != EMPTY:
		return color_map[a]
	if hold_map[a] != EMPTY:
		return hold_map[a]
	return HOLD_WILD


## The cell touching a piston's front face: in front of the piston, or in
## front of its head when it's extended.
func _piston_front(base: int) -> Vector2i:
	var d := piston_map[base]
	var front := cell(base) + DIRS[d]
	if is_extended(base):
		front += DIRS[d]
	return front


## Two pieces stick together under these rules:
## - Black blocks stick only to black blocks.
## - Power and null blocks stick only to a piston's front face and to grey blocks.
## - Grey blocks stick to everything else (blocks, holds, pistons). Green
##   slime is glue too, but grey and green slime never stick to each other.
## - Holds stick to nothing else, except that a wild hold sticks to a piston's
##   front face.
## - A piston's sticky side is its front face (in front of the head when it's
##   extended): a coloured block or another piston there sticks to it. Two
##   pistons facing each other head to head never stick.
## - Coloured blocks stick to blocks of the same colour.
func _pieces_stick(a: int, b: int) -> bool:
	if hold_map[a] == PRISM or hold_map[b] == PRISM:
		return false  # the prism never sticks to anything
	if not _contested.is_empty() and (_contested.has(id_map[a]) or _contested.has(id_map[b])):
		return false  # two or more pistons act on it this round
	# Toggle blocks (on or off) stick to each other only.
	var ta := _tog_piece(a)
	var tb := _tog_piece(b)
	if ta or tb:
		return ta and tb
	var ca := color_map[a]
	var cb := color_map[b]
	if ca == KILL or cb == KILL:
		# Kill blocks stick to each other (a chain moves as one) and to a
		# piston's front face.
		if ca == cb:
			return true
		var k := a if ca == KILL else b
		var o := b if k == a else a
		if piston_map[o] != EMPTY:
			return cell(k) == _piston_front(o)
		return false
	# Grey and green slime are both glue, but they never stick to each other:
	# they slide past one another.
	if is_glue(ca) and is_glue(cb):
		return ca == cb
	if (ca >= SENSOR and ca != SLIME) or (cb >= SENSOR and cb != SLIME):
		return _special_sticks(a, b)
	if ca == BLACK or cb == BLACK:
		return ca == cb
	if is_lamp_like(ca) or is_lamp_like(cb):
		var lamp := a if is_lamp_like(ca) else b
		var other := b if lamp == a else a
		if piston_map[other] != EMPTY:
			return cell(lamp) == _piston_front(other)
		return is_glue(color_map[other])
	if is_glue(ca) or is_glue(cb):
		return true
	var a_piston := piston_map[a] != EMPTY
	var b_piston := piston_map[b] != EMPTY
	if a_piston and b_piston:
		var a_to_b := cell(b) == _piston_front(a)
		var b_to_a := cell(a) == _piston_front(b)
		if a_to_b and b_to_a:
			return false  # head to head
		return a_to_b or b_to_a
	if hold_map[a] != EMPTY or hold_map[b] != EMPTY:
		if hold_map[a] == HOLD_WILD and b_piston:
			return cell(a) == _piston_front(b)
		if hold_map[b] == HOLD_WILD and a_piston:
			return cell(b) == _piston_front(a)
		return false
	# A coloured block only sticks to a piston's front face.
	if a_piston:
		return cell(b) == _piston_front(a)
	if b_piston:
		return cell(a) == _piston_front(b)
	return ca == cb


## Stickiness for the experimental pieces (at least one of a, b is one):
## - Small blocks and off belts (standing up) stick to nothing.
## - Observers (Blinker, Switch, Index) stick like power blocks: to a piston's
##   front face and to grey.
## - Teleport blocks stick to nothing (pistons push them, never pull them).
func _special_sticks(a: int, b: int) -> bool:
	var ca := color_map[a]
	var cb := color_map[b]
	for c in [ca, cb]:
		if c == SMALL or c == TELEPORT or c == LIFE or is_belt_block(c):
			return false
	if ca == LAMP_BLOCK and cb == LAMP_BLOCK:
		return true   # lamps stick to each other, like red to red
	var mine := a if (ca >= SENSOR and ca != SLIME) else b
	var other := b if mine == a else a
	if piston_map[other] != EMPTY:
		return cell(mine) == _piston_front(other)
	return is_glue(color_map[other])


## Extending push: gathers the sticky cluster starting at `start` AND shoves any
## unattached movable pieces sitting directly ahead in direction `d` (along
## with their sticky clusters). Empty if blocked by the edge, `skip`, or an
## immovable chained grey block.
##
## A small block in the push pushes like anything else: what it hits brings
## its sticky cluster along. If that can't move (the cluster is stuck), the
## push is tried again with `breakaway`: the piece the small block touches
## breaks off its cluster (red, blue, grey, green slime, black even when a
## black junction locks it) and is pushed on its own; the rest stays put.
var _push_saw_small := false
func _push_cluster(start: int, d: int, skip: int, breakaway := false) -> Array[int]:
	_reset_contest()
	_by_piston = true
	_push_saw_small = false
	var small_pushed := {}   # piece -> 1 touched by the small block, 2 further ahead
	var group: Array[int] = [_panchor(start)]
	if char_at(cell(start)) != -1:
		group.append(ptok(char_at(cell(start))))  # a character on a kill block the head moves into
	var k := 0
	while k < group.size():
		var a := group[k]
		k += 1
		if is_ptok(a):
			var pto := players[ptok_k(a)] + DIRS[d]
			if not in_bounds(pto):
				return []
			var po := anchor(idx(pto))
			if po == skip:
				return []
			var pc := char_at(pto)
			if pc != -1:
				if not group.has(ptok(pc)):
					group.append(ptok(pc))  # a line of characters is shoved together
				continue
			if po != EMPTY and _passes_player(po):
				continue  # a character can be on a kill block
			if po != EMPTY and not group.has(po):
				group.append(po)
			continue
		if color_map[a] == SMALL:
			_push_saw_small = true
		# Breaking away: what the small block pushes (and what that pushes in
		# turn) comes away from its cluster, and the piece it touches comes
		# away even from a black junction's lock.
		var player_like := breakaway and small_pushed.has(a)
		if is_immovable(a) and not (player_like and small_pushed[a] == 1):
			return []
		for c in _piece_cells(a):
			for sd in 4:
				if player_like:
					break
				var nb := c + DIRS[sd]
				if not in_bounds(nb):
					continue
				if _tog_piece(a) and is_off_tile(idx(nb)) and not _off_tile_free(idx(nb)):
					return []  # an off toggle block with something on it is held down
				var o := _panchor(idx(nb))
				if o == EMPTY or o == skip or group.has(o) or not _pieces_stick(a, o):
					continue
				group.append(o)
			var nxt := c + DIRS[d]
			if not in_bounds(nxt):
				return []
			var onto := _floor_lets(a, nxt)
			if not onto and not _off_tile_free(idx(nxt)):
				return []  # only items and the player go onto conveyor belts
			var off_a := color_map[a] == EMPTY and _tog_piece(a)
			var nc := char_at(nxt)
			if nc != -1 and not off_a:
				if _passes_player(a):
					pass  # a kill block never shoves a character
				elif not group.has(ptok(nc)):
					group.append(ptok(nc))
			# A non-rider meeting a free off toggle block pushes it; riders
			# (and the player) just go onto it.
			var front_o := anchor(idx(nxt)) if onto else idx(nxt)
			if off_a and front_o != EMPTY and (is_rider(front_o) or hold_map[front_o] != EMPTY):
				continue  # an off toggle block slides in under an item or a junction
			if front_o == skip:
				return []
			if front_o == EMPTY or group.has(front_o):
				continue
			if not _resolve_contest(a, front_o):
				group.append(front_o)
				if color_map[a] == SMALL:
					small_pushed[front_o] = 1
				elif player_like:
					small_pushed[front_o] = 2
	# Head to head: two pistons firing against each other in the same tick
	# cancel out. Nothing moves if the group holds a piston that faces back
	# against this push and is extending right now (at any height). A piston
	# standing still is pushed like anything else.
	for a in group:
		if not is_ptok(a) and piston_map[a] == (d ^ 1) and _extending_now.has(a):
			return []
	return group


## Everything connected to the piece on cell `start` (touching up, down, left
## or right), leaving out the piston on cell `skip`. Pistons pull whole
## sticky clusters like this on retraction. Empty if any piece in it can't move.
func _cluster(start: int, skip: int) -> Array[int]:
	_reset_contest()
	_by_piston = true
	var group: Array[int] = [anchor(start)]
	var k := 0
	while k < group.size():
		var a := group[k]
		k += 1
		if is_immovable(a):
			return []
		for c in _piece_cells(a):
			for d in 4:
				var nb := c + DIRS[d]
				if not in_bounds(nb):
					continue
				if _tog_piece(a) and is_off_tile(idx(nb)) and not _off_tile_free(idx(nb)):
					return []  # an off toggle block with something on it is held down
				var o := _panchor(idx(nb))
				if o != EMPTY and o != skip and not group.has(o) and _pieces_stick(a, o):
					group.append(o)
	return group


## Can the whole cluster move one cell in direction d? `vacated` is a cell
## that is about to be free (a retracting head). With push_player, a player in
## the way is shoved along (and added to the group) if they have room.
func _cluster_can_move(group: Array[int], d: int, skip: int, vacated: Vector2i, push_player: bool) -> bool:
	for a in group.duplicate():
		for c in _piece_cells(a):
			var to := c + DIRS[d]
			if not in_bounds(to):
				return false
			if to == vacated:
				continue
			if not _floor_lets(a, to) and not group.has(idx(to)):
				return false  # only items and the player go onto conveyor belts
			var ck := char_at(to)
			if ck != -1 and not is_ptok(a) and _passes_player(a):
				pass  # a kill block pulled onto a character (pops them if live)
			elif ck != -1:
				if not push_player:
					return false
				var pto := to + DIRS[d]
				if not in_bounds(pto):
					return false
				var po := anchor(idx(pto))
				if (po != EMPTY and not group.has(po)) or char_at(pto) != -1:
					return false
				if not group.has(ptok(ck)):
					group.append(ptok(ck))
				continue
			var o := anchor(idx(to))
			if o != EMPTY and (o == skip or not group.has(o)):
				if o != skip and _resolve_contest(a, o):
					continue
				return false
	return true


# --------------------------------------------------------------------- goal

## The goal: reach the prism (step onto it). The prism is always lit.
func is_won() -> bool:
	var prism := hold_map.find(PRISM)
	if prism >= 0:
		return not dead and players.has(cell(prism))  # any one character on the prism
	chain_cells = find_chain()
	return not chain_cells.is_empty()


## Looks for the goal chain in every row (left to right) and every column
## (top to bottom). Returns its cells, or an empty array.
func find_chain() -> Array[Vector2i]:
	var n := goal.size()
	if n == 0:
		return []
	var w := width
	var g := PackedInt32Array(goal)
	var first := g[0]
	# Rows first, then columns, each in reading order. PackedInt32Array.find
	# jumps straight to the next cell with the chain's first colour.
	for horizontal in [true, false]:
		var step := 1 if horizontal else w
		var i := color_map.find(first)
		while i != -1:
			var x := i % w
			var y := i / w
			if (x + n <= w) if horizontal else (y + n <= height):
				var k := 1
				while k < n and color_map[i + k * step] == g[k]:
					k += 1
				if k == n:
					var cells: Array[Vector2i] = []
					for j in n:
						cells.append(cell(i + j * step))
					return cells
			i = color_map.find(first, i + 1)
	return []


# ----------------------------------------------------------------- free roam

## In free roam, grows the board window so there are at least ROAM_MARGIN
## empty cells between everything (pieces, piston heads, the player) and the
## edge. Nothing moves more than one cell per step, so nothing ever reaches
## an edge. Does nothing on a normal board.
func ensure_margin() -> void:
	if not infinite:
		return
	# Nothing moved since the last look: the margin is still fine.
	if _layout_fresh() and _margin_gen == _lay_gen and _margin_w == width and players == _margin_players:
		return
	_margin_gen = _lay_gen
	_margin_w = width
	_margin_players = players.duplicate()
	var lo := Vector2i(width, height)
	var hi := Vector2i(-1, -1)
	for i in color_map.size():
		if occupied(i) or floor_map[i] != EMPTY:
			var c := cell(i)
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	for pc in players:
		lo = Vector2i(mini(lo.x, pc.x), mini(lo.y, pc.y))
		hi = Vector2i(maxi(hi.x, pc.x), maxi(hi.y, pc.y))
	if hi.x < 0:
		return
	var left := ROAM_GROW if lo.x < ROAM_MARGIN else 0
	var top := ROAM_GROW if lo.y < ROAM_MARGIN else 0
	var right := ROAM_GROW if hi.x > width - 1 - ROAM_MARGIN else 0
	var bottom := ROAM_GROW if hi.y > height - 1 - ROAM_MARGIN else 0
	if left or top or right or bottom:
		grow(left, top, right, bottom)


## Adds empty cells on each side of the board window. Everything keeps its
## world position: array cells shift by (left, top) and origin shifts back.
func grow(left: int, top: int, right: int, bottom: int) -> void:
	var nw := width + left + right
	var nh := height + top + bottom
	var layers := [color_map, hold_map, piston_map, head_map, id_map, lock_dir, floor_map, floor_id]
	var grown := []
	for layer in layers:
		var arr := _filled(nw * nh)
		for y in height:
			for x in width:
				arr[(y + top) * nw + x + left] = layer[y * width + x]
		grown.append(arr)
	color_map = grown[0]
	hold_map = grown[1]
	piston_map = grown[2]
	head_map = grown[3]
	id_map = grown[4]
	lock_dir = grown[5]
	floor_map = grown[6]
	floor_id = grown[7]
	lock_map = _filled(nw * nh)
	lock_from = _filled(nw * nh)
	lock_mask = _filled(nw * nh, 0)
	var shift := Vector2i(left, top)
	for k in players.size():
		players[k] += shift
	player += shift
	for k in chain_cells.size():
		chain_cells[k] += shift
	width = nw
	height = nh
	origin -= shift
	update_locks()


# ---------------------------------------------------------------------- undo

func snapshot() -> Dictionary:
	return {
		"width": width,
		"height": height,
		"origin": origin,
		"players": players.duplicate(),
		"player_ids": player_ids.duplicate(),
		"facing": facing,
		"color": color_map.duplicate(),
		"hold": hold_map.duplicate(),
		"piston": piston_map.duplicate(),
		"head": head_map.duplicate(),
		"id": id_map.duplicate(),
		"lock_dir": lock_dir.duplicate(),
		"lock_mask": lock_mask.duplicate(),
		"dead": dead,
		"floor": floor_map.duplicate(),
		"floor_id": floor_id.duplicate(),
		"pulsing": _pulsing.duplicate(),
		"index_bits": _index_bits.duplicate(),
		"switch_flips": _switch_flips.duplicate(),
		"sense": _relay.duplicate(),
		"contact": _belt_contact.duplicate(),
	}


func restore(snap: Dictionary) -> void:
	_carry = false
	width = snap.get("width", width)
	height = snap.get("height", height)
	origin = snap.get("origin", origin)
	lock_map = _filled(width * height)
	lock_from = _filled(width * height)
	players.assign(snap.get("players", [snap.get("player", Vector2i(-1, -1))]))
	player_ids.assign(snap.get("player_ids", range(players.size())))
	player = players[0] if not players.is_empty() else Vector2i(-1, -1)
	popped_cells.clear()
	facing = snap["facing"]
	color_map = snap["color"].duplicate()
	hold_map = snap["hold"].duplicate()
	piston_map = snap["piston"].duplicate()
	head_map = snap["head"].duplicate()
	id_map = snap["id"].duplicate()
	lock_dir = snap["lock_dir"].duplicate()
	lock_mask = snap.get("lock_mask", _filled(color_map.size(), 0)).duplicate()
	dead = bool(snap.get("dead", false))
	floor_map = snap.get("floor", _filled(color_map.size())).duplicate()
	floor_id = snap.get("floor_id", _filled(color_map.size())).duplicate()
	_pulsing = snap.get("pulsing", {}).duplicate()
	_index_bits = snap.get("index_bits", {}).duplicate()
	_switch_flips = snap.get("switch_flips", {}).duplicate()
	_relay = snap.get("sense", {}).duplicate()
	look_all = true
	_rel_gen = -1
	_quiet_gen = -1
	_pw_full = true
	_belt_contact = snap.get("contact", {}).duplicate()
	zoom_trails.clear()
	burned_cells.clear()
	chain_cells = []
	anim_stage.clear()
	update_locks()