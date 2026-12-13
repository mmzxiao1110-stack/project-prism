class_name TouchControls
extends Control
## Touch controls for phones and tablets, in portrait or landscape.
##
## Swipe up, down, left or right to move one block; each swipe is one step
## (on the map the page follows the finger, so swiping right brings in the
## level on the left). Tap anywhere to press
## E (play the level on the map, interact in a level). Buttons: Undo (hold to
## keep undoing) and Reset in levels, and Back (Esc) at the top left.
##
## Everything is sent to the game as the same key presses the keyboard makes,
## so touch and keyboard play exactly alike.

const SWIPE := 60.0          # canvas pixels a finger travels to count as a swipe
const TAP := 22.0            # a touch that moves less than this is a tap
const GAP := 14.0

var mode := "off":           # "off" (title, menus), "map" or "level"
	set(v):
		if v == mode:
			return
		mode = v
		_release_all()
		_refresh()

var _undo: Button
var _restart: Button
var _back: Button
var _held := {}              # keycode -> true while a button holds it down
var _anchor := Vector2.INF   # where the current swipe step started
var _start := Vector2.INF    # where the finger went down
var _stepped := false        # this touch has already moved the player


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_undo = _button("UNDO", 30)
	_undo.button_down.connect(_hold.bind(KEY_Z))
	_undo.button_up.connect(_let_go.bind(KEY_Z))
	_restart = _button("RESET", 30)
	_restart.pressed.connect(_tap.bind(KEY_R))
	_back = _button("", 0)
	_back.draw.connect(_draw_arrow.bind(_back, Vector2.LEFT))
	_back.pressed.connect(_tap.bind(KEY_ESCAPE))
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	b.add_theme_font_override("font", UITheme.font())
	if font_size > 0:
		b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", UITheme.grey_tile("normal"))
	b.add_theme_stylebox_override("hover", UITheme.grey_tile("normal"))
	b.add_theme_stylebox_override("focus", UITheme.grey_tile("normal"))
	b.add_theme_stylebox_override("pressed", UITheme.grey_tile("pressed"))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.modulate.a = 0.9
	add_child(b)
	return b


func _draw_arrow(b: Button, d: Vector2) -> void:
	var c := b.size * 0.5
	var r := minf(b.size.x, b.size.y) * 0.2
	var side := Vector2(-d.y, d.x)
	b.draw_colored_polygon(PackedVector2Array([c + d * r, c - d * r * 0.7 + side * r, c - d * r * 0.7 - side * r]), Color.WHITE)


static func _key_of(d: Vector2i) -> Key:
	match d:
		Vector2i.UP:
			return KEY_W
		Vector2i.DOWN:
			return KEY_S
		Vector2i.LEFT:
			return KEY_A
	return KEY_D


# ------------------------------------------------------------------ keys

func _send(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _hold(key: Key) -> void:
	_held[key] = true
	_send(key, true)


func _let_go(key: Key) -> void:
	if _held.erase(key):
		_send(key, false)


var _last_tap := {}   # key -> ticks of its last tap (one touch can fire a button twice)


func _tap(key: Key) -> void:
	var now := Time.get_ticks_msec()
	if key == KEY_ESCAPE and now - int(_last_tap.get(key, -100000)) < 450:
		return
	_last_tap[key] = now
	_send(key, true)
	_send(key, false)


func _release_all() -> void:
	for k in _held.keys():
		_let_go(k)
	_swipe_key = KEY_NONE


## A swipe holds its direction key down until the finger lifts, like holding
## a key: in a level the game repeats the step on its own clock; on the map
## we send the key repeats (echoes) the way a keyboard does.
const REPEAT := 0.2
var _swipe_key: Key = KEY_NONE
var _swipe_t := 0.0


func _swipe_hold(key: Key) -> void:
	if _swipe_key == key:
		return
	_swipe_end()
	_swipe_key = key
	_swipe_t = 0.0
	_hold(key)


func _swipe_end() -> void:
	if _swipe_key != KEY_NONE:
		_let_go(_swipe_key)
		_swipe_key = KEY_NONE


func _process(delta: float) -> void:
	if _swipe_key == KEY_NONE or mode != "map":
		return
	_swipe_t += delta
	if _swipe_t >= REPEAT:
		_swipe_t -= REPEAT
		var e := InputEventKey.new()
		e.keycode = _swipe_key
		e.physical_keycode = _swipe_key
		e.pressed = true
		e.echo = true
		Input.parse_input_event(e)


# ---------------------------------------------------------------- swipes

func _input(event: InputEvent) -> void:
	if mode == "off":
		_start = Vector2.INF
		return
	var t := event as InputEventScreenTouch
	if t != null and t.index == 0:
		if t.pressed:
			_start = Vector2.INF if _on_button(t.position) else t.position
			_anchor = _start
			_stepped = false
		else:
			_swipe_end()
			if _start != Vector2.INF and not _stepped and (t.position - _start).length() <= TAP:
				_tap(KEY_E)
			_start = Vector2.INF
		return
	var dr := event as InputEventScreenDrag
	if dr == null or dr.index != 0 or _start == Vector2.INF:
		return
	var v := dr.position - _anchor
	if v.length() < SWIPE:
		return
	var d := Vector2i(signi(int(v.x)), 0) if absf(v.x) >= absf(v.y) else Vector2i(0, signi(int(v.y)))
	if mode == "map":
		d = -d   # the map moves with the finger, like sliding a sheet of paper
	_swipe_hold(_key_of(d))   # held until the finger lifts (or turns): repeats like a key
	_anchor = dr.position
	_stepped = true


func _on_button(p: Vector2) -> bool:
	for b in [_undo, _restart, _back]:
		if b.visible and b.get_global_rect().has_point(p):
			return true
	return false


# ---------------------------------------------------------------- layout

func is_portrait() -> bool:
	var vp := get_viewport_rect().size
	return vp.y > vp.x


## Where the game may draw the level or the map's previews: the screen less
## a top bar for the titles and, in levels, the Undo/Reset buttons.
func play_rect(for_mode := "") -> Rect2:
	var vp := get_viewport_rect().size
	var m := for_mode if for_mode != "" else mode
	if is_portrait():
		var top := 300.0 if m == "map" else 220.0
		var bottom := 220.0 if m == "level" else 120.0
		return Rect2(40, top, vp.x - 80, vp.y - top - bottom)
	var side := 300.0 if m == "level" else 160.0
	return Rect2(side, 160, vp.x - side * 2.0, vp.y - 200)


func _layout() -> void:
	var vp := get_viewport_rect().size
	if vp.y > vp.x:
		# a row of two wide buttons along the bottom, in thumb reach
		var w := (vp.x - GAP * 2 - 48) * 0.5
		var h := 130.0
		_undo.size = Vector2(w, h)
		_restart.size = Vector2(w, h)
		_restart.position = Vector2(24, vp.y - h - 48)
		_undo.position = Vector2(24 + w + GAP * 2, vp.y - h - 48)
	else:
		# stacked at the bottom right
		var sz := Vector2(240, 120)
		_undo.size = sz
		_restart.size = sz
		_undo.position = Vector2(vp.x - sz.x - 40, vp.y - sz.y - 40)
		_restart.position = _undo.position - Vector2(0, sz.y + GAP * 2)
	_back.size = Vector2(120, 96)
	_back.position = Vector2(24, 24)


func _refresh() -> void:
	_undo.visible = mode == "level"
	_restart.visible = mode == "level"
	_back.visible = mode != "off"


## The top of the Undo/Reset buttons, so other buttons can sit above them.
func buttons_top() -> float:
	return minf(_undo.position.y, _restart.position.y)
