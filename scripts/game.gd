extends Node2D
## Project Prism: the game. A title screen, then maps you walk around (like
## Baba Is You), each with its own dreamy background and its own new piece,
## and the levels themselves.
##
## There's no on-screen UI while you play: just the level's name for its first
## few seconds. Esc opens the menu. Light the prism (push it against a hold
## that is on) to finish a level.

enum Screen { TITLE, MAP, LEVEL, COMMUNITY }

const CAMPAIGN := "res://levels/campaign/maps.json"
const PROGRESS := "user://progress.cfg"
const EDITOR_SCENE := "res://scenes/main.tscn"
const PISTON_TICK := 0.1
const INTERACT_COOLDOWN := 0.25
## Holding a direction key walks one step every MOVE_REPEAT seconds (the
## first repeat comes after the same 0.25 s: no longer first delay).
const MOVE_REPEAT := 0.25
const TITLE_TIME := 5.0
const WIN_DELAY := 2.4

var screen := Screen.TITLE
var maps: Array = []
var map_index := 0
var completed := {}
var map_spots := {}            # map id -> last cell the player stood on

var sky: PixelSky
var world: Node2D              # holds the board or the overworld
var board: Board
var overworld: Overworld
var state: LevelState
var level_node: Dictionary = {}
var level_data: Dictionary = {}
var undo: Array[Dictionary] = []
var won := false
var _won_timer := 0.0
var _piston_clock := 0.0
var _game_time := 0.0
var _last_interact := -1.0
var _held_dir := Vector2i.ZERO   # the direction key being held in a level
var _held_t := 0.0

var fx: CanvasLayer
var transition: ColorRect
var _busy := false             # a transition is running
var title_label: Label
var subtitle_label: Label
var _title_tween: Tween
var bubbles: CPUParticles2D

var menu_root: Control
var menu_box: VBoxContainer
var menu_items: Array = []     # [label, callable]
var menu_index := 0
var menu_open := false
var title_screen: Control
var title_buttons: VBoxContainer   # Play, Settings, Editor, Community, Quit
var play_button: Button
var settings_panel: Control
var community_panel: Control
var community_list: VBoxContainer
var community_note: Label
var _community_level := {}         # the community level being played ({} = a campaign level)
const SETTINGS := "user://settings.cfg"


func _ready() -> void:
	Board.load_round_corners()
	RenderingServer.set_default_clear_color(Color("0b0a18"))
	var bg := CanvasLayer.new()
	bg.layer = -10
	add_child(bg)
	sky = PixelSky.new()
	sky.preset = "dream"
	bg.add_child(sky)
	world = Node2D.new()
	add_child(world)
	_build_fx()
	_build_main_menu()
	_load_campaign()
	_load_progress()
	_load_game_settings()
	get_viewport().size_changed.connect(_layout)
	_show_title()


# ----------------------------------------------------------------- data

func _load_campaign() -> void:
	maps = MapData.load_all()
	for m in maps:
		var k := 1
		for n in m["nodes"]:
			if n.get("kind", "level") == "level":
				n["number"] = k
				k += 1


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS) != OK:
		return
	for id in cfg.get_value("progress", "completed", []):
		completed[id] = true
	map_index = clampi(int(cfg.get_value("progress", "map", 0)), 0, maxi(0, maps.size() - 1))
	map_spots = cfg.get_value("progress", "spots", {})


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "completed", completed.keys())
	cfg.set_value("progress", "map", map_index)
	cfg.set_value("progress", "spots", map_spots)
	cfg.save(PROGRESS)


func _map_index_of(id: String) -> int:
	for i in maps.size():
		if maps[i]["id"] == id:
			return i
	return 0


# --------------------------------------------------------------- screens

func _clear_world() -> void:
	for c in world.get_children():
		c.queue_free()
	board = null
	overworld = null
	state = null


func _show_title() -> void:
	screen = Screen.TITLE
	_clear_world()
	_close_menu()
	sky.set_preset("dream")
	title_screen.visible = true
	community_panel.visible = false
	settings_panel.visible = false
	play_button.grab_focus.call_deferred()


