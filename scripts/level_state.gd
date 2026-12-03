class_name LevelState
extends RefCounted
## Pure game rules for one Project Prism puzzle. No rendering lives here, so the
## same code drives play mode, undo (snapshots) and the editor preview.
##
## The board is stored as matrices: every grid cell has a hidden number in each
## layer (flat arrays indexed by  i = y * width + x):
##   color_map  EMPTY, or the colour of the block on that cell
##   hold_map   EMPTY, or the colour of the hold on that cell (or HOLD_WILD)
##   id_map     EMPTY, or the id of the block/hold there (only used so the
##              renderer can animate things sliding around)
##   lock_map   NO_LOCK, or the colour of the hold currently holding that block
##   lock_dir   which way the block's hold is (index into DIRS), or NO_LOCK.
##              This is remembered between moves, because holding is sticky.
##
## Rules:
## - Blocks cycle OFF -> colour 1 -> ... -> colour N -> OFF ... every time the
##   player presses interact (N = 1..6, chosen per level). Every free block on
##   the board advances one step.
## - Coloured blocks and holds can be pushed (several in a row push together).
##   OFF blocks are solid: they can't be pushed or walked through.
## - A hold never changes colour. It reaches out in straight lines, like a rook
##   in chess: in each of the 4 directions, the unbroken row of blocks starting
##   right next to it takes the hold's colour and stops cycling. Lines never
##   turn corners.
## - Holding is sticky. A held block stays with its hold for as long as it is
##   still in an unbroken line with it. Another hold can't take it over, and
##   another hold's line stops when it reaches it. Only free blocks can be
##   claimed. If two holds reach the same free block at the same time, the
##   closer one wins (ties go to the hold that comes first in reading order).
## - A WILD hold freezes the blocks in its lines at whatever colour they had.
## - A block pushed out of a line keeps its colour until it cycles again.
## - The goal is a chain of colours. The puzzle is solved when that chain is
##   built from blocks side by side: in a row reading left to right, or in a
##   column reading top to bottom.

enum { OFF, YELLOW, GREEN, BLUE, PURPLE, PINK, ORANGE }
const MAX_COLORS := 6
const HOLD_WILD := 100
const EMPTY := -1
const NO_LOCK := -1
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const COLOR_NAMES := ["Off", "Yellow", "Green", "Blue", "Purple", "Pink", "Orange"]

var width := 0
var height := 0
var num_colors := 3
var color_map := PackedInt32Array()
var hold_map := PackedInt32Array()
var id_map := PackedInt32Array()
var lock_map := PackedInt32Array()
var lock_from := PackedInt32Array()  # cell index of the hold holding each block
var lock_dir := PackedInt32Array()   # direction (DIRS index) towards each block's hold
var entity_count := 0
var player := Vector2i(-1, -1)
var facing := Vector2i.DOWN
var goal: Array[int] = []
var chain_cells: Array[Vector2i] = []  # where the goal chain was found (when solved)


## Builds a state from an editor level (see LevelData for the format).
static func from_level(level: Dictionary) -> LevelState:
	var s := LevelState.new()
	s.width = int(level["width"])
	s.height = int(level["height"])
	s.num_colors = clampi(int(level.get("colors", 3)), 1, MAX_COLORS)
	var n := s.width * s.height
	s.color_map.resize(n)
	s.hold_map.resize(n)
	s.id_map.resize(n)
	s.lock_map.resize(n)
	s.lock_from.resize(n)
	s.lock_dir.resize(n)
	s.lock_dir.fill(NO_LOCK)
	s.color_map.fill(EMPTY)
	s.hold_map.fill(EMPTY)
	s.id_map.fill(EMPTY)
	var blocks: Array = level["blocks"]
	var holds: Array = level["holds"]
	for y in s.height:
		for x in s.width:
			var i := y * s.width + x
			var b := int(blocks[y][x])
			var h := int(holds[y][x])
			if b != EMPTY:
				s.color_map[i] = b
			elif h != EMPTY:
				s.hold_map[i] = h
			else:
				continue
			s.id_map[i] = s.entity_count
			s.entity_count += 1
	var p: Array = level.get("player", [-1, -1])
	s.player = Vector2i(int(p[0]), int(p[1]))
	for c in level.get("goal", []):
		s.goal.append(int(c))
	s.update_locks()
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


