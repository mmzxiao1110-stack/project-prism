class_name LevelState
extends RefCounted
## Pure game rules for one Project Prism puzzle. No rendering lives here, so the
## same code drives play mode, undo (snapshots) and the editor preview.
## tools/prism_lab/prism_lab.cpp is a C++ copy of these rules; keep them in step
## (tools/prism_lab/fuzz_parity.sh checks that they agree).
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
const BURN_KINDS := ["red", "blue", "grey", "black", "power", "null", "kill", "piston", "hold", "prism"]
## What a live kill block burns (fixed for every level).
const BURN_DEFAULT := {"red": true, "blue": true, "grey": true, "black": true, "power": true,
	"null": true, "kill": false, "piston": true, "hold": false, "prism": true}
## Burning these also burns the kill block that did it (just that one block).
const KILL_DIES := {"power": true, "null": true, "piston": true, "prism": true}
const HOLD_WILD := 100
## The Prism (hold_map value PRISM) is the goal: step onto it to win.
const PRISM := 300
const EMPTY := -1
const NO_LOCK := -1
const PLAYER := -2  # stands for the player in a push group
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
var hold_map := PackedInt32Array()
var piston_map := PackedInt32Array()
var head_map := PackedInt32Array()
var id_map := PackedInt32Array()
var lock_map := PackedInt32Array()
var lock_from := PackedInt32Array()  # cell index of a hold holding each block
var lock_dir := PackedInt32Array()   # primary direction (DIRS index) towards a hold, or NO_LOCK
var lock_mask := PackedInt32Array()  # bitmask (1 << d) of all directions holding this block
var entity_count := 0
var player := Vector2i(-1, -1)
var facing := Vector2i.DOWN
var goal: Array[int] = []
var chain_cells: Array[Vector2i] = []  # where the goal chain was found (when solved)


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
	for y in s.height:
		for x in s.width:
			var i := y * s.width + x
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
	var pl: Array = level.get("player", [-1, -1])
	s.player = Vector2i(int(pl[0]), int(pl[1]))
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
## only to a piston's front face (and to grey, with the level toggle).
static func is_lamp_like(c: int) -> bool:
	return c == POWER or c == NULL_BLOCK


## Is a coloured (red, blue, ...) block on cell i?
func _coloured(i: int) -> bool:
	var c := color_map[i]
	return c != EMPTY and c != OFF and c != BLACK and c != KILL and not is_lamp_like(c)


## Is there a power or null block on cell i?
func lamp_works(i: int) -> bool:
	return is_lamp_like(color_map[i])


## Is the power or null block on cell i lit: touching at least one coloured block?
func lamp_lit(i: int) -> bool:
	if not lamp_works(i):
		return false
	var c := cell(i)
	for d in 4:
		var nb := c + DIRS[d]
		if in_bounds(nb) and _coloured(idx(nb)):
			return true
	return false


## Cells of every block that skips the next colour change: each same-colour
## blob touching a null block. Grey, black, lamps, holds, pistons and other colours
## all stop a blob from spreading.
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
	return in_bounds(player)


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
	if c == OFF or c == BLACK or c == KILL or is_lamp_like(c):
		return c  # grey, black, power, null and kill blocks never change
	return (c % num_colors) + 1


# ------------------------------------------------------------------ actions

## Tries to move (and push) one step. Returns true if anything moved.
func try_move(dir: Vector2i) -> bool:
	if dead:
		return false
	ensure_margin()
	facing = dir
	var target := player + dir
	if not in_bounds(target):
		return false
	var d := DIRS.find(dir)
	anim_stage.clear()
	_stage = 0
	burned_cells.clear()
	if hold_map[idx(target)] == PRISM:
		player = target  # step onto the prism: that's the goal
		return true
	if color_map[idx(target)] == KILL:
		# You walk over a kill block that's off; one that's on pops you.
		player = target
		if kill_live(idx(target)):
			dead = true
		elif auto_settle:
			settle()
		return true
	var pushed := occupied(idx(target))
	if pushed:
		# The player ignores stickiness: it pushes the piece in front of it,
		# plus any pieces lined up straight ahead of that one.
		var group := _push_group(idx(target), d, false)
		if group.is_empty():
			return false
		_move_group(group, d)
	player = target
	if pushed:
		update_locks()  # holds only depend on where pieces are, so a plain walk can skip this
	if auto_settle:
		settle()
	return true


