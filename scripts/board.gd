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
	LevelState.SLIME: preload("res://assets/blocks/block_slime.png"),
}
const LAMP_ON_TEX := preload("res://assets/blocks/lamp_on.png")  # the power block, lit
## Kill block: light grey diagonal stripes, 2 on 2 off, on a 12 x 12 grid (each
## pixel 2 x 2 art pixels), sliding right. Drawn faint while it's off.
const KILL_FPS := 6.0
const KILL_OFF_ALPHA := 0.3
## The kill block's stripe colours: live, and off (drawn at KILL_OFF_ALPHA).
static var kill_live_col := Color8(200, 200, 206)   # light grey
static var kill_off_col := Color8(200, 200, 206)
static var _kill_frames: Array[Texture2D] = []


static func kill_tex(frame: int) -> Texture2D:
	if _kill_frames.is_empty():
		for k in 4:
			var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
			img.fill(Color(0, 0, 0, 0))
			for y in 12:
				for x in 12:
					if posmod(x - k + y, 4) < 2:
						img.set_pixel(x, y, Color(1, 1, 1, 1))   # white (#FFFFFF) stripes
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
const SMALL_TEX := preload("res://assets/blocks/small_block.png")
const TELEPORT_TEX := preload("res://assets/blocks/teleport.png")
const SWITCH_IDLE_TEX := preload("res://assets/blocks/switch_idle.png")
const INDEX_TEX := preload("res://assets/blocks/index.png")
const TOGGLE_ON_TEX := preload("res://assets/blocks/toggle_on.png")
const TOGGLE_OFF_TEX := preload("res://assets/blocks/toggle_off.png")
const LIFE_TEX := preload("res://assets/blocks/block_life.png")   # the Life block (misc): a white block
const RELAY_TEX := preload("res://assets/blocks/sense_idle.png")   # the Relay (misc): a green observer
const LAMP_ON_BLOCK_TEX := preload("res://assets/blocks/lamp_block_on.png")   # the Lamp (misc), on: white
const LAMP_OFF_BLOCK_TEX := preload("res://assets/blocks/lamp_block_off.png")   # off: very dark
const LAMP_GAP_ON := Color8(236, 236, 242)   # the gap between two lit lamps
const LAMP_GAP_OFF := Color8(6, 6, 9)        # ... and between two dark ones
const BELT_ANIM_TIME := 0.3   # the chevrons' slide when E runs the belts
const ZOOM_TIME := 0.5        # the teleport block's white trail


## The sprite for a block / item code in color_map (experimental ones too).
static func piece_tex(code: int) -> Texture2D:
	match code:
		LevelState.SENSOR, LevelState.SENSOR_AND: return SENSOR_IDLE_TEX
		LevelState.SMALL: return SMALL_TEX
		LevelState.TELEPORT: return TELEPORT_TEX
		LevelState.SWITCH: return SWITCH_IDLE_TEX
		LevelState.INDEX: return INDEX_TEX
		LevelState.TOGGLE: return TOGGLE_ON_TEX
		LevelState.LIFE: return LIFE_TEX
		LevelState.RELAY: return RELAY_TEX
		LevelState.LAMP_BLOCK: return LAMP_ON_BLOCK_TEX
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
	LevelState.SLIME: Color8(70, 120, 90),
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
var outline := true   # the faint edge line drawn when there is no grid or glass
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
var _pl_wait := {}            # character id -> seconds before it starts moving
var _last_colors := PackedInt32Array()
var _vis_pl := {}             # character id -> drawn position
## Cell index -> how big the piece there is drawn (1 = normal, 0 = gone):
## the reset pop after a won level (see Game._pop_reset).
var cell_scale := {}
var _pop_fx: Array = []       # [cell px, age] for each character that popped
var _hop := 0.0
var _bump := 0.0
var _time := 0.0
var _blink := 0.0
var _next_blink := 2.5
var _twitch := 0.0
var _next_twitch := 4.0
var _win_glow := 0.0
## Seconds since the prism went supernova on a win (-1 = it hasn't).
const GHOST_SPEED := 3.0   # the collected prism's dots: cells a second
var collected := false   # the level's solved: the prism is drawn as a dotted outline
var nova := -1.0
var _nova_armed := false    # won: goes off once the player has (nearly) reached the prism
const NOVA_RISE := 0.45     # the prism brightens to pure white
const NOVA_BLAST := 1.1     # then bursts into light and is gone
const NOVA_HIDE := 0.25     # the player is hidden in the light until this far into the blast
const BAYER := [0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0]
var _puffs: Array = []      # [centre, age] for each piece that just burned
var _dead_t := -1.0         # seconds since the player popped (-1 = alive)
var _belt_ticks := 0        # LevelState.belt_ticks we've animated up to
var _belt_anim := 0.0       # 1 -> 0 while the belts' chevrons slide
var _zooms: Array = []      # [from px, to px, age, seed] teleport trails
## Big boards (free-roam machines) are mostly still. The board only walks
## every piece while something can be sliding or popping, and only redraws
## when something changed or is animating.
var _anim_left := 2.0       # seconds pieces may still be sliding
var _pop_left := 1.0        # seconds a pop may still be shrinking
var _redraw := true         # something changed: draw again
var _was_busy := true
var _last_key := []         # the board's look-affecting settings last frame
var _overlay_drawn := false
var _last_cmap := PackedInt32Array()
var _last_idmap := PackedInt32Array()
var _last_floor := PackedInt32Array()
var _last_head := PackedInt32Array()
## Big still boards are drawn in chunks of CHUNK x CHUNK cells, each its own
## canvas item: only chunks where something changed are drawn again, and only
## once they're on screen. While pieces slide or pop the board draws itself
## whole (only the cells on screen), as before.
const CHUNK := 16
const CHUNK_MIN_CELLS := 2000   # smaller boards just draw whole
var _chunk_mode := false
var _chunks := {}            # Vector2i chunk -> Node2D
var _chunk_dirty := {}       # chunks to draw again once on screen
var _chunk_dims := Vector3i(-1, -1, -1)
var _overlay: Node2D         # characters (in chunk mode), hover box, selection
## The grid fades out when cells are this small on screen (in screen pixels).
const GRID_MIN_PX := 14.0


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
		_pl_wait.clear()
		for i in s.id_map.size():
			if s.id_map[i] != LevelState.EMPTY:
				_vis[s.id_map[i]] = _cell_px(s.cell(i))
				if s.piston_map[i] != LevelState.EMPTY and s.is_extended(i):
					_ext[s.id_map[i]] = 1.0
			if s.floor_id[i] != LevelState.EMPTY and s.floor_id[i] < _vis.size():
				_vis[s.floor_id[i]] = _cell_px(s.cell(i))
		_vis_pl.clear()
		for k in s.players.size():
			_vis_pl[s.player_ids[k]] = _cell_px(s.players[k])
		_win_glow = 0.0
		nova = -1.0
		_nova_armed = false
		_belt_ticks = s.belt_ticks
	_last_colors = _colors_by_id()
	_remember_maps()
	_anim_left = 0.0 if snap else 2.0
	_pop_left = 0.0 if snap else 1.0
	_redraw = true
	queue_redraw()


func _remember_maps() -> void:
	_last_cmap = state.color_map.duplicate()
	_last_idmap = state.id_map.duplicate()
	_last_floor = state.floor_map.duplicate()
	_last_head = state.head_map.duplicate()


