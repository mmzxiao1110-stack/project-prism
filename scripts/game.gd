extends Node2D
## TESERRA: the game. A title screen, then maps you walk around (like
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
## first repeat comes after the same 0.2 s: no longer first delay).
const MOVE_REPEAT := 0.2
const TITLE_TIME := 5.0
const WIN_DELAY := 2.4

var screen := Screen.TITLE
var maps: Array = []
var map_index := 0
var best_moves := {}   # "map/level" -> the fewest moves you beat it in
var level_stats := {}  # "map/level" -> {attempts, resets, undos, inputs}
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
var touch: TouchControls      # swipes and buttons on phones and tablets
var force_touch := false      # show the touch controls on a desktop too (for testing)
var title_label: Label
var subtitle_label: Label
var map_name_label: Label     # the map's title, on top while the map is shown
var _title_tween: Tween

var menu_root: Control
var menu_box: VBoxContainer
var menu_items: Array = []     # [label, callable]
var menu_index := 0
var menu_open := false
var _left_level_at := -100000   # ticks when Esc last left a level for the map
const LEAVE_GUARD_MS := 1200
var title_screen: Control
var title_buttons: VBoxContainer   # Play, Editor, Online, Quit, Settings
var play_button: Button
var settings_panel: Control
var community_panel: Control
var community_list: VBoxContainer
var community_note: Label
var _community_level := {}         # the community level being played ({} = a campaign level)
const SETTINGS := "user://settings.cfg"


func _ready() -> void:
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
	_build_map_editor()
	_build_preview_ui()
	get_viewport().size_changed.connect(_layout)
	if not Campaign.edit_return.is_empty():
		# Back from making a map's level in the editor: that map, in edit mode.
		var back: Dictionary = Campaign.edit_return
		Campaign.edit_return = {}
		map_editing = true
		title_screen.visible = false
		map_index = clampi(int(back.get("map", 0)), 0, maps.size() - 1)
		var bm: Dictionary = maps[map_index]
		var bi := Campaign.node_index(bm, str(back.get("node", "")))
		if bi >= 0:
			map_spots[bm["id"]] = bm["nodes"][bi]["slot"]
		previewing = bool(back.get("preview", false))
		_show_map(map_index)
		return
	_show_title()


# ----------------------------------------------------------------- data

func _load_campaign() -> void:
	maps = Campaign.load_maps()


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PROGRESS) != OK:
		return
	for id in cfg.get_value("progress", "completed", []):
		completed[id] = true
	map_index = clampi(int(cfg.get_value("progress", "map", 0)), 0, maxi(0, maps.size() - 1))
	map_spots = cfg.get_value("progress", "spots", {})
	best_moves = cfg.get_value("progress", "best", {})
	level_stats = cfg.get_value("progress", "stats", {})


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "completed", completed.keys())
	cfg.set_value("progress", "best", best_moves)
	cfg.set_value("progress", "stats", level_stats)
	cfg.set_value("progress", "map", map_index)
	cfg.set_value("progress", "spots", map_spots)
	cfg.save(PROGRESS)


func _map_index_of(id: String) -> int:
	for i in maps.size():
		if maps[i]["id"] == id:
			return i
	return 0


# --------------------------------------------------------------- screens

## A level's name fading in doesn't follow you to the next screen.
func _hide_level_title() -> void:
	if _title_tween:
		_title_tween.kill()
	_title_tween = create_tween().set_parallel(true)
	_title_tween.tween_property(title_label, "modulate:a", 0.0, 1.0 / UI_FADE)
	_title_tween.tween_property(subtitle_label, "modulate:a", 0.0, 1.0 / UI_FADE)


func _clear_world() -> void:
	for c in world.get_children():
		c.queue_free()
	board = null
	overworld = null
	state = null
	_menu_board = null
	_map_bg_chunks.clear()
	_menu_state = null


func _show_title() -> void:
	screen = Screen.TITLE
	Music.play(Music.MENU_SONG, true)   # the menu's song, at full speed (no slow down)
	_ov_focus = false   # the zoomed out map opens zoomed out
	_clear_world()
	_hide_level_title()
	_close_menu()
	# Leaving a map you were editing ends edit mode (its bar and panels too).
	if map_editing:
		map_editing = false
		_slot_menu.visible = false
		_pick_panel.visible = false
	_refresh_map_editor()
	sky.set_preset(_map_theme())
	if map_bg:
		_build_menu_board()
	title_screen.visible = true
	community_panel.visible = false
	settings_panel.visible = false
	play_button.grab_focus.call_deferred()


## The background of the map you're on (the menus use it too).
func _map_theme() -> String:
	if maps.is_empty():
		return "dream"
	return str(maps[clampi(map_index, 0, maps.size() - 1)].get("theme", "dream"))


func _play() -> void:
	if maps.is_empty():
		return
	Sfx.play("64-click-low")   # the same click as going back to the menu
	_go(func(): _show_map(map_index))


func _open_editor() -> void:
	_go(func(): get_tree().change_scene_to_file(EDITOR_SCENE))


func _show_map(i: int) -> void:
	screen = Screen.MAP
	if maps.size() > 0:
		Music.play(Music.song_for_map(str(maps[clampi(i, 0, maps.size() - 1)]["id"])), false)   # the map's song, slow
	title_screen.visible = false
	community_panel.visible = false
	_community_level = {}
	_close_menu()
	_clear_world()
	map_index = clampi(i, 0, maps.size() - 1)
	_codes.clear()   # the map may have been edited: number its levels afresh
	var m: Dictionary = maps[map_index]
	sky.set_preset(str(m.get("theme", "dream")))
	Sfx.minor = str(m.get("theme", "")) == "farewell"  # the sad map plays in a minor key
	overworld = Overworld.new()
	overworld.editing = map_editing
	overworld.preview_road = _map_tool in ["solid", "dotted"]
	world.add_child(overworld)
	var spot := Vector2i(-99999, -99999)   # setup falls back to the start
	if map_spots.has(m["id"]):
		var s: Array = map_spots[m["id"]]
		spot = Vector2i(int(s[0]), int(s[1]))
	overworld.setup(m, completed, spot)
	_pv_board = null
	_pv_world = null   # freed with the old screen (before _layout, or it builds one more that's never freed)
	_layout()
	_save_progress()
	_hide_level_title()
	if not map_editing:
		previewing = true      # there's no map to walk: always the level previews
	if previewing:
		_preview_open(false)   # back from a level (or the editor): its preview again
	_refresh_map_editor()


func _show_level(node: Dictionary) -> void:
	# In a level: the map's song at full speed, carrying on from the same point
	# (a community level: the menu's)
	var song := Music.MENU_SONG if str(node.get("id", "")).begins_with("community:") or maps.is_empty() \
		else Music.song_for_map(str(maps[map_index]["id"]))
	Music.play(song, true)
	screen = Screen.LEVEL
	title_screen.visible = false
	community_panel.visible = false
	_close_menu()
	_clear_world()
	level_node = node
	level_data = LevelData.for_play(LevelData.load_file(str(node["file"])))
	Sfx.reset()
	state = LevelState.from_level(level_data, false)
	state.auto_settle = false
	board = Board.new()
	board.add_to_group("level_board")
	_apply_grid(board)
	board.collected = completed.has(str(node.get("key", node["id"])))   # solved before: the prism's outline
	_stat("attempts")   # every start from the beginning (restarts too)
	world.add_child(board)
	board.set_state(state, true)
	undo.clear()
	won = false
	_piston_clock = 0.0
	_layout()
	if not _community_level.is_empty():
		_show_title_text(str(level_data.get("name", "")), "by %s" % str(level_data.get("author", "Unknown")))
	else:
		var code := _level_code(map_index, str(node.get("id", "")))
		_show_title_text(str(level_data.get("name", "")), ("%s  ·  %s" % [code, str(maps[map_index].get("title", ""))]) if code != "" else str(maps[map_index].get("title", "")))


## Phones turn: a tall window lays the game out for portrait (1080 x 1920),
## a wide one for landscape (1920 x 1080).
func _fit_orientation() -> void:
	var win := get_tree().root.size
	var want := Vector2i(1080, 1920) if win.y > win.x else Vector2i(1920, 1080)
	if get_tree().root.content_scale_size != want:
		get_tree().root.content_scale_size = want


func portrait() -> bool:
	return get_viewport_rect().size.y > get_viewport_rect().size.x


func _layout() -> void:
	_fit_orientation()
	var vp := get_viewport_rect().size
	var area := Rect2(Vector2(vp.x * 0.1, vp.y * 0.14), Vector2(vp.x * 0.8, vp.y * 0.76))
	if board:
		# 2 empty cells around the longer side, clear of the touch controls
		board.fit_level(touch.play_rect("level") if touch and touch.mode != "off" else Rect2(Vector2.ZERO, vp))
	if overworld:
		overworld.center_on(vp)
	if previewing and screen == Screen.MAP and overworld and is_instance_valid(_pv_world) and (_pv_tween == null or not _pv_tween.is_running()):
		_preview_build()
		_pv_cam = _pv_center(_pv_node)
		_pv_apply(_pv_cam, _pv_screen_mid(), _pv_rest_zoom())


func _pv_cell_frac() -> Vector2:
	return PV_CELL_TALL if portrait() else PV_CELL_WIDE


func _pv_spacing_frac() -> Vector2:
	return PV_SPACING_TALL if portrait() else PV_SPACING_WIDE


# ------------------------------------------------------------ transitions

## Runs `then` hidden behind the pixel wave (WaveTransition).
func _go(then: Callable) -> void:
	WaveTransition.play(get_tree(), then)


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
	_fade_pv_ui(delta)
	_fade_other_previews(delta)
	_update_arrows(delta)
	_update_status_bar(delta)
	if touch:
		# swipes move, a tap presses E; Undo / Reset in levels, Back at the top left
		var busy := WaveTransition.busy or menu_open or settings_panel.visible
		var phone := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or force_touch
		if busy or not phone or screen == Screen.TITLE or screen == Screen.COMMUNITY:
			touch.mode = "off"
		elif screen == Screen.LEVEL:
			touch.mode = "level"
		else:
			touch.mode = "map"
	_menu_process(delta)
	_map_bg_process(delta)
	_fade_sky(delta)
	_keep_stats_sharp()
	_place_counter()
	if _pv_ui:
		_preview_ui_refresh()
	if map_name_label:
		map_name_label.visible = screen == Screen.MAP and not maps.is_empty() and not previewing
		if map_name_label.visible:
			map_name_label.text = str(maps[map_index].get("title", "")).to_upper()
			map_name_label.offset_top = 156 if map_editing else 128
	if screen != Screen.LEVEL or state == null:
		return
	if won:
		_won_timer -= delta
		if _won_timer <= 0.0 and not WaveTransition.busy:
			_finish_level()
		return
	if menu_open:
		_held_dir = Vector2i.ZERO
		return
	if _held_dir != Vector2i.ZERO:
		if not dir_held(_held_dir) or state.dead or WaveTransition.busy:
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


# ---------------------------------------------------------- menu backdrop

const MENU_CELL_PX := 80.0     # a cell of the menu's board, on screen
const MENU_PRESS := 2.0        # seconds between its E presses
const MENU_FILL := 0.9         # how full the screen's edges are of blocks
const MENU_W := 460.0          # the main menu's buttons: their full width
var _menu_board: Board
var _menu_state: LevelState
var _menu_press := 0.0
var _menu_tick := 0.0
var _menu_cells: Array = []    # the cells the menu draws from (levels you have cleared)


## The main menu's backdrop: a board filling the screen, scattered with
## blocks taken from the campaign's own levels (and the cat), that presses E
## every couple of seconds, its pistons and belts running as in a level.
func _build_menu_board() -> void:
	var vp := get_viewport_rect().size
	var w := int(ceil(vp.x / MENU_CELL_PX)) + 1
	var h := int(ceil(vp.y / MENU_CELL_PX)) + 1
	var lvl := _menu_level(w, h)
	_menu_state = LevelState.from_level(lvl, false)
	_menu_state.auto_settle = false
	_menu_board = Board.new()
	_menu_board.show_grid = false
	_menu_board.glass = false
	_menu_board.outline = false
	world.add_child(_menu_board)
	_menu_board.set_state(_menu_state, true)
	var sc := MENU_CELL_PX / Board.CELL
	_menu_board.scale = Vector2(sc, sc)
	_menu_board.position = (vp - _menu_board.pixel_size() * sc) * 0.5
	_menu_board.modulate = Color(1, 1, 1, 0.75)   # under the menu: a touch quieter
	_menu_press = 0.0
	_menu_tick = 0.0


## A w x h level of random cells from the levels you've cleared (the very
## first level's before that), no prisms: the cat left of the menu, where it shows.
func _menu_level(w: int, h: int) -> Dictionary:
	_menu_cells = []
	var files := []
	for m in maps:
		for n in m.get("nodes", []):
			if str(n.get("file", "")) != "" and completed.has("%s/%s" % [m["id"], n["id"]]):
				files.append(str(n["file"]))
	if files.is_empty():
		files = _first_level_files(0)
	for c in _level_cells(files):
		if c[1] != LevelState.PRISM:
			_menu_cells.append(c)
	var lvl := LevelData.create(w, h, 2)
	lvl["name"] = "Menu"
	var cat := Vector2i(w / 5, h / 2 + 1)
	lvl["players"] = [[cat.x, cat.y]]
	if _menu_cells.is_empty():
		return lvl
	for y in h:
		for x in w:
			if Vector2i(x, y) == cat or randf() > MENU_FILL * _menu_edge(x, y, w, h):
				continue
			var c: Array = _menu_cells.pick_random()
			for k in 4:
				lvl[["blocks", "holds", "pistons", "floor"][k]][y][x] = c[k]
	return lvl


## How likely a block is at cell (x, y) of the menu's w x h board: thick at
## the screen's edges, bleeding in mainly from the left and right, and none
## in the middle where the title and buttons are.
func _menu_edge(x: int, y: int, w: int, h: int) -> float:
	var dx := absf((x + 0.5) / w - 0.5) * 2.0   # 0 in the middle, 1 at the left/right edge
	var dy := absf((y + 0.5) / h - 0.5) * 2.0
	var side := smoothstep(0.3, 0.9, dx + randf_range(-0.12, 0.12))
	var top := smoothstep(0.7, 1.0, dy + randf_range(-0.08, 0.08)) * 0.55
	return maxf(side, top)


func _menu_process(delta: float) -> void:
	if screen != Screen.TITLE or _menu_state == null or not is_instance_valid(_menu_board):
		return
	_menu_press += delta
	if _menu_press >= MENU_PRESS:
		_menu_press -= MENU_PRESS
		_menu_state.interact()
		_menu_board.on_state_changed(true)
	_menu_tick += delta
	while _menu_tick >= PISTON_TICK:
		_menu_tick -= PISTON_TICK
		if _menu_state.step_round():
			_menu_board.on_state_changed(false)


