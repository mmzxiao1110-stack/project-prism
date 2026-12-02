class_name Board
extends Node2D
## Draws a LevelState: grid, holds, blocks, hold lines and the player.
## Positions ease toward the logical ones so moves and pushes animate.
## In the editor it also draws the hovered cell and a preview of the brush.

const TILE := 96          # sprite size in pixels
const CELL := 102         # grid pitch (tile + 6px gap), matches the grid art
const ART_PX := 4         # one art pixel = 4 screen pixels
const SLIDE_SPEED := 22.0 # higher = snappier movement

const TEX_GRID := preload("res://assets/ui/grid_cell_dark.png")
const TEX_PLAYER := preload("res://assets/player_body.png")
const BLOCK_TEX := {
	LevelState.OFF: preload("res://assets/blocks/block_off.png"),
	LevelState.YELLOW: preload("res://assets/blocks/block_yellow.png"),
	LevelState.GREEN: preload("res://assets/blocks/block_green.png"),
	LevelState.BLUE: preload("res://assets/blocks/block_blue.png"),
	LevelState.PURPLE: preload("res://assets/blocks/block_purple.png"),
	LevelState.PINK: preload("res://assets/blocks/block_pink.png"),
	LevelState.ORANGE: preload("res://assets/blocks/block_orange.png"),
}
const HOLD_TEX := {
	LevelState.OFF: preload("res://assets/blocks/hold_off.png"),
	LevelState.YELLOW: preload("res://assets/blocks/hold_yellow.png"),
	LevelState.GREEN: preload("res://assets/blocks/hold_green.png"),
	LevelState.BLUE: preload("res://assets/blocks/hold_blue.png"),
	LevelState.PURPLE: preload("res://assets/blocks/hold_purple.png"),
	LevelState.PINK: preload("res://assets/blocks/hold_pink.png"),
	LevelState.ORANGE: preload("res://assets/blocks/hold_orange.png"),
	LevelState.HOLD_WILD: preload("res://assets/blocks/hold_wild.png"),
}
const LINK_COLOR := {
	LevelState.OFF: Color("6d6d7d"),
	LevelState.YELLOW: Color("d9a640"),
	LevelState.GREEN: Color("5fb544"),
	LevelState.BLUE: Color("3f9a8f"),
	LevelState.PURPLE: Color("8a74d8"),
	LevelState.PINK: Color("d56d9b"),
	LevelState.ORANGE: Color("d98c45"),
	LevelState.HOLD_WILD: Color("8f7fd0"),
}
const LINK_OUTLINE := Color(0.06, 0.06, 0.12, 0.9)
const EYE_COLOR := Color("1d1b26")

var state: LevelState
var show_grid := true
var edit_mode := false
var hover_cell := Vector2i(-1, -1)
var hover_tex: Texture2D = null      # brush preview drawn on the hovered cell
var hover_erase := false

var _vis: Array[Vector2] = []  # visual position per entity id (blocks and holds)
var _pop: Array[float] = []
var _last_colors := PackedInt32Array()
var _vis_player := Vector2.ZERO
var _hop := 0.0
var _bump := 0.0
var _time := 0.0
var _blink := 0.0
var _next_blink := 2.5
var _win_glow := 0.0


## Shows a new state. With snap = true everything jumps into place (used when
## a level loads or the editor changes the board).
func set_state(s: LevelState, snap := true) -> void:
	state = s
	if snap or _vis.size() != s.entity_count:
		_vis.clear()
		_pop.clear()
		_vis.resize(s.entity_count)
		_pop.resize(s.entity_count)
		_pop.fill(0.0)
		for i in s.id_map.size():
			if s.id_map[i] != LevelState.EMPTY:
				_vis[s.id_map[i]] = _cell_px(s.cell(i))
		_vis_player = _cell_px(s.player)
		_win_glow = 0.0
	_last_colors = _colors_by_id()
	queue_redraw()


## Call after every logical change so colour changes "pop".
func on_state_changed(moved: bool) -> void:
	var colors := _colors_by_id()
	for i in colors.size():
		if i < _last_colors.size() and _last_colors[i] != colors[i] and colors[i] != LevelState.EMPTY:
			_pop[i] = 1.0
	_last_colors = colors
	if moved:
		_hop = 1.0
	queue_redraw()


## Little nudge when the player walks into something solid.
func bump() -> void:
	_bump = 1.0


func pixel_size() -> Vector2:
	if state == null:
		return Vector2.ONE
	return Vector2(state.width * CELL - (CELL - TILE), state.height * CELL - (CELL - TILE))


## Scales and centres the board inside `rect` (in canvas coordinates).
func fit(rect: Rect2) -> void:
	var size := pixel_size()
	var sc := minf(rect.size.x / size.x, rect.size.y / size.y)
	scale = Vector2(sc, sc)
	position = (rect.position + (rect.size - size * sc) * 0.5).round()


