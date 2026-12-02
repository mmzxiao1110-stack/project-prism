class_name Board
extends Node2D
## Draws a LevelState: grid, holds, blocks, chain links and the player.
## Visual positions ease toward the logical ones so moves and pushes animate.

const TILE := 96          # sprite size in pixels
const CELL := 102         # grid pitch (tile + 6px gap), matches the grid art
const ART_PX := 4         # one art pixel = 4 screen pixels
const SLIDE_SPEED := 22.0 # higher = snappier movement

const TEX_GRID := preload("res://assets/ui/grid_cell.png")
const TEX_PLAYER := preload("res://assets/player_body.png")
const BLOCK_TEX := {
	LevelState.OFF: preload("res://assets/blocks/block_off.png"),
	LevelState.YELLOW: preload("res://assets/blocks/block_yellow.png"),
	LevelState.GREEN: preload("res://assets/blocks/block_green.png"),
	LevelState.BLUE: preload("res://assets/blocks/block_blue.png"),
}
const HOLD_TEX := {
	LevelState.OFF: preload("res://assets/blocks/hold_off.png"),
	LevelState.YELLOW: preload("res://assets/blocks/hold_yellow.png"),
	LevelState.GREEN: preload("res://assets/blocks/hold_green.png"),
	LevelState.BLUE: preload("res://assets/blocks/hold_blue.png"),
	LevelState.HOLD_WILD: preload("res://assets/blocks/hold_wild.png"),
}
const LINK_COLOR := {
	LevelState.OFF: Color("6d6d7d"),
	LevelState.YELLOW: Color("d9a640"),
	LevelState.GREEN: Color("5fb544"),
	LevelState.BLUE: Color("3f9a8f"),
	LevelState.HOLD_WILD: Color("8f7fd0"),
}
const LINK_OUTLINE := Color(0.16, 0.15, 0.22, 0.85)
const EYE_COLOR := Color("1d1b26")

var state: LevelState
var _vis_blocks: Array[Vector2] = []
var _pop: Array[float] = []
var _last_colors: Array[int] = []
var _vis_player := Vector2.ZERO
var _hop := 0.0
var _bump := 0.0
var _time := 0.0
var _blink := 0.0
var _next_blink := 2.5


func set_state(s: LevelState) -> void:
	state = s
	snap_visuals()


## Jump all visuals to the logical state (used when a level loads).
func snap_visuals() -> void:
	_vis_blocks.clear()
	_pop.clear()
	for p in state.block_pos:
		_vis_blocks.append(_cell_px(p))
		_pop.append(0.0)
	_last_colors = state.block_color.duplicate()
	_vis_player = _cell_px(state.player)
	queue_redraw()


## Call after every logical change so colour changes "pop".
func on_state_changed(moved: bool) -> void:
	for i in state.block_color.size():
		if i < _last_colors.size() and _last_colors[i] != state.block_color[i]:
			_pop[i] = 1.0
	_last_colors = state.block_color.duplicate()
	if moved:
		_hop = 1.0
	queue_redraw()


## Little nudge when the player walks into something solid.
func bump() -> void:
	_bump = 1.0


func pixel_size() -> Vector2:
	if state == null:
		return Vector2.ZERO
	return Vector2(state.width * CELL - (CELL - TILE), state.height * CELL - (CELL - TILE))


## Pixel rect (board-local) covering every visible cell, ignoring void margins.
func content_rect() -> Rect2:
	var lo := Vector2i(state.width, state.height)
	var hi := Vector2i(-1, -1)
	for y in state.height:
		for x in state.width:
			var c := Vector2i(x, y)
			if state.is_floor(c) or state.holds.has(c):
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		return Rect2(Vector2.ZERO, pixel_size())
	return Rect2(_cell_px(lo), _cell_px(hi - lo) + Vector2(TILE, TILE))


func _cell_px(c: Vector2i) -> Vector2:
	return Vector2(c.x * CELL, c.y * CELL)


