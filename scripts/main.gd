extends Node2D
## Game controller: input, undo history, HUD, win screen and level select.
## The board fills the whole screen below the top bar; the screen edge is the
## border of the level.

const TOP_BAR_H := 96.0
const SAVE_PATH := "user://progress.cfg"
const BG_SHADER := preload("res://shaders/dream_waves.gdshader")

const C_PANEL := Color(0.03, 0.04, 0.10, 0.78)
const C_PANEL_BORDER := Color(0.55, 0.62, 0.95, 0.25)
const C_DIALOG := Color(0.06, 0.07, 0.16, 0.96)
const C_TEXT := Color("e8ecff")
const C_MUTED := Color("8d96c4")
const C_ACCENT := Color("9fe8e0")
const CONTROLS_TEXT := "WASD / Arrows  move\nE / Space  shift colours\nZ  undo     R  restart     Esc  levels"

var level_index := 0
var state: LevelState
var undo_stack: Array[Dictionary] = []
var won := false
var solved := {}  # level index -> true

var board: Board
var title_label: Label
var goal_row: HBoxContainer
var hint_panel: PanelContainer
var hint_label: Label
var moves_label: Label
var win_panel: Control
var win_title: Label
var win_button: Button
var select_panel: Control
var select_grid: GridContainer


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.02, 0.025, 0.07))
	_load_progress()
	_build_background()
	board = Board.new()
	add_child(board)
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	load_level(0)


# ---------------------------------------------------------------- game flow

func load_level(index: int) -> void:
	level_index = clampi(index, 0, Levels.count() - 1)
	state = Levels.make_state(level_index)
	undo_stack.clear()
	won = false
	board.set_state(state)
	win_panel.visible = false
	select_panel.visible = false
	var data: Dictionary = Levels.LEVELS[level_index]
	title_label.text = "%d  ·  %s" % [level_index + 1, data["name"]]
	hint_label.text = data.get("hint", "")
	hint_panel.visible = hint_label.text != ""
	hint_panel.modulate.a = 1.0
	_fill_swatches(goal_row, state.goal)
	_refresh_hud()
	_layout()


func _do_move(dir: Vector2i) -> void:
	var snap := state.snapshot()
	if state.try_move(dir):
		undo_stack.append(snap)
		_after_action(true)
	else:
		board.bump()
		board.queue_redraw()


func _do_interact() -> void:
	undo_stack.append(state.snapshot())
	state.interact()
	_after_action(false)


func _after_action(moved: bool) -> void:
	board.on_state_changed(moved)
	_refresh_hud()
	# Fade the hint once the player gets going so it doesn't hide the board.
	if undo_stack.size() == 2:
		create_tween().tween_property(hint_panel, "modulate:a", 0.0, 0.8)
	if state.is_won():
		_on_win()


func undo() -> void:
	if undo_stack.is_empty():
		return
	state.restore(undo_stack.pop_back())
	won = false
	win_panel.visible = false
	board.on_state_changed(false)
	_refresh_hud()


## Restart is itself undoable, like in Baba Is You.
func restart() -> void:
	if undo_stack.is_empty():
		return
	var fresh := Levels.make_state(level_index)
	undo_stack.append(state.snapshot())
	state.restore(fresh.snapshot())
	won = false
	win_panel.visible = false
	board.on_state_changed(false)
	_refresh_hud()


func _on_win() -> void:
	won = true
	solved[level_index] = true
	_save_progress()
	var last := level_index >= Levels.count() - 1
	win_title.text = "All puzzles solved!" if last else "Solved!"
	win_button.text = "Level select" if last else "Next level  ▶"
	win_panel.visible = true


func _on_win_button() -> void:
	if level_index >= Levels.count() - 1:
		_open_level_select()
	else:
		load_level(level_index + 1)


# -------------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var key: Key = event.keycode
	if select_panel.visible:
		if key == KEY_ESCAPE and not event.echo:
			select_panel.visible = false
			get_viewport().set_input_as_handled()
		return
	var handled := true
	match key:
		KEY_Z, KEY_BACKSPACE, KEY_U:
			undo()
		KEY_R:
			if not event.echo:
				restart()
		KEY_ESCAPE:
			if not event.echo:
				_open_level_select()
		KEY_ENTER, KEY_KP_ENTER:
			if won and not event.echo:
				_on_win_button()
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()
		return
	if won:
		return
	match key:
		KEY_W, KEY_UP:
			_do_move(Vector2i.UP)
		KEY_S, KEY_DOWN:
			_do_move(Vector2i.DOWN)
		KEY_A, KEY_LEFT:
			_do_move(Vector2i.LEFT)
		KEY_D, KEY_RIGHT:
			_do_move(Vector2i.RIGHT)
		KEY_E, KEY_SPACE:
			if not event.echo:
				_do_interact()
		_:
			return
	get_viewport().set_input_as_handled()


# ----------------------------------------------------------------------- UI

func _refresh_hud() -> void:
	moves_label.text = "Moves: %d" % undo_stack.size()


func _fill_swatches(row: HBoxContainer, colors: Array[int]) -> void:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	if colors.is_empty():
		var none := _label("—", 26, C_MUTED)
		none.custom_minimum_size = Vector2(44, 44)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(none)
		return
	for col in colors:
		var tr := TextureRect.new()
		tr.texture = Board.BLOCK_TEX[col]
		tr.custom_minimum_size = Vector2(52, 52)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tr)


