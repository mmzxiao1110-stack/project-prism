class_name Board
extends Node2D
## Draws a LevelState: grid, holds, blocks, hold lines and the player.
## Positions ease toward the logical ones so moves and pushes animate.
## In the editor it also draws the hovered cell and a preview of the brush.

const TILE := 96          # sprite size in pixels
const CELL := 102         # grid pitch (tile + 6px gap), matches the grid art
const ART_PX := 4         # one art pixel = 4 screen pixels
const GRID_PX := 8        # blocks are drawn on a 12 x 12 grid: one grid pixel = 8 screen pixels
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
## Experimental pieces (drawn by tools/sprites/make_experimental.py; replace
## any of these PNGs with your own 96 x 96 art of the same name).
const POWER_LINKED_TEX := preload("res://assets/blocks/power_linked_off.png")  # a sensor's power block
const POWER_LINKED_ON_TEX := preload("res://assets/blocks/power_linked_on.png")
const SENSOR_IDLE_TEX := preload("res://assets/blocks/sensor_idle.png")
const SENSOR_TEX := [
	preload("res://assets/blocks/sensor_right.png"), preload("res://assets/blocks/sensor_left.png"),
	preload("res://assets/blocks/sensor_down.png"), preload("res://assets/blocks/sensor_up.png"),
]
const SENSOR_LIT_TEX := [
	preload("res://assets/blocks/sensor_right_lit.png"), preload("res://assets/blocks/sensor_left_lit.png"),
	preload("res://assets/blocks/sensor_down_lit.png"), preload("res://assets/blocks/sensor_up_lit.png"),
]
const BELT_ON_TEX := [
	preload("res://assets/blocks/belt_on_0.png"), preload("res://assets/blocks/belt_on_1.png"),
	preload("res://assets/blocks/belt_on_2.png"), preload("res://assets/blocks/belt_on_3.png"),
	preload("res://assets/blocks/belt_on_4.png"), preload("res://assets/blocks/belt_on_5.png"),
]
const BELT_OFF_TEX := [
	preload("res://assets/blocks/belt_off_0.png"), preload("res://assets/blocks/belt_off_1.png"),
	preload("res://assets/blocks/belt_off_2.png"), preload("res://assets/blocks/belt_off_3.png"),
	preload("res://assets/blocks/belt_off_4.png"), preload("res://assets/blocks/belt_off_5.png"),
]
const BALL_TEX := preload("res://assets/blocks/ball.png")
const TELEPORT_TEX := preload("res://assets/blocks/teleport.png")
const SPIKE_TEX := preload("res://assets/blocks/spike.png")
const TOGGLE_ON_TEX := preload("res://assets/blocks/toggle_on.png")
const TOGGLE_OFF_TEX := preload("res://assets/blocks/toggle_off.png")
const KEY_TEX := [
	preload("res://assets/blocks/key_gold.png"), preload("res://assets/blocks/key_red.png"),
	preload("res://assets/blocks/key_blue.png"), preload("res://assets/blocks/key_green.png"),
]
const COIN_TEX := [
	preload("res://assets/blocks/coin_gold.png"), preload("res://assets/blocks/coin_red.png"),
	preload("res://assets/blocks/coin_blue.png"), preload("res://assets/blocks/coin_green.png"),
]
const KEY_DOOR_TEX := [
	preload("res://assets/blocks/keydoor_gold.png"), preload("res://assets/blocks/keydoor_red.png"),
	preload("res://assets/blocks/keydoor_blue.png"), preload("res://assets/blocks/keydoor_green.png"),
]
const COIN_DOOR_TEX := [
	preload("res://assets/blocks/coindoor_gold.png"), preload("res://assets/blocks/coindoor_red.png"),
	preload("res://assets/blocks/coindoor_blue.png"), preload("res://assets/blocks/coindoor_green.png"),
]
const ITEM_COLOR := [Color("f2c14e"), Color("e8565b"), Color("4f8fe8"), Color("5cc46a")]
const BELT_ANIM_TIME := 0.3   # the chevrons' slide when E runs the belts
const ZOOM_TIME := 0.35       # the teleport block's flash trail


## Rounded corners: square blocks are drawn with their 4 corner grid pixels
## cut off. A setting (Settings, or the editor's Board popup); on by default.
const ROUND_KEY := ["view", "round_corners"]
static var round_corners := true
static var _round_cache := {}


static func load_round_corners() -> void:
	var cfg := ConfigFile.new()
	cfg.load(LevelData.SETTINGS_PATH)
	round_corners = bool(cfg.get_value(ROUND_KEY[0], ROUND_KEY[1], true))


