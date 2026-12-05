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
	LevelState.RED: preload("res://assets/blocks/block_red.png"),
	LevelState.BLUE: preload("res://assets/blocks/block_blue.png"),
	LevelState.YELLOW: preload("res://assets/blocks/block_yellow.png"),
	LevelState.GREEN: preload("res://assets/blocks/block_green.png"),
	LevelState.PURPLE: preload("res://assets/blocks/block_purple.png"),
	LevelState.ORANGE: preload("res://assets/blocks/block_orange.png"),
	LevelState.LAMP: preload("res://assets/blocks/lamp_off.png"),
	LevelState.BLACK: preload("res://assets/blocks/block_black.png"),
	LevelState.NULL_BLOCK: preload("res://assets/blocks/null_off.png"),
}
const LAMP_ON_TEX := preload("res://assets/blocks/lamp_on.png")  # the power block, lit
## Kill block: black diagonal stripes, 2 on 2 off, on a 12 x 12 grid (each
## pixel 2 x 2 art pixels), sliding right. Drawn faint while it's off.
const KILL_FPS := 6.0
const KILL_OFF_ALPHA := 0.3
static var _kill_frames: Array[Texture2D] = []


static func kill_tex(frame: int) -> Texture2D:
	if _kill_frames.is_empty():
		for k in 4:
			var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			for y in 12:
				for x in 12:
					if posmod(x - k + y, 4) < 2:
						img.set_pixel(x, y, Color(0, 0, 0, 1))
			img.resize(TILE, TILE, Image.INTERPOLATE_NEAREST)
			_kill_frames.append(ImageTexture.create_from_image(img))
	return _kill_frames[posmod(frame, 4)]
const NULL_ON_TEX := preload("res://assets/blocks/null_on.png")
## The Prism: 12-frame glass animations, dark and lit (96 px frames).
const PRISM_DARK := preload("res://assets/blocks/prism_dark.png")
const PRISM_LIT := preload("res://assets/blocks/prism_lit.png")
const PRISM_ICON := preload("res://assets/blocks/prism_icon.png")
const PRISM_FPS := 8.0
## Coloured blocks and holds are drawn this much darker while they're off.
const OFF_SHADE := Color(0.78, 0.78, 0.8)
const BEAM_HEIGHT := 4  # cells
const HOLD_TEX := {
	LevelState.OFF: preload("res://assets/blocks/hold_off.png"),
	LevelState.RED: preload("res://assets/blocks/hold_red.png"),
	LevelState.BLUE: preload("res://assets/blocks/hold_blue.png"),
	LevelState.YELLOW: preload("res://assets/blocks/hold_yellow.png"),
	LevelState.GREEN: preload("res://assets/blocks/hold_green.png"),
	LevelState.PURPLE: preload("res://assets/blocks/hold_purple.png"),
	LevelState.ORANGE: preload("res://assets/blocks/hold_orange.png"),
	LevelState.HOLD_WILD: preload("res://assets/blocks/hold_wild.png"),
}
## Pistons and their extended heads, by direction (LevelState.DIRS order).
const PISTON_TEX := [
	preload("res://assets/blocks/piston_right.png"),
	preload("res://assets/blocks/piston_left.png"),
	preload("res://assets/blocks/piston_down.png"),
	preload("res://assets/blocks/piston_up.png"),
]
const HEAD_TEX := [
	preload("res://assets/blocks/piston_head_right.png"),
	preload("res://assets/blocks/piston_head_left.png"),
	preload("res://assets/blocks/piston_head_down.png"),
	preload("res://assets/blocks/piston_head_up.png"),
]
const EXTEND_SPEED := 14.0
## "Grout" filling the gap between a hold and the blocks it holds: a darker
## shade of the block's own colour (the colour of each sprite's outline).
const GROUT_COLOR := {
	LevelState.OFF: Color8(47, 127, 44),   # slime
	LevelState.RED: Color8(178, 87, 90),
	LevelState.BLUE: Color8(92, 141, 138),
	LevelState.YELLOW: Color8(173, 152, 118),
	LevelState.GREEN: Color8(121, 154, 101),
	LevelState.PURPLE: Color8(133, 116, 171),
	LevelState.ORANGE: Color8(179, 131, 92),
	LevelState.BLACK: Color8(18, 17, 22),
}
const BLOCK_EDGE := 12   # blocks' straight edges run from 12px to 84px along each side
const HOLD_INSET := 8    # holds are drawn 8px smaller on every side
const EYE_COLOR := Color("1d1b26")