# ---------------------------------------------------------- map backdrop

const MAP_BG_PX := 80.0      # a cell of the map's block backdrop, in _pv_world
const MAP_BG_GAP := 2        # empty cells kept around every level
const MAP_BG_FILL := 0.5     # how full the map's backdrop is, between its gaps and cracks
const MAP_BG_CRACK := 0.07   # how wide its cracks are (a band of the noise around 0)
const MAP_BG_HOLE := -0.3    # where the noise is lower than this, an empty patch
const MAP_BG_ALPHA := 0.55   # how strong the backdrop's blocks show
const MAP_BG_CALM := 5       # no pistons, belts or teleports this close to a level
var map_bg := true           # the B toggle: generated blocks behind the menu and the maps
const MAP_BG_CHUNK := Vector2i(16, 10)   # cells per backdrop chunk
var _map_bg_chunks: Array[Board] = []    # the backdrop, in chunks: only the ones on screen run
var _map_bg_tick := 0.0
var _map_bg_press := 0.0
var bg_on_keys := false      # setting: the map's blocks press E with your WASD / E presses, not every 2 s
var _map_bg_key := false     # a key was pressed: press the blocks this frame


## A map's backdrop: one big board behind its levels, scattered with the
## blocks of that map's levels (see _map_bg_cells), kept clear of every
## level. It presses E every MENU_PRESS seconds, or with your key presses
## ("Blocks on keys" in Settings). It's cut into
## chunks, each its own small board, and only those on screen are run and drawn.
func _build_map_bg() -> void:
	for c in _map_bg_chunks:
		if is_instance_valid(c):
			c.queue_free()
	_map_bg_chunks.clear()
	if not map_bg or not is_instance_valid(_pv_world):
		return
	var cells := _map_bg_cells()
	var nanos := _map_brings_nanos()
	if cells.is_empty() and not nanos:
		return
	# where the levels (and their stats) are, in _pv_world
	var keep: Array[Rect2] = []
	var span := Rect2()
	for i in _pv_items:
		var it = _pv_items[i]
		if not is_instance_valid(it):
			continue
		var r := Rect2()
		if it is Board:
			var b := it as Board
			r = Rect2(b.position, b.pixel_size() * b.scale.x)
			r.size.y += 150.0   # its bar and stats
		elif it is MapGate:
			r = Rect2((it as MapGate).position, (it as MapGate).size)
		elif it is Control:
			r = Rect2((it as Control).position, (it as Control).size)
		keep.append(r)
		span = r if span.size == Vector2.ZERO else span.merge(r)
	# ...and the gaps between levels joined by a road, where the arrows go
	var rects := {}
	for i in _pv_items:
		var it = _pv_items[i]
		if is_instance_valid(it):
			rects[i] = _pv_local_rect(it)
	for i in rects:
		for j in overworld.linked(i):
			if j > i and rects.has(j):
				var a: Rect2 = rects[i]
				var b: Rect2 = rects[j]
				var gap := a.merge(b)
				if absf(a.get_center().y - b.get_center().y) < 1.0:   # side by side: just the band between them
					gap = Rect2(Vector2(minf(a.end.x, b.end.x), maxf(a.position.y, b.position.y)),
						Vector2(absf(maxf(a.position.x, b.position.x) - minf(a.end.x, b.end.x)), minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)))
				elif absf(a.get_center().x - b.get_center().x) < 1.0:   # one above the other
					gap = Rect2(Vector2(maxf(a.position.x, b.position.x), minf(a.end.y, b.end.y)),
						Vector2(minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x), absf(maxf(a.position.y, b.position.y) - minf(a.end.y, b.end.y))))
				keep.append(gap)
	var vp := get_viewport_rect().size
	span = span.grow_individual(vp.x * 0.5, vp.y * 0.5, vp.x * 0.5, vp.y * 0.5)
	var w := mini(int(ceil(span.size.x / MAP_BG_PX)), 160)
	var h := mini(int(ceil(span.size.y / MAP_BG_PX)), 100)
	var lvl := LevelData.create(w, h, 2)
	lvl["name"] = "Map backdrop"
	lvl["players"] = []
	# Gaps and cracks: thin winding cracks where one noise crosses 0, and
	# empty patches where another dips low.
	var crack := FastNoiseLite.new()
	crack.seed = randi()
	crack.frequency = 0.06
	crack.fractal_octaves = 2
	var holes := FastNoiseLite.new()
	holes.seed = randi()
	holes.frequency = 0.09
	for y in h:
		for x in w:
			if randf() > MAP_BG_FILL:
				continue
			if absf(crack.get_noise_2d(x, y)) < MAP_BG_CRACK or holes.get_noise_2d(x, y) < MAP_BG_HOLE:
				continue
			var at := span.position + Vector2(x + 0.5, y + 0.5) * MAP_BG_PX
			var near := INF
			for r in keep:
				var dx := maxf(maxf(r.position.x - at.x, at.x - r.end.x), 0.0)
				var dy := maxf(maxf(r.position.y - at.y, at.y - r.end.y), 0.0)
				near = minf(near, maxf(dx, dy) / MAP_BG_PX)
			if near < MAP_BG_GAP + 0.5:
				continue
			# Nanos (the little extra cats) where this map's levels have them
			if nanos and (cells.is_empty() or randf() < 0.12):
				if randf() < 0.45:
					lvl["players"].append([x, y])
				continue
			var c: Array = cells.pick_random()
			if near < MAP_BG_CALM and (c[2] != -1 or c[3] != -1 or c[0] == LevelState.TELEPORT):
				continue
			for k in 4:
				lvl[LevelData.LAYERS[k]][y][x] = c[k]
	var sc := MAP_BG_PX / Board.CELL
	for cy in range(0, h, MAP_BG_CHUNK.y):
		for cx in range(0, w, MAP_BG_CHUNK.x):
			var part := LevelData.cropped(lvl, cx, cy, mini(MAP_BG_CHUNK.x, w - cx), mini(MAP_BG_CHUNK.y, h - cy))
			part["origin"] = [0, 0]
			if LevelData.content_rect(part).is_empty() and LevelData.players_of(part).is_empty():
				continue   # nothing in it
			var st := LevelState.from_level(part, false)
			st.auto_settle = false
			var b := Board.new()
			b.show_grid = false
			b.glass = false
			b.outline = false
			_pv_world.add_child(b)
			_pv_world.move_child(b, 0)   # under the levels
			b.set_state(st, true)
			b.scale = Vector2(sc, sc)
			b.position = span.position + Vector2(cx, cy) * MAP_BG_PX
			b.modulate = Color(1, 1, 1, 0.0 if _on_gate_page() else MAP_BG_ALPHA)
			b.visible = false
			b.set_process(false)
			_map_bg_chunks.append(b)
	_map_bg_tick = 0.0
	_map_bg_press = 0.0


## A map item's rect in _pv_world (a board with its bar and stats under it).
func _pv_local_rect(it) -> Rect2:
	if it is Board:
		var b := it as Board
		var r := Rect2(b.position, b.pixel_size() * b.scale.x)
		r.size.y += 150.0
		return r
	if it is MapGate:
		return Rect2((it as MapGate).position, (it as MapGate).size)
	if it is Control:
		return Rect2((it as Control).position, (it as Control).size)
	return Rect2()


## The cells for map map_index's backdrop: every block, hold, piston and
## belt in that map's levels (no prisms).
func _map_bg_cells() -> Array:
	var files := []
	for n in maps[map_index].get("nodes", []):
		if str(n.get("file", "")) != "":
			files.append(str(n["file"]))
	var out := []
	for c in _level_cells(files):
		if c[1] == LevelState.PRISM:
			c[1] = -1
		if c[0] != -1 or c[1] != -1 or c[2] != -1 or c[3] != -1:
			out.append(c)
	return out


## Whether any of map map_index's levels has more than one cat (Nanos).
func _map_brings_nanos() -> bool:
	for n in maps[map_index].get("nodes", []):
		if str(n.get("file", "")) != "" and LevelData.players_of(LevelData.load_file(str(n["file"]))).size() > 1:
			return true
	return false


## Map mi's first level's file (as a list).
func _first_level_files(mi: int) -> Array:
	for n in maps[mi].get("nodes", []):
		if str(n.get("file", "")) != "" and str(n.get("kind", "")) not in ["start", "end"]:
			return [str(n["file"])]
	return []


## Every [block, hold, piston, floor] cell with something in it, of these level files.
func _level_cells(files: Array) -> Array:
	var out := []
	for f in files:
		var l := LevelData.load_file(f)
		for y in int(l.get("height", 0)):
			for x in int(l.get("width", 0)):
				var c := []
				for layer in LevelData.LAYERS:
					var mat: Array = l.get(layer, [])
					c.append(int(mat[y][x]) if y < mat.size() and x < (mat[y] as Array).size() else -1)
				if c[0] != -1 or c[1] != -1 or c[2] != -1 or c[3] != -1:
					out.append(c)
	return out


func _map_bg_process(delta: float) -> void:
	if _map_bg_chunks.is_empty():
		return
	var on_map := screen == Screen.MAP and is_instance_valid(_pv_world)
	var gate := _on_gate_page()   # no blocks on a map's start / end page
	# what of _pv_world is on screen (and a chunk around it)
	var view := Rect2()
	if on_map:
		var inv := _pv_world.get_global_transform().affine_inverse()
		view = inv * get_viewport_rect()
		view = view.grow(MAP_BG_PX * 4.0)
	var chunk_px := Vector2(MAP_BG_CHUNK) * MAP_BG_PX
	var live: Array[Board] = []
	for b in _map_bg_chunks:
		if not is_instance_valid(b):
			continue
		b.modulate.a = move_toward(b.modulate.a, 0.0 if gate else MAP_BG_ALPHA, delta * 2.0)
		var on := on_map and b.modulate.a > 0.001 and view.intersects(Rect2(b.position, chunk_px))
		if b.visible != on:
			b.visible = on
			b.set_process(on)
		if on:
			live.append(b)
	if live.is_empty():
		_map_bg_key = false
		return
	var press := false
	if bg_on_keys:
		press = _map_bg_key
	else:
		_map_bg_press += delta
		press = _map_bg_press >= MENU_PRESS
		if press:
			_map_bg_press -= MENU_PRESS
	_map_bg_key = false
	_map_bg_tick += delta
	var ticks := 0
	while _map_bg_tick >= PISTON_TICK:
		_map_bg_tick -= PISTON_TICK
		ticks += 1
	for b in live:
		if press:
			b.state.interact()
			b.on_state_changed(true)
		for t in mini(ticks, 2):
			if b.state.step_round():
				b.on_state_changed(false)


func _check_win() -> void:
	if won or not state.is_won():
		return
	won = true
	_won_timer = WIN_DELAY
	board.go_nova()   # the prism goes supernova (Board._draw_nova)


func _finish_level() -> void:
	var key := str(level_node.get("key", level_node["id"]))
	completed[key] = true
	var moves := undo.size()   # one undo step per input that did something
	if not best_moves.has(key) or moves < int(best_moves[key]):
		best_moves[key] = moves
	if not _community_level.is_empty():
		_save_progress()
		_go(func(): _show_community())
		return
	map_spots[maps[map_index]["id"]] = [overworld_spot().x, overworld_spot().y]
	_save_progress()
	if previewing:
		_zoom_out_of_level()   # played from its preview: zoom back out to it
		return
	_go(func(): _show_map(map_index))


func overworld_spot() -> Vector2i:
	return Vector2i(int(level_node["slot"][0]), int(level_node["slot"][1]))


func _act(action: Callable, kind := "walk") -> void:
	_stat("inputs")   # every move and E, whether it did anything or not
	var snap := state.snapshot()
	var m0 := Sfx.measure(state)
	if action.call():
		Sfx.after_action(kind, m0, state)
		undo.append(snap)
		board.on_state_changed(true)
		_check_win()


func _unhandled_input(event: InputEvent) -> void:
	if WaveTransition.busy:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	if menu_open:
		_menu_key(k)
		get_viewport().set_input_as_handled()
		return
	# B: the generated blocks on / off, on every screen (not while typing in a box)
	var typing := get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit
	if k.keycode == KEY_B and not k.echo and not typing:
		_toggle_sky()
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
		# In a level, Esc goes back to the map (zooming back out to the level's
		# preview); on the map, to the main menu.
		if screen == Screen.LEVEL and won:
			get_viewport().set_input_as_handled()
			return   # won: on its way back already
		if screen == Screen.MAP and overview and _ov_focus and previewing:
			_ov_focus = false
			Sfx.play("05-hold")
			_ov_settle(OV_TIME)
			get_viewport().set_input_as_handled()
			return
		# Leaving a level: a second Esc right after it (a double tap, or one
		# touch firing the Back button twice) must not go on to the main menu.
		if screen == Screen.MAP and Time.get_ticks_msec() - _left_level_at < LEAVE_GUARD_MS:
			get_viewport().set_input_as_handled()
			return
		Sfx.play("64-click-low")
		if screen == Screen.LEVEL:
			_left_level_at = Time.get_ticks_msec()
			if not _community_level.is_empty():
				_go(func(): _show_community())
			elif previewing and board != null:
				map_spots[maps[map_index]["id"]] = [overworld_spot().x, overworld_spot().y]
				_zoom_out_of_level()
			else:
				_go(func(): _show_map(map_index))
		else:
			_go(func(): _show_title())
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
	if previewing:
		_preview_key(k)
		return
	# Here only while editing the map's layout.
	if k.keycode == KEY_F and not k.echo and not _map_title.has_focus():
		_preview_open(true)
		return
	if k.keycode == KEY_TAB and not k.echo:
		_set_map_editing(not map_editing)
		if not map_editing:
			_preview_open(true)
		return
	if map_editing:
		return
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
		var kind := str(n.get("kind", "main"))
		if kind in ["start", "end"]:
			_through_gate(kind)
		elif str(n.get("file", "")) != "":
			Sfx.play("50-menu-pick")
			var node: Dictionary = n.duplicate()
			node["key"] = "%s/%s" % [maps[map_index]["id"], n["id"]]
			_go(func(): _show_level(node))


func _step(d: Vector2i) -> void:
	var pushing := false
	for c in state.players:
		var ahead: Vector2i = c + d
		if state.in_bounds(ahead) and state.occupied(state.idx(ahead)):
			pushing = true
	var before := state.players.duplicate()
	_act(func(): return state.try_move(d), "push" if pushing else "walk")
	if state.players == before:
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
				_stat("undos")
				state.restore(undo.pop_back())
				Sfx.play("03-rotate-left")
				board.on_state_changed(false)
		KEY_R:
			if not k.echo:
				_restart()


## Restart the level (R or the menu): counts as a reset (and, as it starts
## again, an attempt).
func _restart() -> void:
	_stat("resets")
	Sfx.play("41-top-out")
	_go(func(): _show_level(level_node))


