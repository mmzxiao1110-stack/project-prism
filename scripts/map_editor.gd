class_name MapEditor
extends Control
## The map creator (Maps button in the level editor). Build the campaign maps:
## place level squares, a start and an end, join them with roads, name every
## stop, pick the level each square opens, set the order, the background and
## the road style, then walk the map as the slime to test it.
##
## Maps live in levels/campaign/maps.json (see MapData). Every edit can be
## undone; Save writes the file.

signal closed
signal play_level(path: String, node_id: String)
signal edit_level(path: String)

const TOP_H := 76.0
const STATUS_H := 40.0
const GAP := 16.0
const TOOLS := [
	["move", "Move", "V", "Click a stop to select it, drag it to move it"],
	["level", "Level", "L", "Click an empty cell to add a level square"],
	["start", "Start", "S", "Where the slime starts (one per map)"],
	["end", "End", "G", "The way out: it can lead to another map"],
	["road", "Road", "R", "Click one stop, then another, to join them. Click the same pair again to remove the road"],
	["erase", "Erase", "X", "Click a stop or a road to remove it (right-click also erases)"],
]

var host: Node        # the level editor: shared UI helpers, sky and toasts
var maps: Array = []
var map_i := 0
var world: Overworld
var tool := "move"
var testing := false
var test_done := {}
var dirty := false

var _undo: Array = []
var _redo: Array = []
var _dragging := -1
var _drag_moved := false
var _panning := false
var _view_custom := false
var _built := false

# UI
var _canvas: Control
var _top: PanelContainer
var _left: PanelContainer
var _right: PanelContainer
var _status: Label
var _map_pick: OptionButton
var _mode_edit: Button
var _mode_test: Button
var _tool_buttons := {}
var _name_edit: LineEdit
var _sub_edit: LineEdit
var _theme_pick: OptionButton
var _style_dotted: Button
var _style_dashed: Button
var _names_toggle: CheckButton
var _sel_card: VBoxContainer
var _sel_info: Label
var _sel_name: LineEdit
var _sel_level: OptionButton
var _sel_level_row: Control
var _sel_to: OptionButton
var _sel_to_row: Control
var _order_list: VBoxContainer
var _all_open: CheckButton
var _level_paths: Array = []   # option index -> path in _sel_level


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Opens the map creator (loads maps.json the first time).
func open() -> void:
	if not _built:
		maps = MapData.load_all()
		if maps.is_empty():
			maps.append(MapData.new_map("map1", "New map"))
		_build()
		_built = true
	visible = true
	world.visible = true
	_set_testing(false)
	_refresh_all()
	_fit()


func close() -> void:
	if dirty:
		autosave()
	visible = false
	world.visible = false
	closed.emit()


func cur() -> Dictionary:
	return maps[map_i]


# ------------------------------------------------------------------- history

func _snapshot() -> void:
	_undo.append([map_i, maps.duplicate(true)])
	if _undo.size() > 200:
		_undo.pop_front()
	_redo.clear()
	_changed()


## Every change saves itself a moment later (and when you leave or quit).
func _changed() -> void:
	dirty = true
	_autosave_t = 1.0


var _autosave_t := -1.0
func _process(delta: float) -> void:
	if _autosave_t > 0.0:
		_autosave_t -= delta
		if _autosave_t <= 0.0:
			autosave()


func autosave() -> void:
	_autosave_t = -1.0
	if not dirty:
		return
	MapData.save_all(maps)   # writes the user copy even if the game folder is read-only
	dirty = false
	_update_status()


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append([map_i, maps.duplicate(true)])
	var s: Array = _undo.pop_back()
	map_i = s[0]
	maps = s[1]
	world.selected = -1
	_refresh_all()


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append([map_i, maps.duplicate(true)])
	var s: Array = _redo.pop_back()
	map_i = s[0]
	maps = s[1]
	world.selected = -1
	_refresh_all()


func save() -> void:
	var err := MapData.save_all(maps)
	if err != "":
		host._toast(err)
		return
	dirty = false
	_refresh_all()
	host._toast("Maps saved  ·  %d map%s" % [maps.size(), "" if maps.size() == 1 else "s"])


# ---------------------------------------------------------------------- maps