func _play() -> void:
	if maps.is_empty():
		return
	_go(func(): _show_map(map_index))


func _open_editor() -> void:
	_go(func(): get_tree().change_scene_to_file(EDITOR_SCENE))


func _show_map(i: int) -> void:
	screen = Screen.MAP
	title_screen.visible = false
	community_panel.visible = false
	_community_level = {}
	_close_menu()
	_clear_world()
	map_index = clampi(i, 0, maps.size() - 1)
	var m: Dictionary = maps[map_index]
	sky.set_preset(str(m.get("theme", "dream")))
	Sfx.minor = str(m.get("theme", "")) == "farewell"  # the sad map plays in a minor key
	overworld = Overworld.new()
	world.add_child(overworld)
	var spot := Vector2i(-99999, -99999)   # setup falls back to the start
	if map_spots.has(m["id"]):
		var s: Array = map_spots[m["id"]]
		spot = Vector2i(int(s[0]), int(s[1]))
	overworld.setup(m, completed, spot)
	_layout()
	_save_progress()
	_show_title_text(str(m.get("name", "")), str(m.get("subtitle", "")))


func _show_level(node: Dictionary) -> void:
	screen = Screen.LEVEL
	title_screen.visible = false
	community_panel.visible = false
	_close_menu()
	_clear_world()
	level_node = node
	level_data = LevelData.load_file(str(node["file"]))
	Sfx.reset()
	state = LevelState.from_level(level_data, false)
	state.auto_settle = false
	board = Board.new()
	board.show_grid = true
	world.add_child(board)
	board.set_state(state, true)
	undo.clear()
	won = false
	_piston_clock = 0.0
	_layout()
	if not _community_level.is_empty():
		_show_title_text(str(level_data.get("name", "")), "by %s" % str(level_data.get("author", "Unknown")))
	else:
		_show_title_text(str(level_data.get("name", "")), "%s  ·  %d" % [str(maps[map_index].get("name", "")), int(node.get("number", 0))])


func _layout() -> void:
	var vp := get_viewport_rect().size
	var area := Rect2(Vector2(vp.x * 0.1, vp.y * 0.14), Vector2(vp.x * 0.8, vp.y * 0.76))
	if board:
		board.fit_level(Rect2(Vector2.ZERO, vp))  # 2 empty cells around the longer side
	if overworld:
		overworld.fit(area)
	if transition:
		transition.size = vp
		(transition.material as ShaderMaterial).set_shader_parameter("rect_size", vp)


# ------------------------------------------------------------ transitions

## Runs `then` hidden behind a dreamy tide sweeping over the screen.
func _go(then: Callable) -> void:
	if _busy:
		return
	_busy = true
	var mat := transition.material as ShaderMaterial
	var m: Dictionary = maps[map_index] if not maps.is_empty() else {}
	var theme: Dictionary = PixelSky.PRESETS.get(str(m.get("theme", "dream")), PixelSky.PRESETS["dream"])
	mat.set_shader_parameter("glow", Color(theme["you"]))
	mat.set_shader_parameter("accent", Color(theme["special"]))
	mat.set_shader_parameter("deep", Color(theme["ground"]).darkened(0.3))
	transition.visible = true
	var tw := create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(then)
	tw.tween_interval(0.15)
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 1.0, 0.0, 1.0).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		transition.visible = false
		_busy = false)


func _show_title_text(text: String, sub: String) -> void:
	title_label.text = text
	subtitle_label.text = sub
	if _title_tween:
		_title_tween.kill()
	title_label.modulate.a = 0.0
	subtitle_label.modulate.a = 0.0
	_title_tween = create_tween().set_parallel(true)
	_title_tween.tween_property(title_label, "modulate:a", 1.0, 1.2).set_delay(0.6)
	_title_tween.tween_property(subtitle_label, "modulate:a", 0.7, 1.2).set_delay(0.9)
	_title_tween.chain().tween_interval(TITLE_TIME - 2.4)
	_title_tween.chain().tween_property(title_label, "modulate:a", 0.0, 1.2)
	_title_tween.parallel().tween_property(subtitle_label, "modulate:a", 0.0, 1.2)