var state: LevelState
var show_grid := true
## Frosted glass: a translucent white panel under the board that blurs the
## background. Always there on fixed-size boards with the grid off.
var glass := true
var _glass_rect: ColorRect
var edit_mode := false
var hover_cell := Vector2i(-1, -1)
var hover_tex: Texture2D = null      # brush preview drawn on the hovered cell
var hover_erase := false
var selection_rect := Rect2i()     # active selection box in grid coordinates (size 0 = none)

var _vis: Array[Vector2] = []  # visual position per entity id (blocks and holds)
var _pop: Array[float] = []
var _ext: Array[float] = []    # how far each piston's head is out (0..1), per entity id
## Piston chains resolve within one action, but each settle round starts its
## animation a little after the previous one, like falling dominoes.
const STAGE_DELAY := 0.1
var _wait: Array[float] = []   # seconds before each entity starts animating
var _player_wait := 0.0
var _last_colors := PackedInt32Array()
var _vis_player := Vector2.ZERO
var _hop := 0.0
var _bump := 0.0
var _time := 0.0
var _blink := 0.0
var _next_blink := 2.5
var _win_glow := 0.0
var _puffs: Array = []      # [centre, age] for each piece that just burned
var _dead_t := -1.0         # seconds since the player popped (-1 = alive)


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
		_ext.resize(s.entity_count)
		_ext.fill(0.0)
		_wait.resize(s.entity_count)
		_wait.fill(0.0)
		_player_wait = 0.0
		for i in s.id_map.size():
			if s.id_map[i] != LevelState.EMPTY:
				_vis[s.id_map[i]] = _cell_px(s.cell(i))
				if s.piston_map[i] != LevelState.EMPTY and s.is_extended(i):
					_ext[s.id_map[i]] = 1.0
		_vis_player = _cell_px(s.player)
		_win_glow = 0.0
	_last_colors = _colors_by_id()
	queue_redraw()


## Call after every logical change so colour changes "pop".
func on_state_changed(moved: bool) -> void:
	for c in state.burned_cells:
		_puffs.append([_cell_px(c) + Vector2(TILE, TILE) * 0.5, 0.0])
	state.burned_cells.clear()
	var colors := _colors_by_id()
	for i in colors.size():
		if i < _last_colors.size() and _last_colors[i] != colors[i] and colors[i] != LevelState.EMPTY:
			_pop[i] = 1.0
	_last_colors = colors
	if moved:
		_hop = 1.0
	for key in state.anim_stage:
		var wait: float = state.anim_stage[key] * STAGE_DELAY
		if key is String:
			_player_wait = wait
		elif key < _wait.size():
			_wait[key] = wait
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
	var top_left := Vector2(state.origin * CELL) if state else Vector2.ZERO
	position = (rect.position + (rect.size - size * sc) * 0.5 - top_left * sc).round()


## Fits the board like a real level: whichever side is longer (relative to the
## screen) gets exactly `margin` empty cells between it and the screen edge.
func fit_level(rect: Rect2, margin := 2.0) -> void:
	var size := pixel_size() + Vector2(CELL, CELL) * margin * 2.0
	var sc := minf(rect.size.x / size.x, rect.size.y / size.y)
	scale = Vector2(sc, sc)
	var top_left := Vector2(state.origin * CELL) if state else Vector2.ZERO
	position = (rect.position + (rect.size - pixel_size() * sc) * 0.5 - top_left * sc).round()


## Zooms by `factor` keeping the point under `canvas_pos` still.
func zoom_at(canvas_pos: Vector2, factor: float) -> void:
	var new_scale := clampf(scale.x * factor, 0.08, 3.0)
	position = canvas_pos - (canvas_pos - position) * (new_scale / scale.x)
	scale = Vector2(new_scale, new_scale)