func new_map() -> void:
	_snapshot()
	var k := maps.size() + 1
	var ids := {}
	for m in maps:
		ids[str(m["id"])] = true
	while ids.has("map%d" % k):
		k += 1
	maps.append(MapData.new_map("map%d" % k, "Map %d" % k))
	map_i = maps.size() - 1
	world.selected = -1
	_refresh_all()
	_fit()


func delete_map() -> void:
	if maps.size() <= 1:
		host._toast("A campaign needs at least one map")
		return
	_snapshot()
	maps.remove_at(map_i)
	map_i = clampi(map_i, 0, maps.size() - 1)
	world.selected = -1
	_refresh_all()
	_fit()
	host._toast("Map deleted  ·  Ctrl+Z brings it back")


func move_map(delta: int) -> void:
	var to := map_i + delta
	if to < 0 or to >= maps.size():
		return
	_snapshot()
	var m = maps.pop_at(map_i)
	maps.insert(to, m)
	map_i = to
	_refresh_all()


func _pick_map(i: int) -> void:
	map_i = i
	world.selected = -1
	world.road_from = -1
	_refresh_all()
	_fit()


# --------------------------------------------------------------------- stops

func _add_stop(kind: String, c: Vector2i) -> void:
	_snapshot()
	var m := cur()
	if kind == "start":
		var s := -1
		for i in m["nodes"].size():
			if str(m["nodes"][i]["kind"]) == "start":
				s = i
		if s >= 0:
			# One start per map: move it here instead.
			m["nodes"][s]["cell"] = [c.x, c.y]
			world.selected = s
			_refresh_all()
			return
	var prefix: String = {"level": "n", "start": "start", "end": "end"}[kind]
	var n := {"id": MapData.unique_id(m, prefix), "kind": kind, "cell": [c.x, c.y]}
	if kind == "level":
		n["name"] = ""
	m["nodes"].append(n)
	world.selected = m["nodes"].size() - 1
	_refresh_all()


func _erase_at(local: Vector2) -> void:
	var m := cur()
	var i := world.index_at(world.cell_at(local))
	if i >= 0:
		_snapshot()
		MapData.remove_node(m, i)
		world.selected = -1
		world.road_from = -1
		_refresh_all()
		return
	var best := -1
	var best_d := Overworld.CELL * 0.3
	for k in m["links"].size():
		var l: Array = m["links"][k]
		var a := world.cell_center(MapData.cell_of(m["nodes"][int(l[0])]))
		var b := world.cell_center(MapData.cell_of(m["nodes"][int(l[1])]))
		var d := Geometry2D.get_closest_point_to_segment(local, a, b).distance_to(local)
		if d < best_d:
			best_d = d
			best = k
	if best >= 0:
		_snapshot()
		m["links"].remove_at(best)
		_refresh_all()


func _road_click(i: int) -> void:
	if i < 0:
		world.road_from = -1
		return
	if world.road_from < 0 or world.road_from == i:
		world.road_from = i
		world.selected = i
		_refresh_selection()
		return
	_snapshot()
	var m := cur()
	var a := world.road_from
	if MapData.has_link(m, a, i):
		var keep := []
		for l in m["links"]:
			if not ((int(l[0]) == a and int(l[1]) == i) or (int(l[0]) == i and int(l[1]) == a)):
				keep.append(l)
		m["links"] = keep
	else:
		m["links"].append([a, i])
	# Keep drawing from the stop you just reached, so a path is click, click, click.
	world.road_from = i
	world.selected = i
	_refresh_all()


func delete_selected() -> void:
	if world.selected < 0:
		return
	_snapshot()
	MapData.remove_node(cur(), world.selected)
	world.selected = -1
	world.road_from = -1
	_refresh_all()


func _move_level(delta: int, i: int) -> void:
	# Swap with the previous / next level square in the list.
	var nodes: Array = cur()["nodes"]
	var j := i + delta
	while j >= 0 and j < nodes.size() and str(nodes[j]["kind"]) != "level":
		j += delta
	if j < 0 or j >= nodes.size():
		return
	_snapshot()
	MapData.move_node(cur(), i, j)
	if world.selected == i:
		world.selected = j
	elif world.selected == j:
		world.selected = i
	_refresh_all()