static func save_round_corners(on: bool) -> void:
	round_corners = on
	var cfg := ConfigFile.new()
	cfg.load(LevelData.SETTINGS_PATH)
	cfg.set_value(ROUND_KEY[0], ROUND_KEY[1], on)
	cfg.save(LevelData.SETTINGS_PATH)


## A square block's sprite, with its corners cut off when rounded corners
## are on.
static func corners(tex: Texture2D) -> Texture2D:
	if not round_corners or tex == null:
		return tex
	if not _round_cache.has(tex):
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width()
		var c := w / 12  # one grid pixel
		for cx in [0, w - c]:
			for cy in [0, w - c]:
				img.fill_rect(Rect2i(cx, cy, c, c), Color(0, 0, 0, 0))
		_round_cache[tex] = ImageTexture.create_from_image(img)
	return _round_cache[tex]


## The sprite for a block / item code in color_map (experimental ones too).
static func piece_tex(code: int) -> Texture2D:
	match code:
		LevelState.SENSOR: return SENSOR_IDLE_TEX
		LevelState.BALL: return BALL_TEX
		LevelState.TELEPORT: return TELEPORT_TEX
		LevelState.SPIKE: return SPIKE_TEX
		LevelState.TOGGLE: return TOGGLE_ON_TEX
	if LevelState.is_key(code):
		return KEY_TEX[LevelState.item_color(code)]
	if LevelState.is_coin(code):
		return COIN_TEX[LevelState.item_color(code)]
	if LevelState.is_key_door(code):
		return KEY_DOOR_TEX[LevelState.item_color(code)]
	if LevelState.is_coin_door(code):
		return COIN_DOOR_TEX[LevelState.item_color(code)]
	if code == LevelState.KILL:
		return kill_tex(0)
	return BLOCK_TEX.get(code, BLOCK_TEX[LevelState.OFF])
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
	LevelState.OFF: Color8(95, 95, 95),
	LevelState.RED: Color8(162, 56, 79),
	LevelState.BLUE: Color8(68, 117, 142),
	LevelState.YELLOW: Color8(173, 152, 118),
	LevelState.GREEN: Color8(121, 154, 101),
	LevelState.PURPLE: Color8(133, 116, 171),
	LevelState.ORANGE: Color8(179, 131, 92),
	LevelState.BLACK: Color8(22, 22, 26),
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
var _twitch := 0.0
var _next_twitch := 4.0
var _win_glow := 0.0
var _puffs: Array = []      # [centre, age] for each piece that just burned
var _dead_t := -1.0         # seconds since the player popped (-1 = alive)
var _belt_ticks := 0        # LevelState.belt_ticks we've animated up to
var _belt_anim := 0.0       # 1 -> 0 while the belts' chevrons slide
var _zooms: Array = []      # [from px, to px, age] teleport flashes
var _sparks: Array = []     # [centre, age] doors opening, keys used, coins collected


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
			# Off toggle blocks keep their id on the floor: place them too, so
			# one that turns on appears where it is (not sliding in from 0, 0).
			if s.floor_id[i] != LevelState.EMPTY and s.floor_id[i] < _vis.size():
				_vis[s.floor_id[i]] = _cell_px(s.cell(i))
		_vis_player = _cell_px(s.player)
		_win_glow = 0.0
		_belt_ticks = s.belt_ticks
	_last_colors = _colors_by_id()
	queue_redraw()


