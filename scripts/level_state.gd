class_name LevelState
extends RefCounted
## Pure game rules for one Project Prism puzzle. No rendering lives here, so the
## same code drives the game, undo (snapshots) and the level checker.
##
## The board is stored as matrices: every grid cell has a hidden number in each
## layer (flat arrays indexed by  i = y * width + x):
##   floor_map  1 = board cell, 0 = void
##   hold_map   EMPTY, or the hold's colour (OFF..BLUE, or HOLD_WILD)
##   color_map  EMPTY, or the colour of the block standing there
##   id_map     EMPTY, or the block's id (only used to animate blocks smoothly)
##   lock_map   NO_LOCK, or the colour of the hold currently holding that block
##
## Rules:
## - Blocks cycle OFF -> YELLOW -> GREEN -> BLUE -> OFF ... every time the player
##   presses interact. Every free block on the board advances one step.
## - Coloured blocks can be pushed (several in a row push together).
##   OFF blocks are solid: they can't be pushed or walked through.
## - Hold blocks never move or change. A hold reaches out in straight lines,
##   like a rook in chess: in each of the 4 directions, the unbroken row of
##   blocks starting right next to it takes on the hold's colour and stops
##   cycling. Lines never turn corners. If two holds reach the same block, the
##   closer one wins (ties go to the hold that comes first in reading order).
## - A WILD hold freezes the blocks in its lines at whatever colour they had.
## - A block pushed out of a line keeps its colour until it cycles again.
## - The goal is a chain of colours. The puzzle is solved when that chain is
##   built on the board: blocks side by side in a row reading left to right, or
##   in a column reading top to bottom.

enum { OFF, YELLOW, GREEN, BLUE }
const NUM_COLORS := 4
const HOLD_WILD := 100
const EMPTY := -1
const NO_LOCK := -1
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var width := 0
var height := 0
var floor_map := PackedByteArray()
var hold_map := PackedInt32Array()
var color_map := PackedInt32Array()
var id_map := PackedInt32Array()
var lock_map := PackedInt32Array()
var lock_from := PackedInt32Array()   # cell index of the hold holding each block
var hold_cells := PackedInt32Array()  # every hold's cell index, reading order
var block_count := 0
var player := Vector2i.ZERO
var facing := Vector2i.DOWN
var goal: Array[int] = []
var chain_cells: Array[Vector2i] = []  # where the goal chain was found (when solved)


## Builds a state from rows of characters. See levels.gd for the legend.
static func from_rows(rows: PackedStringArray, goal_text: String) -> LevelState:
	var s := LevelState.new()
	s.height = rows.size()
	for row in rows:
		s.width = maxi(s.width, row.length())
	var n := s.width * s.height
	s.floor_map.resize(n)
	s.floor_map.fill(1)
	s.hold_map.resize(n)
	s.hold_map.fill(EMPTY)
	s.color_map.resize(n)
	s.color_map.fill(EMPTY)
	s.id_map.resize(n)
	s.id_map.fill(EMPTY)
	s.lock_map.resize(n)
	s.lock_from.resize(n)
	for y in s.height:
		var row: String = rows[y]
		for x in s.width:
			var ch: String = row[x] if x < row.length() else "-"
			var i := y * s.width + x
			match ch:
				"-": s.floor_map[i] = 0
				"P": s.player = Vector2i(x, y)
				"#": s._add_block(i, OFF)
				"y": s._add_block(i, YELLOW)
				"g": s._add_block(i, GREEN)
				"b": s._add_block(i, BLUE)
				"O": s.hold_map[i] = OFF
				"Y": s.hold_map[i] = YELLOW
				"G": s.hold_map[i] = GREEN
				"B": s.hold_map[i] = BLUE
				"W": s.hold_map[i] = HOLD_WILD
				".": pass
				_: push_warning("Unknown level character '%s' at %d,%d" % [ch, x, y])
			if s.hold_map[i] != EMPTY:
				s.hold_cells.append(i)
	for ch in goal_text:
		match ch:
			"y": s.goal.append(YELLOW)
			"g": s.goal.append(GREEN)
			"b": s.goal.append(BLUE)
	s.update_locks()
	return s


func _add_block(i: int, color: int) -> void:
	color_map[i] = color
	id_map[i] = block_count
	block_count += 1


# ------------------------------------------------------------------ queries

func idx(c: Vector2i) -> int:
	return c.y * width + c.x


func cell(i: int) -> Vector2i:
	return Vector2i(i % width, i / width)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func is_floor(c: Vector2i) -> bool:
	return in_bounds(c) and floor_map[idx(c)] == 1


func has_hold(c: Vector2i) -> bool:
	return in_bounds(c) and hold_map[idx(c)] != EMPTY


func has_block(c: Vector2i) -> bool:
	return in_bounds(c) and color_map[idx(c)] != EMPTY


## Cell of every block, indexed by block id.
func block_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.resize(block_count)
	for i in id_map.size():
		if id_map[i] != EMPTY:
			out[id_map[i]] = cell(i)
	return out


## Colour of every block, indexed by block id.
func block_colors() -> Array[int]:
	var out: Array[int] = []
	out.resize(block_count)
	for i in id_map.size():
		if id_map[i] != EMPTY:
			out[id_map[i]] = color_map[i]
	return out


# ------------------------------------------------------------------ actions

## Tries to move (and push) one step. Returns true if anything changed position.
func try_move(dir: Vector2i) -> bool:
	facing = dir
	var target := player + dir
	if not is_floor(target) or has_hold(target):
		return false
	var chain: Array[Vector2i] = []
	var c := target
	while has_block(c):
		if color_map[idx(c)] == OFF:
			return false  # OFF blocks are solid
		chain.append(c)
		c += dir
	if not chain.is_empty() and (not is_floor(c) or has_hold(c)):
		return false
	# Move the far end first so nothing gets overwritten.
	for k in range(chain.size() - 1, -1, -1):
		var from := idx(chain[k])
		var to := idx(chain[k] + dir)
		color_map[to] = color_map[from]
		id_map[to] = id_map[from]
		color_map[from] = EMPTY
		id_map[from] = EMPTY
	player = target
	update_locks()
	return true


## The interact button: every block not held by a hold advances one colour.
func interact() -> void:
	for i in color_map.size():
		if color_map[i] != EMPTY and lock_map[i] == NO_LOCK:
			color_map[i] = (color_map[i] + 1) % NUM_COLORS
	update_locks()


## Recomputes which blocks are held. Each hold looks along its 4 straight
## lines; the closest hold to a block wins.
func update_locks() -> void:
	lock_map.fill(NO_LOCK)
	lock_from.fill(EMPTY)
	var best := PackedInt32Array()
	best.resize(color_map.size())
	best.fill(1 << 30)
	for h in hold_cells:
		var hc := cell(h)
		for d in DIRS:
			var c := hc + d
			var dist := 1
			while has_block(c):
				var i := idx(c)
				if dist < best[i]:
					best[i] = dist
					lock_map[i] = hold_map[h]
					lock_from[i] = h
				c += d
				dist += 1
	for i in lock_map.size():
		if lock_map[i] != NO_LOCK and lock_map[i] != HOLD_WILD:
			color_map[i] = lock_map[i]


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


# --------------------------------------------------------------- undo/solver

func snapshot() -> Dictionary:
	return {
		"player": player,
		"facing": facing,
		"color": color_map.duplicate(),
		"id": id_map.duplicate(),
	}


func restore(snap: Dictionary) -> void:
	player = snap["player"]
	facing = snap["facing"]
	color_map = snap["color"].duplicate()
	id_map = snap["id"].duplicate()
	update_locks()