# ---------------------------------------------------------------------- test

func _set_testing(on: bool) -> void:
	testing = on
	_mode_edit.set_pressed_no_signal(not on)
	_mode_test.set_pressed_no_signal(on)
	world.editing = not on
	world.road_from = -1
	world.hover_cell = Vector2i(-99999, -99999)
	_left.visible = not on
	if on:
		world.all_open = _all_open.button_pressed
		world.setup(cur(), test_done, Vector2i(-99999, -99999))
	else:
		world.all_open = false
		world.completed = {}
	_update_status()


## Called by the level editor after a level played from the map ends.
func level_result(node_id: String, won: bool) -> void:
	visible = true
	world.visible = true
	if won:
		test_done[node_id] = true
	world.completed = test_done
	host.sky.set_preset(str(cur().get("theme", "dream")))
	_fit()


func _test_key(k: InputEventKey) -> bool:
	var d := Vector2i.ZERO
	match k.keycode:
		KEY_W, KEY_UP: d = Vector2i.UP
		KEY_S, KEY_DOWN: d = Vector2i.DOWN
		KEY_A, KEY_LEFT: d = Vector2i.LEFT
		KEY_D, KEY_RIGHT: d = Vector2i.RIGHT
	if d != Vector2i.ZERO:
		if not world.moving():
			Sfx.play("01-move" if world.try_step(d) else "04-rotate-180")
		return true
	if k.keycode in [KEY_E, KEY_SPACE, KEY_ENTER] and not k.echo:
		var n := world.node_here()
		if n.is_empty():
			return true
		match str(n.get("kind", "level")):
			"level":
				var path := str(n.get("source", n.get("file", "")))
				if path == "" or not FileAccess.file_exists(path):
					host._toast("This square has no level yet  ·  pick one in the Selected card")
				else:
					Sfx.play("50-menu-pick")
					visible = false
					world.visible = false
					play_level.emit(path, str(n["id"]))
			"end":
				var to := str(n.get("to", ""))
				var j := _map_index(to)
				if j >= 0:
					Sfx.play("50-menu-pick")
					map_i = j
					_refresh_all()
					world.setup(cur(), test_done, Vector2i(-99999, -99999))
					_fit()
				else:
					host._toast("The end of this map  ·  set where it leads in the Selected card")
		return true
	return false


func _map_index(id: String) -> int:
	for i in maps.size():
		if str(maps[i]["id"]) == id:
			return i
	return -1


