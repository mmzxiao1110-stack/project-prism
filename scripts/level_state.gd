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
##   lock_map    NO_LOCK, or the colour of the hold currently holding that block
##   lock_dir    which way the block's hold is (DIRS index), or NO_LOCK. This is
##               remembered between moves, because holding is sticky.
##
## Rules:
## - Coloured blocks cycle colour 1 -> ... -> colour N -> colour 1 ... every
##   time the player presses interact (N = 1..6, chosen per level; the colours
##   are red, blue, yellow, green, purple, orange). Grey blocks don't cycle.
## - The player pushes one piece, or a straight row of pieces, at a time (an
##   extended piston moves as one 2-cell piece).
## - Grey blocks (OFF) never change colour. They can be pushed around until a
##   grey hold chains them; then they can't move at all.
## - Holds don't change block colours; they only switch pistons on. A hold
##   reaches out in straight lines, like a rook in chess, and holds blocks of
##   ITS OWN colour: in each of the 4 directions, the unbroken row of matching
##   blocks starting right next to it is held. A block of another colour isn't
##   held and ends the line. A WILD hold holds any colour, but never grey;
##   grey holds only chain grey blocks. Blocks keep cycling colour, and a hold
##   lets go of a block as soon as it stops matching.
## - Holding is sticky. A held block stays with its hold for as long as it is
##   still in an unbroken line with it. Another hold can't take it over, and
##   another hold's line stops when it reaches it. If two holds reach the same
##   free block at the same time, the closer one wins (ties go to the hold that
##   comes first in reading order).
## - A piston faces one fixed direction and has no colour. It is active while
##   the hold directly behind it holds at least one block. An active piston
##   extends its head into the cell in front and pushes the whole cluster of
##   pieces connected to what's there (touching up, down, left or right),
##   shoving the player along too. Chained grey blocks and the board edge stop
##   it. When its hold stops holding, it retracts, and because pistons are
##   sticky it pulls the cluster touching its head back with it.
## - Pistons react instantly. After every move and every press of interact,
##   they settle round after round until nothing changes, all within that one
##   action. Each round, every piston decides from how things stood at the
##   start of the round (extend if its hold is holding, retract if not), then
##   they move in reading order. The rounds are only shown as a short stagger
##   in the animation, so chains look like falling dominoes.
## - Interact (E) cycles every block's colour, holds let go of blocks that
##   stopped matching and hold ones that now match, then pistons settle.
## - The goal is a chain of colours. The puzzle is solved when that chain is
##   built from blocks side by side: in a row reading left to right, or in a
##   column reading top to bottom.

enum { OFF, RED, BLUE, YELLOW, GREEN, PURPLE, ORANGE }  # OFF = the grey block
const MAX_COLORS := 6
const HOLD_WILD := 100
const EMPTY := -1
const NO_LOCK := -1
const PLAYER := -2  # stands for the player in a push group
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const COLOR_NAMES := ["Grey", "Red", "Blue", "Yellow", "Green", "Purple", "Orange"]
const DIR_NAMES := ["right", "left", "down", "up"]
const MAX_SETTLE_ROUNDS := 64

var width := 0
var height := 0
var num_colors := 3
var sticky_pistons := true
var color_map := PackedInt32Array()
var hold_map := PackedInt32Array()
var piston_map := PackedInt32Array()
var head_map := PackedInt32Array()
var id_map := PackedInt32Array()
var lock_map := PackedInt32Array()
var lock_from := PackedInt32Array()  # cell index of the hold holding each block
var lock_dir := PackedInt32Array()   # direction (DIRS index) towards each block's hold
var entity_count := 0
var player := Vector2i(-1, -1)
var facing := Vector2i.DOWN
var goal: Array[int] = []
var chain_cells: Array[Vector2i] = []  # where the goal chain was found (when solved)


static func _filled(n: int) -> PackedInt32Array:
	var arr := PackedInt32Array()
	arr.resize(n)
	arr.fill(EMPTY)
	return arr


