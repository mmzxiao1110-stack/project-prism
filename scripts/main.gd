extends Node2D
## Game controller: input, undo history, HUD, win screen and level select.

const TOP_BAR_H := 104.0
const BOTTOM_BAR_H := 66.0
const SAVE_PATH := "user://progress.cfg"

const C_BG := Color("eeeef7")
const C_PANEL := Color("ffffff")
const C_TEXT := Color("3b3950")
const C_MUTED := Color("8a88a3")
const C_ACCENT := Color("8f7fd0")

var level_index := 0
var state: LevelState
var undo_stack: Array[Dictionary] = []
var won := false
var solved := {}  # level index -> true

var board: Board
var ui: CanvasLayer
var title_label: Label
var goal_row: HBoxContainer
var now_row: HBoxContainer
var hint_label: Label
var moves_label: Label
var win_panel: Control
var win_title: Label
var win_button: Button
var select_panel: Control
var select_grid: GridContainer
var theme_res: Theme


func _ready() -> void:
	RenderingServer.set_default_clear_color(C_BG)
	_load_progress()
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
	_fill_swatches(goal_row, state.goal)
	_fill_swatches(now_row, state.current_colors())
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
		tr.custom_minimum_size = Vector2(44, 44)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tr)


func _layout() -> void:
	if state == null:
		return
	var vp := get_viewport_rect().size
	var avail := Rect2(24, TOP_BAR_H + 12, vp.x - 48, vp.y - TOP_BAR_H - BOTTOM_BAR_H - 24)
	var content := board.content_rect()
	var size := content.size
	var sc := minf(1.0, minf(avail.size.x / size.x, avail.size.y / size.y))
	# Prefer whole art-pixel scales (1, 0.75, 0.5) so the pixel art stays
	# crisp, unless that would shrink the board too much.
	var snapped := floorf(sc * 4.0) / 4.0
	if snapped >= sc * 0.88:
		sc = snapped
	board.scale = Vector2(sc, sc)
	board.position = (avail.position + (avail.size - size * sc) * 0.5 - content.position * sc).round()


func _build_ui() -> void:
	theme_res = _make_theme()
	ui = CanvasLayer.new()
	add_child(ui)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme_res
	ui.add_child(root)

	# --- top bar ---
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.custom_minimum_size.y = TOP_BAR_H
	top.add_theme_stylebox_override("panel", _box(C_PANEL, 0, Color("dddbea"), 0, 0, 0, 4))
	root.add_child(top)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 28)
	top.add_child(bar)

	var left := VBoxContainer.new()
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.custom_minimum_size.x = 300
	bar.add_child(left)
	var game_name := _label("PROJECT PRISM", 14, C_ACCENT)
	left.add_child(game_name)
	title_label = _label("", 28, C_TEXT)
	left.add_child(title_label)
	moves_label = _label("", 15, C_MUTED)
	left.add_child(moves_label)

	var center := HBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 36)
	bar.add_child(center)
	goal_row = _swatch_group(center, "GOAL")
	now_row = _swatch_group(center, "NOW")

	var right := HBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size.x = 300
	bar.add_child(right)
	right.add_child(_button("Undo  (Z)", undo))
	right.add_child(_button("Restart  (R)", restart))
	right.add_child(_button("Levels", _open_level_select))

	# --- bottom bar ---
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -BOTTOM_BAR_H
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	hint_label = _label("", 18, C_TEXT)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(hint_label)
	var controls := _label("WASD / Arrows  move      E / Space  shift colours      Z  undo      R  restart      Esc  levels", 14, C_MUTED)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(controls)

	# --- win overlay ---
	win_panel = _overlay(root)
	var win_box := _dialog(win_panel)
	win_title = _label("Solved!", 40, C_TEXT)
	win_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_box.add_child(win_title)
	var win_sub := _label("Press Enter to continue, or Z to undo", 15, C_MUTED)
	win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_box.add_child(win_sub)
	win_button = _button("Next level  ▶", _on_win_button)
	win_box.add_child(win_button)

	# --- level select ---
	select_panel = _overlay(root)
	var sel_box := _dialog(select_panel)
	var sel_title := _label("Levels", 34, C_TEXT)
	sel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sel_box.add_child(sel_title)
	select_grid = GridContainer.new()
	select_grid.columns = 1
	select_grid.add_theme_constant_override("v_separation", 8)
	sel_box.add_child(select_grid)
	sel_box.add_child(_button("Close  (Esc)", func(): select_panel.visible = false))


func _open_level_select() -> void:
	for c in select_grid.get_children():
		c.queue_free()
	for i in Levels.count():
		var mark := "  ✓" if solved.has(i) else ""
		var b := _button("%d.  %s%s" % [i + 1, Levels.LEVELS[i]["name"], mark], load_level.bind(i))
		b.custom_minimum_size.x = 320
		select_grid.add_child(b)
	select_panel.visible = true
	win_panel.visible = false


func _swatch_group(parent: Control, caption: String) -> HBoxContainer:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(box)
	var l := _label(caption, 14, C_MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	return row


func _overlay(root: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.13, 0.12, 0.2, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	root.add_child(dim)
	return dim


func _dialog(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(C_PANEL, 18, Color("cfcbe6"), 4, 4, 4, 4, 36))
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
	s.content_margin_top = pad * 0.75
	s.content_margin_bottom = pad * 0.75
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_font_size("font_size", "Button", 17)
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_hover_color", "Button", C_TEXT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_stylebox("normal", "Button", _box(Color("f3f1fb"), 10, Color("cfcbe6"), 2, 2, 2, 4, 14))
	t.set_stylebox("hover", "Button", _box(Color("e7e3f8"), 10, Color("b9b2e0"), 2, 2, 2, 4, 14))
	t.set_stylebox("pressed", "Button", _box(C_ACCENT, 10, Color("6f60b0"), 2, 4, 2, 2, 14))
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