## The colour after `c` in the cycle (OFF -> 1 -> ... -> num_colors -> OFF).
func next_color(c: int) -> int:
	return 0 if c >= num_colors else c + 1


# ------------------------------------------------------------------ actions

## Tries to move (and push) one step. Returns true if anything moved.
func try_move(dir: Vector2i) -> bool:
	facing = dir
	var target := player + dir
	if not in_bounds(target):
		return false
	var chain: Array[Vector2i] = []
	var c := target
	while has_block(c) or has_hold(c):
		if color_map[idx(c)] == OFF:
			return false  # OFF blocks are solid
		chain.append(c)
		c += dir
	if not chain.is_empty() and not in_bounds(c):
		return false
	# Move the far end first so nothing gets overwritten.
	for k in range(chain.size() - 1, -1, -1):
		var from := idx(chain[k])
		var to := idx(chain[k] + dir)
		color_map[to] = color_map[from]
		hold_map[to] = hold_map[from]
		id_map[to] = id_map[from]
		lock_dir[to] = lock_dir[from]
		color_map[from] = EMPTY
		hold_map[from] = EMPTY
		id_map[from] = EMPTY
		lock_dir[from] = NO_LOCK
	player = target
	update_locks()
	return true


## The interact button: every block not held by a hold advances one colour.
func interact() -> void:
	for i in color_map.size():
		if color_map[i] != EMPTY and lock_map[i] == NO_LOCK:
			color_map[i] = next_color(color_map[i])
	update_locks()


## Recomputes which blocks are held, in two steps:
## 1. Keep: a block that was held stays held if it is still in an unbroken
##    line of blocks held from the same direction, ending at a hold.
## 2. Claim: every hold sends a ray along each of its 4 lines, all rays moving
##    one cell per round (so closer holds get there first). A ray passes over
##    its own hold's blocks, claims free blocks, and stops at the first empty
##    cell or block that belongs to another hold.
func update_locks() -> void:
	var n := color_map.size()
	var keep := PackedInt32Array()
	keep.resize(n)
	keep.fill(NO_LOCK)
	for i in n:
		var d := lock_dir[i]
		if color_map[i] == EMPTY or d == NO_LOCK:
			continue
		var c := cell(i) + DIRS[d]
		while in_bounds(c):
			var j := idx(c)
			if hold_map[j] != EMPTY:
				keep[i] = d
				break
			if color_map[j] == EMPTY or lock_dir[j] != d:
				break
			c += DIRS[d]

	# Rays in a fixed order: holds in reading order, then right, left, down, up.
	var ray_pos: Array[Vector2i] = []
	var ray_dir: Array[int] = []
	for h in n:
		if hold_map[h] != EMPTY:
			for d in 4:
				ray_pos.append(cell(h) + DIRS[d])
				ray_dir.append(d)
	var claimed := PackedInt32Array()
	claimed.resize(n)
	claimed.fill(NO_LOCK)
	var alive := ray_pos.size()
	var active: Array[bool] = []
	active.resize(ray_pos.size())
	active.fill(true)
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
				elif claimed[i] == NO_LOCK:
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
		if hold_map[h] != HOLD_WILD:
			color_map[i] = hold_map[h]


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
		"id": id_map.duplicate(),
		"lock_dir": lock_dir.duplicate(),
	}


func restore(snap: Dictionary) -> void:
	player = snap["player"]
	facing = snap["facing"]
	color_map = snap["color"].duplicate()
	hold_map = snap["hold"].duplicate()
	id_map = snap["id"].duplicate()
	lock_dir = snap["lock_dir"].duplicate()
	chain_cells = []
	update_locks()