## Call after every logical change so colour changes "pop".
func on_state_changed(moved: bool) -> void:
	for c in state.burned_cells:
		_puffs.append([_cell_px(c) + Vector2(TILE, TILE) * 0.5, 0.0])
	state.burned_cells.clear()
	for c in state.unlocked_cells:
		_sparks.append([_cell_px(c) + Vector2(TILE, TILE) * 0.5, 0.0])
	state.unlocked_cells.clear()
	if state.belt_ticks != _belt_ticks:
		_belt_ticks = state.belt_ticks
		_belt_anim = 1.0
	# A teleport block doesn't slide: it's there at once, with a flash.
	for z in state.zoom_trails:
		var to: Vector2i = z[1]
		if state.in_bounds(to):
			var id := state.id_map[state.idx(to)]
			if id != LevelState.EMPTY and id < _vis.size():
				_vis[id] = _cell_px(to)
				_wait[id] = 0.0
		_zooms.append([_cell_px(z[0]), _cell_px(to), 0.0])
	state.zoom_trails.clear()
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
	_next_twitch -= delta
	if _next_twitch <= 0.0:
		_twitch = 0.18
		_next_twitch = randf_range(3.0, 7.0)
	_twitch = maxf(0.0, _twitch - delta)
	for p in _puffs:
		p[1] += delta
	_puffs = _puffs.filter(func(p): return p[1] < PUFF_TIME)
	for p in _sparks:
		p[1] += delta
	_sparks = _sparks.filter(func(p): return p[1] < SPARK_TIME)
	for z in _zooms:
		z[2] += delta
	_zooms = _zooms.filter(func(z): return z[2] < ZOOM_TIME)
	_belt_anim = maxf(0.0, _belt_anim - delta / BELT_ANIM_TIME)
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
	_draw_floor()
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
			if col >= LevelState.SENSOR or (col == LevelState.POWER and state.power_linked(i)):
				_draw_special(i, id, center, size)
				continue
			if col == LevelState.KILL:
				var frame := int(_time * KILL_FPS)
				var live := state.kill_live(i)
				draw_texture_rect(kill_tex(frame), Rect2(center - size * 0.5, size), false,
					Color.WHITE if live else Color(1, 1, 1, KILL_OFF_ALPHA))
				continue
			var tex: Texture2D = BLOCK_TEX[col]
			if state.lamp_lit(i):
				tex = LAMP_ON_TEX if col == LevelState.POWER else NULL_ON_TEX
			var coloured := col >= LevelState.RED and col <= LevelState.ORANGE
			# Coloured blocks are dark (off) until a power block powers their blob.
			var shade := OFF_SHADE if coloured and not state.block_powered(i) else Color.WHITE
			draw_texture_rect(corners(tex), Rect2(center - size * 0.5, size), false, shade)
	_draw_links()
	_draw_beams()
	_draw_chain_glow()
	_draw_puffs()
	_draw_sparks()
	_draw_zooms()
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
	# Pixel perfect: the cat (assets/player_cat.png, 12 x 13) is drawn at 8
	# screen pixels per sprite pixel and never stretched; it pokes one sprite
	# pixel above its cell. Animation is whole sprite pixels only: its eyes
	# look the way it faces, it blinks, and its ear twitches now and then.
	var hop_y := -10.0 * sin(_hop * PI)
	var bump_off := Vector2(state.facing) * 10.0 * sin(_bump * PI)
	var pos := (_vis_player + bump_off + Vector2(0, hop_y)).round()
	var tex := cat_tex(state.facing, _blink > 0.0, _twitch > 0.0)
	var sz := Vector2(tex.get_width(), tex.get_height())
	draw_texture_rect(tex, Rect2(pos + Vector2((TILE - sz.x) * 0.5, TILE - sz.y), sz), false)