# ---------------------------------------------------------------- playing

func _process(delta: float) -> void:
	_game_time += delta
	if screen != Screen.LEVEL or state == null:
		return
	if won:
		_won_timer -= delta
		if _won_timer <= 0.0 and not _busy:
			_finish_level()
		return
	if menu_open:
		_held_dir = Vector2i.ZERO
		return
	if _held_dir != Vector2i.ZERO:
		if not dir_held(_held_dir) or state.dead or _busy:
			_held_dir = Vector2i.ZERO
		else:
			_held_t += delta
			if _held_t >= MOVE_REPEAT:
				_held_t -= MOVE_REPEAT
				_step(_held_dir)
	_piston_clock += delta
	while _piston_clock >= PISTON_TICK:
		_piston_clock -= PISTON_TICK
		var m0 := Sfx.measure(state)
		if state.step_round():
			Sfx.after_round(m0, state)
			board.on_state_changed(false)
			_check_win()


func _check_win() -> void:
	if won or not state.is_won():
		return
	won = true
	_won_timer = WIN_DELAY
	# Light bursts out of the prism like rising bubbles.
	for i in state.hold_map.size():
		if state.hold_map[i] == LevelState.PRISM:
			var p := board.to_global(Vector2(state.cell(i) + state.origin) * Board.CELL + Vector2(Board.TILE, Board.TILE) * 0.5)
			_burst(p)


func _finish_level() -> void:
	Sfx.play("40-finish-40-lines")
	completed[level_node["id"]] = true
	if not _community_level.is_empty():
		_save_progress()
		_go(func(): _show_community())
		return
	map_spots[maps[map_index]["id"]] = [overworld_spot().x, overworld_spot().y]
	_save_progress()
	_go(func(): _show_map(map_index))


func overworld_spot() -> Vector2i:
	return Vector2i(int(level_node["cell"][0]), int(level_node["cell"][1]))


func _act(action: Callable, kind := "walk") -> void:
	var snap := state.snapshot()
	var m0 := Sfx.measure(state)
	if action.call():
		Sfx.after_action(kind, m0, state)
		undo.append(snap)
		board.on_state_changed(true)
		_check_win()


func _unhandled_input(event: InputEvent) -> void:
	if _busy:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	if menu_open:
		_menu_key(k)
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_ESCAPE and not k.echo:
		if screen == Screen.TITLE:
			if settings_panel.visible:
				_close_settings()
				get_viewport().set_input_as_handled()
			return
		if screen == Screen.COMMUNITY:
			_go(func(): _show_title())
			get_viewport().set_input_as_handled()
			return
		_open_menu()
		get_viewport().set_input_as_handled()
		return
	match screen:
		Screen.MAP:
			_map_key(k)
		Screen.LEVEL:
			_level_key(k)


func _dir_of(k: InputEventKey) -> Vector2i:
	match k.keycode:
		KEY_W, KEY_UP:
			return Vector2i.UP
		KEY_S, KEY_DOWN:
			return Vector2i.DOWN
		KEY_A, KEY_LEFT:
			return Vector2i.LEFT
		KEY_D, KEY_RIGHT:
			return Vector2i.RIGHT
	return Vector2i.ZERO


func _map_key(k: InputEventKey) -> void:
	var d := _dir_of(k)
	if d != Vector2i.ZERO:
		if overworld.moving():
			return  # you always finish a road before taking the next one
		Sfx.play("01-move" if overworld.try_step(d) else "04-rotate-180")
		map_spots[maps[map_index]["id"]] = [overworld.player.x, overworld.player.y]
		return
	if k.keycode in [KEY_E, KEY_SPACE, KEY_ENTER] and not k.echo:
		var n := overworld.node_here()
		if n.is_empty():
			return
		var kind := str(n.get("kind", "level"))
		if kind == "start":
			return
		if kind == "end":
			if str(n.get("to", "")) == "":
				return
			Sfx.play("50-menu-pick")
			var to := _map_index_of(str(n["to"]))
			_go(func(): _show_map(to))
		else:
			Sfx.play("50-menu-pick")
			_go(func(): _show_level(n))