## Builds a state from an editor level (see LevelData for the format).
## Pass settle_initial = false for the editor preview so pistons stay retracted at t = 0.
static func from_level(level: Dictionary, settle_initial := true) -> LevelState:
	var s := LevelState.new()
	s.width = int(level["width"])
	s.height = int(level["height"])
	s.num_colors = clampi(int(level.get("colors", 3)), 1, MAX_COLORS)
	s.sticky_pistons = bool(level.get("sticky_pistons", true))
	var n := s.width * s.height
	s.color_map = _filled(n)
	s.hold_map = _filled(n)
	s.piston_map = _filled(n)
	s.head_map = _filled(n)
	s.id_map = _filled(n)
	s.lock_map = _filled(n)
	s.lock_from = _filled(n)
	s.lock_dir = _filled(n)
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
	return OFF if c == OFF else (c % num_colors) + 1  # grey blocks never change


# ------------------------------------------------------------------ actions

## Tries to move (and push) one step. Returns true if anything moved.
func try_move(dir: Vector2i) -> bool:
	facing = dir
	var target := player + dir
	if not in_bounds(target):
		return false
	var d := DIRS.find(dir)
	anim_stage.clear()
	_stage = 0
	if occupied(idx(target)):
		var group := _push_group(idx(target), d, false)
		if group.is_empty():
			return false
		_move_group(group, d)
	player = target
	update_locks()
	settle()
	return true


## The interact button, one tick of time: every block advances one colour,
## holds let go of blocks that no longer match and grab ones that now do, and
## then the pistons settle.
func interact() -> void:
	anim_stage.clear()
	_stage = 0
	for i in color_map.size():
		if color_map[i] != EMPTY:
			color_map[i] = next_color(color_map[i])
	update_locks()
	settle()


## Everything that moves if the piece on cell `start` (or the player, when
## start is PLAYER) is pushed in direction d, as a list of anchor cells, with
## PLAYER standing for the player. Empty if the push is blocked by an OFF block
## or the board edge.
func _push_group(start: int, d: int, push_player: bool) -> Array[int]:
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
				return []  # grey blocks chained to a grey hold can't move
			cells.append(cell(a))
			if piston_map[a] != EMPTY and is_extended(a):
				cells.append(cell(a) + DIRS[piston_map[a]])
		for c in cells:
			var nxt := c + DIRS[d]
			if not in_bounds(nxt):
				return []
			var other := PLAYER if (push_player and nxt == player) else anchor(idx(nxt))
			if other != EMPTY and other != a and not group.has(other):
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
	var saved := []
	for a in group:
		if a == PLAYER:
			continue
		var head := EMPTY
		if piston_map[a] != EMPTY and is_extended(a):
			head = idx(cell(a) + DIRS[piston_map[a]])
		saved.append([a, color_map[a], hold_map[a], piston_map[a], id_map[a], lock_dir[a], head])
		color_map[a] = EMPTY
		hold_map[a] = EMPTY
		piston_map[a] = EMPTY
		id_map[a] = EMPTY
		lock_dir[a] = EMPTY
		if head != EMPTY:
			head_map[head] = EMPTY
	for item in saved:
		var to := idx(cell(item[0]) + DIRS[d])
		_moved_into[to] = true
		if item[4] != EMPTY:
			anim_stage[item[4]] = _stage
		color_map[to] = item[1]
		hold_map[to] = item[2]
		piston_map[to] = item[3]
		id_map[to] = item[4]
		lock_dir[to] = item[5]
		if item[6] != EMPTY:
			head_map[idx(cell(item[6]) + DIRS[d])] = item[3]
	if group.has(PLAYER):
		player += DIRS[d]
		anim_stage["player"] = _stage