## Call after every logical change so colour changes "pop".
func on_state_changed(moved: bool) -> void:
	_grow_ids()
	for c in state.popped_cells:
		_pop_fx.append([_cell_px(c), 0.0])
	state.popped_cells.clear()
	for c in state.burned_cells:
		_pop_fx.append([_cell_px(c), 0.0])   # destroyed by a kill block: the same pop as a Nano
	state.burned_cells.clear()
	if state.belt_ticks != _belt_ticks:
		_belt_ticks = state.belt_ticks
		_belt_anim = 1.0
	# A teleport block doesn't slide: it's there at once, leaving a trail.
	for z in state.zoom_trails:
		var to: Vector2i = z[1]
		if state.in_bounds(to):
			var id := state.id_map[state.idx(to)]
			if id != LevelState.EMPTY and id < _vis.size():
				_vis[id] = _cell_px(to)
				_wait[id] = 0.0
				_pop[id] = 1.0
		_zooms.append([_cell_px(z[0]), _cell_px(to), 0.0, randi() % 1000])
	state.zoom_trails.clear()
	_redraw = true
	# Pieces only slide or pop when something moved or changed colour: on a
	# big board where only power changed, skip walking every cell.
	if state.color_map != _last_cmap or state.id_map != _last_idmap or state.floor_map != _last_floor \
			or state.head_map != _last_head or _last_colors.size() != state.entity_count:
		# Only a move slides pieces; a colour change (E) just pops them, and on
		# a big board (a machine) not even that: it stays in chunks.
		if state.id_map != _last_idmap or state.head_map != _last_head or state.floor_map != _last_floor:
			_anim_left = 2.0
		_remember_maps()
		var colors := _colors_by_id()
		if state.width * state.height < CHUNK_MIN_CELLS:
			for i in colors.size():
				if i < _last_colors.size() and _last_colors[i] != colors[i] and colors[i] != LevelState.EMPTY:
					_pop[i] = 1.0
					_pop_left = 1.0
		_last_colors = colors
	if not state.anim_stage.is_empty():
		_anim_left = 2.0
	if moved:
		_hop = 1.0
	for key in state.anim_stage:
		var wait: float = state.anim_stage[key] * STAGE_DELAY
		if key is String and key.begins_with("p"):
			_pl_wait[int(key.substr(1))] = wait
		elif key < _wait.size():
			_wait[key] = wait
	queue_redraw()


## Pieces that came into being in play (a Life block born, an off belt
## standing up) get new ids past the end of the arrays: make room, and they
## pop in where they are.
func _grow_ids() -> void:
	var n := state.entity_count
	if n <= _vis.size():
		return
	var old := _vis.size()
	_vis.resize(n)
	_pop.resize(n)
	_ext.resize(n)
	_wait.resize(n)
	for id in range(old, n):
		_pop[id] = 0.0
		_ext[id] = 0.0
		_wait[id] = 0.0
	_anim_left = 2.0
	_pop_left = 1.0
	for i in state.id_map.size():
		var id := state.id_map[i]
		if id >= old:
			_vis[id] = _cell_px(state.cell(i))
			_pop[id] = 1.0
		if state.floor_id[i] >= old and state.floor_id[i] < n:
			_vis[state.floor_id[i]] = _cell_px(state.cell(i))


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
	var lo := 0.03 if state and state.infinite else 0.08
	# a big board (a machine) must still zoom out until it all fits, with room
	# to spare: half the scale that fits it on screen
	if state:
		var size := pixel_size()
		var view := get_viewport_rect().size
		lo = minf(lo, 0.5 * minf(view.x / size.x, view.y / size.y))
	var new_scale := clampf(scale.x * factor, lo, 3.0)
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
	if state.width * state.height >= CHUNK_MIN_CELLS:
		return out   # only small boards pop on a colour change
	for i in state.id_map.size():
		if state.id_map[i] != LevelState.EMPTY:
			out[state.id_map[i]] = state.color_map[i]
		elif state.is_off_tile(i) and state.floor_id[i] != LevelState.EMPTY and state.floor_id[i] < out.size():
			out[state.floor_id[i]] = 1000 + state.floor_map[i]   # so a toggle tile pops when it swaps
	return out


func _process(delta: float) -> void:
	if state == null:
		return
	_grow_ids()
	_time += delta
	var k := 1.0 - exp(-SLIDE_SPEED * delta)
	var sliding := _anim_left > 0.0
	_anim_left -= delta
	for i in (state.id_map.size() if sliding else 0):
		var id := state.id_map[i]
		if id != LevelState.EMPTY:
			if _wait[id] > 0.0:
				_wait[id] -= delta
				continue
			_vis[id] = _vis[id].lerp(_cell_px(state.cell(i)), k)
			if state.piston_map[i] != LevelState.EMPTY:
				var target := 1.0 if state.is_extended(i) else 0.0
				_ext[id] = move_toward(_ext[id], target, delta * EXTEND_SPEED)
		var fid := state.floor_id[i]
		if fid != LevelState.EMPTY and fid < _vis.size() and state.is_off_tile(i):
			if _wait[fid] > 0.0:
				_wait[fid] -= delta
			else:
				_vis[fid] = _vis[fid].lerp(_cell_px(state.cell(i)), k)
	if _pop_left > 0.0:
		_pop_left -= delta
		for i in _pop.size():
			_pop[i] = maxf(0.0, _pop[i] - delta * 5.0)
	var pl_moving := false
	for pk in state.players.size():
		var pid: int = state.player_ids[pk]
		if _pl_wait.get(pid, 0.0) > 0.0:
			pl_moving = true
		if not _vis_pl.has(pid):
			_vis_pl[pid] = _cell_px(state.players[pk])
		if _pl_wait.get(pid, 0.0) > 0.0:
			_pl_wait[pid] -= delta
		else:
			var to := _cell_px(state.players[pk])
			_vis_pl[pid] = (_vis_pl[pid] as Vector2).lerp(to, k)
			if (_vis_pl[pid] as Vector2).distance_squared_to(to) > 0.01:
				pl_moving = true
	for f in _pop_fx:
		f[1] += delta
	_pop_fx = _pop_fx.filter(func(f): return f[1] < POP_TIME)
	_hop = maxf(0.0, _hop - delta * 7.0)
	if nova >= 0.0:
		nova += delta
	elif _nova_armed and _player_at_prism():
		nova = 0.0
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
	_belt_anim = maxf(0.0, _belt_anim - delta / BELT_ANIM_TIME)
	for z in _zooms:
		z[2] += delta
	_zooms = _zooms.filter(func(z): return z[2] < ZOOM_TIME)
	if state.dead:
		_dead_t = 0.0 if _dead_t < 0.0 else _dead_t + delta
	else:
		_dead_t = -1.0
	_update_glass()
	_update_grid_view()
	_update_chunks(sliding)
	if _overlay == null:
		_overlay = Node2D.new()
		_overlay.draw.connect(_draw_overlay)
		add_child(_overlay)
	if _chunk_mode or edit_mode:
		_overlay.queue_redraw()   # small: characters, hover box, selection
	elif _overlay_drawn:
		_overlay.queue_redraw()   # once more, to clear it
	_overlay_drawn = _chunk_mode or edit_mode
	# The board itself: redraw while anything on it animates, and once more
	# after it stops. In chunk mode the characters are on the overlay.
	var actors := pl_moving or not _pop_fx.is_empty() or _hop > 0.0 or _bump > 0.0 or _dead_t >= 0.0 \
		or _blink > 0.0 or _twitch > 0.0
	var busy := _redraw or sliding or _pop_left > 0.0 or not cell_scale.is_empty() \
		or not _puffs.is_empty() or not _zooms.is_empty() \
		or nova >= 0.0 or _belt_anim > 0.0 \
		or _win_glow > 0.0 or collected \
		or state.hold_map.has(LevelState.PRISM) or state.color_map.has(LevelState.KILL) \
		or (actors and not _chunk_mode)
	# Only the cells on screen are drawn: draw again when the view moves
	# (not needed in chunk mode: chunks are drawn whole).
	var key := [get_viewport_rect(), show_grid, glass, outline, state.width, state.height, modulate,
		_chunk_mode, null if _chunk_mode else _view_cells(2)]
	if key != _last_key:
		_last_key = key
		busy = true
	if busy or _was_busy:
		queue_redraw()
	_was_busy = busy
	_redraw = false