func _step(d: Vector2i) -> void:
	var ahead := state.player + d
	var pushing := state.in_bounds(ahead) and state.occupied(state.idx(ahead))
	var snap_player := state.player
	_act(func(): return state.try_move(d), "push" if pushing else "walk")
	if state.player == snap_player:
		Sfx.play("04-rotate-180")


## Is a key for direction d still held down?
static func dir_held(d: Vector2i) -> bool:
	match d:
		Vector2i.UP:
			return Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
		Vector2i.DOWN:
			return Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
		Vector2i.LEFT:
			return Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
		Vector2i.RIGHT:
			return Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	return false


func _level_key(k: InputEventKey) -> void:
	if won:
		return
	var d := _dir_of(k)
	if d != Vector2i.ZERO and state.dead:
		return  # popped: only undo (Z) or restart (R)
	if d != Vector2i.ZERO:
		if k.echo:
			return  # held keys repeat on our own clock (see _process)
		_held_dir = d
		_held_t = 0.0
		_step(d)
		return
	match k.keycode:
		KEY_E, KEY_SPACE:
			if not k.echo and not state.dead and _game_time - _last_interact >= INTERACT_COOLDOWN:
				_last_interact = _game_time
				_act(func():
					state.interact()
					return true, "E")
		KEY_Z, KEY_BACKSPACE, KEY_U:
			if not undo.is_empty():
				state.restore(undo.pop_back())
				Sfx.play("03-rotate-left")
				board.on_state_changed(false)
		KEY_R:
			if not k.echo:
				Sfx.play("41-top-out")
				_go(func(): _show_level(level_node))


# ------------------------------------------------------------------- menu

func _open_menu() -> void:
	var items := [["Resume", func(): _close_menu()]]
	if screen == Screen.LEVEL:
		items.append(["Restart", func():
			Sfx.play("41-top-out")
			_go(func(): _show_level(level_node))])
		if not _community_level.is_empty():
			items.append(["Back to community levels", func():
				Sfx.play("51-forfeit")
				_go(func(): _show_community())])
		else:
			items.append(["Back to the map", func():
				Sfx.play("51-forfeit")
				_go(func(): _show_map(map_index))])
	items.append(["Main menu", func(): _go(func(): _show_title())])
	_set_menu(items, false)


func _set_menu(items: Array, on_title: bool) -> void:
	menu_items = items
	menu_index = 0
	for c in menu_box.get_children():
		menu_box.remove_child(c)
		c.queue_free()
	for it in items:
		var l := Label.new()
		l.text = it[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", UITheme.font())
		l.add_theme_font_size_override("font_size", 32)
		menu_box.add_child(l)
	menu_root.visible = true
	(menu_root.get_child(0) as ColorRect).visible = not on_title
	menu_open = true
	_refresh_menu()


func _close_menu() -> void:
	menu_open = false
	if menu_root:
		menu_root.visible = false


func _refresh_menu() -> void:
	for i in menu_box.get_child_count():
		var l: Label = menu_box.get_child(i)
		var on := i == menu_index
		l.text = ("~  %s  ~" % menu_items[i][0]) if on else str(menu_items[i][0])
		l.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0, 1.0) if on else Color(0.7, 0.76, 0.9, 0.5))