## Grid cell under a canvas position (may be out of bounds).
## World cell under a canvas position (subtract state.origin for the array
## cell; it may be outside the board).
func cell_at(canvas_pos: Vector2) -> Vector2i:
	var p := (canvas_pos - position) / scale
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## Pixel position of array cell c. Positions are in world space, so they don't
## change when a free-roam board grows and its origin moves.
func _cell_px(c: Vector2i) -> Vector2:
	return Vector2((c.x + state.origin.x) * CELL, (c.y + state.origin.y) * CELL)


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
			if _wait[id] > 0.0:
				_wait[id] -= delta
				continue
			_vis[id] = _vis[id].lerp(_cell_px(state.cell(i)), k)
			if state.piston_map[i] != LevelState.EMPTY:
				var target := 1.0 if state.is_extended(i) else 0.0
				_ext[id] = move_toward(_ext[id], target, delta * EXTEND_SPEED)
	for i in _pop.size():
		_pop[i] = maxf(0.0, _pop[i] - delta * 5.0)
	if _player_wait > 0.0:
		_player_wait -= delta
	else:
		_vis_player = _vis_player.lerp(_cell_px(state.player), k)
	_hop = maxf(0.0, _hop - delta * 7.0)
	_bump = maxf(0.0, _bump - delta * 6.0)
	_win_glow = move_toward(_win_glow, 1.0 if not state.chain_cells.is_empty() else 0.0, delta * 3.0)
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.13
		_next_blink = randf_range(2.0, 4.5)
	_blink = maxf(0.0, _blink - delta)
	for p in _puffs:
		p[1] += delta
	_puffs = _puffs.filter(func(p): return p[1] < PUFF_TIME)
	if state.dead:
		_dead_t = 0.0 if _dead_t < 0.0 else _dead_t + delta
	else:
		_dead_t = -1.0
	_update_glass()
	queue_redraw()


func _update_glass() -> void:
	var on := glass and not show_grid and not state.infinite  # the grid replaces the glass
	if on and _glass_rect == null:
		_glass_rect = ColorRect.new()
		_glass_rect.show_behind_parent = true
		_glass_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/frosted_glass.gdshader")
		_glass_rect.material = mat
		add_child(_glass_rect)
	if _glass_rect:
		_glass_rect.visible = on
		if on:
			_glass_rect.position = Vector2(-ART_PX * 2, -ART_PX * 2)
			_glass_rect.size = pixel_size() + Vector2(ART_PX * 4, ART_PX * 4)


func _draw() -> void:
	if state == null:
		return
	if show_grid and state.infinite:
		_draw_infinite_grid()
	elif show_grid:
		for y in state.height:
			for x in state.width:
				draw_texture(TEX_GRID, _cell_px(Vector2i(x, y)))
	if not show_grid and not glass and not state.infinite:
		# Faint outline so the edge of the board is visible without a grid or glass.
		var r := Rect2(Vector2(-ART_PX * 2, -ART_PX * 2), pixel_size() + Vector2(ART_PX * 4, ART_PX * 4))
		draw_rect(r, Color(0.95, 0.91, 0.82, 0.28), false, ART_PX / scale.x)
	# Piston heads first, so the piston bodies cover the rod as it slides out.
	for i in state.id_map.size():
		var id := state.id_map[i]
		if id != LevelState.EMPTY and state.piston_map[i] != LevelState.EMPTY and _ext[id] > 0.01:
			var d: int = state.piston_map[i]
			var head_pos := _vis[id] + Vector2(LevelState.DIRS[d]) * CELL * _ext[id]
			draw_texture(HEAD_TEX[d], head_pos)
			# Bridge the gap between the body and the head (the sprite's empty
			# edge plus the gap between cells) with more of the rod.
			var band := TILE / 2
			var dv := Vector2(LevelState.DIRS[d])
			var src := Rect2(0, 0, TILE, band) if d == 2 else (Rect2(0, TILE - band, TILE, band) if d == 3
				else (Rect2(0, 0, band, TILE) if d == 0 else Rect2(TILE - band, 0, band, TILE)))
			var gap := float(CELL - TILE + ART_PX * 2)
			draw_texture_rect_region(HEAD_TEX[d], Rect2(head_pos + src.position - dv * gap, src.size), src)
	for i in state.id_map.size():
		var id := state.id_map[i]
		if id == LevelState.EMPTY:
			continue
		if state.piston_map[i] != LevelState.EMPTY:
			draw_texture(PISTON_TEX[state.piston_map[i]], _vis[id])
		elif state.hold_map[i] == LevelState.PRISM:
			_draw_prism(i, _vis[id])
		elif state.hold_map[i] != LevelState.EMPTY:
			draw_texture(HOLD_TEX[state.hold_map[i]], _vis[id], Color.WHITE if state.hold_on(i) else OFF_SHADE)
		else:
			var s := 1.0 + 0.14 * sin(_pop[id] * PI)
			var size := Vector2(TILE, TILE) * s
			var center := _vis[id] + Vector2(TILE, TILE) * 0.5
			var col := state.color_map[i]
			if col == LevelState.KILL:
				var frame := int(_time * KILL_FPS)
				var live := state.kill_live(i)
				draw_texture_rect(kill_tex(frame), Rect2(center - size * 0.5, size), false,
					Color.WHITE if live else Color(1, 1, 1, KILL_OFF_ALPHA))
				continue
			var tex: Texture2D = BLOCK_TEX[col]
			if state.lamp_lit(i):
				tex = LAMP_ON_TEX if col == LevelState.POWER else NULL_ON_TEX
			var coloured := col != LevelState.OFF and col != LevelState.BLACK and not LevelState.is_lamp_like(col)
			# Coloured blocks are dark (off) until a power block powers their blob.
			var shade := OFF_SHADE if coloured and not state.block_powered(i) else Color.WHITE
			draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, shade)
	_draw_links()
	_draw_beams()
	_draw_chain_glow()
	_draw_puffs()
	if state.has_player():
		if state.dead:
			_draw_pop()
		else:
			_draw_player()
		_draw_prism_over()
	if edit_mode:
		_draw_selection()
		_draw_hover()