# --------------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var handled := true
	if k.ctrl_pressed or k.meta_pressed:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_S:
				save()
			_:
				handled = false
	elif k.keycode == KEY_TAB and not k.echo:
		_set_testing(not testing)
	elif testing:
		if k.keycode == KEY_ESCAPE:
			_set_testing(false)
		else:
			handled = _test_key(k)
	else:
		match k.keycode:
			KEY_V: _set_tool("move")
			KEY_L: _set_tool("level")
			KEY_S: _set_tool("start")
			KEY_G: _set_tool("end")
			KEY_R: _set_tool("road")
			KEY_X: _set_tool("erase")
			KEY_F:
				_view_custom = false
				_fit()
			KEY_DELETE, KEY_BACKSPACE: delete_selected()
			KEY_ESCAPE:
				if world.road_from >= 0:
					world.road_from = -1
				elif world.selected >= 0:
					world.selected = -1
					_refresh_selection()
				else:
					close()
			_:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _on_canvas_input(event: InputEvent) -> void:
	var local := world.get_local_mouse_position()
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.pressed and (b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_zoom(b.position + _canvas.position, 1.12 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			return
		if b.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = b.pressed
			return
		if testing:
			return
		if b.button_index == MOUSE_BUTTON_RIGHT and b.pressed:
			_erase_at(local)
			return
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if not b.pressed:
			_dragging = -1
			return
		var c := world.cell_at(local)
		var i := world.index_at(c)
		match tool:
			"move":
				world.selected = i
				_dragging = i
				_drag_moved = false
				_refresh_selection()
			"level", "start", "end":
				if i >= 0:
					world.selected = i
					_refresh_selection()
				else:
					_add_stop(tool, c)
			"road":
				_road_click(i)
			"erase":
				_erase_at(local)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			world.position += mm.relative
			_view_custom = true
			return
		world.hover_cell = world.cell_at(local)
		if _dragging >= 0 and tool == "move":
			var c := world.cell_at(local)
			if world.index_at(c) < 0:
				if not _drag_moved:
					_snapshot()
					_drag_moved = true
				cur()["nodes"][_dragging]["cell"] = [c.x, c.y]
				_changed()


func _zoom(at: Vector2, factor: float) -> void:
	var s := clampf(world.scale.x * factor, 0.2, 3.0)
	var f := s / world.scale.x
	world.position = at + (world.position - at) * f
	world.scale = Vector2(s, s)
	_view_custom = true


func _fit() -> void:
	if world == null or _canvas == null:
		return
	if _view_custom:
		return
	var area := Rect2(_canvas.position, _canvas.size)
	if area.size.x < 10:
		var vp := get_viewport_rect().size
		area = Rect2(Vector2(GAP * 2 + 200, TOP_H + GAP), vp - Vector2(GAP * 4 + 200 + 340, TOP_H + STATUS_H + GAP * 2))
	if cur()["nodes"].is_empty():
		world.scale = Vector2.ONE
		world.position = area.get_center().round()
		return
	world.fit(area)


func _set_tool(t: String) -> void:
	tool = t
	world.road_from = -1
	for key in _tool_buttons:
		(_tool_buttons[key] as Button).set_pressed_no_signal(key == t)
	_update_status()


# ------------------------------------------------------------------------ UI

func _build() -> void:
	world = Overworld.new()
	world.editing = true
	world.visible = false
	host.add_child(world)
	host.move_child(world, host.board.get_index() + 1)

	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.anchor_right = 1
	_canvas.anchor_bottom = 1
	_canvas.offset_top = TOP_H
	_canvas.offset_bottom = -STATUS_H
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_exited.connect(func(): world.hover_cell = Vector2i(-99999, -99999))
	_canvas.resized.connect(func(): _fit())
	add_child(_canvas)

	_build_top()
	_build_left()
	_build_right()
	_build_status()
	_set_tool("move")


func _build_top() -> void:
	_top = PanelContainer.new()
	_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top.custom_minimum_size.y = TOP_H
	_top.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 0, UITheme.BORDER, 0, Vector4(20, 10, 20, 10)))
	add_child(_top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	_top.add_child(bar)
	bar.add_child(host._button("◀  Levels", close, "Back to the level editor   [Esc]"))
	bar.add_child(host._label("MAP", 16, UITheme.ACCENT))
	_map_pick = OptionButton.new()
	_map_pick.focus_mode = Control.FOCUS_NONE
	_map_pick.custom_minimum_size = Vector2(240, 42)
	_map_pick.item_selected.connect(_pick_map)
	bar.add_child(_map_pick)
	bar.add_child(host._button("◀", func(): move_map(-1), "Move this map earlier in the campaign"))
	bar.add_child(host._button("▶", func(): move_map(1), "Move this map later in the campaign"))
	bar.add_child(host._button("New map", new_map))
	bar.add_child(host._button("Delete map", delete_map))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	_mode_edit = host._segment("Edit", true)
	_mode_test = host._segment("Test", false)
	_mode_edit.pressed.connect(func(): _set_testing(false))
	_mode_test.pressed.connect(func(): _set_testing(true))
	seg.add_child(_mode_edit)
	seg.add_child(_mode_test)
	bar.add_child(seg)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer2)
	bar.add_child(host._button("↶  Undo", undo, "[Ctrl+Z]"))
	bar.add_child(host._button("↷  Redo", redo, "[Ctrl+Y]"))
	var sv: Button = host._button("Save", save, "Write levels/campaign/maps.json   [Ctrl+S]")
	sv.add_theme_color_override("font_color", UITheme.ACCENT)
	bar.add_child(sv)


func _panel(left: bool, width: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 16, UITheme.BORDER, 1, Vector4(16, 16, 16, 16)))
	p.anchor_top = 0
	p.anchor_bottom = 1
	p.offset_top = TOP_H + GAP
	p.offset_bottom = -STATUS_H - GAP
	if left:
		p.offset_left = GAP
		p.offset_right = GAP + width
	else:
		p.anchor_left = 1
		p.anchor_right = 1
		p.offset_left = -GAP - width
		p.offset_right = -GAP
	add_child(p)
	return p