func _menu_key(k: InputEventKey) -> void:
	match k.keycode:
		KEY_W, KEY_UP:
			Sfx.play("50-menu-pick")
			menu_index = (menu_index - 1 + menu_items.size()) % menu_items.size()
			_refresh_menu()
		KEY_S, KEY_DOWN:
			Sfx.play("50-menu-pick")
			menu_index = (menu_index + 1) % menu_items.size()
			_refresh_menu()
		KEY_E, KEY_SPACE, KEY_ENTER:
			if not k.echo:
				Sfx.play("50-menu-pick")
				var cb: Callable = menu_items[menu_index][1]
				if screen != Screen.TITLE:
					_close_menu()
				cb.call()
		KEY_ESCAPE:
			if screen != Screen.TITLE:
				_close_menu()


# --------------------------------------------------------------------- fx

func _build_fx() -> void:
	fx = CanvasLayer.new()
	fx.layer = 10
	add_child(fx)
	var font := UITheme.font()
	bubbles = _make_bubbles()
	fx.add_child(bubbles)

	title_label = Label.new()
	title_label.add_theme_font_override("font", font)
	title_label.add_theme_font_size_override("font_size", 48)
	title_label.add_theme_color_override("font_color", Color(0.93, 0.95, 1.0))
	title_label.add_theme_color_override("font_shadow_color", Color(0.3, 0.45, 0.9, 0.6))
	title_label.add_theme_constant_override("shadow_offset_x", 0)
	title_label.add_theme_constant_override("shadow_offset_y", 4)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title_label.offset_top = 48
	title_label.modulate.a = 0.0
	fx.add_child(title_label)
	subtitle_label = Label.new()
	subtitle_label.add_theme_font_override("font", font)
	subtitle_label.add_theme_font_size_override("font_size", 16)
	subtitle_label.add_theme_color_override("font_color", Color(0.75, 0.82, 1.0))
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	subtitle_label.offset_top = 118
	subtitle_label.modulate.a = 0.0
	fx.add_child(subtitle_label)

	# Title screen: the name, floating gently (the buttons: _build_main_menu).
	title_screen = Control.new()
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(title_screen)
	var name_l := Label.new()
	name_l.text = "PROJECT PRISM"
	name_l.add_theme_font_override("font", font)
	name_l.add_theme_font_size_override("font_size", 96)
	name_l.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	name_l.add_theme_color_override("font_shadow_color", Color(0.45, 0.4, 0.95, 0.55))
	name_l.add_theme_constant_override("shadow_offset_y", 8)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_top = 260
	title_screen.add_child(name_l)
	var tw := create_tween().set_loops()
	tw.tween_property(name_l, "offset_top", 272.0, 2.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(name_l, "offset_top", 260.0, 2.6).set_trans(Tween.TRANS_SINE)

	# Menu: a column of soft words, used by the title screen and by Esc.
	menu_root = Control.new()
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(menu_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.03, 0.1, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 260
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(center)
	menu_box = VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 22)
	center.add_child(menu_box)
	menu_root.visible = false

	transition = ColorRect.new()
	transition.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/dream_transition.gdshader")
	transition.material = mat
	transition.visible = false
	fx.add_child(transition)
	_layout()


func _bubble_texture() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length()
			var a := 0.0
			if d < 7.5 and d > 5.5:
				a = 0.9
			elif d <= 5.5:
				a = 0.18
			if x in [4, 5] and y in [4, 5]:
				a = 1.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Slow bubbles drifting up across the whole screen.
func _make_bubbles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = _bubble_texture()
	p.amount = 28
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(1100, 10)
	p.position = Vector2(960, 1140)
	p.direction = Vector2(0, -1)
	p.spread = 12.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.6
	p.color = Color(0.8, 0.9, 1.0, 0.22)
	return p


## A one-off burst of light bubbles rising from `at` (screen position).
func _burst(at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.texture = _bubble_texture()
	p.one_shot = true
	p.amount = 40
	p.lifetime = 2.2
	p.explosiveness = 0.85
	p.position = at
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.gravity = Vector2(0, -60)
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 260.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.4
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(0.7, 0.8, 1.0, 0.0))
	p.color_ramp = g
	p.hue_variation_min = -1.0
	p.hue_variation_max = 1.0
	fx.add_child(p)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)