## The interact button, one tick of time: every block advances one colour,
## holds let go of blocks that no longer match and grab ones that now do, and
## then the pistons settle.
func interact() -> void:
	if dead:
		return
	burned_cells.clear()
	anim_stage.clear()
	_stage = 0
	var frozen := frozen_cells()
	for i in color_map.size():
		if color_map[i] != EMPTY and not frozen.has(i):
			color_map[i] = next_color(color_map[i])
	update_locks()
	if auto_settle:
		settle()


## Everything that moves if the piece on cell `start` (or the player, when
## start is PLAYER) is pushed in direction d. The player pushes the row ahead,
## plus everything stuck to a grey block in it (grey is the only block that
## stays sticky for the player), as a list of anchor cells, with
## PLAYER standing for the player. Empty if the push is blocked by a locked black block
## or the board edge.
func _push_group(start: int, d: int, push_player: bool) -> Array[int]:
	_reset_contest()
	_by_piston = false
	var group: Array[int] = [start if start == PLAYER else anchor(start)]
	var k := 0
	while k < group.size():
		var a := group[k]
		k += 1
		var cells: Array[Vector2i] = []
		if a == PLAYER:
			cells.append(player)
		else:
			if is_immovable(a):
				return []  # black blocks locked by a black or wild hold can't move
			if not push_player and hold_map[a] != EMPTY and hold_map[a] != PRISM:
				return []  # the player can't push holds: only pistons can
			# The prism can be pushed with another block (walking straight into
			# it is the win, handled in try_move, so it's never first in line).
			if not push_player and color_map[a] == OFF:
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
			if not push_player and nxt == player:
				return []  # a stuck-together group can't fold back onto the player
			if push_player and nxt == player:
				if a != PLAYER and color_map[a] == KILL:
					# A kill block never shoves the player: an off one slides
					# under them, an on one pops them.
					if kill_live(a):
						_kill_player = true
				elif not group.has(PLAYER):
					group.append(PLAYER)
			var other := anchor(idx(nxt))
			if other == EMPTY or other == a or group.has(other):
				continue
			if a == PLAYER:
				if color_map[other] == KILL:
					if kill_live(other):
						_kill_player = true
					continue  # the player can be on a kill block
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
		if a == PLAYER:
			continue
		var head := EMPTY
		if piston_map[a] != EMPTY and is_extended(a):
			head = idx(cell(a) + DIRS[piston_map[a]])
		saved.append([a, color_map[a], hold_map[a], piston_map[a], id_map[a], lock_mask[a], head, _burn_movers.has(a)])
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
	if group.has(PLAYER):
		player += DIRS[d]
		anim_stage["player"] = _stage
	if _kill_player:
		dead = true
	_reset_contest()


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
		OFF: return "grey"
		RED: return "red"
		BLUE: return "blue"
		BLACK: return "black"
		POWER: return "power"
		NULL_BLOCK: return "null"
		KILL: return "kill"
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
	if in_bounds(player) and kill_live(idx(player)):
		dead = true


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
func _update_power() -> void:
	var n := color_map.size()
	_powered.resize(n)
	_powered.fill(0)
	var stack: Array[int] = []
	for i in n:
		if color_map[i] != POWER:
			continue
		var c := cell(i)
		for d in 4:
			var nb := c + DIRS[d]
			if in_bounds(nb) and _coloured(idx(nb)) and _powered[idx(nb)] == 0:
				_powered[idx(nb)] = 1
				stack.append(idx(nb))
	while not stack.is_empty():
		var j: int = stack.pop_back()
		var cj := cell(j)
		for d in 4:
			var nb := cj + DIRS[d]
			if in_bounds(nb) and color_map[idx(nb)] == color_map[j] and _powered[idx(nb)] == 0:
				_powered[idx(nb)] = 1
				stack.append(idx(nb))