## Recomputes which blocks are held, in two steps:
## 1. Keep: a block that was held stays held if it is still in an unbroken
##    line of blocks held from the same direction, ending at a hold.
## 2. Claim: every hold sends a ray along each of its 4 lines, all rays moving
##    one cell per round (so closer holds get there first). A ray passes over
##    its own hold's blocks, claims free blocks of its colour (any colour for a
##    wild hold), and stops at anything else.
func update_locks() -> void:
	var n := color_map.size()
	var keep := _filled(n)
	for i in n:
		var d := lock_dir[i]
		if color_map[i] == EMPTY or d == NO_LOCK:
			continue
		# Walk back to the hold. Every block on the way (and this one) must
		# still be held from the same side and still be the hold's colour.
		var line: Array[int] = [i]
		var c := cell(i) + DIRS[d]
		while in_bounds(c):
			var j := idx(c)
			if hold_map[j] != EMPTY:
				var ok := true
				for k in line:
					if not hold_takes(hold_map[j], color_map[k]):
						ok = false
						break
				if ok:
					keep[i] = d
				break
			if color_map[j] == EMPTY or lock_dir[j] != d:
				break
			line.append(j)
			c += DIRS[d]

	# Rays in a fixed order: holds in reading order, then right, left, down, up.
	var ray_pos: Array[Vector2i] = []
	var ray_dir: Array[int] = []
	var ray_col: Array[int] = []
	for h in n:
		if hold_map[h] != EMPTY:
			for d in 4:
				ray_pos.append(cell(h) + DIRS[d])
				ray_dir.append(d)
				ray_col.append(hold_map[h])
	var claimed := _filled(n)
	var active: Array[bool] = []
	active.resize(ray_pos.size())
	active.fill(true)
	var alive := ray_pos.size()
	while alive > 0:
		for r in ray_pos.size():
			if not active[r]:
				continue
			var c := ray_pos[r]
			var back := ray_dir[r] ^ 1  # direction from the block back to the hold
			var go := false
			if has_block(c):
				var i := idx(c)
				if keep[i] != NO_LOCK:
					go = keep[i] == back
				elif claimed[i] == NO_LOCK and hold_takes(ray_col[r], color_map[i]):
					claimed[i] = back
					go = true
			if go:
				ray_pos[r] = c + DIRS[ray_dir[r]]
			else:
				active[r] = false
				alive -= 1

	lock_map.fill(NO_LOCK)
	lock_from.fill(EMPTY)
	for i in n:
		var d: int = keep[i] if keep[i] != NO_LOCK else claimed[i]
		lock_dir[i] = d if color_map[i] != EMPTY else NO_LOCK
		if color_map[i] == EMPTY or d == NO_LOCK:
			continue
		var c := cell(i) + DIRS[d]
		while hold_map[idx(c)] == EMPTY:
			c += DIRS[d]
		var h := idx(c)
		lock_map[i] = hold_map[h]
		lock_from[i] = h


## Grey blocks can be pushed around, until a grey hold chains them.
func is_immovable(a: int) -> bool:
	return color_map[a] == OFF and lock_dir[a] != NO_LOCK


## Can a hold of colour `hold` hold a block of colour `block`? Wild holds take
## any colour but never grey; grey holds only take grey blocks.
static func hold_takes(hold: int, block: int) -> bool:
	if hold == HOLD_WILD:
		return block != OFF
	return hold == block


## Is the hold on cell h holding at least one block? A held line always
## starts right next to its hold, so checking the 4 neighbours is enough.
func hold_is_holding(h: int) -> bool:
	if hold_map[h] == EMPTY:
		return false
	for d in 4:
		var c := cell(h) + DIRS[d]
		if has_block(c) and lock_from[idx(c)] == h:
			return true
	return false


func piston_active(base: int) -> bool:
	var back := cell(base) - DIRS[piston_map[base]]
	return in_bounds(back) and hold_is_holding(idx(back))


## Settles the pistons straight away, within the current action: round after
## round until nothing changes. Each round, every piston decides from how
## things stood at the start of the round, then they move in reading order.
## Rounds only exist to stagger the animation, like falling dominoes.
func settle() -> void:
	for round in MAX_SETTLE_ROUNDS:
		_stage = round + 1
		var changed := _tick_pistons()
		update_locks()
		if not changed:
			return


