extends SceneTree
## Records a level's stored solution (used with --write-movie).
const DIRS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}
const GLYPH := {"R": "→", "L": "←", "D": "↓", "U": "↑", "E": "E"}
const NAME := {"R": "Move right", "L": "Move left", "D": "Move down", "U": "Move up", "E": "Shift colours"}
var ed
var t := 0.0
var frames := 0
var keys := ""
var i := 0
var next := 2.0
var done_at := -1.0
var glyph: Label
var info: Label
var count: Label
var key_box: PanelContainer

func _init():
	ed = load("res://scenes/main.tscn").instantiate()
	root.add_child(ed)

func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func _hud():
	var layer := CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	var anchor := MarginContainer.new()
	anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	anchor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	anchor.offset_right = -28
	anchor.offset_bottom = -64
	layer.add_child(anchor)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(Color("15141a", 0.92), 16, Color(UITheme.ACCENT, 0.6), 2, Vector4(18, 12, 22, 12)))
	anchor.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	key_box = PanelContainer.new()
	key_box.custom_minimum_size = Vector2(72, 72)
	key_box.add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED, 12, UITheme.BORDER, 2, Vector4(0, 0, 0, 4)))
	row.add_child(key_box)
	glyph = _label(40, UITheme.TEXT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_box.add_child(glyph)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	info = _label(22, UITheme.TEXT)
	col.add_child(info)
	count = _label(16, UITheme.MUTED)
	col.add_child(count)
	info.text = "Solution starts…"
	count.text = "%d keys" % keys.length()
	glyph.text = "▶"

func _process(delta):
	frames += 1
	if frames == 2:
		ed._open_file(OS.get_cmdline_user_args()[0])
		ed.grid_toggle.button_pressed = true
		ed.toggle_play()
		keys = ed.level["solution"]
		_hud()
		return false
	if frames < 2:
		return false
	t += delta
	if i < keys.length() and t >= next:
		var k := keys[i]
		if k == "E":
			ed._play_interact()
		else:
			ed._play_move(DIRS[k])
		i += 1
		glyph.text = GLYPH[k]
		info.text = NAME[k]
		count.text = "Key %d of %d" % [i, keys.length()]
		var hl := UITheme.SPECIAL if k == "E" else UITheme.ACCENT
		key_box.add_theme_stylebox_override("panel", UITheme.box(Color(hl, 0.35), 12, hl, 2, Vector4(0, 0, 0, 4)))
		next = t + (0.55 if k == "E" else 0.24)
		if i == keys.length():
			done_at = t
			info.text = "Solved!"
	elif t >= next - 0.1 and i < keys.length():
		key_box.add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED, 12, UITheme.BORDER, 2, Vector4(0, 0, 0, 4)))
	if done_at > 0 and t > done_at + 3.5:
		quit()
	return false