## Adds one to the current level's count `what` (saved with your progress).
func _stat(what: String) -> void:
	if level_node.is_empty():
		return
	var key := str(level_node.get("key", level_node.get("id", "")))
	var st: Dictionary = level_stats.get(key, {})
	st[what] = int(st.get(what, 0)) + 1
	level_stats[key] = st


# ------------------------------------------------------------------- menu

func _open_menu() -> void:
	var items := [["Resume", func(): _close_menu()]]
	if screen == Screen.LEVEL:
		items.append(["Restart", func(): _restart()])
		if not _community_level.is_empty():
			items.append(["Back to online levels", func():
				Sfx.play("64-click-low")
				_go(func(): _show_community())])
		else:
			items.append(["Back to the map", func():
				Sfx.play("64-click-low")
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
			Sfx.play("60-click")
			menu_index = (menu_index - 1 + menu_items.size()) % menu_items.size()
			_refresh_menu()
		KEY_S, KEY_DOWN:
			Sfx.play("60-click")
			menu_index = (menu_index + 1) % menu_items.size()
			_refresh_menu()
		KEY_E, KEY_SPACE, KEY_ENTER:
			if not k.echo:
				if menu_items[menu_index][1] != Callable(self, "_play"):   # (Play clicks for itself)
					Sfx.play("60-click")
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
	map_name_label = title_label.duplicate()
	map_name_label.modulate.a = 1.0
	map_name_label.visible = false
	fx.add_child(map_name_label)
	subtitle_label = Label.new()
	subtitle_label.add_theme_font_override("font", font)
	subtitle_label.add_theme_font_size_override("font_size", 16)
	subtitle_label.add_theme_color_override("font_color", Color(0.75, 0.82, 1.0))
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	subtitle_label.offset_top = 118
	subtitle_label.modulate.a = 0.0
	fx.add_child(subtitle_label)

	# Title screen: the name, standing still (the buttons: _build_main_menu).
	title_screen = Control.new()
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(title_screen)
	var name_l := Label.new()
	name_l.text = "TESERRA"
	name_l.add_theme_font_override("font", font)
	name_l.add_theme_font_size_override("font_size", 150)
	name_l.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_top = 190
	title_screen.add_child(name_l)
	var ver_l := Label.new()   # the version, under the title
	ver_l.text = "BETA  v%s" % str(ProjectSettings.get_setting("application/config/version", "0.1"))
	ver_l.add_theme_font_override("font", font)
	ver_l.add_theme_font_size_override("font_size", 24)
	ver_l.add_theme_color_override("font_color", Color("8c8c99"))
	ver_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	ver_l.offset_top = 372
	title_screen.add_child(ver_l)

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

	_layout()


# ------------------------------------------------------------- main menu

func _menu_button(text: String, cb: Callable, size: Vector2, font_size: int, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", UITheme.font())
	b.add_theme_font_size_override("font_size", font_size)
	# Grey buttons in the blocks' tile pattern (like the power block).
	b.add_theme_stylebox_override("normal", UITheme.grey_tile("normal"))
	b.add_theme_stylebox_override("hover", UITheme.grey_tile("hover"))
	b.add_theme_stylebox_override("focus", UITheme.grey_tile("hover"))
	b.add_theme_stylebox_override("pressed", UITheme.grey_tile("pressed"))
	b.add_theme_stylebox_override("disabled", UITheme.grey_tile("pressed"))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.add_theme_color_override("font_shadow_color", Color(0.2, 0.2, 0.24, 0.8))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 2)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.pressed.connect(func():
		if WaveTransition.busy:
			return
		cb.call()
		if not WaveTransition.busy:   # (a screen change clicks for itself)
			Sfx.play("60-click"))     # a menu click
	return b


## Play is drawn as the lit power block: the same 12x12 pixel design as the
## block (and as the grey buttons), at the grey buttons' pixel size.
func _style_as_lit_power(b: Button) -> void:
	var pad := Vector4(18, 10, 18, 10)
	var lit := UITheme.tile_box(Color8(186, 166, 120), Color8(255, 248, 226), Color8(240, 228, 196), Color8(255, 255, 244), Color8(255, 255, 255), 4, pad)
	var down := UITheme.tile_box(Color8(160, 140, 98), Color8(232, 222, 192), Color8(214, 200, 164), Color8(240, 236, 214), Color8(248, 246, 232), 4, pad)
	for st in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(st, lit)
	b.add_theme_stylebox_override("pressed", down)
	var ink := Color8(122, 100, 60)   # the block's own tan
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.6))


## The main menu: a big Play button (the campaign maps), Editor and Online
## below it, and Quit and Settings at the bottom.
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
	play_button = _menu_button("PLAY", _play, Vector2(MENU_W, 112), 64, true)
	_style_as_lit_power(play_button)
	title_buttons.add_child(play_button)
	# Editor and Online share the next row; Quit and Settings the bottom one.
	var half := Vector2((MENU_W - 18) / 2.0, 72)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	title_buttons.add_child(row)
	row.add_child(_menu_button("Editor", _open_editor, half, 22))
	# Online levels aren't ready: a dead button saying so.
	var online := _menu_button("Online\ncoming soon", func(): pass, half, 16)
	online.disabled = true
	online.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN
	row.add_child(online)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 18)
	title_buttons.add_child(bottom)
	bottom.add_child(_menu_button("Quit", func(): get_tree().quit(), Vector2(half.x, 56), 18))
	bottom.add_child(_menu_button("Settings", _open_settings, Vector2(half.x, 56), 18))
	_build_settings()
	_build_community()


# --------------------------------------------------------------- settings

var _volume_slider: HSlider
var _sfx_slider: HSlider
var _music_slider: HSlider
var _fullscreen_check: CheckButton
var _hide_previews_check: CheckButton
var _bg_keys_check: CheckButton
var _no_blur_check: CheckButton
var no_blur := false   # setting: no edge blur on the map
var _no_grid_check: CheckButton
var no_grid := false   # setting: no grid under the levels (and their map previews)
var _dark_check: CheckButton
var dark_previews := false   # setting: the levels around the one you're on, darker
const DARK_PV := 0.45        # how bright the darkened previews are
var _overview_check: CheckButton
var _screen_corners_check: CheckButton
var screen_corners := true   # setting: the corner lines in the screen's corners
var _board_corners_check: CheckButton
var board_corners := true    # setting: the corner lines around the level you're on
var overview := false  # setting: the map zoomed out to 3 x 3 levels (see _ov_focus)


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
	var box := _panel(settings_panel, 860)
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
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 16)
	box.add_child(srow)
	var sl := _text("SFX", 18, UITheme.MUTED)
	sl.custom_minimum_size.x = 150
	srow.add_child(sl)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0
	_sfx_slider.max_value = 100
	_sfx_slider.step = 5
	_sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sfx_slider.value_changed.connect(func(v: float):
		_apply_sfx_volume(v)
		Sfx.play("60-click")   # hear how loud
		_save_game_settings())
	srow.add_child(_sfx_slider)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 16)
	box.add_child(mrow)
	var ml := _text("Music", 18, UITheme.MUTED)
	ml.custom_minimum_size.x = 150
	mrow.add_child(ml)
	_music_slider = HSlider.new()
	_music_slider.min_value = 0
	_music_slider.max_value = 100
	_music_slider.step = 5
	_music_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_music_slider.value_changed.connect(func(v: float):
		_apply_music_volume(v)
		_save_game_settings())
	mrow.add_child(_music_slider)
	# the switches: two columns
	var tg := GridContainer.new()
	tg.columns = 2
	tg.add_theme_constant_override("h_separation", 56)
	tg.add_theme_constant_override("v_separation", 18)
	box.add_child(tg)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 16)
	frow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tg.add_child(frow)
	var fl := _text("Fullscreen", 18, UITheme.MUTED)
	fl.custom_minimum_size.x = 150
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frow.add_child(fl)
	_fullscreen_check = CheckButton.new()
	_fullscreen_check.toggled.connect(func(on: bool):
		_apply_fullscreen(on)
		_save_game_settings())
	frow.add_child(_fullscreen_check)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 16)
	hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tg.add_child(hrow)
	var hl := _text("Hide previews", 18, UITheme.MUTED)
	hl.custom_minimum_size.x = 150
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hl)
	_hide_previews_check = CheckButton.new()
	_hide_previews_check.tooltip_text = "On the map, show only the level you're on"
	_hide_previews_check.toggled.connect(func(on: bool):
		hide_previews = on
		_save_game_settings())
	hrow.add_child(_hide_previews_check)
	var krow := HBoxContainer.new()
	krow.add_theme_constant_override("separation", 16)
	krow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tg.add_child(krow)
	var kl := _text("Blocks on keys", 18, UITheme.MUTED)
	kl.custom_minimum_size.x = 150
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	krow.add_child(kl)
	_bg_keys_check = CheckButton.new()
	_bg_keys_check.tooltip_text = "On: the map's blocks press E with your key presses. Off: every 2 seconds"
	_bg_keys_check.toggled.connect(func(on: bool):
		bg_on_keys = on
		_save_game_settings())
	krow.add_child(_bg_keys_check)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 16)
	nrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tg.add_child(nrow)
	var nl := _text("No blur", 18, UITheme.MUTED)
	nl.custom_minimum_size.x = 150
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nrow.add_child(nl)
	_no_blur_check = CheckButton.new()
	_no_blur_check.tooltip_text = "Turn off the blur around the edges of the map"
	_no_blur_check.toggled.connect(func(on: bool):
		no_blur = on
		_apply_pv_fx()
		_save_game_settings())
	nrow.add_child(_no_blur_check)
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 16)
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tg.add_child(grow)
	var gl := _text("No grid", 18, UITheme.MUTED)
	gl.custom_minimum_size.x = 150
	gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grow.add_child(gl)
	_no_grid_check = CheckButton.new()
	_no_grid_check.tooltip_text = "Hide the grid under the levels: the blocks sit on the glass panel"
	_no_grid_check.toggled.connect(func(on: bool):
		no_grid = on
		_refresh_grids()
		_save_game_settings())
	grow.add_child(_no_grid_check)
	_dark_check = _setting_row(tg, "Dark previews", "Darken the levels around the one you're on, on the map", func(on: bool):
		dark_previews = on)
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 16)
	orow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tg.add_child(orow)
	var ol := _text("Zoomed out map", 18, UITheme.MUTED)
	ol.custom_minimum_size.x = 150
	ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orow.add_child(ol)
	_overview_check = CheckButton.new()
	_overview_check.tooltip_text = "See 9 levels at once on the map. E zooms in on one, E again plays it"
	_overview_check.toggled.connect(func(on: bool):
		overview = on
		_ov_focus = false
		_ov_settle(OV_TIME)
		_save_game_settings())
	orow.add_child(_overview_check)
	_screen_corners_check = _setting_row(tg, "Screen corners", "The corner lines in the screen's corners, on the map", func(on: bool):
		screen_corners = on)
	_board_corners_check = _setting_row(tg, "Grid corners", "The corner lines around the level you're on, on the map", func(on: bool):
		board_corners = on)
	var back := _menu_button("Back", _close_settings, Vector2(200, 52), 18)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(back)
	_click_switches(box)


## Every switch in the Settings clicks: higher switching on, lower switching off.
func _click_switches(n: Node) -> void:
	for c in n.get_children():
		if c is CheckButton:
			(c as CheckButton).toggled.connect(func(on: bool): Sfx.play("60-click" if on else "64-click-low"))
		_click_switches(c)


## A level's board: the grid, or (with No grid on) the frosted glass panel alone.
func _apply_grid(b: Board) -> void:
	b.show_grid = not no_grid
	if b.state != null:
		b._update_glass()
		b.queue_redraw()


## A Settings row: a label and a switch (saved with the settings on change).
func _setting_row(box: Container, label: String, tip: String, on_toggle: Callable) -> CheckButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(row)
	var l := _text(label, 18, UITheme.MUTED)
	l.custom_minimum_size.x = 150
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var c := CheckButton.new()
	c.tooltip_text = tip
	c.toggled.connect(func(on: bool):
		on_toggle.call(on)
		_save_game_settings())
	row.add_child(c)
	return c


## The No grid switch: the level being played and every map preview follow it.
func _refresh_grids() -> void:
	if not is_inside_tree():
		return
	for b in get_tree().get_nodes_in_group("level_board"):
		_apply_grid(b)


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


## The sound effects alone (the Volume slider is everything).
## The music alone.
func _apply_music_volume(v: float) -> void:
	var i := Music.make_bus()
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001) / 100.0))
	AudioServer.set_bus_mute(i, v <= 0.0)


func _apply_sfx_volume(v: float) -> void:
	var i := Sfx.make_bus()
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001) / 100.0))
	AudioServer.set_bus_mute(i, v <= 0.0)