# ------------------------------------------------------------- main menu

func _menu_button(text: String, cb: Callable, size: Vector2, font_size: int, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", UITheme.font())
	b.add_theme_font_size_override("font_size", font_size)
	var pad := Vector4(18, 10, 18, 10)
	var base := Color(UITheme.ACCENT, 0.28) if accent else Color(UITheme.RAISED, 0.92)
	var edge := UITheme.ACCENT if accent else UITheme.BORDER
	b.add_theme_stylebox_override("normal", UITheme.box(base, 12, edge, 2, pad))
	b.add_theme_stylebox_override("hover", UITheme.box(base.lightened(0.12), 12, UITheme.ACCENT, 3, pad))
	b.add_theme_stylebox_override("focus", UITheme.box(Color(0, 0, 0, 0), 12, UITheme.TEXT, 3, pad))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(UITheme.ACCENT, 0.45), 12, UITheme.ACCENT, 3, pad))
	b.add_theme_color_override("font_color", UITheme.TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.pressed.connect(func():
		if _busy:
			return
		Sfx.play("50-menu-pick")
		cb.call())
	return b


## The main menu: a big Play button (the campaign maps), then Settings,
## Editor and Community, and Quit.
func _build_main_menu() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 300
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_screen.add_child(center)
	title_buttons = VBoxContainer.new()
	title_buttons.add_theme_constant_override("separation", 18)
	title_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(title_buttons)
	play_button = _menu_button("PLAY", _play, Vector2(560, 120), 56, true)
	title_buttons.add_child(play_button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	title_buttons.add_child(row)
	row.add_child(_menu_button("Settings", _open_settings, Vector2(174, 64), 20))
	row.add_child(_menu_button("Editor", _open_editor, Vector2(174, 64), 20))
	row.add_child(_menu_button("Community", func(): _go(func(): _show_community()), Vector2(174, 64), 20))
	var quit := _menu_button("Quit", func(): get_tree().quit(), Vector2(174, 48), 16)
	quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title_buttons.add_child(quit)
	_build_settings()
	_build_community()


# --------------------------------------------------------------- settings

var _volume_slider: HSlider
var _fullscreen_check: CheckButton


func _panel(parent: Control, width: float) -> VBoxContainer:
	var dim := parent
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", UITheme.box(Color("1f1e26", 0.97), 18, UITheme.BORDER, 2, Vector4(32, 28, 32, 28)))
	c.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	return box


func _text(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", UITheme.font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _build_settings() -> void:
	settings_panel = ColorRect.new()
	(settings_panel as ColorRect).color = Color(0.03, 0.03, 0.08, 0.7)
	settings_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings_panel.visible = false
	settings_panel.theme = UITheme.build()
	fx.add_child(settings_panel)
	var box := _panel(settings_panel, 520)
	var t := _text("Settings", 36, UITheme.TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var vrow := HBoxContainer.new()
	vrow.add_theme_constant_override("separation", 16)
	box.add_child(vrow)
	var vl := _text("Volume", 18, UITheme.MUTED)
	vl.custom_minimum_size.x = 150
	vrow.add_child(vl)
	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0
	_volume_slider.max_value = 100
	_volume_slider.step = 5
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.value_changed.connect(func(v: float):
		_apply_volume(v)
		_save_game_settings())
	vrow.add_child(_volume_slider)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 16)
	box.add_child(frow)
	var fl := _text("Fullscreen", 18, UITheme.MUTED)
	fl.custom_minimum_size.x = 150
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frow.add_child(fl)
	_fullscreen_check = CheckButton.new()
	_fullscreen_check.toggled.connect(func(on: bool):
		_apply_fullscreen(on)
		_save_game_settings())
	frow.add_child(_fullscreen_check)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 16)
	box.add_child(rrow)
	var rl := _text("Rounded corners", 18, UITheme.MUTED)
	rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rrow.add_child(rl)
	var round_check := CheckButton.new()
	round_check.button_pressed = Board.round_corners
	round_check.toggled.connect(func(on: bool):
		Board.save_round_corners(on)
		if board:
			board.queue_redraw())
	rrow.add_child(round_check)
	var back := _menu_button("Back", _close_settings, Vector2(200, 52), 18)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)


func _open_settings() -> void:
	settings_panel.visible = true
	_volume_slider.grab_focus.call_deferred()


func _close_settings() -> void:
	settings_panel.visible = false
	if screen == Screen.TITLE:
		play_button.grab_focus.call_deferred()


func _apply_volume(v: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001) / 100.0))
	AudioServer.set_bus_mute(0, v <= 0.0)