## The grid's own layer, under the board, filtered smoothly (with mipmaps): at
## the map's small scales, nearest filtering made its pixel lines uneven, some
## one screen pixel wide and some two.
var _grid_layer: Node2D
var _grid_key := ""


func _update_grid() -> void:
	var on := show_grid and not state.infinite
	if on and _grid_layer == null:
		_grid_layer = GridLayer.new()
		_grid_layer.show_behind_parent = true
		_grid_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_grid_layer)
		move_child(_grid_layer, 0)
	if _grid_layer:
		_grid_layer.visible = on
		var key := "%s %s %d %d" % [state.origin.x, state.origin.y, state.width, state.height]
		if on and key != _grid_key:
			_grid_key = key
			_grid_layer.queue_redraw()


class GridLayer extends Node2D:
	func _draw() -> void:
		var b := get_parent() as Board
		if b == null or b.state == null:
			return
		for y in b.state.height:
			for x in b.state.width:
				draw_texture(Board.TEX_GRID, b._cell_px(Vector2i(x, y)))


func _update_glass() -> void:
	_update_grid()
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


## The cells on screen (plus `margin`), clipped to the board.
func _view_cells(margin: int) -> Rect2i:
	var view := get_viewport_rect()
	var inv := get_global_transform_with_canvas().affine_inverse()
	var a := inv * view.position
	var b := inv * view.end
	var o := Vector2(state.origin) * CELL
	var x0 := maxi(0, floori((minf(a.x, b.x) - o.x) / CELL) - margin)
	var y0 := maxi(0, floori((minf(a.y, b.y) - o.y) / CELL) - margin)
	var x1 := mini(state.width, ceili((maxf(a.x, b.x) - o.x) / CELL) + margin)
	var y1 := mini(state.height, ceili((maxf(a.y, b.y) - o.y) / CELL) + margin)
	return Rect2i(x0, y0, maxi(0, x1 - x0), maxi(0, y1 - y0))


## The cell indexes on screen (plus `margin`).
func _view_list(margin: int) -> PackedInt32Array:
	var r := _view_cells(margin)
	var out := PackedInt32Array()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(y * state.width + x)
	return out


func _has_pistons() -> bool:
	return state.piston_map.count(LevelState.EMPTY) != state.piston_map.size()


## How many screen pixels one cell takes.
func _cell_screen_px() -> float:
	return CELL * get_global_transform_with_canvas().get_scale().x


## Can the board be drawn in chunks right now? Only when nothing on it
## moves by itself: no sliding or popping pieces, no animated blocks.
func _chunkable(sliding: bool) -> bool:
	if sliding or _pop_left > 0.0 or not cell_scale.is_empty() or nova >= 0.0:
		return false
	if state.width * state.height < CHUNK_MIN_CELLS:
		return false
	return not state.hold_map.has(LevelState.PRISM) and not state.color_map.has(LevelState.KILL) \
		and state.floor_map.count(LevelState.EMPTY) == state.floor_map.size()


func _draw_chunk(n: Node2D, k: Vector2i) -> void:
	if state == null or not _chunk_mode:
		return
	for y in range(k.y * CHUNK, mini(state.height, (k.y + 1) * CHUNK)):
		for x in range(k.x * CHUNK, mini(state.width, (k.x + 1) * CHUNK)):
			_draw_piece(n, y * state.width + x)


func _chunk_node(k: Vector2i) -> Node2D:
	var n: Node2D = _chunks.get(k)
	if n == null:
		n = Node2D.new()
		n.draw.connect(func(): _draw_chunk(n, k))
		add_child(n)
		if _overlay:
			move_child(_overlay, -1)   # the overlay stays on top
		_chunks[k] = n
	return n


func _all_chunks_dirty() -> void:
	for cy in ceili(state.height / float(CHUNK)):
		for cx in ceili(state.width / float(CHUNK)):
			_chunk_dirty[Vector2i(cx, cy)] = true


## Chunks: switch in and out of chunk mode, mark the chunks whose cells the
## engine says changed, and draw the dirty ones that are on screen.
func _update_chunks(sliding: bool) -> void:
	var dims := Vector3i(state.width, state.height, state.origin.x * 100003 + state.origin.y)
	if dims != _chunk_dims:
		_chunk_dims = dims
		for n in _chunks.values():
			n.queue_free()
		_chunks.clear()
		_chunk_dirty.clear()
		_lod_clear()
		state.look_all = true
	var want := _chunkable(sliding)
	if want != _chunk_mode:
		_chunk_mode = want
		for n in _chunks.values():
			n.visible = want and not _lod_mode
		state.look_all = true
		_redraw = true
	if state.look_all:
		state.look_all = false
		state.look_cells.clear()
		if _chunk_mode:
			_all_chunks_dirty()
		_lod_stale = true
	elif not state.look_cells.is_empty():
		if _chunk_mode:
			var w := state.width
			for i in state.look_cells:
				_chunk_dirty[Vector2i((i % w) / CHUNK, (i / w) / CHUNK)] = true
		if not _lod_stale and not _lod_imgs.is_empty():
			_lod_pending.append_array(state.look_cells)
		state.look_cells.clear()
	_update_lod()
	if not _chunk_mode or _lod_mode or _chunk_dirty.is_empty():
		return
	var vr := _view_cells(CHUNK)
	var c0 := Vector2i(vr.position.x / CHUNK, vr.position.y / CHUNK)
	var c1 := Vector2i((vr.end.x + CHUNK - 1) / CHUNK, (vr.end.y + CHUNK - 1) / CHUNK)
	for k in _chunk_dirty.keys():
		if k.x >= c0.x and k.y >= c0.y and k.x < c1.x and k.y < c1.y:
			_chunk_dirty.erase(k)
			_chunk_node(k).queue_redraw()


## Zoomed far out on a big still board, a block is only a few screen pixels:
## drawing every sprite then costs seconds a frame. Instead the board is drawn
## as pictures of LOD_TILE x LOD_TILE cells, a few pixels per cell, and only
## the cells the engine says changed are painted again.
const LOD_PX := 6.0          # below this many screen pixels per cell
const LOD_TILE := 128        # cells per side of one picture
var _lod_mode := false
var _lod_res := 4            # picture pixels per cell (per side)
var _lod_stale := true       # every cell must be painted again
var _lod_pending := PackedInt32Array()
var _lod_imgs := {}          # Vector2i -> Image
var _lod_sprites := {}       # Vector2i -> Sprite2D
var _lod_dirty := {}         # pictures to upload again
var _lod_cache := {}         # [texture, shade] / colour -> small Image