func _apply_fullscreen(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func _load_game_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	var v := float(cfg.get_value("game", "volume", 80.0))
	var full := bool(cfg.get_value("game", "fullscreen", false))
	PixelSky.plain = true   # the colourful sky shows only on a map's start and end pages
	sky.flat = 1.0   # no fade on starting up
	_volume_slider.set_value_no_signal(v)
	var sv := float(cfg.get_value("game", "sfx_volume", 100.0))
	_sfx_slider.set_value_no_signal(sv)
	_apply_sfx_volume(sv)
	var mv := float(cfg.get_value("game", "music_volume", 100.0))
	_music_slider.set_value_no_signal(mv)
	_apply_music_volume(mv)
	_fullscreen_check.set_pressed_no_signal(full)
	_apply_map_blur(true, false)
	hide_previews = bool(cfg.get_value("game", "hide_previews", false))
	_hide_previews_check.set_pressed_no_signal(hide_previews)
	bg_on_keys = bool(cfg.get_value("game", "bg_on_keys", false))
	_bg_keys_check.set_pressed_no_signal(bg_on_keys)
	no_blur = bool(cfg.get_value("game", "no_blur", false))
	_no_blur_check.set_pressed_no_signal(no_blur)
	no_grid = bool(cfg.get_value("game", "no_grid", false))
	_no_grid_check.set_pressed_no_signal(no_grid)
	dark_previews = bool(cfg.get_value("game", "dark_previews", false))
	_dark_check.set_pressed_no_signal(dark_previews)
	_refresh_grids()
	screen_corners = bool(cfg.get_value("game", "screen_corners", true))
	_screen_corners_check.set_pressed_no_signal(screen_corners)
	board_corners = bool(cfg.get_value("game", "board_corners", true))
	_board_corners_check.set_pressed_no_signal(board_corners)
	overview = bool(cfg.get_value("game", "overview", false))
	_overview_check.set_pressed_no_signal(overview)
	_refresh_grids()
	_apply_pv_fx()
	map_bg = bool(cfg.get_value("game", "map_bg", true))
	_apply_volume(v)
	if full:
		_apply_fullscreen(true)


## The blocks toggle (B, or its button on every screen): the generated
## blocks behind the menu and the maps, on or off.
func _toggle_sky() -> void:
	map_bg = not map_bg
	_save_game_settings()
	if screen == Screen.TITLE:
		if is_instance_valid(_menu_board):
			_menu_board.queue_free()
		_menu_board = null
		_menu_state = null
		if map_bg:
			_build_menu_board()
	elif screen == Screen.MAP and previewing and is_instance_valid(_pv_world):
		_build_map_bg()


## On a map's start or end page (no blocks there: the backdrop and the
## other levels fade away).
func _on_gate_page() -> bool:
	if screen != Screen.MAP or not previewing or overworld == null or maps.size() <= map_index or _pv_node < 0:
		return false
	var nodes: Array = maps[map_index]["nodes"]
	return _pv_node < nodes.size() and str(nodes[_pv_node].get("kind", "")) in ["start", "end"]


## The sky fades in on a map's start and end pages, and back out to flat
## dark grey on its levels (and everywhere else).
func _fade_sky(delta: float) -> void:
	var want := 0.0
	if PixelSky.plain:
		want = 1.0
		if screen == Screen.MAP and previewing and overworld != null and maps.size() > map_index and _pv_node >= 0:
			var nodes: Array = maps[map_index]["nodes"]
			if _pv_node < nodes.size() and str(nodes[_pv_node].get("kind", "")) in ["start", "end"]:
				want = 0.0
	sky.flat = move_toward(sky.flat, want, delta * 1.6)


## Shares settings.cfg with the editor: only the [game] section is ours.
func _save_game_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "volume", _volume_slider.value)
	cfg.set_value("game", "sfx_volume", _sfx_slider.value)
	cfg.set_value("game", "music_volume", _music_slider.value)
	cfg.set_value("game", "fullscreen", _fullscreen_check.button_pressed)
	cfg.set_value("game", "hide_previews", hide_previews)
	cfg.set_value("game", "bg_on_keys", bg_on_keys)
	cfg.set_value("game", "no_blur", no_blur)
	cfg.set_value("game", "no_grid", no_grid)
	cfg.set_value("game", "overview", overview)
	cfg.set_value("game", "dark_previews", dark_previews)
	cfg.set_value("game", "screen_corners", screen_corners)
	cfg.set_value("game", "board_corners", board_corners)
	cfg.set_value("game", "map_bg", map_bg)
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
	var t := _text("Online levels", 34, UITheme.TEXT)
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
	_hide_level_title()
	_community_level = {}
	Music.play(Music.MENU_SONG, true)
	sky.set_preset(_map_theme())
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


# ------------------------------------------------------------ map editing
# Tab on a map: edit it (you're the only player). The invisible grid shows,
# with a grey mark on every square a level can go. Tools: Main / Side / Hard
# levels, Start, End, Solid / Dotted roads (click one level, then another),
# Erase. Clicking a square with a level tool opens New (make it in the editor)
# / Select (pick one of your saved levels). Everything saves straight away to
# the map's file (levels/campaign/maps/).

var map_editing := false
var _map_bar: Control
var _map_title: LineEdit
var _map_tool := "main"
var _map_tool_buttons := {}
var _slot_menu: PanelContainer
var _slot_target := -1        # node the slot menu is for
var _pick_panel: Control
var _pick_list: VBoxContainer
var _map_count: Label
var _map_theme_button: Button
var _undo: Array[String] = []     # map editing: earlier versions of this map (JSON)
var _redo: Array[String] = []
var _move_node := -1              # Move tool: the level being dragged
const NO_CELL := -99999
var _panel_from := Vector2i(NO_CELL, NO_CELL)   # Panel tool: where the drag started


## The panel between two grid squares (both included), kept to where panels may go.
func _panel_rect(a: Vector2i, b: Vector2i) -> Rect2i:
	var r := Rect2i(a.min(b), (a - b).abs() + Vector2i.ONE)
	return r.intersection(Overworld.PANEL_AREA)


func _build_map_editor() -> void:
	_map_bar = PanelContainer.new()
	_map_bar.theme = UITheme.build()
	_map_bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 0, UITheme.BORDER, 0, Vector4(16, 8, 16, 8)))
	_map_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_map_bar.visible = false
	fx.add_child(_map_bar)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	_map_bar.add_child(rows)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	rows.add_child(row)
	_map_title = LineEdit.new()
	_map_title.custom_minimum_size = Vector2(220, 40)
	_map_title.placeholder_text = "Map title"
	_map_title.text_changed.connect(func(t: String):
		maps[map_index]["title"] = t
		Campaign.save_map(maps[map_index]))
	_map_title.text_submitted.connect(func(_t): get_viewport().gui_release_focus())
	row.add_child(_map_title)
	var group := ButtonGroup.new()
	for t in [["main", "Main"], ["side", "Side"], ["hard", "Hard"], ["start", "Start"], ["end", "End"],
			["solid", "Solid road"], ["dotted", "Dotted road"], ["move", "Move"], ["panel", "Panel"], ["erase", "Erase"]]:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		var tool: String = t[0]
		b.pressed.connect(func():
			_map_tool = tool
			if overworld:
				overworld.selected = -1
				overworld.preview_road = tool in ["solid", "dotted"])
		row.add_child(b)
		_map_tool_buttons[tool] = b
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_map_bar_button(row, "Undo", func(_b): _map_undo(), "Ctrl+Z")
	_map_bar_button(row, "Redo", func(_b): _map_redo(), "Ctrl+Y")
	var done := Button.new()
	done.text = "Done  [Tab]"
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(func(): _set_map_editing(false))
	row.add_child(done)

	# Second row: which map, and the maps themselves.
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	rows.add_child(row2)
	_map_bar_button(row2, "◂", func(_b): _switch_map(map_index - 1), "Previous map")
	_map_count = Label.new()
	_map_count.custom_minimum_size = Vector2(120, 0)
	_map_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row2.add_child(_map_count)
	_map_bar_button(row2, "▸", func(_b): _switch_map(map_index + 1), "Next map")
	_map_bar_button(row2, "New map", func(_b): _new_map(), "Add an empty map after this one")
	_map_bar_button(row2, "Delete map", _delete_map, "Click twice to delete this map")
	_map_bar_button(row2, "Move ◂", func(_b): _move_map(-1), "Swap this map with the one before")
	_map_bar_button(row2, "Move ▸", func(_b): _move_map(1), "Swap this map with the one after")
	_map_theme_button = _map_bar_button(row2, "", func(_b): _cycle_theme(), "Change the map's background")
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(spacer2)
	for t in [["Copy", _map_copy], ["Paste", _map_paste], ["Download", _map_download]]:
		_map_bar_button(row2, t[0], t[1], "")
	_map_tool_buttons["main"].button_pressed = true

	_slot_menu = PanelContainer.new()
	_slot_menu.theme = UITheme.build()
	_slot_menu.add_theme_stylebox_override("panel", UITheme.box(Color("1f1e26", 0.97), 10, UITheme.BORDER, 1, Vector4(10, 10, 10, 10)))
	_slot_menu.visible = false
	fx.add_child(_slot_menu)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_slot_menu.add_child(col)
	var nb := Button.new()
	nb.text = "New"
	nb.tooltip_text = "Make this level in the editor"
	nb.pressed.connect(_slot_new)
	col.add_child(nb)
	var sb := Button.new()
	sb.text = "Select"
	sb.tooltip_text = "Pick one of your saved levels"
	sb.pressed.connect(_slot_select)
	col.add_child(sb)

	_pick_panel = ColorRect.new()
	(_pick_panel as ColorRect).color = Color(0.03, 0.03, 0.08, 0.7)
	_pick_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pick_panel.theme = UITheme.build()
	_pick_panel.visible = false
	fx.add_child(_pick_panel)
	var box := _panel(_pick_panel, 560)
	box.add_child(_text("Pick a level", 26, UITheme.TEXT))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 460)
	box.add_child(scroll)
	_pick_list = VBoxContainer.new()
	_pick_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_pick_list)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(func(): _pick_panel.visible = false)
	box.add_child(cancel)


func _map_bar_button(row: Control, text: String, act: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): act.call(b))
	row.add_child(b)
	return b


# ---------------------------------------------------------- map list

## Editing: go to another map (stays in the editor).
func _switch_map(i: int) -> void:
	if i < 0 or i >= maps.size() or i == map_index:
		return
	_undo.clear()
	_redo.clear()
	_show_map(i)


func _new_map() -> void:
	var id := Campaign.new_map_id(maps)
	var m := Campaign.blank(id, "New map", map_index + 2, str(maps[map_index].get("theme", "dream")))
	maps.insert(map_index + 1, m)
	Campaign.renumber(maps)
	_switch_map(map_index + 1)


## Twice to delete (the first click asks). The map's level files stay.
func _delete_map(b: Button) -> void:
	if maps.size() <= 1:
		_flash(b, "Last map")
		return
	if b.text != "Sure?":
		_flash(b, "Sure?")
		return
	Campaign.delete_map(maps[map_index])
	maps.remove_at(map_index)
	Campaign.renumber(maps)
	_undo.clear()
	_redo.clear()
	b.text = "Delete map"
	_show_map(mini(map_index, maps.size() - 1))


func _move_map(d: int) -> void:
	var j := map_index + d
	if j < 0 or j >= maps.size():
		return
	var m = maps[map_index]
	maps[map_index] = maps[j]
	maps[j] = m
	Campaign.renumber(maps)
	map_index = j
	_refresh_map_editor()
	_save_progress()


func _cycle_theme() -> void:
	var m: Dictionary = maps[map_index]
	var order: Array = PixelSky.PRESET_ORDER
	m["theme"] = order[(order.find(str(m.get("theme", "dream"))) + 1) % order.size()]
	Campaign.save_map(m)
	sky.set_preset(str(m["theme"]))
	_refresh_map_editor()


# ---------------------------------------------------------- undo / redo

func _map_snap() -> String:
	return JSON.stringify(maps[map_index])


## Call with the map as it was before a change (if it did change).
func _map_changed(before: String) -> void:
	if _map_snap() == before:
		return
	_undo.append(before)
	if _undo.size() > 200:
		_undo.pop_front()
	_redo.clear()


func _map_restore(json: String) -> void:
	var data = JSON.parse_string(json)
	if typeof(data) != TYPE_DICTIONARY:
		return
	var m: Dictionary = maps[map_index]
	m.clear()
	m.merge(data)
	Campaign._clean(m)
	Campaign.save_map(m)
	overworld.selected = -1
	overworld.setup(m, completed, overworld.player)
	_refresh_map_editor()


func _map_undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(_map_snap())
	_map_restore(_undo.pop_back())


func _map_redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(_map_snap())
	_map_restore(_redo.pop_back())


## Shows a word on a button for a moment (Copied, Pasted, ...).
func _flash(b: Button, word: String) -> void:
	var was := b.text
	b.text = word
	get_tree().create_timer(1.2).timeout.connect(func(): b.text = was)


func _map_json() -> String:
	var m: Dictionary = maps[map_index]
	return JSON.stringify({"title": m.get("title", ""), "nodes": m["nodes"], "roads": m["roads"], "panels": m.get("panels", [])}, "\t")


## Copy: the map's layout (title, levels, roads, panels) as JSON text.
func _map_copy(b: Button) -> void:
	DisplayServer.clipboard_set(_map_json())
	_flash(b, "Copied")


## Paste: replaces this map's layout with one copied before.
func _map_paste(b: Button) -> void:
	var json := JSON.new()
	var data = json.data if json.parse(DisplayServer.clipboard_get()) == OK else null
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("nodes")) != TYPE_ARRAY:
		_flash(b, "Not a map")
		return
	var m: Dictionary = maps[map_index]
	var before := _map_snap()
	m["nodes"] = data["nodes"]
	m["roads"] = data.get("roads", [])
	m["panels"] = data.get("panels", [])
	if str(data.get("title", "")) != "":
		m["title"] = str(data["title"])
	Campaign._clean(m)
	Campaign.save_map(m)
	_map_changed(before)
	overworld.selected = -1
	overworld.setup(m, completed, overworld.player)
	_refresh_map_editor()
	_flash(b, "Pasted")


var _map_save_dialog: FileDialog


## Download: saves the layout as a .json file anywhere on your computer.
func _map_download(b: Button) -> void:
	if _map_save_dialog == null:
		_map_save_dialog = FileDialog.new()
		_map_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_map_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_map_save_dialog.filters = PackedStringArray(["*.json ; TESERRA map"])
		_map_save_dialog.use_native_dialog = true
		_map_save_dialog.title = "Save map layout as JSON"
		_map_save_dialog.file_selected.connect(func(path: String):
			if not path.ends_with(".json"):
				path += ".json"
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(_map_json())
				f.close())
		add_child(_map_save_dialog)
	_map_save_dialog.current_file = "%s.json" % str(maps[map_index]["id"])
	_map_save_dialog.popup_centered_ratio(0.6)


func _set_map_editing(on: bool) -> void:
	map_editing = on
	_slot_menu.visible = false
	_pick_panel.visible = false
	if overworld:
		overworld.editing = on
		overworld.selected = -1
		if not on:
			overworld.reset_view()
			overworld.setup(maps[map_index], completed, overworld.player)
	_refresh_map_editor()


func _refresh_map_editor() -> void:
	var show := map_editing and screen == Screen.MAP and not previewing
	_map_bar.visible = show
	if show:
		if not _map_title.has_focus():
			_map_title.text = str(maps[map_index].get("title", ""))
		_map_count.text = "Map %d / %d" % [map_index + 1, maps.size()]
		_map_theme_button.text = "Theme: %s" % str(maps[map_index].get("theme", "dream")).capitalize()
	if not show:
		_slot_menu.visible = false


func _input(event: InputEvent) -> void:
	if not map_editing or screen != Screen.MAP or overworld == null or _pick_panel.visible or previewing:
		return
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and (k.ctrl_pressed or k.meta_pressed) and not _map_title.has_focus():
		if k.keycode == KEY_Z and not k.shift_pressed:
			_map_undo()
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_Y or (k.keycode == KEY_Z and k.shift_pressed):
			_map_redo()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var before := _map_snap()
		_map_input(event)
		_map_changed(before)
	elif event is InputEventMouseMotion:
		_map_input(event)