## One settle round. A piston that something moved onto, or that was pushed
## away earlier in the round, skips it. Returns true if any piston changed.
func _tick_pistons() -> bool:
	var changed := false
	var plans := []
	for i in piston_map.size():
		if piston_map[i] != EMPTY:
			plans.append([i, piston_active(i)])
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
			if front == player:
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
			if sticky_pistons:
				var stuck := head + DIRS[d]
				if in_bounds(stuck) and occupied(idx(stuck)):
					var group := _cluster(idx(stuck), base)
					if not group.is_empty() and _cluster_can_move(group, d ^ 1, base, head, false):
						_move_group(group, d ^ 1)  # sticky: the cluster comes back with the head
			changed = true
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


## Two pieces stick together if:
## - Either piece is a grey block (grey blocks stick to everything).
## - Holds and pistons never stick together.
## - One is a piston (pistons stick to all blocks and other pistons).
## - Both have the same colour (wild holds stick to any non-grey block/hold).
func _pieces_stick(a: int, b: int) -> bool:
	if color_map[a] == OFF or color_map[b] == OFF:
		return true
	var a_hold := hold_map[a] != EMPTY
	var b_hold := hold_map[b] != EMPTY
	var a_piston := piston_map[a] != EMPTY
	var b_piston := piston_map[b] != EMPTY
	if (a_hold and b_piston) or (a_piston and b_hold):
		return false
	if a_piston or b_piston:
		return true
	var ca := _stick_color(a)
	var cb := _stick_color(b)
	if ca == OFF or cb == OFF:
		return ca == OFF and cb == OFF
	if ca == HOLD_WILD or cb == HOLD_WILD:
		return true
	return ca == cb


## Extending push: gathers the sticky cluster starting at `start` AND shoves any
## unattached movable pieces sitting directly ahead in direction `d` (along
## with their sticky clusters). Empty if blocked by the edge, `skip`, or an
## immovable chained grey block.
func _push_cluster(start: int, d: int, skip: int) -> Array[int]:
	var group: Array[int] = [anchor(start)]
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
				if not group.has(PLAYER):
					group.append(PLAYER)
			else:
				var front_o := anchor(idx(nxt))
				if front_o == skip:
					return []
				if front_o != EMPTY and not group.has(front_o):
					group.append(front_o)
	return group


## Everything connected to the piece on cell `start` (touching up, down, left
## or right), leaving out the piston on cell `skip`. Pistons pull whole
## sticky clusters like this on retraction. Empty if any piece in it can't move.
func _cluster(start: int, skip: int) -> Array[int]:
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
			if to == player:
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
				return false
	return true


# --------------------------------------------------------------------- goal

func is_won() -> bool:
	chain_cells = find_chain()
	return not chain_cells.is_empty()


## Looks for the goal chain in every row (left to right) and every column
## (top to bottom). Returns its cells, or an empty array.
func find_chain() -> Array[Vector2i]:
	var n := goal.size()
	if n == 0:
		return []
	for dir in [Vector2i.RIGHT, Vector2i.DOWN]:
		for y in height:
			for x in width:
				var cells: Array[Vector2i] = []
				for k in n:
					var c: Vector2i = Vector2i(x, y) + dir * k
					if not in_bounds(c) or color_map[idx(c)] != goal[k]:
						break
					cells.append(c)
				if cells.size() == n:
					return cells
	return []


# ---------------------------------------------------------------------- undo

func snapshot() -> Dictionary:
	return {
		"player": player,
		"facing": facing,
		"color": color_map.duplicate(),
		"hold": hold_map.duplicate(),
		"piston": piston_map.duplicate(),
		"head": head_map.duplicate(),
		"id": id_map.duplicate(),
		"lock_dir": lock_dir.duplicate(),
	}


func restore(snap: Dictionary) -> void:
	player = snap["player"]
	facing = snap["facing"]
	color_map = snap["color"].duplicate()
	hold_map = snap["hold"].duplicate()
	piston_map = snap["piston"].duplicate()
	head_map = snap["head"].duplicate()
	id_map = snap["id"].duplicate()
	lock_dir = snap["lock_dir"].duplicate()
	chain_cells = []
	anim_stage.clear()
	update_locks()