func _process(delta: float) -> void:
	if state == null:
		return
	_time += delta
	var k := 1.0 - exp(-SLIDE_SPEED * delta)
	for i in _vis_blocks.size():
		_vis_blocks[i] = _vis_blocks[i].lerp(_cell_px(state.block_pos[i]), k)
		_pop[i] = maxf(0.0, _pop[i] - delta * 5.0)
	_vis_player = _vis_player.lerp(_cell_px(state.player), k)
	_hop = maxf(0.0, _hop - delta * 7.0)
	_bump = maxf(0.0, _bump - delta * 6.0)
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.13
		_next_blink = randf_range(2.0, 4.5)
	_blink = maxf(0.0, _blink - delta)
	queue_redraw()


func _draw() -> void:
	if state == null:
		return
	# Grid
	for y in state.height:
		for x in state.width:
			var c := Vector2i(x, y)
			if state.is_floor(c):
				draw_texture(TEX_GRID, _cell_px(c))
	# Holds
	for h in state.hold_order:
		draw_texture(HOLD_TEX[state.holds[h]], _cell_px(h))
	# Blocks
	for i in state.block_pos.size():
		var tex: Texture2D = BLOCK_TEX[state.block_color[i]]
		var s := 1.0 + 0.14 * sin(_pop[i] * PI)
		var size := Vector2(TILE, TILE) * s
		var center := _vis_blocks[i] + Vector2(TILE, TILE) * 0.5
		draw_texture_rect(tex, Rect2(center - size * 0.5, size), false)
	_draw_links()
	_draw_player()


## Clamps between blocks (and holds) that are part of the same held chain.
func _draw_links() -> void:
	var by_pos := {}
	for i in state.block_pos.size():
		by_pos[state.block_pos[i]] = i
	for i in state.block_pos.size():
		var lock := state.block_lock[i]
		if lock == LevelState.NO_LOCK:
			continue
		for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var n: Vector2i = state.block_pos[i] + d
			var other := Vector2.INF
			if state.holds.has(n) and state.holds[n] == lock:
				other = _cell_px(n)
			elif (d == Vector2i.RIGHT or d == Vector2i.DOWN) and by_pos.has(n):
				var j: int = by_pos[n]
				if state.block_lock[j] == lock:
					other = _vis_blocks[j]
			if other != Vector2.INF:
				_draw_link(_vis_blocks[i], other, LINK_COLOR[lock])


func _draw_link(a: Vector2, b: Vector2, col: Color) -> void:
	var half := Vector2(TILE, TILE) * 0.5
	var mid := (a + b) * 0.5 + half
	var horizontal := absf(a.x - b.x) > absf(a.y - b.y)
	var size := Vector2(7, 4) * ART_PX if horizontal else Vector2(4, 7) * ART_PX
	var r := Rect2(mid - size * 0.5, size)
	draw_rect(r, LINK_OUTLINE)
	draw_rect(r.grow(-ART_PX), col)


func _draw_player() -> void:
	var hop_y := -10.0 * sin(_hop * PI)
	var bump_off := Vector2(state.facing) * 10.0 * sin(_bump * PI)
	var squash := 1.0 + 0.06 * sin(_time * 3.0)
	var pos := _vis_player + bump_off + Vector2(0, hop_y)
	# Gentle breathing: stretch vertically around the feet.
	var h := TILE * squash
	var w := TILE / squash
	var body := Rect2(pos + Vector2((TILE - w) * 0.5, TILE - h), Vector2(w, h))
	draw_texture_rect(TEX_PLAYER, body, false)
	# Eyes look in the facing direction.
	var look := Vector2(state.facing) * ART_PX
	var eye_h := ART_PX if _blink > 0.0 else 3 * ART_PX
	var eye_top := body.position.y + (11 * ART_PX) * squash + (3 * ART_PX - eye_h) * 0.5
	for ex in [7, 14]:
		var x: float = body.position.x + ex * ART_PX / squash
		var r := Rect2(Vector2(x, eye_top) + look, Vector2(2 * ART_PX, eye_h))
		draw_rect(r, EYE_COLOR)
		if _blink <= 0.0:
			draw_rect(Rect2(r.position, Vector2(ART_PX, ART_PX)), Color.WHITE)