func _map_input(event: InputEvent) -> void:
	var local := overworld.to_local(get_viewport().get_canvas_transform().affine_inverse() * event.position) if event is InputEventMouse else Vector2.ZERO
	if event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			overworld.pan_by(event.relative)   # right / middle drag: pan
		overworld.hover_slot = overworld.slot_at(local)
		if _panel_from.x != NO_CELL:
			overworld.panel_drag = _panel_rect(_panel_from, overworld.cell_at(local))
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		overworld.zoom_at(mb.position, 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1)   # wheel: zoom
		get_viewport().set_input_as_handled()
		return
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mb.pressed:
		if _move_node != -1:
			# Move tool: drop the level on an empty spot (its roads follow).
			var to := overworld.slot_at(local)
			var mm: Dictionary = maps[map_index]
			if to.x >= 0 and Campaign.node_at(mm, to) == -1 and _move_node < mm["nodes"].size():
				mm["nodes"][_move_node]["slot"] = [to.x, to.y]
				Campaign.save_map(mm)
			_move_node = -1
			overworld.selected = -1
			return
		if _panel_from.x != NO_CELL:
			# Panel tool: let go to place the rectangle dragged out.
			var r := _panel_rect(_panel_from, overworld.cell_at(local))
			_panel_from = Vector2i(NO_CELL, NO_CELL)
			overworld.panel_drag = Rect2i()
			maps[map_index]["panels"].append([r.position.x, r.position.y, r.size.x, r.size.y])
			Campaign.save_map(maps[map_index])
		return
	if _slot_menu.visible and _slot_menu.get_global_rect().has_point(mb.position):
		return
	if _map_bar.get_global_rect().has_point(mb.position):
		return
	_slot_menu.visible = false
	var slot := overworld.slot_at(local)
	var cell := overworld.cell_at(local)
	if _map_tool == "move":
		_move_node = Campaign.node_at(maps[map_index], slot) if slot.x >= 0 else -1
		overworld.selected = _move_node
		get_viewport().set_input_as_handled()
		return
	if _map_tool == "panel" and overworld.PANEL_AREA.has_point(cell):
		get_viewport().set_input_as_handled()
		_panel_from = cell
		overworld.panel_drag = _panel_rect(cell, cell)
		return
	if _map_tool == "erase" and (slot.x < 0 or Campaign.node_at(maps[map_index], slot) == -1):
		# Erase a panel: the last one placed under the click.
		var panels: Array = maps[map_index]["panels"]
		for k in range(panels.size() - 1, -1, -1):
			if Rect2i(panels[k][0], panels[k][1], panels[k][2], panels[k][3]).has_point(cell):
				panels.remove_at(k)
				Campaign.save_map(maps[map_index])
				get_viewport().set_input_as_handled()
				return
	if slot.x < 0:
		return
	get_viewport().set_input_as_handled()
	_map_click(slot, mb.position)


func _map_click(slot: Vector2i, at: Vector2) -> void:
	var m: Dictionary = maps[map_index]
	var i := Campaign.node_at(m, slot)
	match _map_tool:
		"main", "side", "hard":
			if i == -1:
				m["nodes"].append({"id": Campaign.new_id(m), "kind": _map_tool, "slot": [slot.x, slot.y]})
				i = m["nodes"].size() - 1
			elif str(m["nodes"][i]["kind"]) in ["start", "end"]:
				return
			else:
				m["nodes"][i]["kind"] = _map_tool
			_slot_target = i
			_slot_menu.position = at + Vector2(12, 12)
			_slot_menu.visible = true
		"start", "end":
			if i != -1:
				return
			var j := Campaign.node_index(m, _map_tool)
			if j == -1:
				m["nodes"].append({"id": _map_tool, "kind": _map_tool, "slot": [slot.x, slot.y]})
			else:
				m["nodes"][j]["slot"] = [slot.x, slot.y]
		"solid", "dotted":
			if i == -1:
				overworld.selected = -1
				return
			if overworld.selected == -1 or overworld.selected == i:
				overworld.selected = i if overworld.selected == -1 else -1
				return
			var a := str(m["nodes"][overworld.selected]["id"])
			var b := str(m["nodes"][i]["id"])
			var existing := -1
			for k in m["roads"].size():
				var r: Dictionary = m["roads"][k]
				if (r["a"] == a and r["b"] == b) or (r["a"] == b and r["b"] == a):
					existing = k
			if existing != -1 and m["roads"][existing]["style"] == _map_tool:
				m["roads"].remove_at(existing)   # same road again: remove it
			elif existing != -1:
				m["roads"][existing]["style"] = _map_tool
			else:
				m["roads"].append({"a": a, "b": b, "style": _map_tool})
			overworld.selected = i   # keep chaining roads from here
		"erase":
			if i == -1:
				return
			var id := str(m["nodes"][i]["id"])
			m["nodes"].remove_at(i)
			m["roads"] = m["roads"].filter(func(r): return r["a"] != id and r["b"] != id)
			overworld.selected = -1
	Campaign.save_map(m)
	overworld.queue_redraw()


## New: make this square's level in the editor (saved straight into the
## campaign folder), with a Back to map button there.
func _slot_new() -> void:
	_slot_menu.visible = false
	var m: Dictionary = maps[map_index]
	var n: Dictionary = m["nodes"][_slot_target]
	var path := Campaign.level_path(m, str(n["id"]))
	if not FileAccess.file_exists(path):
		var l := LevelData.create(12, 8)
		l["name"] = "%s %s" % [str(m.get("title", "")), str(n["id"]).trim_prefix("n")]
		Campaign.write_level(path, l)
	n["file"] = path
	Campaign.save_map(m)
	Campaign.edit_return = {"map": map_index, "node": str(n["id"]), "path": path}
	_go(func(): get_tree().change_scene_to_file(EDITOR_SCENE))