func _lod_clear() -> void:
	for n in _lod_sprites.values():
		n.queue_free()
	_lod_sprites.clear()
	_lod_imgs.clear()
	_lod_dirty.clear()
	_lod_pending.clear()
	_lod_stale = true


func _update_lod() -> void:
	var want := _chunk_mode and _cell_screen_px() < LOD_PX
	if want != _lod_mode:
		_lod_mode = want
		for n in _chunks.values():
			n.visible = _chunk_mode and not want
		for n in _lod_sprites.values():
			n.visible = want
		_redraw = true
	if not _lod_mode:
		return
	if _lod_imgs.is_empty() or _lod_stale:
		_lod_build()
	elif not _lod_pending.is_empty():
		var w := state.width
		for i in _lod_pending:
			_lod_paint(i, w)
		_lod_pending.clear()
	for k in _lod_dirty.keys():
		var img: Image = _lod_imgs[k]
		img.generate_mipmaps()
		var sp: Sprite2D = _lod_sprites.get(k)
		if sp == null:
			sp = Sprite2D.new()
			sp.centered = false
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sp.texture = ImageTexture.create_from_image(img)
			sp.position = _cell_px(k * LOD_TILE)
			sp.scale = Vector2.ONE * (float(CELL) / _lod_res)
			add_child(sp)
			if _overlay:
				move_child(_overlay, -1)
			_lod_sprites[k] = sp
		else:
			(sp.texture as ImageTexture).update(img)
	_lod_dirty.clear()


func _lod_build() -> void:
	_lod_stale = false
	_lod_pending.clear()
	# 4 picture pixels a cell side, fewer on huge boards (memory: 4 bytes a pixel)
	var cells := state.width * state.height
	_lod_res = 4 if cells <= 1_500_000 else (2 if cells <= 6_000_000 else 1)
	var r := _lod_res
	for k in _lod_imgs.keys():
		(_lod_imgs[k] as Image).fill(Color(0, 0, 0, 0))
	for ty in ceili(state.height / float(LOD_TILE)):
		for tx in ceili(state.width / float(LOD_TILE)):
			var k := Vector2i(tx, ty)
			if not _lod_imgs.has(k):
				var cw := mini(LOD_TILE, state.width - tx * LOD_TILE)
				var ch := mini(LOD_TILE, state.height - ty * LOD_TILE)
				_lod_imgs[k] = Image.create(cw * r, ch * r, false, Image.FORMAT_RGBA8)
			_lod_dirty[k] = true
	# Lamps (most of a big screen) in runs along each row: one fill a run
	var w := state.width
	var lamp := LevelState.LAMP_BLOCK
	for y in state.height:
		var x := 0
		var base := y * w
		while x < w:
			var i := base + x
			if state.id_map[i] == LevelState.EMPTY:
				x += 1
				continue
			if state.color_map[i] != lamp:
				_lod_paint(i, w)
				x += 1
				continue
			var on := state.block_powered(i)
			var e := x + 1
			# a run stays inside one picture
			var stop := mini(w, (x / LOD_TILE + 1) * LOD_TILE)
			while e < stop and state.color_map[base + e] == lamp and state.id_map[base + e] != LevelState.EMPTY \
					and state.block_powered(base + e) == on:
				e += 1
			var k := Vector2i(x / LOD_TILE, y / LOD_TILE)
			var img: Image = _lod_imgs[k]
			img.fill_rect(Rect2i((x - k.x * LOD_TILE) * _lod_res, (y - k.y * LOD_TILE) * _lod_res,
				(e - x) * _lod_res, _lod_res), LAMP_GAP_ON if on else LAMP_GAP_OFF)
			x = e


func _lod_paint(i: int, w: int) -> void:
	var x := i % w
	var y := i / w
	var k := Vector2i(x / LOD_TILE, y / LOD_TILE)
	var img: Image = _lod_imgs.get(k)
	if img == null:
		return
	var r := _lod_res
	var dst := Vector2i((x - k.x * LOD_TILE) * r, (y - k.y * LOD_TILE) * r)
	var src = _lod_look(i)
	if src is Color:
		img.fill_rect(Rect2i(dst, Vector2i(r, r)), src)
	else:
		img.blit_rect(src, Rect2i(0, 0, r, r), dst)
	_lod_dirty[k] = true


## What cell i looks like, small: a solid colour or a small picture of the
## sprite _draw_piece would draw (without its little indicator marks).
func _lod_look(i: int) -> Variant:
	if state.id_map[i] == LevelState.EMPTY:
		return Color(0, 0, 0, 0)
	if state.piston_map[i] != LevelState.EMPTY:
		return _lod_small(PISTON_TEX[state.piston_map[i]], Color.WHITE)
	if state.hold_map[i] == LevelState.PRISM:
		return Color(1, 1, 1, 0.8)   # (boards with a prism never use pictures)
	if state.hold_map[i] != LevelState.EMPTY:
		return _lod_small(HOLD_TEX[state.hold_map[i]], Color.WHITE if state.hold_on(i) else OFF_SHADE)
	var col := state.color_map[i]
	if col == LevelState.LAMP_BLOCK:
		return LAMP_GAP_ON if state.block_powered(i) else LAMP_GAP_OFF
	if col == LevelState.POWER and state.power_linked(i):
		return _lod_small(POWER_LINKED_ON_TEX if state.power_working(i) else POWER_LINKED_TEX, Color.WHITE)
	if LevelState.is_belt_block(col):
		return _lod_small(BELT_OFF_TEX[0], Color.WHITE)
	if col >= LevelState.SENSOR:
		return _lod_small(piece_tex(col), Color.WHITE)
	if col == LevelState.KILL:
		return kill_live_col if state.kill_live(i) else Color(kill_off_col, KILL_OFF_ALPHA)
	var tex: Texture2D = BLOCK_TEX[col]
	if state.lamp_lit(i):
		tex = LAMP_ON_TEX if col == LevelState.POWER else NULL_ON_TEX
	var coloured := col >= LevelState.RED and col <= LevelState.ORANGE
	return _lod_small(tex, OFF_SHADE if coloured and not state.block_powered(i) else Color.WHITE)


func _lod_small(tex: Texture2D, shade: Color) -> Image:
	var key := [tex, shade, _lod_res]
	var img: Image = _lod_cache.get(key)
	if img == null:
		img = tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		# the sprite is TILE of a CELL: leave its share of the gap clear
		var full := Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
		img.resize(TILE, TILE, Image.INTERPOLATE_BILINEAR)
		full.blit_rect(img, Rect2i(0, 0, TILE, TILE), Vector2i((CELL - TILE) / 2, (CELL - TILE) / 2))
		full.resize(_lod_res, _lod_res, Image.INTERPOLATE_LANCZOS)
		if shade != Color.WHITE:
			for yy in _lod_res:
				for xx in _lod_res:
					full.set_pixel(xx, yy, full.get_pixel(xx, yy) * shade)
		img = full
		_lod_cache[key] = img
	return img