## Free roam has no edges, so the grid covers whatever is on screen.
func _draw_infinite_grid() -> void:
	var view := get_viewport_rect()
	var a := (view.position - position) / scale
	var b := (view.end - position) / scale
	var x0 := floori(a.x / CELL) - 1
	var y0 := floori(a.y / CELL) - 1
	var x1 := ceili(b.x / CELL) + 1
	var y1 := ceili(b.y / CELL) + 1
	if (x1 - x0) * (y1 - y0) > 8000:
		return  # zoomed too far out for the grid to be useful
	for y in range(y0, y1):
		for x in range(x0, x1):
			draw_texture(TEX_GRID, Vector2(x * CELL, y * CELL))


## Fills the gap between each held block and the next tile back towards every
## hold holding it, like grout between floor tiles.
func _draw_links() -> void:
	for i in state.lock_mask.size():
		var mask := state.lock_mask[i]
		if mask == 0 or state.color_map[i] == LevelState.EMPTY:
			continue
		var p := state.cell(i)
		for d in 4:
			if (mask & (1 << d)) == 0:
				continue
			var back := p + LevelState.DIRS[d]
			if not state.in_bounds(back):
				continue
			var j := state.idx(back)
			if state.id_map[j] == LevelState.EMPTY:
				continue
			var inset := HOLD_INSET if state.hold_map[j] != LevelState.EMPTY else 0
			_draw_grout(_vis[state.id_map[i]], _vis[state.id_map[j]], inset, GROUT_COLOR[state.color_map[i]])


## Fills the space between tile `a` and tile `b` (whose drawn edge is inset by
## `b_inset` pixels) across the full straight part of their facing edges.
func _draw_grout(a: Vector2, b: Vector2, b_inset: int, col: Color) -> void:
	var r: Rect2
	if absf(a.x - b.x) > absf(a.y - b.y):
		var left := a if a.x < b.x else b
		var right := b if a.x < b.x else a
		var l_inset := b_inset if left == b else 0
		var r_inset := b_inset if right == b else 0
		var x0 := left.x + TILE - l_inset
		var x1 := right.x + r_inset
		r = Rect2(x0, a.y + BLOCK_EDGE, x1 - x0, TILE - BLOCK_EDGE * 2)
	else:
		var top := a if a.y < b.y else b
		var bottom := b if a.y < b.y else a
		var t_inset := b_inset if top == b else 0
		var b_in := b_inset if bottom == b else 0
		var y0 := top.y + TILE - t_inset
		var y1 := bottom.y + b_in
		r = Rect2(a.x + BLOCK_EDGE, y0, TILE - BLOCK_EDGE * 2, y1 - y0)
	if r.size.x > 0 and r.size.y > 0:
		draw_rect(r, col)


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


func _draw_selection() -> void:
	if selection_rect.size.x <= 0 or selection_rect.size.y <= 0:
		return
	var a := _cell_px(selection_rect.position)
	var b := _cell_px(selection_rect.end - Vector2i.ONE) + Vector2(TILE, TILE)
	var r := Rect2(a, b - a).grow(ART_PX)
	var pulse := 0.65 + 0.35 * sin(_time * 5.0)
	draw_rect(r, Color(0.45, 0.85, 1.0, 0.14), true)
	draw_rect(r, Color(0.45, 0.85, 1.0, pulse), false, ART_PX)