## Select: pick one of your saved levels (it's copied into the campaign folder).
func _slot_select() -> void:
	_slot_menu.visible = false
	for c in _pick_list.get_children():
		c.queue_free()
	var found := LevelData.list_all()
	if found.is_empty():
		_pick_list.add_child(_text("You have no saved levels yet.", 16, UITheme.MUTED))
	for info in found:
		var b := Button.new()
		b.text = "%s   (%s)" % [str(info.get("name", "")), str(info.get("folder", ""))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var path: String = str(info["path"])
		b.pressed.connect(func(): _pick_level(path))
		_pick_list.add_child(b)
	_pick_panel.visible = true


func _pick_level(src: String) -> void:
	_pick_panel.visible = false
	var m: Dictionary = maps[map_index]
	var n: Dictionary = m["nodes"][_slot_target]
	var level := LevelData.load_file(src)
	if level.is_empty():
		return
	var path := Campaign.level_path(m, str(n["id"]))
	Campaign.write_level(path, level)
	n["file"] = path
	Campaign.save_map(m)
	overworld.queue_redraw()


# --------------------------------------------------------- level preview
# Zoom into a level's box on the map and see the level itself. Every level of
# the map is laid out like the map, as a matrix: the one you're on is lit in
# the middle, the others peek in darker around it. WASD travels the roads
# (the view glides over), E / Space plays (in map edit mode: opens it in the
# editor), F goes back to the map.

const PREVIEW_ZOOM := 0.26    # seconds: the box opening into the level (and back)
const PREVIEW_GLIDE := 0.26   # seconds: gliding to the next level (eased in and out)
const PREVIEW_STEP_GAP := 0.2 # seconds: the least time between two steps, however fast WASD is pressed or held
const LEVEL_ZOOM := 0.45      # seconds: zooming from a preview into its level (and back out)
const PV_CELL_WIDE := Vector2(0.5, 0.56)      # a level's space, in screens (landscape)
const PV_SPACING_WIDE := Vector2(0.56, 0.62)  # from one map spot to the next, in screens: the neighbours peek in
const PV_CELL_TALL := Vector2(0.84, 0.34)     # the same in portrait
const PV_SPACING_TALL := Vector2(0.92, 0.68)  # neighbours just off screen in portrait
var previewing := true       # the map is its level previews (the overworld only shows to edit the layout)
var _pv_world: Node2D         # every level of the map (in world, so leaving the map frees it)
var _pv_items := {}           # node index -> Board (or a Label for start / end / empty spots)
var _pv_board: Board          # the level you're on (null for start, end, an empty spot)
var _pv_node := -1
var _pv_cam := Vector2.ZERO   # the point of _pv_world in the middle of the screen
var _pv_zoom := 1.0
const OV_ZOOM := 0.42         # the zoomed out map: 3 x 3 levels on screen
const OV_TIME := 0.42         # seconds: zooming between the 9 and the 1
const OV_BAR := 2.4           # how much thicker the bars are, zoomed out
var _ov_focus := false        # zoomed out map: zoomed in on one level (E once)
var _ov_blur := 1.0           # the edge blur, less of it zoomed out (so the outer levels show)
var _pv_tween: Tween
var _pv_bars := {}   # node -> its LevelBar on the previews
var _codes := {}     # map id -> {level id: "map.level" code name}
var _pv_last_step := -100000   # msec: the last WASD step on the previews
var _pv_ui: Control
var _pv_name: Label
var _pv_sub: Label
var _pv_button: Button        # on the map: "Zoom in"
var _sky_button: Button       # on every screen: background on / off
var _minimap: Minimap
var _pv_blur: ColorRect       # the edge blur (shaders/edge_blur.gdshader)
var _blur_tween: Tween
var hide_previews := false   # setting: show only the level you're on
var stats_glow := false      # setting: let the edge blur glow over the stats
## The preview hidden while its level's board zooms in or out over it (two
## boards on top of each other would double up their see-through tiles).
var _pv_zooming: Node = null
## The board scale the stats under a preview are drawn at, whatever the
## level's own (a 7 x 5 level's): they're the same size on every level.
const STATS_AT := 0.75
var _pv_arrows: PreviewArrows   # ...with arrows where the hidden levels are
var _arrows_node := -1   # the level the arrows are showing round (lags _pv_node while they fade)
const ARROWS_FADE := 6.0   # the arrows fade in or out in 1/6 s
var map_blur := true         # setting: blur the map's edges, or lift the levels instead
var _blur_v := 0.0           # how far the previews are "on" (fades with the zooms)
var _blur_mix := 1.0         # 1 = blur, 0 = lift (animates on the toggle)
var _mix_tween: Tween
const PV_LIFT := Board.CELL * 0.32   # how far a level floats up with the blur off
var _pv_open_before := {}     # node index -> true: open when you entered a level from its preview


func _build_preview_ui() -> void:
	_pv_ui = Control.new()
	_pv_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pv_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pv_ui.visible = false
	fx.add_child(_pv_ui)
	# Blur fading in towards the edges of the screen, under the titles. Its own
	# node (not in _pv_ui), so it can fade with the zooms.
	_pv_blur = ColorRect.new()
	_pv_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pv_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bm := ShaderMaterial.new()
	bm.shader = preload("res://shaders/edge_blur.gdshader")
	_pv_blur.material = bm
	_pv_blur.visible = false
	fx.add_child(_pv_blur)
	fx.move_child(_pv_blur, _pv_ui.get_index())
	# Name and subtitle top left, out of the way of the level.
	_pv_name = title_label.duplicate()
	_pv_name.modulate.a = 1.0
	_pv_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pv_name.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_pv_name.position = Vector2(150, 110)
	_pv_ui.add_child(_pv_name)
	_minimap = Minimap.new()
	_pv_arrows = PreviewArrows.new()
	fx.add_child(_pv_arrows)   # not in _pv_ui (which hides at once): it fades out on its own
	_pv_ui.add_child(_minimap)
	_pv_sub = subtitle_label.duplicate()
	_pv_sub.modulate.a = 0.85
	_pv_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pv_sub.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_pv_sub.position = Vector2(153, 186)
	_pv_ui.add_child(_pv_sub)
	_pv_button = Button.new()
	_pv_button.theme = UITheme.build()
	_pv_button.text = "Zoom in  [F]"
	_pv_button.focus_mode = Control.FOCUS_NONE
	_pv_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pv_button.offset_left = -294
	_pv_button.offset_top = -154
	_pv_button.offset_right = -48
	_pv_button.offset_bottom = -114
	_pv_button.pressed.connect(func():
		if previewing:
			_preview_close()
		else:
			_preview_open(true))
	fx.add_child(_pv_button)
	_sky_button = Button.new()
	_sky_button.theme = UITheme.build()
	_sky_button.focus_mode = Control.FOCUS_NONE
	_sky_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_sky_button.offset_left = -294
	_sky_button.offset_top = -106   # level with the map's down arrows
	_sky_button.offset_right = -48
	_sky_button.offset_bottom = -66
	_sky_button.pressed.connect(_toggle_sky)
	fx.add_child(_sky_button)
	touch = TouchControls.new()
	fx.add_child(touch)


func _preview_ui_refresh() -> void:
	var on_map := screen == Screen.MAP and overworld != null and not WaveTransition.busy
	_pv_ui.visible = _pv_ui.modulate.a > 0.001   # (it fades: see _fade_pv_ui)
	_pv_button.visible = on_map and map_editing
	_pv_button.text = "Layout  [F]" if previewing else "Previews  [F]"
	_sky_button.visible = false   # no button now (B still toggles the blocks); it stays as a place marker for the counter and arrows
	_sky_button.text = "Blocks: On  [B]" if map_bg else "Blocks: Off  [B]"
	if _blur_tween == null or not _blur_tween.is_running():
		_set_blur(1.0 if screen == Screen.MAP and previewing and overworld != null else 0.0)


## The map's UI (name, minimap, counter, corners) fades out and in: entering
## and leaving a level (it waits for the zoom), and through a map's start and
## end (with the transition), instead of popping on and off.
const UI_FADE := 4.0   # per second: a quarter of a second
func _fade_pv_ui(delta: float) -> void:
	if _pv_ui == null:
		return
	var want := screen == Screen.MAP and overworld != null and previewing and not WaveTransition.busy \
		and not is_instance_valid(_pv_zooming)
	_pv_ui.modulate.a = move_toward(_pv_ui.modulate.a, 1.0 if want else 0.0, delta * UI_FADE)
	_pv_ui.visible = _pv_ui.modulate.a > 0.001


func _set_blur(v: float) -> void:
	_blur_v = v
	_apply_pv_fx()


## The map's edge blur, or (with the blur off in Settings) each level lifted
## a little off the map. Both follow _blur_v, so they
## fade with the zooms; the setting cross-fades between them.
func _apply_pv_fx() -> void:
	if _pv_blur == null:
		return   # still starting up: the settings load before the map UI
	var b := 0.0 if no_blur else _blur_v * _blur_mix * _ov_blur
	(_pv_blur.material as ShaderMaterial).set_shader_parameter("strength", b)
	_pv_blur.visible = b > 0.001
	var lift := 0.0 if no_blur else _blur_v * (1.0 - _blur_mix)
	for i in _pv_items:
		var board = _pv_items[i]
		if is_instance_valid(board) and board is Board:
			_lift_board(board, lift)


## Floats board b up by `k` (0..1) of PV_LIFT. Its bar, stats and barrier
## are its children: they're moved back down, so only the tiles rise.
func _lift_board(b: Board, k: float) -> void:
	if not b.has_meta("rest"):
		b.set_meta("rest", b.position)
	var up := PV_LIFT * k
	b.position = b.get_meta("rest") - Vector2(0, up * b.scale.y)
	for c in b.get_children():
		if c is LevelBar or c is PreviewBarrier:
			c.position.y = up


## The prism counter stands where the Blocks button was.
func _place_counter() -> void:
	if _minimap == null or not _pv_ui.visible:
		return
	_minimap.counter_at = Vector2(0.0, _sky_button.get_global_rect().end.y)   # down where the Blocks button was


## Keeps the map's edge blur off the stats under the level you're on (it
## lays a blurred copy over them, a soft white glow), unless "Stats glow" is on.
func _keep_stats_sharp() -> void:
	if _pv_blur == null or not _pv_blur.visible:
		return
	var keep := Rect2()
	var cur = _pv_items.get(_pv_node)
	if not stats_glow and is_instance_valid(cur) and cur is Board:
		for c in (cur as Board).get_children():
			if c is LevelBar:
				var bar: LevelBar = c
				var r := (bar.get_global_transform() * bar.stats_rect()).grow(28.0)
				var vp := _pv_blur.get_viewport_rect().size
				keep = Rect2(r.position / vp, r.size / vp)
	(_pv_blur.material as ShaderMaterial).set_shader_parameter("keep", Vector4(keep.position.x, keep.position.y, keep.end.x, keep.end.y))


## With "Hide previews" on, only the level you're on shows on the map: the
## others fade out, and moving fades the next one in.
func _fade_other_previews(delta: float) -> void:
	var gate := _on_gate_page()   # a map's start / end page: no other levels round it
	for i in _pv_items:
		var it = _pv_items[i]
		if not is_instance_valid(it) or it == _pv_zooming:
			continue   # (the level zooming in or out stays hidden: its board stands in)
		var want := 1.0 if (not hide_previews and not gate and not (it is MapGate)) or i == _pv_node else 0.0
		it.modulate.a = move_toward(it.modulate.a, want, delta * 4.0)
		# Dark previews: the levels around the one you're on, darker
		var lit := DARK_PV if dark_previews and i != _pv_node else 1.0
		var v := move_toward(it.modulate.r, lit, delta * 3.0)
		it.modulate = Color(v, v, v, it.modulate.a)
		it.visible = it.modulate.a > 0.001


## The map's arrows: they fade in and out (switching levels, zooming into or
## out of one, coming from the menu), at their own pace whatever the previews do.
func _update_arrows(delta: float) -> void:
	if _pv_arrows == null:
		return
	# only at rest on the map: not while zooming into or out of a level, nor in
	# a transition; fading out, they stay where they were
	var on := screen == Screen.MAP and is_instance_valid(overworld) and previewing \
		and not WaveTransition.busy and not is_instance_valid(_pv_zooming) \
		and _pv_items.has(_pv_node) and is_instance_valid(_pv_items[_pv_node])
	# Switching levels, the arrows fade out with the level you left (moving
	# with it), then fade back in round the one you've arrived at.
	if _arrows_node != _pv_node:
		_pv_arrows.strength = move_toward(_pv_arrows.strength, 0.0, delta * ARROWS_FADE)
		if _pv_arrows.strength <= 0.001 or not _pv_items.has(_arrows_node) or not is_instance_valid(_pv_items[_arrows_node]):
			_arrows_node = _pv_node
	else:
		_pv_arrows.strength = move_toward(_pv_arrows.strength, 1.0 if on else 0.0, delta * ARROWS_FADE)
	if not on or not _pv_items.has(_arrows_node) or not is_instance_valid(_pv_items[_arrows_node]):
		return
	# the level the arrows are on, on screen, and the ways its roads lead
	var cur = _pv_items[_arrows_node]
	_pv_arrows.level_rect = _pv_global_rect(cur)
	_pv_arrows.top_y = _minimap.row_y                                  # level with the title
	_pv_arrows.bottom_y = _sky_button.get_global_rect().get_center().y  # and with the Background button
	var dirs := {}
	var at := {}
	var gates := {}
	var here := overworld.slot_of(_arrows_node)
	for j in overworld.linked(_arrows_node):
		var dv := overworld.slot_of(j) - here
		var d := Vector2i(signi(dv.x), 0) if absi(dv.x) >= absi(dv.y) else Vector2i(0, signi(dv.y))
		dirs[d] = dirs.get(d, false) or overworld.is_open(j)
		if overworld.kind(j) in ["start", "end"]:
			gates[d] = true   # that way is a map's start or end page: three chevrons...
		# with the neighbours showing, left and right arrows sit in the gap
		# between this level and that one
		if not hide_previews and d.y == 0 and _pv_items.has(j) and is_instance_valid(_pv_items[j]):
			var nr := _pv_global_rect(_pv_items[j])
			var r := _pv_arrows.level_rect
			var x := (r.end.x + nr.position.x) * 0.5 if d.x > 0 else (r.position.x + nr.end.x) * 0.5
			at[d] = Vector2(x, r.get_center().y)
	# ...halfway between the board's edge and the screen's
	var vr := get_viewport_rect()
	var lr := _pv_arrows.level_rect
	for d in gates:
		match d:
			Vector2i.RIGHT:
				at[d] = Vector2((lr.end.x + vr.end.x) * 0.5, lr.get_center().y)
			Vector2i.LEFT:
				at[d] = Vector2((lr.position.x + vr.position.x) * 0.5, lr.get_center().y)
			Vector2i.UP:
				at[d] = Vector2(lr.get_center().x, (lr.position.y + vr.position.y) * 0.5)
			Vector2i.DOWN:
				at[d] = Vector2(lr.get_center().x, (lr.end.y + vr.end.y) * 0.5)
	_pv_arrows.dirs = dirs
	_pv_arrows.at = at
	_pv_arrows.gates = gates


## A preview's rect on screen.
func _pv_global_rect(it) -> Rect2:
	if it is Board and (it as Board).state != null:
		var b: Board = it
		return b.get_global_transform() * Rect2(Vector2(b.state.origin * Board.CELL), b.pixel_size())
	if it is MapGate:
		var g: MapGate = it
		return g.get_global_transform() * Rect2(Vector2.ZERO, g.size)
	if it is Control:
		return (it as Control).get_global_rect()
	return Rect2((it as Node2D).global_position, Vector2.ZERO)


func _set_blur_mix(v: float) -> void:
	_blur_mix = v
	_apply_pv_fx()


## The Settings switch: blur, or lift; animated.
func _apply_map_blur(on: bool, animate := true) -> void:
	map_blur = on
	if _mix_tween:
		_mix_tween.kill()
	var to := 1.0 if on else 0.0
	if not animate:
		_set_blur_mix(to)
		return
	_mix_tween = create_tween()
	_mix_tween.tween_method(_set_blur_mix, _blur_mix, to, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


## Fades the edge blur from a to b over the next `time` seconds.
func _fade_blur(a: float, b: float, time: float) -> void:
	if _blur_tween:
		_blur_tween.kill()
	_set_blur(a)
	_blur_tween = create_tween()
	_blur_tween.tween_method(_set_blur, a, b, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


## Lays out every level of the map (boards, and words for the other spots).
func _preview_build() -> void:
	if is_instance_valid(_pv_world):
		_pv_world.queue_free()
	_pv_items.clear()
	_pv_bars.clear()
	_pv_world = Node2D.new()
	world.add_child(_pv_world)
	var vp := get_viewport_rect().size
	var cell := vp * _pv_cell_frac()
	var m: Dictionary = maps[map_index]
	for i in m["nodes"].size():
		var n: Dictionary = m["nodes"][i]
		var c := _pv_center(i)
		var b := _preview_board(i)
		if b:
			_pv_world.add_child(b)
			b.fit_level(Rect2(c - cell * 0.5, cell), 1.0)
			_pv_items[i] = b
			var key := "%s/%s" % [m["id"], n["id"]]
			b.collected = completed.has(key)
			var lb := LevelBar.new()
			lb.width = b.pixel_size().x
			lb.top = b.pixel_size().y
			lb.solved = b.collected
			lb.best = int(best_moves.get(key, -1))
			lb.stats = level_stats.get(key, {})
			lb.stats_scale = STATS_AT / b.scale.x
			lb.stats_a = 1.0 if i == _pv_node and _pv_stats_on() else 0.0   # only the level you're on shows its stats
			_pv_bars[i] = lb
			b.add_child(lb)
			# A white line around levels you can't play yet; one the level you
			# just beat unlocked shortens away once the screen has surfaced.
			var locked := not overworld.is_open(i)
			var fresh := not locked and not _pv_open_before.is_empty() and not _pv_open_before.has(i)
			if locked or fresh:
				var bar := _preview_barrier(i, b)
				b.add_child(bar)
				if fresh:
					var tw := bar.create_tween()
					tw.tween_interval(LEVEL_ZOOM + 0.15)
					tw.tween_callback(func(): Sfx.play("10-clear-single"))
					tw.tween_property(bar, "amount", 0.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
					tw.tween_callback(bar.queue_free)
		elif str(n.get("kind", "")) in ["start", "end"]:
			var g := MapGate.new()
			g.mode = _gate_mode(str(n["kind"]))
			g.maps = maps
			g.index = map_index
			g.completed = completed
			g.open = overworld.is_open(i)
			g.size = cell
			g.position = (c - cell * 0.5).round()
			_pv_world.add_child(g)
			_pv_items[i] = g
		else:
			var l := Label.new()
			l.text = "EMPTY"
			l.add_theme_font_override("font", UITheme.font())
			l.add_theme_font_size_override("font_size", 64)
			l.add_theme_color_override("font_color", Color(0.93, 0.95, 1.0))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.size = cell
			l.position = c - cell * 0.5
			_pv_world.add_child(l)
			_pv_items[i] = l
	_pv_open_before.clear()
	_build_map_bg()
	_apply_pv_fx()
	_fade_other_previews(1000.0)   # start already faded, no flash


## The white line by locked level i (board b), across the side facing the
## level that leads to it: an open one it's joined to, else any it's joined
## to, else the level you're looking at.
func _preview_barrier(i: int, b: Board) -> PreviewBarrier:
	var from := -1
	for j in overworld.linked(i):
		if overworld.is_open(j):
			from = j
			break
	if from < 0 and not overworld.linked(i).is_empty():
		from = overworld.linked(i)[0]
	if from < 0:
		from = _pv_node
	var d := Vector2(overworld.slot_of(from) - overworld.slot_of(i))
	if absf(d.x) >= absf(d.y):
		d = Vector2(signf(d.x) if d.x != 0.0 else -1.0, 0)
	else:
		d = Vector2(0, signf(d.y))
	var size := b.pixel_size()
	var c := size * 0.5
	var gap := Board.ART_PX * 6.0
	var bar := PreviewBarrier.new()
	if d.x != 0.0:
		var x := c.x + d.x * (c.x + gap)
		bar.a = Vector2(x, c.y - size.y * 0.5)
		bar.b = Vector2(x, c.y + size.y * 0.5)
	else:
		var y := c.y + d.y * (c.y + gap)
		bar.a = Vector2(c.x - size.x * 0.5, y)
		bar.b = Vector2(c.x + size.x * 0.5, y)
	bar.width = Board.ART_PX * 2.0
	return bar


## The middle of node i's space in _pv_world.
func _pv_center(i: int) -> Vector2:
	var s := overworld.slot_of(i)
	return Vector2(s) * get_viewport_rect().size * _pv_spacing_frac()


## Puts _pv_world's point `cam` at screen point `at`, at zoom z.
func _pv_apply(cam: Vector2, at: Vector2, z: float) -> void:
	if not is_instance_valid(_pv_world):
		return
	_pv_world.scale = Vector2(z, z)
	_pv_world.position = (at - cam * z).round()
	# zoomed out, the bars under the levels thicken so they still read
	var bold := remap(clampf(z, OV_ZOOM, 1.0), OV_ZOOM, 1.0, OV_BAR, 1.0)
	for i in _pv_bars:
		if is_instance_valid(_pv_bars[i]):
			(_pv_bars[i] as LevelBar).bold = bold
	var ob := remap(clampf(z, OV_ZOOM, 1.0), OV_ZOOM, 1.0, 0.2, 1.0)
	if not is_equal_approx(ob, _ov_blur):
		_ov_blur = ob
		if _pv_blur != null:
			var bs := 0.0 if no_blur else _blur_v * _blur_mix * _ov_blur
			(_pv_blur.material as ShaderMaterial).set_shader_parameter("strength", bs)
			_pv_blur.visible = bs > 0.001


## The map's zoom at rest: 1 level a screen, or (zoomed out map) 3 x 3.
func _pv_rest_zoom() -> float:
	return OV_ZOOM if overview and not _ov_focus else 1.0


## Whether the level you're on shows its stats (never on the zoomed out map).
func _pv_stats_on() -> bool:
	return not overview or _ov_focus


## Glides the map's zoom to where it rests now (after the zoomed out map's
## switch, or zooming in or out of one of its levels), fading the stats to
## match; the view keeps the level you're on in the middle.
func _ov_settle(time: float) -> void:
	if screen != Screen.MAP or not previewing or not is_instance_valid(_pv_world):
		return
	var z0 := _pv_world.scale.x
	var z1 := _pv_rest_zoom()
	_pv_zoom = z1
	var mid := _pv_screen_mid()
	var from := (mid - _pv_world.position) / z0
	var to := _pv_center(_pv_node)
	_pv_cam = to
	if is_instance_valid(_pv_bars.get(_pv_node)):
		(_pv_bars[_pv_node] as LevelBar).fade(1.0 if _pv_stats_on() else 0.0, time)
	if _pv_tween:
		_pv_tween.kill()
	_pv_tween = create_tween()
	_pv_tween.tween_method(func(t: float): _pv_apply(from.lerp(to, t), mid, lerpf(z0, z1, t)),
		0.0, 1.0, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _pv_screen_mid() -> Vector2:
	return get_viewport_rect().size * 0.5 + Vector2(0, 12)


## How small the level's space is in its box on the map (the zoom's start).
func _pv_box_zoom() -> float:
	var box := float(Overworld.CELL) * overworld.scale.x
	var it = _pv_items.get(_pv_node)
	var size := get_viewport_rect().size * _pv_cell_frac()
	if it is Board:
		size = (it as Board).pixel_size() * (it as Board).scale.x
	return box / maxf(size.x, size.y)


## Opens the preview on the level the cat stands on (zoom: grow out of its box).
func _preview_open(zoom: bool) -> void:
	if screen != Screen.MAP or overworld == null:
		return
	overworld.snap()
	previewing = true
	_slot_menu.visible = false
	_pv_node = Campaign.node_at(maps[map_index], overworld.player)
	_minimap.setup(maps[map_index], overworld, _pv_node)
	_minimap.all = Vector2i.ZERO
	for mi in maps.size():
		_minimap.all += _crystals(mi)
	_minimap.row_y = _pv_name.get_rect().get_center().y   # level with the title
	_preview_build()
	_pv_board = _pv_items.get(_pv_node) as Board
	_pv_cam = _pv_center(_pv_node)
	_pv_zoom = _pv_rest_zoom()
	_preview_text()
	_refresh_map_editor()
	var mid := _pv_screen_mid()
	if not zoom:
		overworld.visible = false
		_pv_apply(_pv_cam, mid, _pv_zoom)
		return
	Sfx.play("50-menu-pick")
	_fade_blur(0.0, 1.0, PREVIEW_ZOOM)
	var box_c := overworld.to_global(overworld.slot_center(overworld.player))
	var z0 := _pv_box_zoom()
	_pv_apply(_pv_cam, box_c, z0)
	if _pv_tween:
		_pv_tween.kill()
	_pv_tween = create_tween().set_parallel(true)
	_pv_tween.tween_property(overworld, "modulate:a", 0.0, PREVIEW_ZOOM)
	var z1 := _pv_zoom
	_pv_tween.tween_method(func(t: float): _pv_apply(_pv_cam, box_c.lerp(mid, t), lerpf(z0, z1, t)),
		0.0, 1.0, PREVIEW_ZOOM).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_pv_tween.chain().tween_callback(func():
		overworld.visible = false
		overworld.modulate.a = 1.0)


## Back to the map (the levels shrink into the box).
func _preview_close() -> void:
	if not previewing or overworld == null:
		return
	previewing = false
	_fade_blur(1.0, 0.0, PREVIEW_ZOOM)
	_preview_ui_refresh()
	overworld.visible = true
	overworld.modulate.a = 0.0
	map_spots[maps[map_index]["id"]] = [overworld.player.x, overworld.player.y]
	var box_c := overworld.to_global(overworld.slot_center(overworld.player))
	var z1 := _pv_box_zoom()
	var mid := _pv_screen_mid()
	var w := _pv_world
	_pv_world = null
	_pv_items.clear()
	_pv_board = null
	if _pv_tween:
		_pv_tween.kill()
	_pv_tween = create_tween().set_parallel(true)
	_pv_tween.tween_property(overworld, "modulate:a", 1.0, PREVIEW_ZOOM)
	if is_instance_valid(w):
		_pv_tween.tween_property(w, "modulate:a", 0.0, PREVIEW_ZOOM).set_ease(Tween.EASE_IN)
		var cam := _pv_cam
		_pv_tween.tween_method(func(t: float):
			if is_instance_valid(w):
				w.scale = Vector2.ONE * lerpf(1.0, z1, t)
				w.position = (mid.lerp(box_c, t) - cam * w.scale.x).round(),
			0.0, 1.0, PREVIEW_ZOOM).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_pv_tween.chain().tween_callback(w.queue_free)
	_refresh_map_editor()


## A board showing node i's level (null when it has no level file).
func _preview_board(i: int) -> Board:
	if i < 0:
		return null
	var n: Dictionary = maps[map_index]["nodes"][i]
	var f := str(n.get("file", ""))
	if f == "" or not FileAccess.file_exists(f):
		return null
	var data := LevelData.for_play(LevelData.load_file(f))
	if data.is_empty():
		return null
	var s := LevelState.from_level(data, false)
	s.auto_settle = false
	var b := Board.new()
	b.add_to_group("level_board")
	_apply_grid(b)
	b.set_state(s, true)
	return b


## WASD: travel the road that way; the view glides over to that level.
func _preview_step(d: Vector2i) -> void:
	var now := Time.get_ticks_msec()
	if now - _pv_last_step < int(PREVIEW_STEP_GAP * 1000.0):
		return   # spamming: wait for the gap
	_pv_last_step = now
	if not overworld.try_step(d):
		Sfx.play("04-rotate-180")
		return
	overworld.snap()
	Sfx.play("01-move")
	map_spots[maps[map_index]["id"]] = [overworld.player.x, overworld.player.y]
	var left := _pv_node
	_pv_node = Campaign.node_at(maps[map_index], overworld.player)
	_pv_board = _pv_items.get(_pv_node) as Board
	_ov_focus = false   # zoomed out map: moving on zooms back out to the 9
	# the stats fade out under the level you leave and in under the one you reach
	if is_instance_valid(_pv_bars.get(left)):
		(_pv_bars[left] as LevelBar).fade(0.0, PREVIEW_GLIDE * 0.6)
	if is_instance_valid(_pv_bars.get(_pv_node)):
		(_pv_bars[_pv_node] as LevelBar).fade(1.0 if _pv_stats_on() else 0.0, PREVIEW_GLIDE * 1.4)
	_minimap.travel(_pv_node, PREVIEW_GLIDE)
	_preview_text()
	var mid := _pv_screen_mid()
	var from := _pv_cam
	var gliding := _pv_tween != null and _pv_tween.is_running()
	var z0 := _pv_zoom
	if is_instance_valid(_pv_world):
		z0 = _pv_world.scale.x
		if gliding or not is_equal_approx(z0, _pv_rest_zoom()):
			from = (mid - _pv_world.position) / z0   # where the view is now, mid-glide
	var z1 := _pv_rest_zoom()
	_pv_zoom = z1
	var to := _pv_center(_pv_node)
	_pv_cam = to
	if _pv_tween:
		_pv_tween.kill()
	_pv_tween = create_tween()
	# From a standstill ease in and out; mid-glide it's already moving, so only ease out.
	var time := PREVIEW_GLIDE if is_equal_approx(z0, z1) else OV_TIME
	_pv_tween.tween_method(func(t: float): _pv_apply(from.lerp(to, t), mid, lerpf(z0, z1, t)),
		0.0, 1.0, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if gliding else Tween.EASE_IN_OUT)


func _preview_text() -> void:
	var m: Dictionary = maps[map_index]
	var n: Dictionary = m["nodes"][_pv_node] if _pv_node >= 0 else {}
	var kind := str(n.get("kind", ""))
	var of := "Map %d of %d" % [map_index + 1, maps.size()]
	if kind == "start":
		_pv_name.text = str(m.get("title", ""))
		_pv_sub.text = ("Start  ·  %s  ·  back to %s" % [of, str(maps[map_index - 1].get("title", ""))]) if map_index > 0 else "Start  ·  %s" % of
	elif kind == "end":
		if map_index + 1 < maps.size():
			_pv_name.text = str(maps[map_index + 1].get("title", ""))
			_pv_sub.text = "Next map  ·  Map %d of %d  ·  from %s" % [map_index + 2, maps.size(), str(m.get("title", ""))]
		else:
			_pv_name.text = "The End"
			_pv_sub.text = "%s  ·  the last map" % str(m.get("title", ""))
	elif _pv_board == null:
		_pv_name.text = "Empty"
		_pv_sub.text = "%s level" % kind.capitalize()
	else:
		_pv_name.text = str(LevelData.load_file(str(n.get("file", ""))).get("name", ""))
		# (whether it's solved, and in how few moves, the bar and stats show)
		_pv_sub.text = "%s  ·  %s  ·  %s level" % [_level_code(map_index, str(n["id"])), str(m.get("title", "")), kind.capitalize()]


func _preview_key(k: InputEventKey) -> void:
	if k.keycode == KEY_F and not k.echo:
		if map_editing:
			_preview_close()   # to the map's layout (only to edit it)
		return
	if k.keycode == KEY_TAB and not k.echo:
		_set_map_editing(not map_editing)
		# Leaving edit mode can send the cat back to an open level: show that one.
		_preview_open(false)
		return
	var d := _dir_of(k)
	if bg_on_keys and not k.echo and (d != Vector2i.ZERO or k.keycode == KEY_E):
		_map_bg_key = true   # the blocks press E too (see _map_bg_process)
	if d != Vector2i.ZERO:
		_preview_step(d)
		return
	if k.keycode not in [KEY_E, KEY_SPACE, KEY_ENTER] or k.echo or _pv_node < 0:
		return
	var m: Dictionary = maps[map_index]
	var n: Dictionary = m["nodes"][_pv_node]
	var kind := str(n.get("kind", "main"))
	if map_editing:
		if kind not in ["start", "end"]:
			_open_in_editor(_pv_node)
		return
	if kind in ["start", "end"]:
		_through_gate(kind)
		return
	if _pv_board == null:
		return
	if overview and not _ov_focus:
		# zoomed out map: the first E zooms in on the level, the second plays it
		# (pressed mid-zoom, it carries straight on into the level, no cut)
		_ov_focus = true
		Sfx.play("05-hold")
		_ov_settle(OV_TIME)
		return
	Sfx.play("50-menu-pick")
	var node: Dictionary = n.duplicate()
	node["key"] = "%s/%s" % [m["id"], n["id"]]
	# Remember what's open, so a win can show what it unlocked.
	_pv_open_before.clear()
	for j in m["nodes"].size():
		if overworld.is_open(j):
			_pv_open_before[j] = true
	_zoom_into_level(node)


## Map mi's crystals (one per level, its prism): (collected, total).
func _crystals(mi: int) -> Vector2i:
	var m: Dictionary = maps[mi]
	var out := Vector2i.ZERO
	for n in m["nodes"]:
		if str(n.get("kind", "")) in ["start", "end"] or str(n.get("file", "")) == "":
			continue
		out.y += 1
		if completed.has("%s/%s" % [m["id"], n["id"]]):
			out.x += 1
	return out


## A level's code name, "map.level" (like 2.16): levels are numbered in play
## order, walking the roads out from the start (ties in the map file's order).
func _level_code(mi: int, id: String) -> String:
	if mi < 0 or mi >= maps.size():
		return ""
	var m: Dictionary = maps[mi]
	if not _codes.has(m["id"]):
		var nodes: Array = m["nodes"]
		var ids := []
		for n in nodes:
			ids.append(str(n["id"]))
		var adj := {}
		for i in ids:
			adj[i] = []
		for r in m.get("roads", []):
			if adj.has(r["a"]) and adj.has(r["b"]):
				adj[r["a"]].append(r["b"])
				adj[r["b"]].append(r["a"])
		var order := []
		var seen := {"start": true}
		var queue := ["start"]
		while not queue.is_empty():
			var c: String = queue.pop_front()
			var next: Array = adj.get(c, []).duplicate()
			next.sort_custom(func(a, b): return ids.find(a) < ids.find(b))
			for nb in next:
				if not seen.has(nb):
					seen[nb] = true
					queue.append(nb)
					order.append(nb)
		for i in ids:   # levels no road reaches go last
			if not seen.has(i):
				order.append(i)
		var codes := {}
		var k := 0
		for i in order:
			if str(nodes[ids.find(i)].get("file", "")) != "":
				k += 1
				codes[i] = "%d.%d" % [mi + 1, k]
		_codes[m["id"]] = codes
	return str(_codes[m["id"]].get(id, ""))


## What a start or end spot's gate shows (MapGate.mode).
func _gate_mode(kind: String) -> String:
	if kind == "end":
		return "next" if map_index + 1 < maps.size() else "last"
	return "back" if map_index > 0 else "first"


## Through a start or end gate: the end goes on to the next map, arriving at
## its start; the start goes back to the map before, arriving at its end.
func _through_gate(kind: String) -> void:
	var to := map_index + (1 if kind == "end" else -1)
	if to < 0 or to >= maps.size():
		return
	var land := Campaign.node_index(maps[to], "start" if kind == "end" else "end")
	if land >= 0:
		map_spots[maps[to]["id"]] = maps[to]["nodes"][land]["slot"]
	Sfx.play("50-menu-pick")
	_go(func(): _show_map(to))


## From a preview into its level: the matrix zooms in until the preview is
## the level's board at play size, the neighbours and the blur fading away.
func _zoom_into_level(node: Dictionary) -> void:
	var w := _pv_world
	var pvb := _pv_board
	world.remove_child(w)   # keep the matrix through the zoom
	_show_level(node)       # the level is already on screen: no transition
	world.add_child(w)
	world.move_child(w, 0)
	_pv_world = null
	pvb.visible = false
	_pv_zooming = pvb
	var to_pos := board.position
	var to_sc := board.scale.x
	var from_pos := w.position + w.scale.x * pvb.position
	var from_sc := w.scale.x * pvb.scale.x
	var b := board
	var place := func(t: float):
		if not is_instance_valid(b) or not is_instance_valid(w):
			return
		var sc := lerpf(from_sc, to_sc, t)
		b.scale = Vector2(sc, sc)
		b.position = from_pos.lerp(to_pos, t)
		var z := sc / pvb.scale.x
		w.scale = Vector2(z, z)
		w.position = b.position - z * pvb.position
	place.call(0.0)
	_fade_blur(1.0, 0.0, LEVEL_ZOOM)
	if _pv_tween:
		_pv_tween.kill()
	_pv_tween = create_tween().set_parallel(true)
	_pv_tween.tween_method(place, 0.0, 1.0, LEVEL_ZOOM).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_pv_tween.tween_property(w, "modulate:a", 0.0, LEVEL_ZOOM).set_ease(Tween.EASE_IN)
	_pv_tween.chain().tween_callback(func():
		_pv_zooming = null
		w.queue_free()
		if is_instance_valid(b):
			b.position = to_pos
			b.scale = Vector2(to_sc, to_sc))


## Back from a won level to its preview: the board shrinks back into the
## matrix (and fades into the preview's board), the blur fading in.
func _zoom_out_of_level() -> void:
	var old := board
	var from_pos := old.position
	var from_sc := old.scale.x
	world.remove_child(old)
	_show_map(map_index)   # previewing: builds the preview at rest
	if not is_instance_valid(_pv_world) or _pv_board == null:
		old.queue_free()
		return
	world.add_child(old)   # on top
	var w := _pv_world
	var pvb := _pv_board
	_board_tiles_alpha(pvb, 0.0)   # the old board stands in for its tiles (and grid) until it lands (its bar shows)
	_pv_zooming = pvb
	var to_pos := w.position + w.scale.x * pvb.position
	var to_sc := w.scale.x * pvb.scale.x
	var place := func(t: float):
		if not is_instance_valid(old) or not is_instance_valid(w):
			return
		var sc := lerpf(from_sc, to_sc, t)
		old.scale = Vector2(sc, sc)
		old.position = from_pos.lerp(to_pos, t)
		var z := sc / pvb.scale.x
		w.scale = Vector2(z, z)
		w.position = old.position - z * pvb.position
	place.call(0.0)
	_fade_blur(0.0, 1.0, LEVEL_ZOOM)
	if _pv_tween:
		_pv_tween.kill()
	_pv_tween = create_tween().set_parallel(true)
	_pv_tween.tween_method(place, 0.0, 1.0, LEVEL_ZOOM).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_pv_tween.chain().tween_callback(func():
		_pv_zooming = null
		_pv_apply(_pv_cam, _pv_screen_mid(), _pv_rest_zoom())
		_pop_reset(old, pvb))


const POP_OUT := 0.2      # the won board's moved pieces pop away
const POP_IN := 0.24      # and pop back in where the level starts
const POP_SPREAD := 0.12  # each piece a little after the last, at random

## A won level back on the map goes back to how it starts: every piece that
## moved pops away on the won board, then the start's pieces pop in, each with
## a pop.
func _pop_reset(old: Board, pvb: Board) -> void:
	if not is_instance_valid(pvb):
		if is_instance_valid(old):
			old.queue_free()
		return
	var moved := _moved_cells(old.state, pvb.state) if is_instance_valid(old) else []
	if moved.is_empty() or not is_instance_valid(old):
		if is_instance_valid(old):
			old.queue_free()
		_board_tiles_alpha(pvb, 1.0)
		return
	var delay := {}
	for i in moved:
		delay[i] = randf() * POP_SPREAD
	# 0 -> 1: a quick swell (to 1.18), then down to nothing; and the reverse
	var out_k := func(t: float) -> float:
		return lerpf(1.0, 1.18, t / 0.35) if t < 0.35 else lerpf(1.18, 0.0, (t - 0.35) / 0.65)
	var in_k := func(t: float) -> float:
		return lerpf(0.0, 1.18, t / 0.65) if t < 0.65 else lerpf(1.18, 1.0, (t - 0.65) / 0.35)
	var tw := create_tween()
	tw.tween_callback(func(): Sfx.play("63-pop"))
	tw.tween_method(func(t: float):
		if not is_instance_valid(old):
			return
		for i in moved:
			old.cell_scale[i] = out_k.call(clampf((t - delay[i]) / POP_OUT, 0.0, 1.0))
		old.queue_redraw(), 0.0, POP_OUT + POP_SPREAD, POP_OUT + POP_SPREAD)
	tw.tween_callback(func():
		if is_instance_valid(old):
			old.queue_free()
		if is_instance_valid(pvb):
			for i in moved:
				pvb.cell_scale[i] = 0.0
			_board_tiles_alpha(pvb, 1.0)
			pvb.queue_redraw()
		Sfx.play("63-pop"))
	tw.tween_method(func(t: float):
		if not is_instance_valid(pvb):
			return
		for i in moved:
			pvb.cell_scale[i] = in_k.call(clampf((t - delay[i]) / POP_IN, 0.0, 1.0))
		pvb.queue_redraw(), 0.0, POP_IN + POP_SPREAD, POP_IN + POP_SPREAD)
	tw.tween_callback(func():
		if is_instance_valid(pvb):
			pvb.cell_scale.clear()
			pvb.queue_redraw())


## Shows or hides board b's tiles and its grid (or glass) under them, but not
## its bar and stats. (Only hiding the board's own drawing left its grid
## showing under the board that stands in for it: two grids, brighter.)
func _board_tiles_alpha(b: Board, a: float) -> void:
	if not is_instance_valid(b):
		return
	b.self_modulate.a = a
	if b.state != null:
		b._update_glass()   # (a new board makes its grid a frame late: make it now)
	for c in [b._grid_layer, b._glass_rect]:
		if is_instance_valid(c):
			var ci: CanvasItem = c
			ci.modulate = Color(ci.modulate, a)


## Cells whose piece (block, piston, hold or cat) differs between two states
## of the same level.
func _moved_cells(a: LevelState, b: LevelState) -> Array:
	var out := []
	if a == null or b == null or a.width != b.width or a.height != b.height:
		return out
	var pa := {}
	var pb := {}
	for c in a.players:
		pa[a.idx(c)] = true
	for c in b.players:
		pb[b.idx(c)] = true
	for i in a.color_map.size():
		var ka := [a.color_map[i], a.hold_map[i], a.piston_map[i], pa.has(i)]
		var kb := [b.color_map[i], b.hold_map[i], b.piston_map[i], pb.has(i)]
		if ka != kb:
			out.append(i)
	return out


## Opens map node i's level in the editor (making the file if it has none);
## the editor's Back to map comes back to this level's preview.
func _open_in_editor(i: int) -> void:
	var m: Dictionary = maps[map_index]
	var n: Dictionary = m["nodes"][i]
	var path := str(n.get("file", ""))
	if path == "":
		path = Campaign.level_path(m, str(n["id"]))
	if not FileAccess.file_exists(path):
		var l := LevelData.create(12, 8)
		l["name"] = "%s %s" % [str(m.get("title", "")), str(n["id"]).trim_prefix("n")]
		Campaign.write_level(path, l)
	n["file"] = path
	Campaign.save_map(m)
	Campaign.edit_return = {"map": map_index, "node": str(n["id"]), "path": path, "preview": previewing}
	_go(func(): get_tree().change_scene_to_file(EDITOR_SCENE))


# ---------------------------------------------------------- status bar
## Line corners in the map screen's top left and bottom right: green once the
## level you're on is solved, grey while it isn't, tapering off along the
## edges. Their colour follows you as you travel.
var _status_bar: StatusBar
const UNFINISHED_COL := Color("8c8c99")   # the corners on a level not yet finished: grey
var _status_col := Color(UNFINISHED_COL, 0.0)


func _update_status_bar(delta: float) -> void:
	if _pv_ui == null:
		return
	if _status_bar == null:
		_status_bar = StatusBar.new()
		_pv_ui.add_child(_status_bar)
	var want := Color(_status_col, 0.0)
	if screen == Screen.MAP and overworld != null and _pv_node >= 0 and maps.size() > map_index:
		var m: Dictionary = maps[map_index]
		var n: Dictionary = m["nodes"][_pv_node]
		want = LevelBar.SOLVED if completed.has("%s/%s" % [m["id"], n["id"]]) else UNFINISHED_COL
	var k := 1.0 - exp(-delta * 6.0)
	_status_col = _status_col.lerp(want, k)
	# the small corners on the level you're on: where its board is on screen
	var cur = _pv_items.get(_pv_node)
	var on := is_instance_valid(cur) and cur is Board and (cur as Board).state != null \
		and not is_instance_valid(_pv_zooming) and _pv_ui.visible
	var rect := _status_bar.board_rect
	if on:
		var bd: Board = cur
		var to_ui := _status_bar.get_global_transform_with_canvas().affine_inverse() * bd.get_global_transform_with_canvas()
		rect = to_ui * Rect2(Vector2(bd.state.origin) * Board.CELL, bd.pixel_size())
	var ba := move_toward(_status_bar.board_a, (cur as CanvasItem).modulate.a if on else 0.0, delta * 5.0)
	var sa := move_toward(_status_bar.screen_a, 1.0 if screen_corners else 0.0, delta * 5.0)
	if not board_corners:
		ba = move_toward(_status_bar.board_a, 0.0, delta * 5.0)
	if not _status_col.is_equal_approx(_status_bar.col) or rect != _status_bar.board_rect or ba != _status_bar.board_a \
			or sa != _status_bar.screen_a:
		_status_bar.screen_a = sa
		_status_bar.col = _status_col
		_status_bar.board_rect = rect
		_status_bar.board_a = ba
		_status_bar.queue_redraw()


class StatusBar extends Control:
	## Every corner is pixel art: art pixels PX screen pixels across, rounded
	## to whole pixels of the real window (so every one is the same size) and
	## snapped to them. Each arm is thickest at the corner and steps down a
	## pixel at a time, ending in dots.
	const PX := 3.0
	const INSET := 24.0      # the screen corners' distance in from the edges
	const BIG_THICK := 3     # the screen corners: pixels thick at the corner
	const BIG_X := 560.0     # how far they run along the top or bottom edge
	const BIG_Y := 340.0     # and down or up the side
	const SMALL_THICK := 2   # the board's corners
	const SMALL_LEN := 76    # pixels along each side
	const GAP := 8           # pixels between the board and its corners: as far as the screen's corners are from its edges (INSET)
	## The light's layers: [share of the reach, strength, colour]. A warm,
	## nearly white core by the line, through warm green, out to a long faint
	## green. Added together they fall off softly, like light.
	const LIGHT_LAYERS := [
		[0.06, 0.75, Color("fff4c8")],
		[0.16, 0.45, Color("e2f5b0")],
		[0.38, 0.28, Color("a8e0a0")],
		[0.7, 0.16, Color("8ccda0")],
		[1.0, 0.1, Color("7cc49a")],
	]
	const BIG_GLOW := 44.0          # art pixels: the screen's corners light nearly to the board's
	const SMALL_GLOW := 40.0
	var _glows := []
	var _light: Control
	var col := Color(0, 0, 0, 0)
	## The level you're on, on screen (this control's space), and how much its
	## corners show.
	var board_rect := Rect2()
	var board_a := 0.0
	var screen_a := 1.0   # how much the screen's corners show (Settings)

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
		_light = Control.new()   # the corners' light, added onto the screen
		_light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_light.show_behind_parent = true
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_light.material = m
		_light.draw.connect(_draw_light)
		add_child(_light)

	func _draw() -> void:
		_glows.clear()
		if _light:
			_light.queue_redraw()   # (it draws what this fills in below)
		if col.a <= 0.002:
			return
		var ft := get_viewport().get_final_transform() * get_global_transform_with_canvas()
		var sc := ft.get_scale().x
		var p := maxf(1.0, roundf(PX * sc)) / sc    # one art pixel, in this control's space
		var c := Color(col, col.a * 0.95 * screen_a)
		# the screen's top left and bottom right
		if screen_a > 0.002:
			var tl := _snap(ft, Vector2(INSET, INSET))
			var br := _snap(ft, size - Vector2(INSET, INSET))
			var nx := int(roundf(BIG_X / p))
			var ny := int(roundf(BIG_Y / p))
			var ga := col.a * screen_a
			_glow(tl, 1.0, nx, ny, BIG_THICK, 1.0, BIG_GLOW, p, ga)    # into the screen
			_glow(br, -1.0, nx, ny, BIG_THICK, 1.0, BIG_GLOW, p, ga)
			_corner(tl, 1.0, nx, ny, BIG_THICK, p, c)
			_corner(br, -1.0, nx, ny, BIG_THICK, p, c)
		# the board's
		if board_a > 0.002 and board_rect.size.x > 0.0:
			var bc := Color(col, col.a * board_a)
			var off := Vector2(p, p) * (GAP + SMALL_THICK)
			var btl := _snap(ft, board_rect.position - off)
			var bbr := _snap(ft, board_rect.end + off)
			_glow(btl, 1.0, SMALL_LEN, SMALL_LEN, SMALL_THICK, -1.0, SMALL_GLOW, p, col.a * board_a)   # away from the board
			_glow(bbr, -1.0, SMALL_LEN, SMALL_LEN, SMALL_THICK, -1.0, SMALL_GLOW, p, col.a * board_a)
			_corner(btl, 1.0, SMALL_LEN, SMALL_LEN, SMALL_THICK, p, bc)
			_corner(bbr, -1.0, SMALL_LEN, SMALL_LEN, SMALL_THICK, p, bc)

	## Light from a corner, on one side of its two arms: `side` 1 on the inside
	## of the corner (the screen's corners: towards the middle), -1 on the
	## outside (the board's: away from the board), reaching `g` art pixels.
	## Drawn added onto what's behind (light, not paint) in layers: a hot, warm
	## core against the line and wider, fainter green falloff, so it fades
	## out like light does. It thins along the arm the way the line does.
	func _glow(at: Vector2, d: float, nx: int, ny: int, thick: int, side: float, g: float, p: float, a: float) -> void:
		if a > 0.002:
			_glows.append([at, d, nx, ny, thick, side, g, p, a])

	func _draw_light() -> void:
		for gl in _glows:
			for layer in LIGHT_LAYERS:
				var w: float = gl[6] * layer[0]
				var c: Color = Color(layer[2], layer[1] * gl[8])
				_light_arm(gl[0], gl[1], true, gl[2], gl[4], gl[5], w, gl[7], c)
				_light_arm(gl[0], gl[1], false, gl[3], gl[4], gl[5], w, gl[7], c)
				if gl[5] < 0.0:   # round the outside of the corner itself
					var at: Vector2 = gl[0]
					var q: float = gl[7] * gl[1]
					var z := Color(c, 0.0)
					for k in 6:   # a quarter fan
						var a0 := PI + k * PI / 12.0
						var a1 := PI + (k + 1) * PI / 12.0
						_light.draw_polygon(PackedVector2Array([at, at + Vector2(cos(a0), sin(a0)) * w * q, at + Vector2(cos(a1), sin(a1)) * w * q]),
							PackedColorArray([c, z, z]))

	func _light_arm(at: Vector2, d: float, along_x: bool, n: int, thick: int, side: float, g: float, p: float, c: Color) -> void:
		const SEG := 24
		var from := 0.0
		if side > 0.0 and not along_x:
			from = thick   # the inside of the second arm starts below the first arm
		var pt := func(i: float, w: float) -> Vector2:
			var v := Vector2(i, w) if along_x else Vector2(w, i)
			return at + v * p * d
		var z := Color(c, 0.0)
		for s in SEG:
			var i0 := lerpf(from, n, float(s) / SEG)
			var i1 := lerpf(from, n, float(s + 1) / SEG)
			var f0 := pow(clampf(1.0 - i0 / n, 0.0, 1.0), 0.6)
			var f1 := pow(clampf(1.0 - i1 / n, 0.0, 1.0), 0.6)
			var near := float(thick) if side > 0.0 else 0.0
			var far := near + g * side
			_light.draw_polygon(PackedVector2Array([pt.call(i0, near), pt.call(i1, near), pt.call(i1, far), pt.call(i0, far)]),
				PackedColorArray([Color(c, c.a * f0), Color(c, c.a * f1), z, z]))

	## A point moved onto the real window's pixel grid.
	func _snap(ft: Transform2D, at: Vector2) -> Vector2:
		return ft.affine_inverse() * (ft * at).round()

	## A corner from its outer point: `d` 1 runs right and down (a top left
	## corner), -1 left and up (a bottom right one). nx and ny pixels long.
	func _corner(at: Vector2, d: float, nx: int, ny: int, thick: int, p: float, c: Color) -> void:
		for i in nx:
			var t := _thick(i, nx, thick)
			if t > 0:
				_block(at, d, Vector2(i, 0), Vector2(1, t), p, c)
		for i in range(thick, ny):   # (the first rows are the other arm's)
			var t := _thick(i, ny, thick)
			if t > 0:
				_block(at, d, Vector2(0, i), Vector2(t, 1), p, c)

	## A block of w by h pixels, `at` pixels in from the corner.
	func _block(corner: Vector2, d: float, at: Vector2, wh: Vector2, p: float, c: Color) -> void:
		var r := Rect2(corner + at * p * d, wh * p * d).abs()
		draw_rect(r, c)

	## An arm's thickness i pixels along: full at the corner, a pixel less at
	## a time, then a dashed end.
	func _thick(i: int, n: int, thick: int) -> int:
		var f := 1.0 - float(i) / n
		if f < maxf(0.12, 10.0 / n):   # the last stretch (at least ten pixels): dashed
			return 1 if (n - 1 - i) % 4 < 2 else 0   # dashes two pixels long, two apart
		return clampi(ceili(thick * pow(f, 0.8) - 0.001), 1, thick)