## The grid: hidden when cells are tiny on screen (zoomed out), and in free
## roam it only covers the screen.
func _update_grid_view() -> void:
	var big_enough := _cell_screen_px() >= GRID_MIN_PX
	if show_grid and state.infinite and big_enough:
		_draw_infinite_grid()
	elif _roam_grid:
		_roam_grid.visible = false
	if _grid_layer:
		_grid_layer.visible = show_grid and not state.infinite and big_enough


func _draw() -> void:
	if state == null:
		return
	_grow_ids()
	# (the free-roam grid is updated from _process; a finite grid is drawn by _grid_layer, smoothly filtered)
	if outline and not show_grid and not glass and not state.infinite:
		# Faint outline so the edge of the board is visible without a grid or glass.
		var r := Rect2(Vector2(-ART_PX * 2, -ART_PX * 2), pixel_size() + Vector2(ART_PX * 4, ART_PX * 4))
		draw_rect(r, Color(0.95, 0.91, 0.82, 0.28), false, ART_PX / scale.x)
	_draw_floor()
	# Piston heads first, so the piston bodies cover the rod as it slides out.
	for i in (_view_list(2) if _has_pistons() else []):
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
	if not _chunk_mode:
		var vr := _view_cells(2)
		for y in range(vr.position.y, vr.end.y):
			for x in range(vr.position.x, vr.end.x):
				_draw_piece(self, y * state.width + x)
	_draw_links()
	_draw_chain_glow()
	_draw_puffs()
	_draw_zooms()
	if not _chunk_mode:
		_draw_actors(self)
		_draw_prism_over()


## The characters and their pops: on the board, or over the chunks.
func _draw_actors(ci: CanvasItem) -> void:
	for f in _pop_fx:
		_draw_pop(ci, f[0], f[1])
	if state.has_player():
		var hidden := nova >= 0.0 and nova < NOVA_RISE + NOVA_HIDE   # inside the light
		for pk in state.players.size():
			if not hidden:
				_draw_player(ci, _vis_pl.get(state.player_ids[pk], _cell_px(state.players[pk])),
					cell_scale.get(state.idx(state.players[pk]), 1.0))


## Drawn above the board and its chunks: the characters (when the board is
## in chunks) and the editor's hover box and selection.
func _draw_overlay() -> void:
	if state == null:
		return
	if _chunk_mode:
		_draw_actors(_overlay)
	if edit_mode:
		_draw_selection(_overlay)
		_draw_hover(_overlay)


## One piece (block, hold, piston...) on cell i, drawn on `ci` (the board or one
## of its chunks).
func _draw_piece(ci: CanvasItem, i: int) -> void:
	var id := state.id_map[i]
	if id == LevelState.EMPTY:
		return
	var cs: float = cell_scale.get(i, 1.0)
	if cs <= 0.001:
		return
	if cs != 1.0 and state.hold_map[i] != LevelState.PRISM:
		var c0 := _vis[id] + Vector2(TILE, TILE) * 0.5
		var sz0 := Vector2(TILE, TILE) * cs
		var t0: Texture2D = PISTON_TEX[state.piston_map[i]] if state.piston_map[i] != LevelState.EMPTY \
			else (HOLD_TEX[state.hold_map[i]] if state.hold_map[i] != LevelState.EMPTY else null)
		if t0 != null:
			ci.draw_texture_rect(t0, Rect2(c0 - sz0 * 0.5, sz0), false)
			return
	if state.piston_map[i] != LevelState.EMPTY:
		ci.draw_texture(PISTON_TEX[state.piston_map[i]], _vis[id])
	elif state.hold_map[i] == LevelState.PRISM:
		_draw_prism(i, _vis[id])
	elif state.hold_map[i] != LevelState.EMPTY:
		var htex: Texture2D = HOLD_TEX[state.hold_map[i]]
		ci.draw_texture(htex, _vis[id], Color.WHITE if state.hold_on(i) else OFF_SHADE)
	else:
		var s := (1.0 + 0.14 * sin(_pop[id] * PI)) * cs
		var size := Vector2(TILE, TILE) * s
		var center := _vis[id] + Vector2(TILE, TILE) * 0.5
		var col := state.color_map[i]
		if col >= LevelState.SENSOR or (col == LevelState.POWER and state.power_linked(i)):
			_draw_special(ci, i, id, center, size)
			return
		if col == LevelState.KILL:
			var frame := int(_time * KILL_FPS)
			var live := state.kill_live(i)
			ci.draw_texture_rect(kill_tex(frame), Rect2(center - size * 0.5, size), false,
				kill_live_col if live else Color(kill_off_col, KILL_OFF_ALPHA))
			return
		var tex: Texture2D = BLOCK_TEX[col]
		if state.lamp_lit(i):
			tex = LAMP_ON_TEX if col == LevelState.POWER else NULL_ON_TEX
		var coloured := col >= LevelState.RED and col <= LevelState.ORANGE
		# Coloured blocks are dark (off) until a power block powers their blob.
		var shade := OFF_SHADE if coloured and not state.block_powered(i) else Color.WHITE
		ci.draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, shade)
		if col == LevelState.NULL_BLOCK:
			_draw_null_marks(ci, i, center, size)


## Free roam has no edges, so the grid covers whatever is on screen, at any
## zoom: one tiled rectangle (the grid art is exactly one cell), seamless. It
## goes on its own layer behind the board, the only one that tiles textures.
var _roam_grid: Node2D
var _roam_rect := Rect2()


func _draw_infinite_grid() -> void:
	if _roam_grid == null:
		_roam_grid = Node2D.new()
		_roam_grid.show_behind_parent = true
		_roam_grid.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_roam_grid.draw.connect(func():
			if _roam_grid.visible:
				_roam_grid.draw_texture_rect(TEX_GRID, _roam_rect, true))
		add_child(_roam_grid)
	var view := get_viewport_rect()
	var inv := get_global_transform_with_canvas().affine_inverse()
	var a := inv * view.position
	var b := inv * view.end
	var x0 := floori(minf(a.x, b.x) / CELL) - 1
	var y0 := floori(minf(a.y, b.y) / CELL) - 1
	var x1 := ceili(maxf(a.x, b.x) / CELL) + 1
	var y1 := ceili(maxf(a.y, b.y) / CELL) + 1
	var r := Rect2(x0 * CELL, y0 * CELL, (x1 - x0) * CELL, (y1 - y0) * CELL)
	_roam_grid.visible = true
	if r != _roam_rect:
		_roam_rect = r
		_roam_grid.queue_redraw()


## Fills the gap between each held block and the next tile back towards every
## hold holding it, like grout between floor tiles.
func _draw_links() -> void:
	if state.lock_mask.count(0) == state.lock_mask.size():
		return   # nothing held
	for i in _view_list(2):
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
func _draw_grout(a: Vector2, b: Vector2, b_inset: int, col: Color, ci: CanvasItem = null) -> void:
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
		(ci if ci != null else self).draw_rect(r, col)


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


func _draw_selection(ci: CanvasItem) -> void:
	if selection_rect.size.x <= 0 or selection_rect.size.y <= 0:
		return
	var a := _cell_px(selection_rect.position)
	var b := _cell_px(selection_rect.end - Vector2i.ONE) + Vector2(TILE, TILE)
	var r := Rect2(a, b - a).grow(ART_PX)
	var pulse := 0.65 + 0.35 * sin(_time * 5.0)
	ci.draw_rect(r, Color(0.45, 0.85, 1.0, 0.14), true)
	ci.draw_rect(r, Color(0.45, 0.85, 1.0, pulse), false, ART_PX)