## The player sprite, one frame: its black pixels (the eyes) moved one
## sprite pixel towards `look` (if they stay on the face), squeezed to their
## bottom row for a blink, and the left ear's tip folded for a twitch.
static var _cat_cache := {}
static func cat_tex(look: Vector2i, blink: bool, twitch: bool) -> Texture2D:
	var key := [look, blink, twitch]
	if _cat_cache.has(key):
		return _cat_cache[key]
	var big := TEX_PLAYER.get_image()
	if big.is_compressed():
		big.decompress()
	big.convert(Image.FORMAT_RGBA8)
	var w := big.get_width() / GRID_PX
	var h := big.get_height() / GRID_PX
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, big.get_pixel(x * GRID_PX, y * GRID_PX))
	var eyes: Array[Vector2i] = []
	var face := Color.WHITE
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and c.r < 0.2 and c.g < 0.2 and c.b < 0.2:
				eyes.append(Vector2i(x, y))
	var bottom := 0
	for e in eyes:
		bottom = maxi(bottom, e.y)
	for e in eyes:
		img.set_pixel(e.x, e.y, face)
	var ok := true
	for e in eyes:
		var t := e + look
		if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h or img.get_pixelv(t) != face:
			ok = false
	var shift := look if ok else Vector2i.ZERO
	for e in eyes:
		if blink and e.y != bottom:
			continue
		var t := e + shift
		img.set_pixel(t.x, t.y, Color.BLACK)
	if twitch:
		for x in w / 2:
			img.set_pixel(x, 0, Color(0, 0, 0, 0))
	img.resize(w * GRID_PX, h * GRID_PX, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(img)
	_cat_cache[key] = tex
	return tex

# ------------------------------------------------------- experimental pieces

const SPARK_TIME := 0.6


## Conveyor belts and off toggle blocks (the floor layer), under everything.
## Belts' chevrons slide one step each time E runs them.
func _draw_floor() -> void:
	var frame := int((1.0 - _belt_anim) * 6.0) % 6 if _belt_anim > 0.0 else 0
	for i in state.floor_map.size():
		var f := state.floor_map[i]
		if f == LevelState.EMPTY:
			continue
		var pos := _cell_px(state.cell(i))
		if f == LevelState.FLOOR_TOGGLE:
			draw_texture(corners(TOGGLE_OFF_TEX), pos)
			continue
		var on := state.belt_on(i)
		var tex: Texture2D = (BELT_ON_TEX if on else BELT_OFF_TEX)[frame if on else 0]
		var centre := pos + Vector2(TILE, TILE) * 0.5
		var angle: float = [0.0, PI, PI * 0.5, -PI * 0.5][f]
		draw_set_transform(centre, angle, Vector2.ONE)
		draw_texture(tex, -Vector2(TILE, TILE) * 0.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Sensors, a sensor's power block, items (they bob, so they look
## collectible), doors, teleport, spike and toggle blocks.
func _draw_special(i: int, id: int, center: Vector2, size: Vector2) -> void:
	var col := state.color_map[i]
	var rect := Rect2(center - size * 0.5, size)
	if col == LevelState.POWER:
		draw_texture_rect(corners(POWER_LINKED_ON_TEX if state.power_pulsing(i) else POWER_LINKED_TEX), rect, false)
		return
	if col == LevelState.SENSOR:
		var d := state.sensor_dir(i)
		if d == LevelState.EMPTY:
			draw_texture_rect(corners(SENSOR_IDLE_TEX), rect, false)
			return
		var p := state.idx(state.cell(i) + LevelState.DIRS[d ^ 1])
		var lit := state.power_pulsing(p)
		draw_texture_rect(corners((SENSOR_LIT_TEX if lit else SENSOR_TEX)[d]), rect, false)
		return
	var phase := float(id) * 1.7
	if col == LevelState.BALL or LevelState.is_key(col) or LevelState.is_coin(col):
		# Items hop one grid pixel up and down, so they look collectible
		# (whole grid pixels only: they stay pixel perfect).
		var up := GRID_PX if sin(_time * 3.0 + phase) > 0.0 else 0
		draw_texture_rect(piece_tex(col), Rect2(center - size * 0.5 - Vector2(0, up), size), false)
		return
	var t := piece_tex(col)
	draw_texture_rect(corners(t) if col != LevelState.SPIKE else t, rect, false)


## Gold sparkles where a door opened, a key was used or a coin collected.
func _draw_sparks() -> void:
	for p in _sparks:
		var t: float = p[1] / SPARK_TIME
		var centre: Vector2 = p[0]
		for k in 10:
			var ang := k * TAU / 10.0 + t * 2.0
			var dist := TILE * (0.1 + 0.6 * t)
			var sz := ART_PX * 2.0 * (1.0 - t)
			var pos := centre + Vector2(cos(ang), sin(ang)) * dist - Vector2(0, TILE * 0.3 * t)
			draw_rect(Rect2(pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(1.0, 0.9, 0.45, 1.0 - t))
		if t < 0.3:
			var r := TILE * 0.35 * (1.0 - t / 0.3)
			draw_rect(Rect2(centre - Vector2(r, r), Vector2(r, r) * 2.0), Color(1, 0.95, 0.7, 0.5 * (1.0 - t / 0.3)))


## The teleport block's zoom: a bright streak from where it was pushed to
## where it stopped, and a flash there.
func _draw_zooms() -> void:
	for z in _zooms:
		var t: float = z[2] / ZOOM_TIME
		var a: Vector2 = z[0] + Vector2(TILE, TILE) * 0.5
		var b: Vector2 = z[1] + Vector2(TILE, TILE) * 0.5
		var fade := 1.0 - t
		var horizontal := absf(b.x - a.x) > absf(b.y - a.y)
		for k in 3:
			var w := TILE * (0.7 - k * 0.22) * fade
			var c: Color = [Color(0.55, 0.25, 0.9, 0.35 * fade), Color(0.85, 0.5, 1.0, 0.55 * fade), Color(1, 1, 1, 0.85 * fade)][k]
			var r := Rect2(a.min(b), (b - a).abs())
			if horizontal:
				r = Rect2(Vector2(r.position.x, a.y - w * 0.5), Vector2(r.size.x, w))
			else:
				r = Rect2(Vector2(a.x - w * 0.5, r.position.y), Vector2(w, r.size.y))
			draw_rect(r, c)
		var f := TILE * 0.6 * (1.0 + t)
		draw_rect(Rect2(b - Vector2(f, f) * 0.5, Vector2(f, f)), Color(1, 0.85, 1, 0.6 * fade), false, ART_PX)