## The board always fills the area under the top bar, edge to edge.
func _layout() -> void:
	if state == null:
		return
	var vp := get_viewport_rect().size
	var area := Vector2(vp.x, vp.y - TOP_BAR_H)
	var size := Vector2(state.width, state.height) * Board.CELL
	var sc := minf(area.x / size.x, area.y / size.y)
	board.scale = Vector2(sc, sc)
	board.position = Vector2((area.x - size.x * sc) * 0.5, TOP_BAR_H + (area.y - size.y * sc) * 0.5).round()


func _build_background() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = BG_SHADER
	rect.material = mat
	layer.add_child(rect)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	ui.add_child(root)

	# --- top bar ---
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.custom_minimum_size.y = TOP_BAR_H
	top.add_theme_stylebox_override("panel", _box(C_PANEL, 0, C_PANEL_BORDER, 0, 0, 0, 2, 22))
	root.add_child(top)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 28)
	top.add_child(bar)

	var left := VBoxContainer.new()
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.custom_minimum_size.x = 420
	left.add_theme_constant_override("separation", 0)
	bar.add_child(left)
	left.add_child(_label("PROJECT PRISM", 15, C_ACCENT))
	title_label = _label("", 30, C_TEXT)
	left.add_child(title_label)
	moves_label = _label("", 15, C_MUTED)
	left.add_child(moves_label)

	var center := HBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 14)
	bar.add_child(center)
	var goal_caption := _label("GOAL", 15, C_MUTED)
	goal_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(goal_caption)
	goal_row = HBoxContainer.new()
	goal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	goal_row.add_theme_constant_override("separation", 0)
	center.add_child(goal_row)

	var right := HBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size.x = 420
	bar.add_child(right)
	right.add_child(_button("Undo  (Z)", undo))
	right.add_child(_button("Restart  (R)", restart))
	right.add_child(_button("Levels", _open_level_select))

	# --- hint (floats over the bottom of the board, fades after a few moves) ---
	var hint_anchor := CenterContainer.new()
	hint_anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint_anchor.offset_top = -74
	hint_anchor.offset_bottom = -16
	hint_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hint_anchor)
	hint_panel = PanelContainer.new()
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.add_theme_stylebox_override("panel", _box(Color(0.03, 0.04, 0.10, 0.72), 14, C_PANEL_BORDER, 2, 2, 2, 2, 18))
	hint_anchor.add_child(hint_panel)
	hint_label = _label("", 20, C_TEXT)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_panel.add_child(hint_label)

	# --- win overlay ---
	win_panel = _overlay(root)
	var win_box := _dialog(win_panel)
	win_title = _label("Solved!", 44, C_TEXT)
	win_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_box.add_child(win_title)
	var win_sub := _label("Press Enter to continue, or Z to undo", 17, C_MUTED)
	win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_box.add_child(win_sub)
	win_button = _button("Next level  ▶", _on_win_button)
	win_box.add_child(win_button)

	# --- level select ---
	select_panel = _overlay(root)
	var sel_box := _dialog(select_panel)
	var sel_title := _label("Levels", 38, C_TEXT)
	sel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sel_box.add_child(sel_title)
	select_grid = GridContainer.new()
	select_grid.columns = 1
	select_grid.add_theme_constant_override("v_separation", 8)
	sel_box.add_child(select_grid)
	var controls := _label(CONTROLS_TEXT, 16, C_MUTED)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sel_box.add_child(controls)
	sel_box.add_child(_button("Close  (Esc)", func(): select_panel.visible = false))


func _open_level_select() -> void:
	for c in select_grid.get_children():
		c.queue_free()
	for i in Levels.count():
		var mark := "  ✓" if solved.has(i) else ""
		var b := _button("%d.  %s%s" % [i + 1, Levels.LEVELS[i]["name"], mark], load_level.bind(i))
		b.custom_minimum_size.x = 360
		select_grid.add_child(b)
	select_panel.visible = true
	win_panel.visible = false


func _overlay(root: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.05, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	root.add_child(dim)
	return dim


func _dialog(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(C_DIALOG, 18, C_PANEL_BORDER, 3, 3, 3, 3, 40))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	return box


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b


func _box(bg: Color, radius: int, border: Color, bl := 0, bt := 0, br := 0, bb := 0, pad := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.border_width_left = bl
	s.border_width_top = bt
	s.border_width_right = br
	s.border_width_bottom = bb
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.5
	s.content_margin_bottom = pad * 0.5
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_font_size("font_size", "Button", 19)
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color("0b0d1e"))
	t.set_stylebox("normal", "Button", _box(Color(0.14, 0.16, 0.30, 0.9), 10, Color(0.55, 0.62, 0.95, 0.35), 2, 2, 2, 4, 18))
	t.set_stylebox("hover", "Button", _box(Color(0.20, 0.23, 0.42, 0.95), 10, Color(0.62, 0.9, 0.88, 0.6), 2, 2, 2, 4, 18))
	t.set_stylebox("pressed", "Button", _box(C_ACCENT, 10, Color("5fb8b0"), 2, 4, 2, 2, 18))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	return t


# ----------------------------------------------------------------- progress

func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for i in cfg.get_value("progress", "solved", []):
			solved[int(i)] = true


func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "solved", solved.keys())
	cfg.save(SAVE_PATH)