## The Prism: a glass prism with a light sweep; lit, it fills with a drifting
## rainbow and glows.
func _draw_prism(i: int, pos: Vector2) -> void:
	if nova >= NOVA_RISE:
		return   # gone in the supernova
	if collected:
		_draw_prism_ghost(pos)
		return
	var lit := state.prism_lit(i)
	var frame := int(_time * PRISM_FPS) % 12
	var sheet: Texture2D = PRISM_LIT if lit else PRISM_DARK
	draw_texture_rect_region(sheet, _prism_rect(i, pos), Rect2(frame * TILE, 0, TILE, TILE))


## The prism's tile; on a belt it's drawn smaller, so the belt shows round it
## (like the small block riding one).
const PRISM_ON_BELT := 0.72
func _prism_rect(i: int, pos: Vector2) -> Rect2:
	var f := state.floor_map[i] if i >= 0 and i < state.floor_map.size() else LevelState.EMPTY
	if f >= 0 and f <= 3:
		var sz := Vector2(TILE, TILE) * PRISM_ON_BELT
		return Rect2(pos + (Vector2(TILE, TILE) - sz) * 0.5, sz)
	return Rect2(pos, Vector2(TILE, TILE))


## A prism you've already collected (the level is solved): just its outline,
## dotted on a 12 x 12 grid filling the tile (each dot 8 px, two art pixels),
## the dots marching round it counter-clockwise and cycling through the
## rainbow. It still works as the goal.
func _draw_prism_ghost(pos: Vector2) -> void:
	var n := 12
	var cell := float(TILE) / n
	var ring: Array[Vector2i] = []   # the edge cells, clockwise from the top left
	for x in n: ring.append(Vector2i(x, 0))
	for y in range(1, n): ring.append(Vector2i(n - 1, y))
	for x in range(n - 2, -1, -1): ring.append(Vector2i(x, n - 1))
	for y in range(n - 2, 0, -1): ring.append(Vector2i(0, y))
	# a dot every other cell, gliding against the clock (the ring runs
	# clockwise) in whole art-pixel steps (half a cell)
	var phase := floorf(fmod(_time * GHOST_SPEED, 2.0) * 2.0) * 0.5
	var size := ring.size()
	for j in size / 2:
		var u := fposmod(j * 2.0 - phase, float(size))
		var c0: Vector2 = Vector2(ring[int(u) % size])
		var c1: Vector2 = Vector2(ring[(int(u) + 1) % size])
		var at := c0.lerp(c1, u - floorf(u))
		var hue := fmod(u / size + _time * 0.12, 1.0)
		draw_rect(Rect2((pos + at * cell).round(), Vector2(cell, cell)), Color.from_hsv(hue, 0.4, 1.0, 0.9))


## The player walks onto the prism to win. The prism is drawn again on top of
## the player, flaring brighter the closer they get, so the overlap is hidden
## in light.
func _draw_prism_over() -> void:
	if nova >= 0.0:
		for i in state.hold_map.size():
			if state.hold_map[i] == LevelState.PRISM:
				_draw_nova(i, _vis[state.id_map[i]])
		return
	for i in state.hold_map.size():
		if state.hold_map[i] != LevelState.PRISM:
			continue
		var pos: Vector2 = _vis[state.id_map[i]]
		var d := 99.0
		for v in _vis_pl.values():
			d = minf(d, ((v as Vector2) - pos).length() / CELL)
		if d >= 1.0:
			return
		var near := 1.0 - d
		_draw_prism(i, pos)
		# No glow: just a white flash on the prism itself as you step onto it.
		draw_rect(_prism_rect(i, pos), Color(1, 1, 1, 0.55 * near * near))
		return


## The win: call when the level is won. The supernova starts once the player
## has all but reached the prism, so the two never show overlapping.
func go_nova() -> void:
	_nova_armed = true


func _player_at_prism() -> bool:
	for i in state.hold_map.size():
		if state.hold_map[i] != LevelState.PRISM:
			continue
		var pos: Vector2 = _vis[state.id_map[i]]
		for v in _vis_pl.values():
			if ((v as Vector2) - pos).length() < CELL * 0.3:
				return true
	return true if _vis_pl.is_empty() else false


## One art pixel (ART_PX square) of the effect, on the prism sprite's grid.
func _art_px(origin: Vector2, x: int, y: int, col: Color) -> void:
	draw_rect(Rect2(origin + Vector2(x, y) * ART_PX, Vector2(ART_PX, ART_PX)), col)


## Ordered dither: is art pixel (x, y) lit at brightness v (0..1)?
func _lit(x: int, y: int, v: float) -> bool:
	return v * 16.0 > BAYER[(posmod(y, 4)) * 4 + posmod(x, 4)] + 0.5


## Squircle "radius" of an art pixel's offset from the centre.
func _sq(dx: float, dy: float) -> float:
	return sqrt(sqrt(dx * dx * dx * dx + dy * dy * dy * dy))


## The win: the prism swells with light, dithering to pure white while light
## spills over its edges (hiding the player stepping in), then bursts like a
## supernova: a squircle core, a squircle shock ring and sparks, all drawn in
## whole art pixels on the prism's own grid, and is gone.
func _draw_nova(i: int, pos: Vector2) -> void:
	var n := TILE / ART_PX                 # the sprite's width in art pixels (24)
	var half := n * 0.5
	var white := Color(1, 1, 1)
	var pale := Color(0.82, 0.94, 1.0)
	if nova < NOVA_RISE:
		var t := nova / NOVA_RISE
		var e := t * t * (3.0 - 2.0 * t)
		var shake := Vector2i(0, 0)
		if e > 0.4:   # trembling, a whole art pixel at a time
			shake = [Vector2i(1, 0), Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, 1)][int(nova * 40.0) % 4]
		var o := pos + Vector2(shake) * ART_PX
		var frame := int(_time * PRISM_FPS) % 12
		draw_texture_rect_region(PRISM_LIT, Rect2(o, Vector2(TILE, TILE)), Rect2(frame * TILE, 0, TILE, TILE))
		var spill := 6.0 + 3.0 * e            # how far the light spills past the edge
		var fz := 0.75 + 0.25 * e
		for y in range(-9, n + 9):
			for x in range(-9, n + 9):
				var d := _sq(x + 0.5 - half, y + 0.5 - half) - half
				if d < 0.0:
					if _lit(x, y, e * 1.05):
						_art_px(o, x, y, white)
				elif d < spill:
					var v := fz * (1.0 - d / spill)
					if _lit(x, y, v):
						_art_px(o, x, y, white if v > 0.5 else pale)
		return
	var b := (nova - NOVA_RISE) / NOVA_BLAST
	if b >= 1.0:
		return
	var out := 1.0 - pow(1.0 - b, 3.0)        # fast, then slowing
	var fade := 1.0 - b
	var rc := half * (1.15 + out * 2.0)        # the core
	var rr := half * (1.3 + out * 4.2)         # the shock ring
	var ring_w := 0.6 + 1.2 * fade
	var core_fade := pow(fade, 1.6)
	var reach := int(ceil(rr + 2.0))
	var c := int(half)
	for y in range(c - reach, c + reach):
		for x in range(c - reach, c + reach):
			var r := _sq(x + 0.5 - half, y + 0.5 - half)
			if r < rc:
				var v := clampf((1.0 - r / rc) * 2.4 * core_fade, 0.0, 1.0)
				if _lit(x, y, v):
					_art_px(pos, x, y, white if v > 0.55 else pale)
					continue
			if absf(r - rr) < ring_w and _lit(x, y, fade * 1.2):
				_art_px(pos, x, y, pale)
	# sparks: whole art pixels flung out along the ring, rainbow tinted
	for k in 16:
		var a := TAU * k / 16.0 + float(i) * 0.7
		var cs := cos(a)
		var sn := sin(a)
		# a point on the squircle, so the sparks keep its shape
		var dir := Vector2(signf(cs) * sqrt(absf(cs)), signf(sn) * sqrt(absf(sn)))
		var dist := rr * (0.75 + 0.35 * fmod(k * 0.618, 1.0)) + 2.0
		if fade < float(k % 4) * 0.12:
			continue
		var p := Vector2i((Vector2(half, half) + dir * dist).floor())
		var col := Color.from_hsv(fmod(k / 16.0 + _time * 0.3, 1.0), 0.3, 1.0)
		_art_px(pos, p.x, p.y, col)
		if k % 2 == 0 and fade > 0.4:
			_art_px(pos, p.x + 1, p.y, col)
			_art_px(pos, p.x, p.y + 1, col)
			_art_px(pos, p.x + 1, p.y + 1, col)