func _build_left() -> void:
	_left = _panel(true, 200)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_left.add_child(col)
	col.add_child(host._section_label("TOOLS"))
	var group := ButtonGroup.new()
	for t in TOOLS:
		var b := Button.new()
		b.text = "%s   %s" % [t[1], t[2]]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 44
		b.tooltip_text = t[3]
		b.pressed.connect(_set_tool.bind(t[0]))
		col.add_child(b)
		_tool_buttons[t[0]] = b
	var tip: Label = host._hint("Wheel zooms, middle-drag pans, F fits. Tab tests the map.")
	tip.custom_minimum_size.x = 160
	col.add_child(tip)


func _build_right() -> void:
	_right = _panel(false, 340)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)

	# Map
	var mc: VBoxContainer = host._card(col, "MAP")
	mc.add_child(host._label("Name", 14, UITheme.MUTED))
	_name_edit = LineEdit.new()
	_name_edit.text_changed.connect(func(t):
		_snapshot_once("name")
		cur()["name"] = t
		_refresh_map_pick())
	mc.add_child(_name_edit)
	mc.add_child(host._label("Subtitle", 14, UITheme.MUTED))
	_sub_edit = LineEdit.new()
	_sub_edit.placeholder_text = "shown when you arrive"
	_sub_edit.text_changed.connect(func(t):
		_snapshot_once("sub")
		cur()["subtitle"] = t)
	mc.add_child(_sub_edit)
	mc.add_child(host._label("Background", 14, UITheme.MUTED))
	_theme_pick = OptionButton.new()
	_theme_pick.focus_mode = Control.FOCUS_NONE
	_theme_pick.custom_minimum_size.y = 42
	for p in PixelSky.PRESET_ORDER:
		_theme_pick.add_icon_item(host._dot_icon(Color(PixelSky.PRESETS[p]["you"]), Color(PixelSky.PRESETS[p]["special"])), p.capitalize())
	_theme_pick.item_selected.connect(func(i):
		_snapshot()
		cur()["theme"] = PixelSky.PRESET_ORDER[i]
		host.sky.set_preset(PixelSky.PRESET_ORDER[i]))
	mc.add_child(_theme_pick)
	mc.add_child(host._label("Roads", 14, UITheme.MUTED))
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	_style_dotted = host._segment("Dotted", true)
	_style_dashed = host._segment("Dashed", false)
	_style_dotted.pressed.connect(func(): _set_style("dotted"))
	_style_dashed.pressed.connect(func(): _set_style("dashed"))
	seg.add_child(_style_dotted)
	seg.add_child(_style_dashed)
	mc.add_child(seg)
	_names_toggle = CheckButton.new()
	_names_toggle.text = "Show names"
	_names_toggle.focus_mode = Control.FOCUS_NONE
	_names_toggle.toggled.connect(func(on):
		_snapshot()
		cur()["show_names"] = on)
	mc.add_child(_names_toggle)

	# Selected stop
	_sel_card = host._card(col, "SELECTED")
	_sel_info = host._label("", 16, UITheme.TEXT)
	_sel_card.add_child(_sel_info)
	_sel_card.add_child(host._label("Name", 14, UITheme.MUTED))
	_sel_name = LineEdit.new()
	_sel_name.text_changed.connect(func(t):
		if world.selected >= 0:
			_snapshot_once("node_name_%d" % world.selected)
			cur()["nodes"][world.selected]["name"] = t)
	_sel_card.add_child(_sel_name)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	lv.add_child(host._label("Level", 14, UITheme.MUTED))
	_sel_level = OptionButton.new()
	_sel_level.focus_mode = Control.FOCUS_NONE
	_sel_level.custom_minimum_size.y = 42
	_sel_level.clip_text = true
	_sel_level.item_selected.connect(_on_level_picked)
	lv.add_child(_sel_level)
	lv.add_child(host._button("Edit this level", _edit_selected_level, "Open it in the level editor"))
	_sel_level_row = lv
	_sel_card.add_child(lv)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 8)
	tv.add_child(host._label("Leads to", 14, UITheme.MUTED))
	_sel_to = OptionButton.new()
	_sel_to.focus_mode = Control.FOCUS_NONE
	_sel_to.custom_minimum_size.y = 42
	_sel_to.item_selected.connect(_on_to_picked)
	tv.add_child(_sel_to)
	_sel_to_row = tv
	_sel_card.add_child(tv)
	_sel_card.add_child(host._button("Delete stop", delete_selected, "[Delete]"))

	# Order
	var oc: VBoxContainer = host._card(col, "LEVEL ORDER")
	oc.add_child(host._hint("Squares are numbered in this order."))
	_order_list = VBoxContainer.new()
	_order_list.add_theme_constant_override("separation", 6)
	oc.add_child(_order_list)

	# Test
	var tc: VBoxContainer = host._card(col, "TEST")
	tc.add_child(host._hint("Tab or Test: walk the map as the slime. Arrows move along the roads, E enters a level, Esc goes back to editing."))
	_all_open = CheckButton.new()
	_all_open.text = "All stops open"
	_all_open.focus_mode = Control.FOCUS_NONE
	_all_open.toggled.connect(func(on):
		world.all_open = on and testing)
	tc.add_child(_all_open)
	tc.add_child(host._button("Reset test progress", func():
		test_done.clear()
		world.completed = test_done
		if testing:
			world.setup(cur(), test_done, Vector2i(-99999, -99999))))


