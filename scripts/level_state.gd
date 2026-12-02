class_name LevelState
extends RefCounted
## Pure game rules for one Project Prism puzzle. No rendering lives here, so the
## same code drives the game, undo (snapshots) and the headless level solver.
##
## Rules:
## - Blocks cycle OFF -> YELLOW -> GREEN -> BLUE -> OFF ... every time the player
##   presses interact. Every free block on the board advances one step.
## - Coloured blocks can be pushed (several in a row push together).
##   OFF blocks are solid: they can't be pushed or walked through.
## - Hold blocks never move or change. Any block touching a hold (4-way, no
##   diagonals), or touching a chain of blocks that touches one, takes on the
##   hold's colour and stops cycling. The closest hold wins if chains meet.
## - A WILD hold freezes the blocks attached to it at whatever colour they had.
## - A block pushed out of a chain keeps its colour until it cycles again.
## - The puzzle is solved when the coloured (non-OFF) blocks on the board match
##   the goal combination exactly. OFF blocks never count.

enum { OFF, YELLOW, GREEN, BLUE }
const NUM_COLORS := 4
const HOLD_WILD := 100
const NO_LOCK := -1
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var width := 0
var height := 0
var void_cells := {}            # Vector2i -> true. Cells that are not part of the board.
var holds := {}                 # Vector2i -> colour (OFF..BLUE) or HOLD_WILD
var hold_order: Array[Vector2i] = []
var block_pos: Array[Vector2i] = []
var block_color: Array[int] = []
var block_lock: Array[int] = []  # NO_LOCK, a colour, or HOLD_WILD
var player := Vector2i.ZERO
var facing := Vector2i.DOWN
var goal: Array[int] = []


## Builds a state from rows of characters. See levels.gd for the legend.
static func from_rows(rows: PackedStringArray, goal_text: String) -> LevelState:
	var s := LevelState.new()
	s.height = rows.size()
	for row in rows:
		s.width = maxi(s.width, row.length())
	for y in s.height:
		var row: String = rows[y]
		for x in s.width:
			var ch: String = row[x] if x < row.length() else "-"
			var c := Vector2i(x, y)
			match ch:
				"-": s.void_cells[c] = true
				"P": s.player = c
				"#": s._add_block(c, OFF)
				"y": s._add_block(c, YELLOW)
				"g": s._add_block(c, GREEN)
				"b": s._add_block(c, BLUE)
				"O": s._add_hold(c, OFF)
				"Y": s._add_hold(c, YELLOW)
				"G": s._add_hold(c, GREEN)
				"B": s._add_hold(c, BLUE)
				"W": s._add_hold(c, HOLD_WILD)
				".": pass
				_: push_warning("Unknown level character '%s' at %s" % [ch, c])
	for ch in goal_text:
		match ch:
			"y": s.goal.append(YELLOW)
			"g": s.goal.append(GREEN)
			"b": s.goal.append(BLUE)
	s.goal.sort()
	s.update_locks()
	return s


func _add_block(c: Vector2i, color: int) -> void:
	block_pos.append(c)
	block_color.append(color)
	block_lock.append(NO_LOCK)


func _add_hold(c: Vector2i, color: int) -> void:
	holds[c] = color
	hold_order.append(c)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func is_floor(c: Vector2i) -> bool:
	return in_bounds(c) and not void_cells.has(c)


func block_at(c: Vector2i) -> int:
	for i in block_pos.size():
		if block_pos[i] == c:
			return i
	return -1


## Tries to move (and push) one step. Returns true if anything changed position.
func try_move(dir: Vector2i) -> bool:
	facing = dir
	var target := player + dir
	if not is_floor(target) or holds.has(target):
		return false
	var chain: Array[int] = []
	var c := target
	while true:
		var bi := block_at(c)
		if bi == -1:
			break
		if block_color[bi] == OFF:
			return false  # OFF blocks are solid
		chain.append(bi)
		c += dir
	if not chain.is_empty() and (not is_floor(c) or holds.has(c)):
		return false
	for bi in chain:
		block_pos[bi] += dir
	player = target
	update_locks()
	return true


## The interact button: every block not held by a hold advances one colour.
func interact() -> void:
	for i in block_color.size():
		if block_lock[i] == NO_LOCK:
			block_color[i] = (block_color[i] + 1) % NUM_COLORS
	update_locks()


## Recomputes which blocks are attached to a hold (multi-source BFS, so the
## nearest hold wins) and applies the hold colours.
func update_locks() -> void:
	var by_pos := {}
	for i in block_pos.size():
		block_lock[i] = NO_LOCK
		by_pos[block_pos[i]] = i
	var frontier: Array[int] = []
	for h in hold_order:
		for d in DIRS:
			var bi: int = by_pos.get(h + d, -1)
			if bi != -1 and block_lock[bi] == NO_LOCK:
				block_lock[bi] = holds[h]
				frontier.append(bi)
	while not frontier.is_empty():
		var next: Array[int] = []
		for bi in frontier:
			for d in DIRS:
				var ni: int = by_pos.get(block_pos[bi] + d, -1)
				if ni != -1 and block_lock[ni] == NO_LOCK:
					block_lock[ni] = block_lock[bi]
					next.append(ni)
		frontier = next
	for i in block_lock.size():
		if block_lock[i] != NO_LOCK and block_lock[i] != HOLD_WILD:
			block_color[i] = block_lock[i]


## Colours of all non-OFF blocks, sorted (what the "Now" row in the HUD shows).
func current_colors() -> Array[int]:
	var out: Array[int] = []
	for col in block_color:
		if col != OFF:
			out.append(col)
	out.sort()
	return out


func is_won() -> bool:
	return not goal.is_empty() and current_colors() == goal


func snapshot() -> Dictionary:
	return {
		"player": player,
		"facing": facing,
		"pos": block_pos.duplicate(),
		"color": block_color.duplicate(),
	}


func restore(snap: Dictionary) -> void:
	player = snap["player"]
	facing = snap["facing"]
	block_pos = snap["pos"].duplicate()
	block_color = snap["color"].duplicate()
	update_locks()


## Compact key used by the solver to detect repeated states.
func state_key() -> String:
	return "%s|%s|%s" % [player, block_pos, block_color]