## Lit prisms shine a soft rainbow beam straight up, like a beacon.
func _draw_beams() -> void:
	for i in state.hold_map.size():
		if state.hold_map[i] != LevelState.PRISM or not state.prism_lit(i):
			continue
		var id := state.id_map[i]
		var base := _vis[id] + Vector2(TILE * 0.5, 0)
		var height := CELL * BEAM_HEIGHT
		var steps := 24
		for k in steps:
			var t := float(k) / steps
			var fade := (1.0 - t) * (0.55 + 0.15 * sin(_time * 4.0 + t * 6.0))
			var w := TILE * (0.46 - 0.18 * t)
			var hue := fmod(_time * 0.2 + t * 0.6, 1.0)
			var col := Color.from_hsv(hue, 0.35, 1.0, 0.24 * fade)
			var y0 := base.y - height * (t + 1.0 / steps)
			draw_rect(Rect2(Vector2(base.x - w * 0.5, y0), Vector2(w, height / steps + 1)), col)
			var core := Color(1, 1, 1, 0.18 * fade)
			draw_rect(Rect2(Vector2(base.x - w * 0.18, y0), Vector2(w * 0.36, height / steps + 1)), core)


## The Prism: a glass prism with a light sweep; lit, it fills with a drifting
## rainbow and glows.
func _draw_prism(i: int, pos: Vector2) -> void:
	var lit := state.prism_lit(i)
	var frame := int(_time * PRISM_FPS) % 12
	var sheet: Texture2D = PRISM_LIT if lit else PRISM_DARK
	draw_texture_rect_region(sheet, Rect2(pos, Vector2(TILE, TILE)), Rect2(frame * TILE, 0, TILE, TILE))


## The player walks onto the prism to win. The prism is drawn again on top of
## the player, flaring brighter the closer they get, so the overlap is hidden
## in light.
func _draw_prism_over() -> void:
	for i in state.hold_map.size():
		if state.hold_map[i] != LevelState.PRISM:
			continue
		var pos: Vector2 = _vis[state.id_map[i]]
		var d := (_vis_player - pos).length() / CELL
		if d >= 1.0:
			return
		var near := 1.0 - d
		_draw_prism(i, pos)
		# No glow: just a white flash on the prism itself as you step onto it.
		draw_rect(Rect2(pos, Vector2(TILE, TILE)), Color(1, 1, 1, 0.55 * near * near))
		return


func _draw_hover() -> void:
	if not state.in_bounds(hover_cell):
		return
	var r := Rect2(_cell_px(hover_cell), Vector2(TILE, TILE))
	if hover_tex and not hover_erase:
		draw_texture_rect(hover_tex, r, false, Color(1, 1, 1, 0.55))
	var col := Color("e88fb4") if hover_erase else Color("f2e8d2")
	col.a = 0.6 + 0.3 * sin(_time * 6.0)
	draw_rect(r.grow(ART_PX), col, false, ART_PX)


const PUFF_TIME := 0.45
const POP_TIME := 0.5


## Pixel bits flying out of a piece that burned on a kill block.
func _draw_puffs() -> void:
	for p in _puffs:
		var t: float = p[1] / PUFF_TIME
		var centre: Vector2 = p[0]
		for k in 8:
			var ang := k * TAU / 8.0 + 0.4
			var dist := TILE * (0.15 + 0.5 * t)
			var sz := ART_PX * 3.0 * (1.0 - t)
			var pos := centre + Vector2(cos(ang), sin(ang)) * dist
			draw_rect(Rect2(pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(0.1, 0.1, 0.12, 1.0 - t))


## The player popping: a white burst of pixels where they stood.
func _draw_pop() -> void:
	var t := clampf(_dead_t / POP_TIME, 0.0, 1.0)
	if t >= 1.0:
		return
	var centre := _vis_player + Vector2(TILE, TILE) * 0.5
	var sq := ART_PX * 3.0 * (1.0 - t)
	for k in 10:
		var ang := k * TAU / 10.0
		var dist := TILE * (0.1 + 0.55 * t)
		var pos := centre + Vector2(cos(ang), sin(ang)) * dist
		draw_rect(Rect2(pos - Vector2(sq, sq) * 0.5, Vector2(sq, sq)), Color(1, 1, 1, 1.0 - t))
	if t < 0.25:
		var r := TILE * 0.3 * (1.0 - t * 4.0)
		draw_rect(Rect2(centre - Vector2(r, r), Vector2(r, r) * 2.0), Color(1, 1, 1, 0.9))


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