## Is the coloured block on cell i powered (on)?
func block_powered(i: int) -> bool:
	return i < _powered.size() and _powered[i] == 1


func update_locks() -> void:
	_update_power()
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
	for h in n:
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
	_update_kill()


## Black blobs touching a black hold or a wild hold can't move. The blob is
## every black block joined to that one through black blocks.
var _bedrock := PackedByteArray()
func _update_bedrock() -> void:
	var n := color_map.size()
	_bedrock.resize(n)
	_bedrock.fill(0)
	var stack: Array[int] = []
	for h in n:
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


func _update_networks() -> void:
	var n := hold_map.size()
	_net_on.resize(n)
	_net_on.fill(0)
	for h in n:
		if _plain_hold(h) and hold_map[h] != OFF and hold_is_holding(h):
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
	if block == OFF or block == BLACK or block == KILL or is_lamp_like(block):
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
		var changed := _tick_pistons()
		if not changed:
			return
		update_locks()


## One clock tick of piston time: a single settle round. Returns true if any
## piston extended or retracted. Play mode calls this 10 times a second.
func step_round() -> bool:
	burned_cells.clear()
	ensure_margin()
	anim_stage.clear()
	_stage = 0
	var changed := _tick_pistons()
	if changed:
		update_locks()
	return changed


## One settle round. A piston that something moved onto, or that was pushed
## away earlier in the round, skips it. Returns true if any piston changed.
var _extending_now := {}  # pistons extending this tick (see head to head)
func _tick_pistons() -> bool:
	var changed := false
	var plans := []
	_extending_now.clear()
	for i in piston_map.size():
		if piston_map[i] != EMPTY:
			var on := piston_active(i)
			plans.append([i, on])
			if on and not is_extended(i):
				_extending_now[i] = true
	_moved_into.clear()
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
			if front == player and not occupied(fi):
				var pg := _push_group(PLAYER, d, true)
				if pg.is_empty() or pg.has(base):
					continue
				_move_group(pg, d)
			elif occupied(fi):
				var group := _push_cluster(fi, d, base)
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
			if in_bounds(stuck) and occupied(idx(stuck)):
				var group := _cluster(idx(stuck), base)
				if not group.is_empty() and _cluster_can_move(group, d ^ 1, base, head, false):
					_move_group(group, d ^ 1)
			changed = true
	_extending_now.clear()
	return changed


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
## - Grey blocks stick to everything else (blocks, holds, pistons).
## - Holds stick to nothing else, except that a wild hold sticks to a piston's
##   front face.
## - A piston's sticky side is its front face (in front of the head when it's
##   extended): a coloured block or another piston there sticks to it. Two
##   pistons facing each other head to head never stick.
## - Coloured blocks stick to blocks of the same colour.
func _pieces_stick(a: int, b: int) -> bool:
	if hold_map[a] == PRISM or hold_map[b] == PRISM:
		return false  # the prism never sticks to anything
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
	if ca == BLACK or cb == BLACK:
		return ca == cb
	if is_lamp_like(ca) or is_lamp_like(cb):
		var lamp := a if is_lamp_like(ca) else b
		var other := b if lamp == a else a
		if piston_map[other] != EMPTY:
			return cell(lamp) == _piston_front(other)
		return color_map[other] == OFF
	if ca == OFF or cb == OFF:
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