func _build_status() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -STATUS_H
	bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 0, UITheme.BORDER, 0, Vector4(20, 0, 20, 0)))
	add_child(bar)
	_status = host._label("", 14, UITheme.MUTED)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_status)


var _once_key := ""
## Typing in a text box makes one undo step, not one per letter.
func _snapshot_once(key: String) -> void:
	if _once_key != key:
		_snapshot()
		_once_key = key
	_changed()


func _set_style(s: String) -> void:
	_snapshot()
	cur()["road_style"] = s
	_style_dotted.set_pressed_no_signal(s == "dotted")
	_style_dashed.set_pressed_no_signal(s == "dashed")


func _on_level_picked(idx: int) -> void:
	if world.selected < 0:
		return
	_snapshot()
	var n: Dictionary = cur()["nodes"][world.selected]
	var path := str(_level_paths[idx])
	if path == "":
		n.erase("source")
		n.erase("file")
	elif path.begins_with("user://"):
		n["source"] = path   # copied into the game folder on Save
	else:
		n.erase("source")
		n["file"] = path
	if path != "" and str(n.get("name", "")) == "":
		# Name the stop after its level, until you rename it.
		n["name"] = str(LevelData.load_file(path).get("name", ""))
	_refresh_all()


func _on_to_picked(idx: int) -> void:
	if world.selected < 0:
		return
	_snapshot()
	var n: Dictionary = cur()["nodes"][world.selected]
	if idx == 0:
		n.erase("to")
	else:
		var others := _other_maps()
		n["to"] = str(others[idx - 1]["id"])


func _other_maps() -> Array:
	var out := []
	for i in maps.size():
		if i != map_i:
			out.append(maps[i])
	return out


func _edit_selected_level() -> void:
	if world.selected < 0:
		return
	var n: Dictionary = cur()["nodes"][world.selected]
	var path := str(n.get("source", n.get("file", "")))
	if path == "" or not FileAccess.file_exists(path):
		host._toast("Pick a level for this square first")
		return
	visible = false
	world.visible = false
	edit_level.emit(path)


func _refresh_all() -> void:
	_once_key = ""
	MapData.normalize(cur())
	world.map = cur()
	if testing:
		world.setup(cur(), test_done, world.player)
	_refresh_map_pick()
	_name_edit.text = str(cur()["name"]) if _name_edit.text != str(cur()["name"]) else _name_edit.text
	_sub_edit.text = str(cur()["subtitle"]) if _sub_edit.text != str(cur()["subtitle"]) else _sub_edit.text
	_theme_pick.select(maxi(0, PixelSky.PRESET_ORDER.find(str(cur()["theme"]))))
	host.sky.set_preset(str(cur()["theme"]))
	_style_dotted.set_pressed_no_signal(str(cur()["road_style"]) == "dotted")
	_style_dashed.set_pressed_no_signal(str(cur()["road_style"]) == "dashed")
	_names_toggle.set_pressed_no_signal(bool(cur()["show_names"]))
	_refresh_selection()
	_refresh_order()
	_update_status()