func _apply_fullscreen(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func _load_game_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	var v := float(cfg.get_value("game", "volume", 80.0))
	var full := bool(cfg.get_value("game", "fullscreen", false))
	_volume_slider.set_value_no_signal(v)
	_fullscreen_check.set_pressed_no_signal(full)
	_apply_volume(v)
	if full:
		_apply_fullscreen(true)


## Shares settings.cfg with the editor: only the [game] section is ours.
func _save_game_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "volume", _volume_slider.value)
	cfg.set_value("game", "fullscreen", _fullscreen_check.button_pressed)
	cfg.save(SETTINGS)


# -------------------------------------------------------------- community

func _build_community() -> void:
	community_panel = Control.new()
	community_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	community_panel.visible = false
	community_panel.theme = UITheme.build()
	fx.add_child(community_panel)
	var box := _panel(community_panel, 900)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var t := _text("Community levels", 34, UITheme.TEXT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(_menu_button("Paste level", _paste_community_level, Vector2(170, 48), 16))
	head.add_child(_menu_button("Back", func(): _go(func(): _show_title()), Vector2(120, 48), 16))
	community_note = _text("", 15, UITheme.MUTED)
	community_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(community_note)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	community_list = VBoxContainer.new()
	community_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	community_list.add_theme_constant_override("separation", 10)
	scroll.add_child(community_list)


func _show_community() -> void:
	screen = Screen.COMMUNITY
	_close_menu()
	_clear_world()
	_community_level = {}
	sky.set_preset("dream")
	title_screen.visible = false
	community_panel.visible = true
	_fill_community()


func _fill_community() -> void:
	for c in community_list.get_children():
		c.queue_free()
	var levels := Community.list()
	community_note.text = ("Levels made by players. Make one in the Editor, beat it, then press Publish. "
		+ "Got a level as text? Copy it and press Paste level.")
	if levels.is_empty():
		var none := _text("No community levels yet.", 18, UITheme.FAINT)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		community_list.add_child(none)
		return
	var first: Button = null
	for info in levels:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.RAISED, 0.7), 10, UITheme.BORDER, 1, Vector4(16, 10, 16, 10)))
		community_list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		row.add_child(h)
		var done := completed.has("community:" + str(info["id"]))
		var info_box := VBoxContainer.new()
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info_box)
		info_box.add_child(_text(("✓  " if done else "") + str(info["name"]), 20, UITheme.ACCENT if done else UITheme.TEXT))
		info_box.add_child(_text("by %s   ·   %d × %d   ·   %s" % [info["author"], info["width"], info["height"], info["published"]], 13, UITheme.MUTED))
		var play := _menu_button("Play", func(): _go(func(): _play_community(info)), Vector2(120, 48), 16, true)
		play.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(play)
		if first == null:
			first = play
	if first:
		first.grab_focus.call_deferred()


func _play_community(info: Dictionary) -> void:
	_community_level = info
	_show_level({"id": "community:" + str(info["id"]), "file": info["path"], "number": 0})


func _paste_community_level() -> void:
	var path := Community.import_text(DisplayServer.clipboard_get())
	if path == "":
		community_note.text = "The clipboard doesn't hold a level. Copy a level's JSON text first (the editor's Copy JSON button makes one)."
		return
	_fill_community()
	community_note.text = "Level added from the clipboard."