## Extending push: gathers the sticky cluster starting at `start` AND shoves any
## unattached movable pieces sitting directly ahead in direction `d` (along
## with their sticky clusters). Empty if blocked by the edge, `skip`, or an
## immovable chained grey block.
func _push_cluster(start: int, d: int, skip: int) -> Array[int]:
	_reset_contest()
	_by_piston = true
	var group: Array[int] = [anchor(start)]
	if cell(start) == player:
		group.append(PLAYER)  # the player standing on a kill block the head moves into
	var k := 0
	while k < group.size():
		var a := group[k]
		k += 1
		if a == PLAYER:
			var pto := player + DIRS[d]
			if not in_bounds(pto):
				return []
			var po := anchor(idx(pto))
			if po == skip:
				return []
			if po != EMPTY and color_map[po] == KILL:
				if kill_live(po):
					_kill_player = true
				continue  # the player can be on a kill block
			if po != EMPTY and not group.has(po):
				group.append(po)
			continue
		if is_immovable(a):
			return []
		for c in _piece_cells(a):
			for sd in 4:
				var nb := c + DIRS[sd]
				if not in_bounds(nb):
					continue
				var o := anchor(idx(nb))
				if o != EMPTY and o != skip and not group.has(o) and _pieces_stick(a, o):
					group.append(o)
			var nxt := c + DIRS[d]
			if not in_bounds(nxt):
				return []
			if nxt == player:
				if color_map[a] == KILL:
					if kill_live(a):
						_kill_player = true  # it never shoves the player
				elif not group.has(PLAYER):
					group.append(PLAYER)
			var front_o := anchor(idx(nxt))
			if front_o == skip:
				return []
			if front_o == EMPTY or group.has(front_o):
				continue
			if not _resolve_contest(a, front_o):
				group.append(front_o)
	# Head to head: two pistons firing against each other in the same tick
	# cancel out. Nothing moves if the group holds a piston that faces back
	# against this push and is extending right now (at any height). A piston
	# standing still is pushed like anything else.
	for a in group:
		if a != PLAYER and piston_map[a] == (d ^ 1) and _extending_now.has(a):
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
				var o := anchor(idx(nb))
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
			if to == player and a != PLAYER and color_map[a] == KILL:
				if kill_live(a):
					_kill_player = true  # a live kill block pulled onto the player pops them
			elif to == player:
				if not push_player:
					return false
				var pto := player + DIRS[d]
				if not in_bounds(pto):
					return false
				var po := anchor(idx(pto))
				if po != EMPTY and not group.has(po):
					return false
				if not group.has(PLAYER):
					group.append(PLAYER)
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
		return has_player() and not dead and cell(prism) == player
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
	var lo := Vector2i(width, height)
	var hi := Vector2i(-1, -1)
	for i in color_map.size():
		if occupied(i):
			var c := cell(i)
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	if in_bounds(player):
		lo = Vector2i(mini(lo.x, player.x), mini(lo.y, player.y))
		hi = Vector2i(maxi(hi.x, player.x), maxi(hi.y, player.y))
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
	var layers := [color_map, hold_map, piston_map, head_map, id_map, lock_dir]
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
	lock_map = _filled(nw * nh)
	lock_from = _filled(nw * nh)
	lock_mask = _filled(nw * nh, 0)
	var shift := Vector2i(left, top)
	if in_bounds(player):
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
		"player": player,
		"facing": facing,
		"color": color_map.duplicate(),
		"hold": hold_map.duplicate(),
		"piston": piston_map.duplicate(),
		"head": head_map.duplicate(),
		"id": id_map.duplicate(),
		"lock_dir": lock_dir.duplicate(),
		"lock_mask": lock_mask.duplicate(),
		"dead": dead,
	}


func restore(snap: Dictionary) -> void:
	width = snap.get("width", width)
	height = snap.get("height", height)
	origin = snap.get("origin", origin)
	lock_map = _filled(width * height)
	lock_from = _filled(width * height)
	player = snap["player"]
	facing = snap["facing"]
	color_map = snap["color"].duplicate()
	hold_map = snap["hold"].duplicate()
	piston_map = snap["piston"].duplicate()
	head_map = snap["head"].duplicate()
	id_map = snap["id"].duplicate()
	lock_dir = snap["lock_dir"].duplicate()
	lock_mask = snap.get("lock_mask", _filled(color_map.size(), 0)).duplicate()
	dead = bool(snap.get("dead", false))
	burned_cells.clear()
	chain_cells = []
	anim_stage.clear()
	update_locks()