func _refresh_map_pick() -> void:
	_map_pick.clear()
	for i in maps.size():
		var nm := str(maps[i]["name"])
		_map_pick.add_item("%d.  %s" % [i + 1, nm if nm != "" else "(no name)"])
	_map_pick.select(map_i)


func _refresh_selection() -> void:
	var i := world.selected
	var nodes: Array = cur()["nodes"]
	_sel_card.get_parent().visible = i >= 0 and i < nodes.size()
	if not _sel_card.get_parent().visible:
		return
	var n: Dictionary = nodes[i]
	var kind := str(n["kind"])
	var nums := MapData.numbers(cur())
	_sel_info.text = {"level": "Level %d" % int(nums.get(i, 0)), "start": "Start", "end": "End"}.get(kind, kind)
	if _sel_name.text != str(n.get("name", "")):
		_sel_name.text = str(n.get("name", ""))
	_sel_level_row.visible = kind == "level"
	_sel_to_row.visible = kind == "end"
	if kind == "level":
		_sel_level.clear()
		_level_paths = [""]
		_sel_level.add_item("— no level —")
		var current := str(n.get("source", n.get("file", "")))
		var found := 0
		var entries := []
		for e in LevelData.list_all():
			var label := str(e["name"]) if str(e["folder"]) == "" else "%s / %s" % [str(e["folder"]).replace("/", " / "), e["name"]]
			entries.append({"path": e["path"], "name": label})
		if current != "" and not current.begins_with("user://"):
			entries = [{"path": current, "name": "%s  (in the game)" % str(LevelData.load_file(current).get("name", current.get_file()))}] + entries
		for e in entries:
			_level_paths.append(e["path"])
			_sel_level.add_item(str(e["name"]))
			if str(e["path"]) == current:
				found = _level_paths.size() - 1
		_sel_level.select(found)
	if kind == "end":
		_sel_to.clear()
		_sel_to.add_item("— nowhere (the end) —")
		var sel := 0
		var others := _other_maps()
		for k in others.size():
			_sel_to.add_item(str(others[k]["name"]))
			if str(others[k]["id"]) == str(n.get("to", "")):
				sel = k + 1
		_sel_to.select(sel)


func _refresh_order() -> void:
	for c in _order_list.get_children():
		_order_list.remove_child(c)
		c.queue_free()
	var nodes: Array = cur()["nodes"]
	var nums := MapData.numbers(cur())
	if nums.is_empty():
		_order_list.add_child(host._label("No level squares yet", 14, UITheme.FAINT))
	for i in nodes.size():
		if not nums.has(i):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var nm := str(nodes[i].get("name", ""))
		var b := Button.new()
		b.text = "%d.  %s" % [nums[i], nm if nm != "" else "(no name)"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 38
		var idx: int = i
		b.pressed.connect(func():
			world.selected = idx
			_refresh_selection())
		if not (nodes[i].has("file") or nodes[i].has("source")):
			b.add_theme_color_override("font_color", UITheme.DANGER)
			b.tooltip_text = "No level picked yet"
		row.add_child(b)
		var up: Button = host._button("↑", func(): _move_level(-1, idx), "Earlier")
		up.custom_minimum_size = Vector2(38, 38)
		var dn: Button = host._button("↓", func(): _move_level(1, idx), "Later")
		dn.custom_minimum_size = Vector2(38, 38)
		row.add_child(up)
		row.add_child(dn)
		_order_list.add_child(row)


func _update_status() -> void:
	if _status == null:
		return
	if testing:
		_status.text = "Testing  ·  Arrows move along the roads  ·  E enters  ·  Esc / Tab back to editing"
		return
	var m := cur()
	var levels := MapData.numbers(m).size()
	var info := "%d level%s  ·  %d road%s%s" % [levels, "" if levels == 1 else "s", m["links"].size(),
		"" if m["links"].size() == 1 else "s", "  ·  saving…" if dirty else "  ·  saved"]
	for t in TOOLS:
		if t[0] == tool:
			_status.text = "%s  ·  %s        %s" % [t[1], t[3], info]