func _draw_hover(ci: CanvasItem) -> void:
	if not state.in_bounds(hover_cell) and not state.infinite:
		return   # (free roam has no edges: the ghost goes anywhere)
	var r := Rect2(_cell_px(hover_cell), Vector2(TILE, TILE))
	if hover_tex and not hover_erase:
		ci.draw_texture_rect(hover_tex, r, false, Color(1, 1, 1, 0.55))
	var col := Color("e88fb4") if hover_erase else Color("f2e8d2")
	col.a = 0.6 + 0.3 * sin(_time * 6.0)
	ci.draw_rect(r.grow(ART_PX), col, false, ART_PX)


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
func _draw_pop(ci: CanvasItem, at: Vector2, age: float) -> void:
	var t := clampf(age / POP_TIME, 0.0, 1.0)
	if t >= 1.0:
		return
	var centre := at + Vector2(TILE, TILE) * 0.5
	var sq := ART_PX * 3.0 * (1.0 - t)
	for k in 10:
		var ang := k * TAU / 10.0
		var dist := TILE * (0.1 + 0.55 * t)
		var pos := centre + Vector2(cos(ang), sin(ang)) * dist
		ci.draw_rect(Rect2(pos - Vector2(sq, sq) * 0.5, Vector2(sq, sq)), Color(1, 1, 1, 1.0 - t))
	if t < 0.25:
		var r := TILE * 0.3 * (1.0 - t * 4.0)
		ci.draw_rect(Rect2(centre - Vector2(r, r), Vector2(r, r) * 2.0), Color(1, 1, 1, 0.9))


func _draw_player(ci: CanvasItem, vis: Vector2, cs := 1.0) -> void:
	if cs <= 0.001:
		return
	# Pixel perfect: the cat (assets/player_cat.png, 12 x 13) is drawn at 8
	# screen pixels per sprite pixel and never stretched; it pokes one sprite
	# pixel above its cell. Animation is whole sprite pixels only: its eyes
	# look the way it faces, it blinks, and its ear twitches now and then.
	var hop_y := -10.0 * sin(_hop * PI)
	var bump_off := Vector2(state.facing) * 10.0 * sin(_bump * PI)
	var pos := (vis + bump_off + Vector2(0, hop_y)).round()
	var tex := cat_tex(state.facing, _blink > 0.0, _twitch > 0.0)
	var sz := Vector2(tex.get_width(), tex.get_height())
	if cs != 1.0:   # popping: scaled about the cell's middle
		var mid := pos + Vector2(TILE, TILE) * 0.5
		var r := Rect2(pos + Vector2((TILE - sz.x) * 0.5, TILE - sz.y), sz)
		r = Rect2(mid + (r.position - mid) * cs, r.size * cs)
		ci.draw_texture_rect(tex, r, false)
		return
	ci.draw_texture_rect(tex, Rect2(pos + Vector2((TILE - sz.x) * 0.5, TILE - sz.y), sz), false)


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