## Grid cell under a canvas position (may be out of bounds).
func cell_at(canvas_pos: Vector2) -> Vector2i:
	var p := (canvas_pos - position) / scale
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _cell_px(c: Vector2i) -> Vector2:
	return Vector2(c.x * CELL, c.y * CELL)


func _colors_by_id() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(state.entity_count)
	out.fill(LevelState.EMPTY)
	for i in state.id_map.size():
		if state.id_map[i] != LevelState.EMPTY:
			out[state.id_map[i]] = state.color_map[i]
	return out


func _process(delta: float) -> void:
	if state == null:
		return
	_time += delta
	var k := 1.0 - exp(-SLIDE_SPEED * delta)
	for i in state.id_map.size():
		var id := state.id_map[i]
		if id != LevelState.EMPTY:
			_vis[id] = _vis[id].lerp(_cell_px(state.cell(i)), k)
	for i in _pop.size():
		_pop[i] = maxf(0.0, _pop[i] - delta * 5.0)
	_vis_player = _vis_player.lerp(_cell_px(state.player), k)
	_hop = maxf(0.0, _hop - delta * 7.0)
	_bump = maxf(0.0, _bump - delta * 6.0)
	_win_glow = move_toward(_win_glow, 1.0 if not state.chain_cells.is_empty() else 0.0, delta * 3.0)
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.13
		_next_blink = randf_range(2.0, 4.5)
	_blink = maxf(0.0, _blink - delta)
	queue_redraw()


func _draw() -> void:
	if state == null:
		return
	if show_grid:
		for y in state.height:
			for x in state.width:
				draw_texture(TEX_GRID, _cell_px(Vector2i(x, y)))
	if edit_mode or not show_grid:
		# Faint outline so the edge of the board is always visible.
		var r := Rect2(Vector2(-ART_PX * 2, -ART_PX * 2), pixel_size() + Vector2(ART_PX * 4, ART_PX * 4))
		draw_rect(r, Color(0.95, 0.91, 0.82, 0.16 if show_grid else 0.28), false, ART_PX / scale.x)
	for i in state.id_map.size():
		var id := state.id_map[i]
		if id == LevelState.EMPTY:
			continue
		if state.hold_map[i] != LevelState.EMPTY:
			draw_texture(HOLD_TEX[state.hold_map[i]], _vis[id])
		else:
			var s := 1.0 + 0.14 * sin(_pop[id] * PI)
			var size := Vector2(TILE, TILE) * s
			var center := _vis[id] + Vector2(TILE, TILE) * 0.5
			draw_texture_rect(BLOCK_TEX[state.color_map[i]], Rect2(center - size * 0.5, size), false)
	_draw_links()
	_draw_chain_glow()
	if state.has_player():
		_draw_player()
	if edit_mode:
		_draw_hover()


## Clamps along each hold's straight lines, from the hold to every held block.
func _draw_links() -> void:
	for i in state.lock_map.size():
		var lock := state.lock_map[i]
		if lock == LevelState.NO_LOCK:
			continue
		var p := state.cell(i)
		var from := state.cell(state.lock_from[i])
		var back := p + (from - p).sign()  # one cell back towards the hold
		var j := state.idx(back)
		if state.id_map[j] != LevelState.EMPTY:
			_draw_link(_vis[state.id_map[i]], _vis[state.id_map[j]], LINK_COLOR[lock])


func _draw_link(a: Vector2, b: Vector2, col: Color) -> void:
	var mid := (a + b) * 0.5 + Vector2(TILE, TILE) * 0.5
	var horizontal := absf(a.x - b.x) > absf(a.y - b.y)
	var size := Vector2(7, 4) * ART_PX if horizontal else Vector2(4, 7) * ART_PX
	var r := Rect2(mid - size * 0.5, size)
	draw_rect(r, LINK_OUTLINE)
	draw_rect(r.grow(-ART_PX), col)


## A bright frame around the finished goal chain.
func _draw_chain_glow() -> void:
	if state.chain_cells.is_empty() or _win_glow <= 0.0:
		return
	var a := _cell_px(state.chain_cells[0])
	var b := _cell_px(state.chain_cells[-1]) + Vector2(TILE, TILE)
	var r := Rect2(a, b - a).grow(ART_PX * 2)
	var pulse := 0.6 + 0.4 * sin(_time * 5.0)
	draw_rect(r, Color(1, 1, 1, _win_glow * pulse), false, ART_PX)
	draw_rect(r.grow(ART_PX * 2), Color(0.6, 1, 0.95, _win_glow * pulse * 0.35), false, ART_PX)


func _draw_hover() -> void:
	if not state.in_bounds(hover_cell):
		return
	var r := Rect2(_cell_px(hover_cell), Vector2(TILE, TILE))
	if hover_tex and not hover_erase:
		draw_texture_rect(hover_tex, r, false, Color(1, 1, 1, 0.55))
	var col := Color("e88fb4") if hover_erase else Color("f2e8d2")
	col.a = 0.6 + 0.3 * sin(_time * 6.0)
	draw_rect(r.grow(ART_PX), col, false, ART_PX)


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