## Conveyor belts (the floor layer), under everything.
## Belts' chevrons slide one step each time E runs them.
func _draw_floor() -> void:
	var frame := int((1.0 - _belt_anim) * 6.0) % 6 if _belt_anim > 0.0 else 0
	if state.floor_map.count(LevelState.EMPTY) == state.floor_map.size():
		return   # no belts or toggle tiles
	for i in _view_list(2):
		var f := state.floor_map[i]
		if f == LevelState.EMPTY:
			continue
		if state.is_off_tile(i):
			# A toggle block that's off: it slides when a piston pushes it.
			var fid := state.floor_id[i]
			var at := _vis[fid] if fid != LevelState.EMPTY and fid < _vis.size() else _cell_px(state.cell(i))
			var ps := 1.0 + 0.14 * sin((_pop[fid] if fid != LevelState.EMPTY and fid < _pop.size() else 0.0) * PI)
			var sz := Vector2(TILE, TILE) * ps
			draw_texture_rect(TOGGLE_OFF_TEX, Rect2(at + Vector2(TILE, TILE) * 0.5 - sz * 0.5, sz), false)
			continue
		var pos := _cell_px(state.cell(i))
		var on := state.belt_on(i)
		var f2 := frame if state.belt_running(i) else 0   # a paused belt's arrows stay still
		var tex: Texture2D = (BELT_ON_TEX if on else BELT_OFF_TEX)[f2 if on else 0]
		var centre := pos + Vector2(TILE, TILE) * 0.5
		var angle: float = [0.0, PI, PI * 0.5, -PI * 0.5][f]
		draw_set_transform(centre, angle, Vector2.ONE)
		draw_texture(tex, -Vector2(TILE, TILE) * 0.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Observers (Blinker, Switch, Index), their power blocks, small, teleport
## and belt blocks.
func _draw_special(ci: CanvasItem, i: int, id: int, center: Vector2, size: Vector2) -> void:
	var col := state.color_map[i]
	var rect := Rect2(center - size * 0.5, size)
	if col == LevelState.POWER:
		ci.draw_texture_rect(POWER_LINKED_ON_TEX if state.power_working(i) else POWER_LINKED_TEX, rect, false)
		return
	if LevelState.is_belt_block(col):
		# An off belt, standing up as a pushable block.
		ci.draw_set_transform(center, [0.0, PI, PI * 0.5, -PI * 0.5][col - LevelState.BELT_BLOCK], Vector2.ONE)
		ci.draw_texture_rect(BELT_OFF_TEX[0], Rect2(-size * 0.5, size), false)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if LevelState.is_observer(col):
		# The ring, plus an indicator on every side it watches: green while
		# the power block that side drives is on, red while it's off. An AND
		# gate's indicators (power on two opposite sides) are taller (6 grid
		# pixels, not 4).
		ci.draw_texture_rect(piece_tex(col), rect, false)
		var g := size.x / 12.0
		var pair := state.sensor_pair(i)
		for d in state.sensor_sides(i):
			# The power block this side drives: the one opposite it (or the
			# pair).
			var drives: Array = pair if not pair.is_empty() else ([state.sensor_opposite_power(i, d)] if state.sensor_opposite_power(i, d) != LevelState.EMPTY else [])
			var on := false
			for p in drives:
				on = on or state.power_working(p)
			var rows := [3, 4, 5, 6, 7, 8] if state.sensor_and(i) else [4, 5, 6, 7]
			for y in rows:
				for part in [[10, 1]]:   # one light line, 1 grid pixel deep
					var x: int = part[0]
					var q := Vector2i(x, y)
					match d:
						1:
							q = Vector2i(11 - x, y)
						2:
							q = Vector2i(y, x)
						3:
							q = Vector2i(y, 11 - x)
					var marks: Array = ON_MARK if on else OFF_MARK
					var c: Color = marks[part[1]]
					ci.draw_rect(Rect2(rect.position + Vector2(q) * g, Vector2(g, g)), c)
		return
	if col == LevelState.LAMP_BLOCK:
		var on := state.block_powered(i)
		ci.draw_texture_rect(LAMP_ON_BLOCK_TEX if on else LAMP_OFF_BLOCK_TEX, rect, false)
		# lamps in the same state next to each other: fill the gap, so a wall
		# of lamps reads as one big pixel
		var c := state.cell(i)
		for d in [0, 2]:   # right and down (each pair once)
			var nb: Vector2i = c + LevelState.DIRS[d]
			if not state.in_bounds(nb):
				continue
			var j := state.idx(nb)
			if state.color_map[j] == LevelState.LAMP_BLOCK and state.block_powered(j) == on and state.id_map[j] != LevelState.EMPTY:
				_draw_grout(_vis[id], _vis[state.id_map[j]], 0, LAMP_GAP_ON if on else LAMP_GAP_OFF, ci)
		return
	var phase := float(id) * 1.7
	var t := piece_tex(col)
	ci.draw_texture_rect(t, rect, false)


## An observer's indicator: a light line, 1 x 4 grid pixels (1 x 6 on an AND gate). Green while the
## power block it drives is on, red while it's off.
const OFF_MARK := [Color8(200, 30, 40), Color8(255, 120, 115)]
const ON_MARK := [Color8(40, 190, 70), Color8(140, 245, 150)]


## A null block's indicators: on each side where it's nulling something, a
## light strip 1 x 2 grid pixels, one pixel in from that edge,
## coloured by what it touches: red, blue or metal (a conveyor belt).
const NULL_MARK := {
	"red": [Color8(220, 50, 60), Color8(255, 140, 140)],
	"blue": [Color8(60, 110, 220), Color8(140, 180, 255)],
	"metal": [Color8(140, 132, 176), Color8(214, 210, 232)],
}


func _draw_null_marks(ci: CanvasItem, i: int, center: Vector2, size: Vector2) -> void:
	var g := size.x / 12.0
	var top_left := center - size * 0.5
	for d in 4:
		var nb := state.cell(i) + LevelState.DIRS[d]
		if not state.in_bounds(nb):
			continue
		var j := state.idx(nb)
		var c := state.color_map[j]
		var kind := ""
		if c == LevelState.RED:
			kind = "red"
		elif c == LevelState.BLUE:
			kind = "blue"
		elif state.is_belt(j) and state.belt_on(j):
			kind = "metal"
		if kind == "":
			continue
		# Cells for the right side, turned to side d.
		for k in 2:
			for part in [[9, 1]]:
				var x: int = part[0]
				var y: int = 5 + k
				var p := Vector2i(x, y)
				match d:
					1:
						p = Vector2i(11 - x, y)
					2:
						p = Vector2i(y, x)
					3:
						p = Vector2i(y, 11 - x)
				ci.draw_rect(Rect2(top_left + Vector2(p) * g, Vector2(g, g)), NULL_MARK[kind][part[1]])


## The teleport block's trail, all in white, pixel-sized (8 px steps):
## - a streak along the path that snaps in toward where it stopped,
## - afterimages of the block in every cell it crossed, shrinking away,
## - sparks thrown off the path,
## - a square shockwave where it lands (and a small one where it left).
func _draw_zooms() -> void:
	var ghost := white_silhouette(TELEPORT_TEX)
	var half := Vector2(TILE, TILE) * 0.5
	for z in _zooms:
		var t: float = clampf(z[2] / ZOOM_TIME, 0.0, 1.0)
		var a: Vector2 = z[0] + half
		var b: Vector2 = z[1] + half
		var steps := int(round(a.distance_to(b) / CELL))
		if steps <= 0:
			continue
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var fade := 1.0 - t
		# Afterimages, strongest right behind it.
		for k in steps:
			var near := float(k + 1) / float(steps + 1)
			var s := TILE * (0.45 + 0.4 * near) * (1.0 - 0.5 * t)
			var pos := a + (b - a) * (float(k) / float(steps))
			draw_texture_rect(ghost, Rect2(pos - Vector2(s, s) * 0.5, Vector2(s, s)), false,
				Color(1, 1, 1, fade * fade * (0.15 + 0.55 * near)))
		# The streak: its tail races to the landing cell; it thins out.
		var tail := a.lerp(b, 1.0 - pow(1.0 - t, 3.0))
		var w := snappedf(maxf(8.0, 40.0 * fade), 8.0)
		var core := snappedf(maxf(0.0, 16.0 * fade), 8.0)
		if tail.distance_to(b) > 2.0:
			_draw_bar(tail, b, side, w, Color(1, 1, 1, 0.35 * fade))
		if core > 0.0 and tail.distance_to(b) > 2.0:
			_draw_bar(tail, b, side, core, Color(1, 1, 1, 0.95 * fade))
		# Sparks: little white squares flung off the path.
		var rng := RandomNumberGenerator.new()
		rng.seed = int(z[3])
		for k in steps * 5:
			var along := rng.randf()
			var out := rng.randf_range(-1.0, 1.0)
			var speed := rng.randf_range(40.0, 120.0)
			var p := a.lerp(b, along) + side * out * (12.0 + speed * t) - dir * speed * 0.4 * t
			var sz := 8.0 if rng.randf() < 0.7 else 16.0
			var life := rng.randf_range(0.5, 1.0)
			if t < life:
				var al := 1.0 - t / life
				p = (p / 4.0).floor() * 4.0
				draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(1, 1, 1, al))
		# Shockwaves: an expanding square at the landing cell, a small one at the start.
		_draw_ring(b, TILE * (1.0 + 0.7 * t), snappedf(maxf(4.0, 16.0 * fade), 4.0), Color(1, 1, 1, fade))
		_draw_ring(a, TILE * (0.6 + 0.5 * t), 8.0, Color(1, 1, 1, 0.6 * fade * fade))


func _draw_bar(from: Vector2, to: Vector2, side: Vector2, width: float, col: Color) -> void:
	var h := side * width * 0.5
	draw_colored_polygon(PackedVector2Array([from - h, to - h, to + h, from + h]), col)


func _draw_ring(centre: Vector2, size: float, width: float, col: Color) -> void:
	var r := Rect2(centre - Vector2(size, size) * 0.5, Vector2(size, size))
	draw_rect(r, col, false, width)


## A sprite's shape in plain white (for afterimages).
static var _white_cache := {}
static func white_silhouette(tex: Texture2D) -> Texture2D:
	if not _white_cache.has(tex):
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					img.set_pixel(x, y, Color(1, 1, 1, 1))
		_white_cache[tex] = ImageTexture.create_from_image(img)
	return _white_cache[tex]
