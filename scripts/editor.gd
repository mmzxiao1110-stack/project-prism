extends Node2D
## TESERRA level editor. The game opens straight into it.
##
## Edit mode: paint blocks, holds, pistons, the prism and the player start onto
## the grid and set the board size, then press Play to test the level. Play
## mode hides all the UI and runs the real rules.

const TOP_H := 76.0
const LEFT_W := 140.0   # two tool buttons across
const RIGHT_W := 340.0
const STATUS_H := 40.0
const GAP := 18.0
const ICON_PLAYER := preload("res://assets/ui/icon_player.png")
const ICON_ERASE := preload("res://assets/ui/icon_erase.png")

enum Mode { EDIT, PLAY }

var mode := Mode.EDIT
var level: Dictionary                 # the level being edited (see LevelData)
var edit_state: LevelState            # preview of `level`
var edit_undo: Array[Dictionary] = []
var edit_redo: Array[Dictionary] = []
var tools: Array[Dictionary] = []
var tool_index := 1
var _stroke_before := {}               # level before the current paint stroke
var _stroke_erase := false
var _stroke_last := Vector2i.ZERO      # last painted world cell in this stroke
var _stroke_has_last := false
var _autosave_timer := 0.0

var _sel_rect := Rect2i()              # active selection box on the grid
var _sel_anchor := Vector2i(-1, -1)    # drag start cell for box select
var _sel_dragging := false             # true when dragging an existing selection
var _sel_drag_start := Vector2i(-1, -1)
var _sel_drag_origin := Rect2i()
var _sel_drag_base := {}               # level snapshot at start of selection move
var _sel_clipboard := {}               # copied selection {w, h, blocks, holds, pistons, player}

var solution_btn: Button
var _autoplay: Tween
var play_state: LevelState
var play_undo: Array[Dictionary] = []
## Everything the player did this run, for "Copy solution": U D L R for moves
## (walks too), E for interact, and ~N for N piston ticks that moved something
## in between (pistons run in real time, so the timing can matter).
var play_log: Array[String] = []
var _log_undo: Array = []   # play_log as it was at each play_undo entry
var _ticks_since := 0       # piston ticks that changed something since the last input
var won := false

var sky: PixelSky
var board: Board
var board_area: Control
var name_edit: LineEdit
var edit_btn: Button
var play_btn: Button
var file_actions: HBoxContainer
var play_actions: HBoxContainer
var left_panel: PanelContainer
var board_popup: PopupPanel   # the Board settings (size, free roam, grid), from the top row
var _board_btn: Button
var tool_grid_root: VBoxContainer
var _tool_scroll: ScrollContainer
var tool_buttons: Array[Button] = []
var width_value: Label
var height_value: Label
var roam_toggle: CheckButton
var misc_toggle: CheckButton
## Misc blocks: experiments (the Life block), shown in the palette only while
## this is on. Not part of the game's rules or the campaign.
var misc_blocks := false
## Free roam's timer: in play, presses E by itself, 2 times a second at 1x
## (0 = off). The piston clock speeds up with it.
const TIMER_SPEEDS := [0, 1, 2, 4, 8, 16, 32]
## At high timer speeds the game does at most this much simulation per frame
## (milliseconds); past it, time is dropped (the machine slows down) rather than
## the frame rate.
const TIMER_BUDGET_MS := 12
const TIMER_RATE := 2.0
var timer_speed := 0
var _timer_clock := 0.0
var timer_bar: PanelContainer
var _timer_btns: Array[Button] = []
## Free roam's round speed: piston / observer rounds run this many times faster
## (10 a second at 1x), with or without the timer. With the timer on, both
## speed up together, so a faster round speed means more rounds between E
## presses (5 at 1x, 50 at 10x): slow machines like the computer keep up.
const ROUND_SPEEDS := [1, 2, 5, 10, 20, 0]   # 0: Max
const MAX_ROUND_MS := 10   # Max: rounds run until this much of each frame is used
var round_speed := 1
var _round_btns: Array[Button] = []
var _piston_dir := 0          # direction of the piston brush (Q / E turn it)
var _belt_dir := 0            # direction of the conveyor belt brush (Q / E turn it)
var _view_custom := false     # true once the view has been panned or zoomed (F resets)
var _panning := false
var _play_view_custom := false  # free-roam play: true once panned or zoomed (F fits again)
## Rotating clockwise / anticlockwise maps each direction (LevelState.DIRS order:
## right, left, down, up) to the next one round.
const ROT_CW := [2, 3, 1, 0]
const ROT_CCW := [3, 2, 0, 1]
var grid_toggle: CheckButton
var status_left: Label
var status_right: Label
var toast: PanelContainer
var toast_label: Label
var toast_tween: Tween
var open_dialog: Control
var open_list: VBoxContainer
var win_overlay: Control
var top_bar: PanelContainer     # hidden in play mode, so a level looks like the real game
var status_bar: PanelContainer
var level_folder := ""        # the folder of your levels this level saves into
var _browse := ""             # the folder shown in the Open dialog
var _export_dialog: FileDialog
## Set while a level is being played from the map creator's test walk:
## {"level": the level you were editing, "node": the stop's id}.


func _notification(what: int) -> void:
	# Quitting saves the maps you were working on (levels autosave already).
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if not level.is_empty():
			LevelData.autosave(level)


func _ready() -> void:
	Music.stop()   # no music in the editor
	RenderingServer.set_default_clear_color(UITheme.BG)
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	sky = PixelSky.new()
	bg_layer.add_child(sky)

	board = Board.new()
	add_child(board)
	_build_ui()
	_load_settings()
	_place_tool_bar()

	level = LevelData.load_autosave()
	if level.is_empty():
		level = LevelData.create()
	# Making a campaign map's level: open it, save it as you go, and swap the
	# Menu button for Back to map.
	if not Campaign.edit_return.is_empty():
		var l := LevelData.load_file(str(Campaign.edit_return["path"]))
		if not l.is_empty():
			level = l
		_menu_btn.text = "◂ Back to map"
		_menu_btn.tooltip_text = "Save this level and go back to the map"
	_rebuild_tools()
	_level_changed(false)
	_select_tool(1)
	get_viewport().size_changed.connect(_layout)
	_set_mode(Mode.EDIT)


## Pistons run on their own clock in play mode: one round every PISTON_TICK
## seconds, whether or not you press anything, so loops keep looping.
const PISTON_TICK := 0.1
## Shortest time between two E presses in play mode (4 per second).
const INTERACT_COOLDOWN := 0.25
var _last_interact := -1.0
var _game_time := 0.0  # seconds since the game started (frame time, so it works at any speed)
var _piston_clock := 0.0


func _process(delta: float) -> void:
	_game_time += delta
	if mode == Mode.PLAY and play_state:
		if not _autoplay_queue.is_empty():
			_autoplay_tick(delta)
		if _held_dir != Vector2i.ZERO:
			if not preload("res://scripts/game.gd").dir_held(_held_dir) or won or play_state.dead:
				_held_dir = Vector2i.ZERO
			else:
				_held_t += delta
				if _held_t >= MOVE_REPEAT:
					_held_t -= MOVE_REPEAT
					_play_move(_held_dir)
		var rs := _round_speed()
		var maxed := rs == 0   # Max: as many rounds as fit in the frame
		if maxed:
			rs = 1000
		var tick := PISTON_TICK / rs
		var quiet := rs >= 4   # no sounds at 4x and up (and no measuring for them)
		var start := Time.get_ticks_msec()
		var changed := false
		if _timer_on():
			tick = PISTON_TICK / (timer_speed * rs)
			quiet = timer_speed * rs >= 4
			if not won and not play_state.dead and _autoplay_queue.is_empty():
				_timer_clock += delta
				var every := 1.0 / (TIMER_RATE * timer_speed)
				while _timer_clock >= every:
					_timer_clock -= every
					_play_interact(not quiet, quiet)
					if play_undo.size() > 300:
						play_undo.pop_front()
					if Time.get_ticks_msec() - start > TIMER_BUDGET_MS:
						_timer_clock = 0.0   # too slow to keep up: drop the rest
		_piston_clock += delta
		if maxed:
			_piston_clock = 0.0
			# at least MAX_ROUND_MS, more when drawing a frame is slow (big
			# boards): about as much time for rounds as for drawing
			var budget := clampf(delta * 1000.0 * 0.5, MAX_ROUND_MS, 250.0)
			while Time.get_ticks_msec() - start < budget:
				if not play_state.step_round():
					break   # settled: nothing more until something changes
				changed = true
				_last_piston_change = _game_time
				_ticks_since += 1
		while _piston_clock >= tick:
			_piston_clock -= tick
			if quiet:
				if play_state.step_round():
					changed = true
					_last_piston_change = _game_time
					_ticks_since += 1
				if Time.get_ticks_msec() - start > TIMER_BUDGET_MS:
					_piston_clock = 0.0
				continue
			var m0 := Sfx.measure(play_state)
			if play_state.step_round():
				Sfx.after_round(m0, play_state)
				_last_piston_change = _game_time
				_ticks_since += 1
				board.on_state_changed(false)
				_update_status()
				if not won and play_state.is_won():
					_on_won()
		if changed:   # fast timer: the board catches up once a frame
			board.on_state_changed(false)
			_update_status()
			if not won and play_state.is_won():
				_on_won()
	if _autosave_timer > 0.0:
		_autosave_timer -= delta
		if _autosave_timer <= 0.0:
			LevelData.autosave(level)


# ====================================================================== EDIT

## Call after `level` changes. Rebuilds the preview at t = 0 and refreshes the panels.
func _level_changed(autosave := true) -> void:
	edit_state = LevelState.from_level(level, false)
	if mode == Mode.EDIT:
		board.set_state(edit_state, true)
	if name_edit.text != str(level["name"]):
		name_edit.text = str(level["name"])
	width_value.text = str(int(level["width"]))
	height_value.text = str(int(level["height"]))
	if roam_toggle:
		roam_toggle.set_pressed_no_signal(bool(level.get("infinite", false)))
	_clamp_selection()
	_update_status()
	_layout()
	if autosave:
		_autosave_timer = 0.6
		if not Campaign.edit_return.is_empty():
			Campaign.write_level(str(Campaign.edit_return["path"]), level)


## Saves an undo point before changing the level.
func _push_undo() -> void:
	edit_undo.append(LevelData.copy(level))
	if edit_undo.size() > 300:
		edit_undo.pop_front()
	edit_redo.clear()
	level.erase("solution")  # an edited level may no longer match its solution


func edit_undo_action() -> void:
	if edit_undo.is_empty():
		_toast("Nothing to undo")
		return
	edit_redo.append(LevelData.copy(level))
	Sfx.play("03-rotate-left")
	var colors_before := int(level["colors"])
	level = edit_undo.pop_back()
	_after_history_jump(colors_before)


func edit_redo_action() -> void:
	if edit_redo.is_empty():
		_toast("Nothing to redo")
		return
	edit_undo.append(LevelData.copy(level))
	Sfx.play("02-rotate-right")
	var colors_before := int(level["colors"])
	level = edit_redo.pop_back()
	_after_history_jump(colors_before)


func _after_history_jump(colors_before: int) -> void:
	if int(level["colors"]) != colors_before:
		_rebuild_tools()
	_level_changed()


func new_level() -> void:
	_push_undo()
	_clear_selection()
	_view_custom = false
	level = LevelData.create(int(level["width"]), int(level["height"]), int(level["colors"]))
	_level_changed()
	_toast("New level  ·  Ctrl+Z brings the old one back")


func save_level() -> void:
	if str(level["name"]).strip_edges() == "":
		level["name"] = "Untitled"
		name_edit.text = "Untitled"
	LevelData.save(level, level_folder)
	LevelData.autosave(level)
	_save_settings()
	_toast("Saved “%s”%s" % [level["name"], "" if level_folder == "" else "  in  " + level_folder.replace("/", " / ")])


func _on_name_changed(text: String) -> void:
	level["name"] = text
	_autosave_timer = 0.6


func resize_board(w: int, h: int) -> void:
	w = clampi(w, LevelData.MIN_W, LevelData.MAX_W)
	h = clampi(h, LevelData.MIN_H, LevelData.MAX_H)
	if w == int(level["width"]) and h == int(level["height"]):
		return
	_push_undo()
	level = LevelData.resized(level, w, h)
	_level_changed()


## Fits the whole board in view again (undoes panning and zooming).
func fit_view() -> void:
	if mode == Mode.PLAY:
		_play_view_custom = false
	else:
		_view_custom = false
	_layout()


func _mark_view_custom() -> void:
	if mode == Mode.PLAY:
		_play_view_custom = true
	else:
		_view_custom = true


func _on_roam_toggled(on: bool) -> void:
	if bool(level.get("infinite", false)) == on:
		return
	if not on:
		# Back to a fixed board: cut it down to what's on it, centred, so
		# nothing is lost when it's saved (fixed boards are at most MAX_W × MAX_H).
		var r := LevelData.content_rect(level)
		var w := LevelData.MIN_W if r.is_empty() else int(r[2])
		var h := LevelData.MIN_H if r.is_empty() else int(r[3])
		if w > LevelData.MAX_W or h > LevelData.MAX_H:
			roam_toggle.set_pressed_no_signal(true)
			_toast("Too big for a fixed board (%d × %d, the limit is %d × %d)" % [w, h, LevelData.MAX_W, LevelData.MAX_H])
			return
		_push_undo()
		# the smallest board that holds everything
		var cw := clampi(w, LevelData.MIN_W, LevelData.MAX_W)
		var ch := clampi(h, LevelData.MIN_H, LevelData.MAX_H)
		var x0 := 0 if r.is_empty() else int(r[0]) - (cw - w) / 2
		var y0 := 0 if r.is_empty() else int(r[1]) - (ch - h) / 2
		level = LevelData.cropped(level, x0, y0, cw, ch)
		level["infinite"] = false
		level.erase("origin")
	else:
		_push_undo()
		level["infinite"] = true
	_level_changed()
	_toast("Free roam on: paint anywhere, the board has no edges" if on else "Free roam off")


## Q / E: rotates the selection (Select tool), the piston brush, or the piston
## under the mouse, 90 degrees anticlockwise / clockwise.
func rotate_object(clockwise: bool) -> void:
	var turn: Array = ROT_CW if clockwise else ROT_CCW
	var kind: String = tools[tool_index]["kind"]
	if kind == "select" and _has_selection():
		_rotate_selection(clockwise)
		return
	if kind == "piston":
		_piston_dir = turn[_piston_dir]
		_rebuild_tools()
		_select_tool_by("piston", -1)
		return
	if kind == "floor" and int(tools[tool_index]["color"]) < 4:
		_belt_dir = turn[_belt_dir]
		_rebuild_tools()
		_select_tool_by("floor", _belt_dir)
		return
	var c := board.hover_cell
	if edit_state.in_bounds(c):
		var pistons: Array = _ensure_pistons(level)
		if pistons[c.y][c.x] != -1:
			_push_undo()
			pistons[c.y][c.x] = turn[pistons[c.y][c.x]]
			_level_changed()
			return
		var floors: Array = LevelData.floor_of(level)
		if int(floors[c.y][c.x]) >= 0 and int(floors[c.y][c.x]) < 4:
			_push_undo()
			floors[c.y][c.x] = turn[int(floors[c.y][c.x])]
			_level_changed()
			return
	_toast("Q / E rotate a selection (S), the piston or belt brush, or the piston / belt under the mouse (on a sensor: AND toggle)")


func _rotate_selection(clockwise: bool) -> void:
	var r := _sel_rect
	var w := r.size.x
	var h := r.size.y
	var region := _extract_region(level, r)
	var turn: Array = ROT_CW if clockwise else ROT_CCW
	var out := {"w": h, "h": w, "blocks": LevelData.matrix(h, w, -1), "holds": LevelData.matrix(h, w, -1),
		"pistons": LevelData.matrix(h, w, -1), "floor": LevelData.matrix(h, w, -1), "players": []}
	for y in h:
		for x in w:
			var nx := (h - 1 - y) if clockwise else y
			var ny := x if clockwise else (w - 1 - x)
			out["blocks"][ny][nx] = region["blocks"][y][x]
			out["holds"][ny][nx] = region["holds"][y][x]
			var pv: int = region["pistons"][y][x]
			out["pistons"][ny][nx] = turn[pv] if pv != -1 else -1
			var fv: int = region["floor"][y][x]
			out["floor"][ny][nx] = turn[fv] if fv >= 0 and fv < 4 else fv
	for pl in region["players"]:
		out["players"].append(Vector2i((h - 1 - pl.y) if clockwise else pl.y, pl.x if clockwise else (w - 1 - pl.x)))
	var before := LevelData.copy(level)
	var pos := r.position
	var size := Vector2i(h, w)
	if bool(level.get("infinite", false)):
		if not _reach(pos + _origin()) or not _reach(pos + size - Vector2i.ONE + _origin()):
			level = before
			return
		pos = _sel_rect.position  # _reach may have shifted everything
	else:
		var lw := int(level["width"])
		var lh := int(level["height"])
		if size.x > lw or size.y > lh:
			_toast("The rotated selection doesn't fit on the board")
			return
		pos = Vector2i(clampi(pos.x, 0, lw - size.x), clampi(pos.y, 0, lh - size.y))
	_clear_region(level, Rect2i(pos, r.size))
	_stamp_region(level, out, pos)
	edit_undo.append(before)
	edit_redo.clear()
	level.erase("solution")
	_set_selection(Rect2i(pos, size))
	_level_changed()


# -------------------------------------------------------------- selection

func _has_selection() -> bool:
	return _sel_rect.size.x > 0 and _sel_rect.size.y > 0


func _set_selection(r: Rect2i) -> void:
	_sel_rect = r
	if board:
		board.selection_rect = r
		board.queue_redraw()
	_update_status()


func _clear_selection() -> void:
	_sel_anchor = Vector2i(-1, -1)
	_sel_dragging = false
	_sel_drag_base = {}
	_set_selection(Rect2i())


func _clamp_selection() -> void:
	if not _has_selection():
		return
	var bounds := Rect2i(0, 0, int(level["width"]), int(level["height"]))
	var clipped := _sel_rect.intersection(bounds)
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		_clear_selection()
	else:
		_set_selection(clipped)


func _rect_from_cells(a: Vector2i, b: Vector2i) -> Rect2i:
	var w := int(level["width"])
	var h := int(level["height"])
	var ca := Vector2i(clampi(a.x, 0, w - 1), clampi(a.y, 0, h - 1))
	var cb := Vector2i(clampi(b.x, 0, w - 1), clampi(b.y, 0, h - 1))
	var tl := Vector2i(mini(ca.x, cb.x), mini(ca.y, cb.y))
	var br := Vector2i(maxi(ca.x, cb.x), maxi(ca.y, cb.y))
	return Rect2i(tl, br - tl + Vector2i.ONE)


## The level's characters as a plain list, made the only form ("players").
func _players(lvl: Dictionary) -> Array:
	var ps := LevelData.players_of(lvl)
	lvl["players"] = ps
	lvl.erase("player")
	return ps


func _ensure_pistons(lvl: Dictionary) -> Array:
	if not lvl.has("pistons"):
		lvl["pistons"] = LevelData.matrix(int(lvl["width"]), int(lvl["height"]), -1)
	return lvl["pistons"]


func _extract_region(src: Dictionary, rect: Rect2i) -> Dictionary:
	var blocks := LevelData.matrix(rect.size.x, rect.size.y, -1)
	var holds := LevelData.matrix(rect.size.x, rect.size.y, -1)
	var pistons := LevelData.matrix(rect.size.x, rect.size.y, -1)
	var floors := LevelData.matrix(rect.size.x, rect.size.y, -1)
	var src_pistons := _ensure_pistons(src)
	var src_floor := LevelData.floor_of(src)
	for dy in rect.size.y:
		for dx in rect.size.x:
			var sx := rect.position.x + dx
			var sy := rect.position.y + dy
			blocks[dy][dx] = src["blocks"][sy][sx]
			holds[dy][dx] = src["holds"][sy][sx]
			pistons[dy][dx] = src_pistons[sy][sx]
			floors[dy][dx] = src_floor[sy][sx]
	var pl := []
	for p in _players(src):
		if rect.has_point(Vector2i(int(p[0]), int(p[1]))):
			pl.append(Vector2i(int(p[0]), int(p[1])) - rect.position)
	return {
		"w": rect.size.x,
		"h": rect.size.y,
		"blocks": blocks,
		"holds": holds,
		"pistons": pistons,
		"floor": floors,
		"players": pl,
	}


func _clear_region(dst: Dictionary, rect: Rect2i) -> void:
	var dst_pistons := _ensure_pistons(dst)
	var dst_floor := LevelData.floor_of(dst)
	for dy in rect.size.y:
		for dx in rect.size.x:
			var x := rect.position.x + dx
			var y := rect.position.y + dy
			if x < 0 or y < 0 or x >= int(dst["width"]) or y >= int(dst["height"]):
				continue
			dst["blocks"][y][x] = -1
			dst["holds"][y][x] = -1
			dst_pistons[y][x] = -1
			dst_floor[y][x] = -1
	dst["players"] = _players(dst).filter(func(p): return not rect.has_point(Vector2i(int(p[0]), int(p[1]))))


func _stamp_region(dst: Dictionary, region: Dictionary, origin: Vector2i) -> void:
	var w := int(dst["width"])
	var h := int(dst["height"])
	var dst_pistons := _ensure_pistons(dst)
	var dst_floor := LevelData.floor_of(dst)
	for dy in int(region["h"]):
		for dx in int(region["w"]):
			var x := origin.x + dx
			var y := origin.y + dy
			if x < 0 or y < 0 or x >= w or y >= h:
				continue
			dst["blocks"][y][x] = region["blocks"][dy][dx]
			dst["holds"][y][x] = region["holds"][dy][dx]
			dst_pistons[y][x] = region["pistons"][dy][dx]
			dst_floor[y][x] = region.get("floor", [])[dy][dx] if region.has("floor") else -1
	var rect := Rect2i(origin, Vector2i(int(region["w"]), int(region["h"])))
	var ps: Array = _players(dst).filter(func(p): return not rect.has_point(Vector2i(int(p[0]), int(p[1]))))
	for pl in region.get("players", []):
		var px: int = origin.x + pl.x
		var py: int = origin.y + pl.y
		if px >= 0 and py >= 0 and px < w and py < h:
			ps.append([px, py])
			dst["blocks"][py][px] = -1
			dst["holds"][py][px] = -1
			dst_pistons[py][px] = -1
	dst["players"] = ps


func copy_selection() -> void:
	if not _has_selection():
		_toast("Select an area first  ·  pick Select (S) and drag")
		return
	_sel_clipboard = _extract_region(level, _sel_rect)
	_toast("Copied %d × %d selection" % [_sel_rect.size.x, _sel_rect.size.y])


func paste_selection() -> void:
	if _sel_clipboard.is_empty():
		_toast("Nothing copied yet  ·  select an area and press Ctrl+C")
		return
	var w := int(level["width"])
	var h := int(level["height"])
	var rw := int(_sel_clipboard["w"])
	var rh := int(_sel_clipboard["h"])
	var target := board.hover_cell if edit_state.in_bounds(board.hover_cell) else (_sel_rect.position if _has_selection() else Vector2i(0, 0))
	target.x = clampi(target.x, 0, maxi(0, w - rw))
	target.y = clampi(target.y, 0, maxi(0, h - rh))
	_push_undo()
	_stamp_region(level, _sel_clipboard, target)
	_select_tool_by("select", -1)
	_set_selection(Rect2i(target, Vector2i(mini(rw, w - target.x), mini(rh, h - target.y))))
	_level_changed()
	_toast("Pasted %d × %d selection" % [_sel_rect.size.x, _sel_rect.size.y])


func delete_selection() -> void:
	if not _has_selection():
		return
	var before := LevelData.copy(level)
	_clear_region(level, _sel_rect)
	if level != before:
		edit_undo.append(before)
		edit_redo.clear()
		level.erase("solution")
		_level_changed()
		_toast("Cleared selection")


# -------------------------------------------------------------- painting

func _on_board_input(event: InputEvent) -> void:
	# Pan and zoom while editing and while playing a free-roam level (a normal
	# played level stays put, like the real game): wheel zooms around the
	# cursor, middle-drag pans, F fits again.
	var can_view := mode == Mode.EDIT or bool(level.get("infinite", false))
	if not can_view:
		_panning = false
		return
	if event is InputEventMouseButton:
		var wb := event as InputEventMouseButton
		if wb.pressed and (wb.button_index == MOUSE_BUTTON_WHEEL_UP or wb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			board.zoom_at(wb.position + board_area.position, 1.12 if wb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			_mark_view_custom()
			return
		if wb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = wb.pressed
			return
	elif event is InputEventMouseMotion and _panning:
		board.position += (event as InputEventMouseMotion).relative
		_mark_view_custom()
		return
	if mode != Mode.EDIT:
		return
	var is_select: bool = tools[tool_index]["kind"] == "select"
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return
		var c := _cell_at(mb.position)
		if is_select:
			_handle_select_mouse_button(mb, c - _origin())
			return
		if mb.pressed:
			get_viewport().gui_release_focus()
			_stroke_before = LevelData.copy(level)
			_stroke_erase = mb.button_index == MOUSE_BUTTON_RIGHT
			_stroke_has_last = false
			_paint_to(c)
		elif not _stroke_before.is_empty():
			_end_stroke()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var c := _cell_at(mm.position)
		board.hover_cell = c - _origin()
		_update_status()
		if is_select:
			_handle_select_mouse_motion(mm, c - _origin())
			return
		if not _stroke_before.is_empty() and mm.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_paint_to(c)


func _handle_select_mouse_button(mb: InputEventMouseButton, c: Vector2i) -> void:
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		if mb.pressed and _has_selection():
			_clear_selection()
		return
	if mb.pressed:
		get_viewport().gui_release_focus()
		if _has_selection() and _sel_rect.has_point(c):
			_sel_dragging = true
			_sel_drag_start = c
			_sel_drag_origin = _sel_rect
			_sel_drag_base = LevelData.copy(level)
		elif edit_state.in_bounds(c):
			_sel_dragging = false
			_sel_anchor = c
			_set_selection(Rect2i(c, Vector2i.ONE))
		else:
			_clear_selection()
	else:
		if _sel_dragging:
			_sel_dragging = false
			if level != _sel_drag_base:
				edit_undo.append(_sel_drag_base)
				edit_redo.clear()
				level.erase("solution")
				_level_changed()
			_sel_drag_base = {}
		elif _sel_anchor.x >= 0:
			_sel_anchor = Vector2i(-1, -1)


func _handle_select_mouse_motion(mm: InputEventMouseMotion, c: Vector2i) -> void:
	if not (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	if _sel_dragging:
		var w := int(level["width"])
		var h := int(level["height"])
		var delta := c - _sel_drag_start
		var nx := clampi(_sel_drag_origin.position.x + delta.x, 0, w - _sel_drag_origin.size.x)
		var ny := clampi(_sel_drag_origin.position.y + delta.y, 0, h - _sel_drag_origin.size.y)
		var target := Vector2i(nx, ny)
		if target == _sel_rect.position:
			return
		var region := _extract_region(_sel_drag_base, _sel_drag_origin)
		level = LevelData.copy(_sel_drag_base)
		_clear_region(level, _sel_drag_origin)
		_stamp_region(level, region, target)
		_set_selection(Rect2i(target, _sel_drag_origin.size))
		edit_state = LevelState.from_level(level, false)
		board.set_state(edit_state, true)
	elif _sel_anchor.x >= 0:
		_set_selection(_rect_from_cells(_sel_anchor, c))


## World cell under the mouse. Level matrices use array cells: subtract the
## level's origin (non-zero only in free roam).
func _cell_at(local_pos: Vector2) -> Vector2i:
	return board.cell_at(local_pos + board_area.position)


func _origin() -> Vector2i:
	var o: Array = level.get("origin", [0, 0])
	return Vector2i(int(o[0]), int(o[1]))


## Free roam: grows the level so world cell `w` is on it (with a margin).
## Returns false on a normal board if the cell is off it.
func _reach(w: Vector2i) -> bool:
	var c := w - _origin()
	var lw := int(level["width"])
	var lh := int(level["height"])
	if c.x >= 0 and c.y >= 0 and c.x < lw and c.y < lh:
		return true
	if not bool(level.get("infinite", false)):
		return false
	var m := LevelState.ROAM_GROW
	var left := (m - c.x) if c.x < 0 else 0
	var top := (m - c.y) if c.y < 0 else 0
	var right := (c.x - lw + 1 + m) if c.x >= lw else 0
	var bottom := (c.y - lh + 1 + m) if c.y >= lh else 0
	if lw + left + right > LevelData.MAX_ROAM or lh + top + bottom > LevelData.MAX_ROAM:
		_toast("Free-roam levels can be up to %d × %d cells" % [LevelData.MAX_ROAM, LevelData.MAX_ROAM])
		return false
	level = LevelData.grown(level, left, top, right, bottom)
	if _has_selection():
		_sel_rect.position += Vector2i(left, top)
	_view_custom = true  # world positions don't change, so keep the view where it is
	return true


## Paints every cell on the line from the last painted cell to `c`, so fast
## drags don't leave gaps.
func _paint_to(c: Vector2i) -> void:
	var cells: Array[Vector2i] = [c]
	if _stroke_has_last:
		cells = _line(_stroke_last, c)
	var changed := false
	for cell in cells:
		changed = _apply_tool(cell) or changed
	_stroke_last = c
	_stroke_has_last = true
	if changed:
		edit_state = LevelState.from_level(level, false)
		board.set_state(edit_state, true)


func _end_stroke() -> void:
	if level != _stroke_before:
		edit_undo.append(_stroke_before)
		edit_redo.clear()
		level.erase("solution")
		_level_changed()
	_stroke_before = {}


func _apply_tool(world: Vector2i) -> bool:
	var kind0: String = "erase" if _stroke_erase else tools[tool_index]["kind"]
	if kind0 == "erase":
		var e := world - _origin()
		if e.x < 0 or e.y < 0 or e.x >= int(level["width"]) or e.y >= int(level["height"]):
			return false  # nothing to erase off the board
	elif not _reach(world):
		return false
	var c := world - _origin()
	var blocks: Array = level["blocks"]
	var holds: Array = level["holds"]
	if not level.has("pistons"):
		level["pistons"] = LevelData.matrix(int(level["width"]), int(level["height"]), -1)
	var pistons: Array = level["pistons"]
	var floors: Array = LevelData.floor_of(level)
	var ps := _players(level)
	var is_player := false
	for p in ps:
		if int(p[0]) == c.x and int(p[1]) == c.y:
			is_player = true
	var t := tools[tool_index]
	var kind: String = "erase" if _stroke_erase else t["kind"]
	var on_z_floor := int(floors[c.y][c.x]) != -1   # a belt
	match kind:
		"erase":
			if blocks[c.y][c.x] == -1 and holds[c.y][c.x] == -1 and pistons[c.y][c.x] == -1 and floors[c.y][c.x] == -1 and not is_player:
				return false
			level["players"] = ps.filter(func(p): return not (int(p[0]) == c.x and int(p[1]) == c.y))
			blocks[c.y][c.x] = -1
			holds[c.y][c.x] = -1
			pistons[c.y][c.x] = -1
			floors[c.y][c.x] = -1
		"floor":
			# Conveyor belts lie on the floor: items and the player can stand
			# on them.
			var fv := int(t["color"])
			if floors[c.y][c.x] == fv:
				return false
			floors[c.y][c.x] = fv
			# Only the player, items and junctions can be on a Z-floor tile.
			if not _is_item_code(int(blocks[c.y][c.x])):
				blocks[c.y][c.x] = -1
			pistons[c.y][c.x] = -1
		"player":
			# Characters are placed like blocks: as many as you like.
			if is_player:
				return false
			ps.append([c.x, c.y])
			blocks[c.y][c.x] = -1
			holds[c.y][c.x] = -1
			pistons[c.y][c.x] = -1
		"block", "hold", "piston", "prism":
			var layer: Array = {"block": blocks, "hold": holds, "piston": pistons, "prism": holds}[kind]
			var value := int(t["color"])
			if kind == "prism":
				value = LevelState.PRISM
			if is_player or layer[c.y][c.x] == value:
				return false
			blocks[c.y][c.x] = -1
			holds[c.y][c.x] = -1
			pistons[c.y][c.x] = -1
			layer[c.y][c.x] = value
			# Only the player, items and junctions can be on a Z-floor tile
			# (a belt); anything else replaces it.
			var rider := kind == "prism" or kind == "hold" or (kind == "block" and _is_item_code(value))
			if on_z_floor and not rider:
				floors[c.y][c.x] = -1
	return true


static func _is_item_code(v: int) -> bool:
	return v == LevelState.SMALL


func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var d := (b - a).abs()
	var s := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var err := d.x - d.y
	var p := a
	while true:
		out.append(p)
		if p == b:
			break
		var e2 := err * 2
		if e2 > -d.y:
			err -= d.y
			p.x += s.x
		if e2 < d.x:
			err += d.x
			p.y += s.y
	return out


# ----------------------------------------------------------------- tools

static func _select_icon() -> ImageTexture:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	var col := Color(0.95, 0.91, 0.82)
	for i in range(4, 20):
		if (i / 2) % 2 == 0:
			img.set_pixel(i, 4, col)
			img.set_pixel(i, 19, col)
			img.set_pixel(4, i, col)
			img.set_pixel(19, i, col)
	return ImageTexture.create_from_image(img)


func _rebuild_tools() -> void:
	var prev_kind: String = tools[tool_index]["kind"] if tool_index < tools.size() else "block"
	var prev_color: int = tools[tool_index]["color"] if tool_index < tools.size() else 1
	var n := int(level["colors"])
	tools.clear()
	# LEVEL BLOCKS
	tools.append({"kind": "player", "color": -1, "name": "Player start", "key": "P", "tex": ICON_PLAYER, "section": "level"})
	# N-BLOCKS: grey (the glue), black, then the colours.
	tools.append({"kind": "block", "color": LevelState.OFF, "name": "Grey block (glue: sticks to everything but green slime)", "key": "1",
		"tex": Board.BLOCK_TEX[LevelState.OFF], "section": "n"})
	tools.append({"kind": "block", "color": LevelState.SLIME, "name": "Green slime block (glue: sticks to everything but grey)", "key": "",
		"tex": Board.BLOCK_TEX[LevelState.SLIME], "section": "n"})
	tools.append({"kind": "block", "color": LevelState.BLACK, "name": "Black block", "key": "B",
		"tex": Board.BLOCK_TEX[LevelState.BLACK], "section": "n"})
	for c in range(1, n + 1):
		tools.append({"kind": "block", "color": c, "name": "%s block" % LevelState.COLOR_NAMES[c],
			"key": str(c + 1), "tex": Board.BLOCK_TEX[c], "section": "n"})
	tools.append({"kind": "block", "color": LevelState.SMALL, "section": "n",
		"name": "Small block (pushable, sticks to nothing, no powers)", "key": "", "tex": Board.SMALL_TEX})
	tools.append({"kind": "block", "color": LevelState.TELEPORT, "section": "n",
		"name": "Teleport block (zooms until it touches something when pushed)", "key": "", "tex": Board.TELEPORT_TEX})
	tools.append({"kind": "prism", "color": -1, "name": "Prism (the goal: step onto it to win)", "key": "O",
		"tex": Board.PRISM_ICON, "section": "level"})
	# FUNCTION BLOCKS
	tools.append({"kind": "block", "color": LevelState.POWER, "name": "Power block", "key": "N",
		"tex": Board.BLOCK_TEX[LevelState.POWER], "section": "function"})
	tools.append({"kind": "block", "color": LevelState.NULL_BLOCK, "name": "Null block", "key": "M",
		"tex": Board.BLOCK_TEX[LevelState.NULL_BLOCK], "section": "function"})
	tools.append({"kind": "block", "color": LevelState.SENSOR, "section": "function",
		"name": "Blinker (a change on a watched side pulses the power block opposite it for one round; 2 power blocks side by side: OR, opposite: AND)",
		"key": "", "tex": Board.SENSOR_IDLE_TEX})
	tools.append({"kind": "block", "color": LevelState.SWITCH, "section": "function",
		"name": "Switch (holds the power block opposite a side on while something is on that side)", "key": "", "tex": Board.SWITCH_IDLE_TEX})
	tools.append({"kind": "block", "color": LevelState.INDEX, "section": "function",
		"name": "Index (flips the power block opposite a side each time something arrives on that side)", "key": "", "tex": Board.INDEX_TEX})
	# Z-BLOCKS: only the player, items and junctions go onto belts.
	tools.append({"kind": "block", "color": LevelState.KILL, "name": "Kill block (on while it touches an on junction: pops you, burns what it touches)",
		"key": "K", "tex": _kill_icon(), "section": "z"})
	tools.append({"kind": "floor", "color": _belt_dir, "section": "z",
		"name": "Conveyor belt (power it from the side; E carries items, junctions and you)", "key": "Q / E to rotate",
		"tex": _belt_icon(_belt_dir)})
	tools.append({"kind": "floor", "color": LevelState.FLOOR_TOGGLE, "section": "z", "key": "",
		"name": "Toggle block (off: dark green floor you can stand on; on while it touches an on junction: a green block. Sticks only to toggles; only pistons move it)",
		"tex": Board.TOGGLE_ON_TEX})
	tools.append({"kind": "piston", "color": _piston_dir, "name": "Piston", "key": "I  ·  Q / E to rotate", "section": "z",
		"tex": Board.PISTON_TEX[_piston_dir]})
	# JUNCTIONS
	for c in n + 1:
		tools.append({"kind": "hold", "color": c, "name": "%s junction" % ("Black" if c == 0 else LevelState.COLOR_NAMES[c]),
			"key": "Shift+%d" % (c + 1), "tex": Board.HOLD_TEX[c], "section": "hold"})
	tools.append({"kind": "hold", "color": LevelState.HOLD_WILD, "name": "Wild junction", "key": "H",
		"tex": Board.HOLD_TEX[LevelState.HOLD_WILD], "section": "hold"})
	# MISC (experiments, behind the Misc blocks switch)
	if misc_blocks:
		tools.append({"kind": "block", "color": LevelState.LIFE, "section": "misc", "key": "",
			"name": "Life block (misc: Game of Life, one generation per E; only sees other Life blocks)", "tex": Board.LIFE_TEX})
		tools.append({"kind": "block", "color": LevelState.RELAY, "section": "misc", "key": "",
			"name": "Relay (misc: reads powered wires; its power blocks follow the side opposite them, two opposite = AND, a null inverts)", "tex": Board.RELAY_TEX})
		tools.append({"kind": "block", "color": LevelState.LAMP_BLOCK, "section": "misc", "key": "",
			"name": "Lamp (misc: white while it touches a working power block, dark otherwise; E doesn't change it; lamps join into one big pixel)", "tex": Board.LAMP_ON_BLOCK_TEX})
	# EDIT
	tools.append({"kind": "select", "color": -1, "name": "Select", "key": "S", "tex": _select_icon(), "section": "edit"})
	tools.append({"kind": "erase", "color": -1, "name": "Eraser", "key": "X", "tex": ICON_ERASE, "section": "edit"})

	_clear(tool_grid_root)
	tool_buttons.clear()
	var group := ButtonGroup.new()
	var sections := [["LEVEL BLOCKS", ["level"]], ["N-BLOCKS", ["n"]], ["FUNCTION BLOCKS", ["function"]],
		["Z-BLOCKS", ["z"]], ["JUNCTIONS", ["hold"]], ["MISC", ["misc"]], ["EDIT", ["edit"]]]
	var bottom := dock == "bottom"
	# The bar's own buttons: move it (left <-> bottom) and minimize it.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(_bar_button("left" if bottom else "down", func(): set_dock("left" if bottom else "bottom"),
		"Move the tools to the left" if bottom else "Move the tools to a single row at the bottom"))
	var row: HBoxContainer = null
	if bottom:
		row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		tool_grid_root.add_child(row)
		head.custom_minimum_size.x = 0
		var hv := VBoxContainer.new()
		hv.alignment = BoxContainer.ALIGNMENT_CENTER
		hv.add_child(head)
		row.add_child(hv)
	# (down the side, the button goes at the bottom, under the tools)
	if bottom:
		for sec in sections:
			row.add_child(_vsep())
			for i in tools.size():
				if tools[i].get("section", tools[i]["kind"]) in sec[1]:
					var tb := _tool_button(tools[i], group)
					tb.custom_minimum_size = Vector2(58, 58)
					row.add_child(tb)
	else:
		# Down the side: two across, in groups split by a gap (no titles).
		var placed := {}
		for grp in _side_groups():
			if tool_grid_root.get_child_count() > 0:
				var gap := Control.new()
				gap.custom_minimum_size.y = SIDE_GAP
				tool_grid_root.add_child(gap)
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 6)
			tool_grid_root.add_child(grid)
			for key in grp:
				var k := _tool_find(key[0], key[1])
				if k == -1 or placed.has(k):
					continue
				placed[k] = true
				var tb := _tool_button(tools[k], group)
				tb.custom_minimum_size = Vector2(50, 50)
				grid.add_child(tb)
			if grp == _side_groups_main()[1]:
				# more colours (a level with 3+): after red and blue
				for k in tools.size():
					if tools[k]["kind"] == "block" and tools[k]["color"] >= 3 and tools[k]["color"] <= LevelState.ORANGE and not placed.has(k):
						placed[k] = true
						var tb2 := _tool_button(tools[k], group)
						tb2.custom_minimum_size = Vector2(50, 50)
						grid.add_child(tb2)
	if not bottom:
		var gap2 := Control.new()
		gap2.custom_minimum_size.y = SIDE_GAP
		tool_grid_root.add_child(gap2)
		tool_grid_root.add_child(head)
	# Keep the same tool selected when the palette changes, if it still exists.
	_select_tool(1)
	_select_tool_by(prev_kind, prev_color)


## The tool groups down the side, as [kind, colour] pairs (two per row):
## Nano and prism; the plain blocks; power, teleport and the colours; the
## observers and null; the Z-blocks; the junctions; then select and erase.
const SIDE_GAP := 14
func _side_groups() -> Array:
	var g := _side_groups_main()
	if misc_blocks:
		g.insert(g.size() - 1, [["block", LevelState.LIFE], ["block", LevelState.RELAY], ["block", LevelState.LAMP_BLOCK]])
	return g


func _side_groups_main() -> Array:
	return [
		[["player", -1], ["prism", -1]],
		[["block", LevelState.BLACK], ["block", LevelState.SLIME], ["block", LevelState.SMALL], ["block", LevelState.OFF]],
		[["block", LevelState.POWER], ["block", LevelState.TELEPORT], ["block", 1], ["block", 2]],
		[["block", LevelState.NULL_BLOCK], ["block", LevelState.SENSOR], ["block", LevelState.SWITCH], ["block", LevelState.INDEX]],
		[["piston", -2], ["floor", LevelState.FLOOR_TOGGLE], ["floor", -3], ["block", LevelState.KILL]],
		[["hold", 0], ["hold", 1], ["hold", LevelState.HOLD_WILD], ["hold", 2]],
		[["select", -1], ["erase", -1]],
	]


## The tool of this kind and colour (-2: any piston, -3: the belt).
func _tool_find(kind: String, color: int) -> int:
	for k in tools.size():
		var t: Dictionary = tools[k]
		if t["kind"] != kind:
			continue
		if color == -2 or (color == -3 and t["color"] != LevelState.FLOOR_TOGGLE) or t["color"] == color \
				or (color == -1 and kind in ["player", "prism", "select", "erase"]):
			return k
	return -1


## Tool icon for a conveyor belt pointing in direction d.
func _belt_icon(d: int) -> Texture2D:
	var img: Image = Board.BELT_ON_TEX[0].get_image()
	match d:
		1:
			img.rotate_180()
		2:
			img.rotate_90(CLOCKWISE)
		3:
			img.rotate_90(COUNTERCLOCKWISE)
	return ImageTexture.create_from_image(img)


func _tool_button(t: Dictionary, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.icon = t["tex"]
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(66, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = ("%s   [%s]" % [t["name"], t["key"]]) if str(t["key"]) != "" else str(t["name"])
	var pad := Vector4(9, 9, 9, 9)
	b.add_theme_stylebox_override("normal", UITheme.box(Color(0, 0, 0, 0.22), 12, Color(UITheme.BORDER, 0.6), 1, pad))
	b.add_theme_stylebox_override("hover", UITheme.box(Color(1, 1, 1, 0.06), 12, Color(UITheme.ACCENT, 0.5), 2, pad))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(UITheme.ACCENT, 0.18), 12, UITheme.ACCENT, 3, pad))
	b.add_theme_stylebox_override("hover_pressed", UITheme.box(Color(UITheme.ACCENT, 0.24), 12, UITheme.ACCENT, 3, pad))
	var index := tool_buttons.size()
	b.pressed.connect(func(): _select_tool(_tool_index_of(index)))
	b.set_meta("tool", t)
	tool_buttons.append(b)
	return b


## Tool buttons are laid out by section, so map a button back to its tool.
func _tool_index_of(button_index: int) -> int:
	return tools.find(tool_buttons[button_index].get_meta("tool"))


func _select_tool(index: int) -> void:
	tool_index = clampi(index, 0, tools.size() - 1)
	var t := tools[tool_index]
	for b in tool_buttons:
		b.set_pressed_no_signal(b.get_meta("tool") == t)
	board.hover_tex = t["tex"] if (t["kind"] != "erase" and t["kind"] != "select") else null
	board.hover_erase = t["kind"] == "erase"
	_update_status()


func _select_tool_by(kind: String, color: int) -> void:
	for i in tools.size():
		if tools[i]["kind"] == kind and (color == -1 or tools[i]["color"] == color):
			_select_tool(i)
			return


# ====================================================================== PLAY

func _set_mode(m: int) -> void:
	if mode == Mode.PLAY and m == Mode.EDIT:
		Sfx.play("51-forfeit")
	Sfx.reset()
	mode = m
	var playing := mode == Mode.PLAY
	_panning = false
	_play_view_custom = false
	edit_btn.set_pressed_no_signal(not playing)
	play_btn.set_pressed_no_signal(playing)
	left_panel.visible = not playing
	if board_popup:
		board_popup.hide()
	# Play mode shows only the level, like the real game: no bars at all.
	top_bar.visible = not playing
	status_bar.visible = not playing
	file_actions.visible = not playing
	play_actions.visible = playing
	if timer_bar:
		timer_bar.visible = playing and bool(level.get("infinite", false))
	name_edit.editable = not playing
	_stop_autoplay()
	solution_btn.visible = playing and level.has("solution")
	win_overlay.visible = false
	board.edit_mode = not playing
	board.hover_cell = Vector2i(-1, -1)
	if playing:
		play_state = LevelState.from_level(LevelData.for_play(level), false)
		play_state.auto_settle = false
		_piston_clock = 0.0
		_timer_clock = 0.0
		play_undo.clear()
		play_log.clear()
		_log_undo.clear()
		_ticks_since = 0
		won = false
		board.set_state(play_state, true)
	else:
		board.set_state(edit_state, true)
	_update_status()
	_layout()


func toggle_play() -> void:
	if mode == Mode.PLAY:
		_set_mode(Mode.EDIT)
		return
	if not edit_state.has_player():
		_toast("Place the player first  ·  pick the Player tool (P) and click a cell")
		play_btn.set_pressed_no_signal(false)
		return
	_set_mode(Mode.PLAY)


func _log_input(key: String) -> void:
	_log_undo.append(play_log.duplicate())
	if _ticks_since > 0 and not play_log.is_empty():
		play_log.append("~%d" % _ticks_since)
	_ticks_since = 0
	play_log.append(key)


func _play_move(dir: Vector2i) -> void:
	var snap := play_state.snapshot()
	var m0 := Sfx.measure(play_state)
	var pushing := false
	for c in play_state.players:
		var ahead: Vector2i = c + dir
		if play_state.in_bounds(ahead) and play_state.occupied(play_state.idx(ahead)):
			pushing = true
	if play_state.try_move(dir):
		Sfx.after_action("push" if pushing else "walk", m0, play_state)
		play_undo.append(snap)
		_log_input({Vector2i.UP: "U", Vector2i.DOWN: "D", Vector2i.LEFT: "L", Vector2i.RIGHT: "R"}[dir])
		_after_play_action(true)
	else:
		Sfx.play("04-rotate-180")
		board.bump()


func _play_interact(sound := true, _fast := false) -> void:
	play_undo.append(play_state.snapshot())
	_log_input("E")
	var m0 := Sfx.measure(play_state) if sound else {}
	play_state.interact()
	if sound:
		Sfx.after_action("E", m0, play_state)
	_after_play_action(false)


func _after_play_action(moved: bool) -> void:
	board.on_state_changed(moved)
	_update_status()
	if play_state.is_won() and not won:
		_on_won()


func play_undo_action() -> void:
	if play_undo.is_empty():
		return
	play_state.restore(play_undo.pop_back())
	Sfx.play("03-rotate-left")
	if not _log_undo.is_empty():
		play_log.assign(_log_undo.pop_back())
	_ticks_since = 0
	won = false
	win_overlay.visible = false
	board.on_state_changed(false)
	_update_status()


## Plays the level's stored solution from the start, one step at a time.
## Solutions are either plain keys ("RRUE") or space-separated steps:
## "R@3,2" walks to (3,2) and pushes right, "E@1,4" walks there and presses E,
## "~3" waits 3 piston ticks.
var _autoplay_queue: Array = []
var _last_piston_change := -100.0  # when a piston last moved (autoplay waits for them to settle)
var _autoplay_wait := 0.0
func toggle_solution() -> void:
	if not _autoplay_queue.is_empty() or (_autoplay and _autoplay.is_running()):
		_stop_autoplay()
		return
	var sol := str(level.get("solution", ""))
	_set_mode(Mode.PLAY)
	solution_btn.text = "Stop solution"
	if sol.contains(" ") or sol.contains("@"):
		_autoplay_queue = Array(sol.split(" ", false))
		_autoplay_wait = 0.4
		return
	_autoplay = create_tween()
	for k in sol:
		_autoplay.tween_interval(0.36 if k == "E" else 0.17)
		_autoplay.tween_callback(_autoplay_step.bind(k))
	_autoplay.tween_callback(func(): solution_btn.text = "Show solution")


## One step of a space-separated solution (see toggle_solution).
func _autoplay_tick(delta: float) -> void:
	_autoplay_wait -= delta
	if _autoplay_wait > 0.0 or _autoplay_queue.is_empty():
		return
	if _game_time - _last_piston_change < PISTON_TICK * 1.6:
		return  # the solver's moves assume the pistons have come to rest
	var tok: String = _autoplay_queue[0]
	if tok.begins_with("~"):
		_autoplay_queue.pop_front()
		_autoplay_wait = PISTON_TICK * int(tok.substr(1))
	elif tok.contains("@"):
		var xy := tok.substr(tok.find("@") + 1).split(",")
		var at := Vector2i(int(xy[0]), int(xy[1]))
		if not play_state.players.is_empty() and play_state.players[0] != at:
			var step := _walk_step(at)
			if step == Vector2i.ZERO:
				_autoplay_wait = PISTON_TICK  # blocked for now (pistons moving): try again soon
				return
			_play_move(step)
			_autoplay_wait = 0.13
			return
		_autoplay_queue.pop_front()
		_autoplay_step(tok.substr(0, 1))
		_autoplay_wait = 0.5
	else:
		_autoplay_queue.pop_front()
		_autoplay_step(tok)
		_autoplay_wait = 0.36 if tok == "E" else 0.17
	if _autoplay_queue.is_empty():
		_finish_autoplay_walk()


## After the last step: walk onto the prism, if it can be reached.
func _finish_autoplay_walk() -> void:
	var p := play_state.hold_map.find(LevelState.PRISM)
	if p >= 0 and not won:
		_autoplay_queue.append("W@%d,%d" % [play_state.cell(p).x, play_state.cell(p).y])
	else:
		solution_btn.text = "Show solution"


## First step of a shortest walk to `to` (through empty cells; the prism
## counts as walkable), or ZERO if it can't be reached.
func _walk_step(to: Vector2i) -> Vector2i:
	var s := play_state
	if s.players.is_empty():
		return Vector2i.ZERO
	var me: Vector2i = s.players[0]   # walk-to steps follow the first character
	var prev := {me: me}
	var q: Array[Vector2i] = [me]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c == to:
			break
		for d in LevelState.DIRS:
			var n: Vector2i = c + d
			if s.in_bounds(n) and not prev.has(n) and (not s.occupied(s.idx(n)) or s.hold_map[s.idx(n)] == LevelState.PRISM
					or (s.color_map[s.idx(n)] == LevelState.KILL and not s.kill_live(s.idx(n)))):
				prev[n] = c
				q.append(n)
	if not prev.has(to):
		return Vector2i.ZERO
	var c2 := to
	while prev[c2] != me:
		c2 = prev[c2]
	return c2 - me


func _autoplay_step(k: String) -> void:
	match k:
		"E": _play_interact()
		"U": _play_move(Vector2i.UP)
		"D": _play_move(Vector2i.DOWN)
		"L": _play_move(Vector2i.LEFT)
		"R": _play_move(Vector2i.RIGHT)


func _stop_autoplay() -> void:
	_autoplay_queue.clear()
	if _autoplay:
		_autoplay.kill()
		_autoplay = null
	if solution_btn:
		solution_btn.text = "Show solution"


## Restart is itself undoable.
func play_restart() -> void:
	if play_undo.is_empty():
		return
	play_undo.append(play_state.snapshot())
	_log_undo.append(play_log.duplicate())
	play_log.clear()
	_ticks_since = 0
	play_state.restore(LevelState.from_level(LevelData.for_play(level), false).snapshot())
	Sfx.play("41-top-out")
	Sfx.reset()
	won = false
	win_overlay.visible = false
	board.on_state_changed(false)
	_update_status()


# ===================================================================== INPUT

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var k := event as InputEventKey
	if open_dialog.visible:
		if k.keycode == KEY_ESCAPE:
			open_dialog.visible = false
			get_viewport().set_input_as_handled()
		return
	var handled := _handle_common_key(k)
	if not handled:
		handled = _handle_play_key(k) if mode == Mode.PLAY else _handle_edit_key(k)
	if handled:
		get_viewport().set_input_as_handled()


func _handle_common_key(k: InputEventKey) -> bool:
	if k.echo or k.ctrl_pressed:
		return false
	match k.keycode:
		KEY_TAB, KEY_F5:
			toggle_play()
		KEY_G:
			grid_toggle.button_pressed = not grid_toggle.button_pressed
		KEY_F:
			if mode == Mode.EDIT or bool(level.get("infinite", false)):
				fit_view()
		_:
			return false
	return true


func _handle_edit_key(k: InputEventKey) -> bool:
	if k.ctrl_pressed or k.meta_pressed:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					edit_redo_action()
				else:
					edit_undo_action()
			KEY_Y:
				edit_redo_action()
			KEY_S:
				save_level()
			KEY_O:
				open_levels()
			KEY_N:
				new_level()
			KEY_C:
				copy_selection()
			KEY_V:
				paste_selection()
			_:
				return false
		return true
	if k.echo:
		return false
	if k.keycode >= KEY_1 and k.keycode <= KEY_7:
		var c := int(k.keycode - KEY_1)
		if c <= int(level["colors"]):
			_select_tool_by("hold" if k.shift_pressed else "block", c)
		return true
	match k.keycode:
		KEY_P:
			_select_tool_by("player", -1)
		KEY_H:
			_select_tool_by("hold", LevelState.HOLD_WILD)
		KEY_I:
			_select_tool_by("piston", -1)
		KEY_N:
			_select_tool_by("block", LevelState.POWER)
		KEY_M:
			_select_tool_by("block", LevelState.NULL_BLOCK)
		KEY_B:
			_select_tool_by("block", LevelState.BLACK)
		KEY_K:
			_select_tool_by("block", LevelState.KILL)
		KEY_O:
			_select_tool_by("prism", -1)
		KEY_Q:
			rotate_object(false)
		KEY_E:
			rotate_object(true)
		KEY_S:
			_select_tool_by("select", -1)
		KEY_ESCAPE:
			if _has_selection():
				_clear_selection()
		KEY_BACKSPACE:
			if _has_selection():
				delete_selection()
		KEY_X:
			_select_tool_by("erase", -1)
		KEY_DELETE:
			if _has_selection():
				delete_selection()
			else:
				_select_tool_by("erase", -1)
		KEY_BRACKETLEFT:
			_select_tool((tool_index - 1 + tools.size()) % tools.size())
		KEY_BRACKETRIGHT:
			_select_tool((tool_index + 1) % tools.size())
		_:
			return false
	return true


## A direction key in play mode: one step now; holding it repeats every
## MOVE_REPEAT seconds from _process (the OS key repeat is ignored).
const MOVE_REPEAT := 0.15
var _held_dir := Vector2i.ZERO
var _held_t := 0.0


func _play_dir_key(d: Vector2i, echo: bool) -> void:
	if echo or won or play_state.dead:
		return
	_held_dir = d
	_held_t = 0.0
	_play_move(d)


func _handle_play_key(k: InputEventKey) -> bool:
	if _autoplay and _autoplay.is_running() and k.keycode != KEY_ESCAPE:
		return true
	match k.keycode:
		KEY_ESCAPE:
			if not k.echo:
				_set_mode(Mode.EDIT)
		KEY_Z, KEY_BACKSPACE, KEY_U:
			play_undo_action()
		KEY_R:
			if not k.echo:
				play_restart()
		KEY_W, KEY_UP:
			_play_dir_key(Vector2i.UP, k.echo)
		KEY_S, KEY_DOWN:
			_play_dir_key(Vector2i.DOWN, k.echo)
		KEY_A, KEY_LEFT:
			_play_dir_key(Vector2i.LEFT, k.echo)
		KEY_D, KEY_RIGHT:
			_play_dir_key(Vector2i.RIGHT, k.echo)
		KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			if not bool(level.get("infinite", false)):
				return false
			if not k.echo:
				set_timer_speed(TIMER_SPEEDS[k.keycode - KEY_0])
		KEY_E, KEY_SPACE:
			# At most 4 presses a second: extra presses inside the cooldown are ignored.
			if not won and not play_state.dead and not k.echo and _game_time - _last_interact >= INTERACT_COOLDOWN:
				_last_interact = _game_time
				_play_interact()
		_:
			return false
	return true


# ======================================================================= UI

func _layout() -> void:
	if board == null or board.state == null:
		return
	var vp := get_viewport_rect().size
	if timer_bar:
		timer_bar.reset_size()
		timer_bar.position = Vector2(round((vp.x - timer_bar.size.x) * 0.5), GAP)
	var area: Rect2
	if mode == Mode.EDIT:
		# The board gets everything the tool bar doesn't (all of it when the
		# bar is minimized).
		var left := LEFT_W + GAP if dock == "left" else GAP
		var bottom := STATUS_H + GAP + (BOTTOM_H if dock == "bottom" else 0.0)
		area = Rect2(left, TOP_H + GAP, vp.x - left - GAP, vp.y - TOP_H - GAP - bottom)
	else:
		area = Rect2(GAP, GAP, vp.x - GAP * 2, vp.y - GAP * 2)  # the whole screen
	board_area.position = area.position
	board_area.size = area.size
	if mode == Mode.PLAY:
		if not _play_view_custom:
			board.fit_level(Rect2(Vector2.ZERO, vp))  # 2 empty cells around the longer side
	elif not _view_custom:
		board.fit(area.grow(-8))


func _update_status() -> void:
	if status_left == null or level.is_empty():
		return
	var info := "%d × %d" % [int(level["width"]), int(level["height"])]
	if mode == Mode.PLAY:
		status_left.text = "WASD / Arrows  move     E / Space  shift colours     Z  undo     R  restart     Esc  back to editor     Wheel / Middle-drag  zoom / pan     F  fit"
		status_right.text = "Moves %d   ·   %s" % [play_undo.size(), info]
		return
	var tool_kind: String = tools[tool_index]["kind"] if tool_index < tools.size() else ""
	var tool_name: String = tools[tool_index]["name"] if tool_index < tools.size() else ""
	if tool_kind == "select":
		var sel_txt := " (%d × %d)" % [_sel_rect.size.x, _sel_rect.size.y] if _has_selection() else ""
		status_left.text = "Select%s" % sel_txt
	else:
		status_left.text = tool_name.get_slice(" (", 0)   # just the block's name
	var c := board.hover_cell
	var where := ""
	if edit_state and edit_state.in_bounds(c):
		where = "Cell %d, %d   ·   " % [c.x, c.y]
	status_right.text = where + info


func _toast(text: String) -> void:
	toast_label.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	if toast_tween:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(2.4)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.5)
	toast_tween.tween_callback(func(): toast.visible = false)


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# --------------------------------------------------------------- open dialog

func open_levels() -> void:
	_browse = level_folder if DirAccess.dir_exists_absolute(LevelData.folder_path(level_folder)) else ""
	_fill_open()
	open_dialog.visible = true


## The Open dialog shows one folder at a time: its subfolders, then its levels.
func _fill_open() -> void:
	_clear(open_list)
	# Where you are, and the way back up.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var crumbs := "YOUR LEVELS" if _browse == "" else "YOUR LEVELS  /  " + "  /  ".join(_browse.split("/"))
	var where := _label(crumbs, 16, UITheme.ACCENT)
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where.clip_text = true
	head.add_child(where)
	if _browse != "":
		head.add_child(_button("◀  Up", func():
			_browse = _browse.get_base_dir() if _browse.contains("/") else ""
			_fill_open(), "Back to the folder above"))
	open_list.add_child(head)
	# New folder / save here.
	var tools_row := HBoxContainer.new()
	tools_row.add_theme_constant_override("separation", 8)
	var name_in := LineEdit.new()
	name_in.placeholder_text = "new folder name"
	name_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var make := func():
		var rel := LevelData.make_folder(_browse, name_in.text)
		if rel == "":
			_toast("Type a folder name first")
			return
		_toast("Made folder “%s”" % rel.get_file())
		_fill_open()
	name_in.text_submitted.connect(func(_t): make.call())
	tools_row.add_child(name_in)
	tools_row.add_child(_button("+ Folder", make, "Make a folder here"))
	tools_row.add_child(_button("Save here", func():
		level_folder = _browse
		save_level()
		_fill_open(), "Save the level you're building into this folder"))
	open_list.add_child(tools_row)
	# Levels that come with the game (top only).
	if _browse == "":
		var bundled := LevelData.list_bundled()
		if not bundled.is_empty():
			open_list.add_child(_section_label("COMES WITH THE GAME"))
			for info in bundled:
				open_list.add_child(_level_row(info, true))
	var subs := LevelData.folders(_browse)
	var levels := LevelData.list(_browse)
	if subs.is_empty() and levels.is_empty():
		var empty := _label("Nothing here yet.\nSave (Ctrl+S) keeps the level you're building in this folder.", 16, UITheme.MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.custom_minimum_size.y = 120
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		open_list.add_child(empty)
	for sub in subs:
		open_list.add_child(_folder_row(sub if _browse == "" else _browse.path_join(sub)))
	for info in levels:
		info["folder"] = _browse
		open_list.add_child(_level_row(info, false))


func _folder_row(folder: String) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.ACCENT, 0.07), 10, Color(UITheme.ACCENT, 0.35), 1, Vector4(16, 10, 10, 10)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	h.add_child(text)
	var title := _label("▸  %s" % folder.get_file(), 18, UITheme.TEXT)
	text.add_child(title)
	var n := LevelData.count_levels(folder)
	text.add_child(_label("folder  ·  %d level%s" % [n, "" if n == 1 else "s"], 13, UITheme.MUTED))
	var rename_in := LineEdit.new()
	rename_in.visible = false
	rename_in.text = folder.get_file()
	rename_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rename_in.text_submitted.connect(func(new_name):
		var moved := LevelData.rename_folder(folder, new_name)
		if moved == "":
			_toast("Couldn't rename (empty name, or that folder exists)")
			return
		if level_folder == folder:
			level_folder = moved
		_fill_open())
	text.add_child(rename_in)
	var open_b := _button("Open", func():
		_browse = folder
		_fill_open())
	open_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(open_b)
	var ren := _button("Rename", func():
		rename_in.visible = true
		title.visible = false
		rename_in.grab_focus()
		rename_in.select_all(), "Type the new name, then Enter")
	ren.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ren)
	var del := _button("Delete", Callable(), "Click twice: deletes the folder and every level in it")
	del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	del.add_theme_color_override("font_color", UITheme.DANGER)
	del.pressed.connect(func():
		if del.text == "Delete":
			del.text = "Sure? (%d)" % n if n > 0 else "Sure?"
			return
		LevelData.delete_folder(folder)
		if level_folder == folder or level_folder.begins_with(folder + "/"):
			level_folder = ""
		_fill_open()
		_toast("Deleted folder “%s”" % folder.get_file()))
	h.add_child(del)
	return row


func _level_row(info: Dictionary, bundled: bool) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.22), 10, Color(UITheme.BORDER, 0.6), 1, Vector4(16, 10, 10, 10)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	h.add_child(text)
	var name_l := _label(str(info["name"]), 18, UITheme.TEXT)
	name_l.clip_text = true
	text.add_child(name_l)
	var when := "comes with the game" if bundled else Time.get_datetime_string_from_unix_time(int(info["modified"]), true).replace("T", "  ")
	text.add_child(_label("%d × %d  ·  %s" % [info["width"], info["height"], when], 13, UITheme.MUTED))
	var open_b := _button("Open", func():
		if not bundled:
			level_folder = str(info.get("folder", ""))
		_open_file(info["path"]))
	open_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(open_b)
	if bundled:
		return row
	# Move to another folder.
	var move := OptionButton.new()
	move.focus_mode = Control.FOCUS_NONE
	move.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	move.custom_minimum_size = Vector2(120, 42)
	move.tooltip_text = "Move this level to another folder"
	move.add_item("Move to…")
	var targets := []
	for f in LevelData.all_folders():
		if f != str(info.get("folder", "")):
			targets.append(f)
			move.add_item("Your levels" if f == "" else "  " + f.replace("/", " / "))
	move.item_selected.connect(func(i):
		if i == 0:
			return
		var dest := str(targets[i - 1])
		if LevelData.move_level(info["path"], dest) == "":
			_toast("Couldn't move it")
		else:
			_toast("Moved “%s” to %s" % [info["name"], "Your levels" if dest == "" else dest])
		_fill_open())
	h.add_child(move)
	var del := _button("Delete", Callable(), "Click twice to delete")
	del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	del.add_theme_color_override("font_color", UITheme.DANGER)
	del.pressed.connect(func():
		if del.text == "Delete":
			del.text = "Sure?"  # the second click confirms
			return
		LevelData.delete(info["path"])
		_fill_open()
		_toast("Deleted “%s”" % info["name"]))
	h.add_child(del)
	return row


func _open_file(path: String) -> void:
	var loaded := LevelData.load_file(path)
	if loaded.is_empty():
		_toast("Couldn't read that level")
		return
	_load_level(loaded)
	_toast("Opened “%s”" % loaded["name"])


func _load_level(new_level: Dictionary) -> void:
	_push_undo()
	_clear_selection()
	_view_custom = false
	level = new_level
	open_dialog.visible = false
	_rebuild_tools()
	if mode == Mode.PLAY:
		_set_mode(Mode.EDIT)
	_level_changed()


func _copy_level() -> void:
	DisplayServer.clipboard_set(LevelData.to_json(level))
	_toast("Level JSON copied to the clipboard")


## Saves the level as a .json file anywhere on your computer.
func export_level() -> void:
	if _export_dialog == null:
		_export_dialog = FileDialog.new()
		_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_export_dialog.filters = PackedStringArray(["*.json ; TESERRA level"])
		_export_dialog.use_native_dialog = true
		_export_dialog.title = "Save level as JSON"
		_export_dialog.file_selected.connect(func(path: String):
			if not path.ends_with(".json"):
				path += ".json"
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f == null:
				_toast("Couldn't write %s" % path)
				return
			f.store_string(LevelData.to_json(level))
			f.close()
			_toast("Saved %s" % path.get_file()))
		add_child(_export_dialog)
	_export_dialog.current_file = "%s.json" % LevelData.slug(str(level["name"]))
	_export_dialog.popup_centered_ratio(0.6)


func _paste_level() -> void:
	var pasted := LevelData.from_json(DisplayServer.clipboard_get())
	if pasted.is_empty():
		_toast("The clipboard doesn't contain a TESERRA level")
		return
	_load_level(pasted)
	_toast("Pasted “%s”" % pasted["name"])


# ----------------------------------------------------------------- settings

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(LevelData.SETTINGS_PATH)
	grid_toggle.set_pressed_no_signal(cfg.get_value("view", "grid", true))
	board.show_grid = grid_toggle.button_pressed
	level_folder = str(cfg.get_value("files", "folder", ""))
	dock = str(cfg.get_value("view", "dock", "left"))
	misc_blocks = bool(cfg.get_value("view", "misc_blocks", false))
	if misc_toggle:
		misc_toggle.set_pressed_no_signal(misc_blocks)
	sky.set_preset("dark")   # the editor's background: always dark grey


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(LevelData.SETTINGS_PATH)  # keep the game's and community's sections
	cfg.set_value("view", "grid", board.show_grid)
	cfg.set_value("files", "folder", level_folder)
	cfg.set_value("view", "dock", dock)
	cfg.set_value("view", "misc_blocks", misc_blocks)
	cfg.save(LevelData.SETTINGS_PATH)


func _on_grid_toggled(on: bool) -> void:
	board.show_grid = on
	board.queue_redraw()
	_save_settings()


# ----------------------------------------------------------------- building

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.build()
	ui.add_child(root)

	# Board area: takes the mouse for painting (the panels sit on top of it).
	board_area = Control.new()
	board_area.mouse_filter = Control.MOUSE_FILTER_STOP
	board_area.gui_input.connect(_on_board_input)
	board_area.mouse_exited.connect(func():
		board.hover_cell = Vector2i(-1, -1)
		_update_status())
	root.add_child(board_area)

	_build_top_bar(root)
	_build_left_panel(root)
	_build_right_panel(root)
	_build_status_bar(root)
	_build_toast(root)
	_build_open_dialog(root)
	_build_win_overlay(root)
	_build_timer_bar(root)


## Free roam's timer, at the top of the screen in play: Off, 1x (2 E a second), 2x, 4x, 8x.
func _build_timer_bar(root: Control) -> void:
	timer_bar = PanelContainer.new()
	timer_bar.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.PANEL, 0.92), 10, UITheme.BORDER, 1, Vector4(12, 8, 12, 8)))
	timer_bar.visible = false
	root.add_child(timer_bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	timer_bar.add_child(h)
	var l := _label("Timer", 14, UITheme.MUTED)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	var group := ButtonGroup.new()
	_timer_btns.clear()
	for k in TIMER_SPEEDS.size():
		var sp: int = TIMER_SPEEDS[k]
		var b := _button("Off" if sp == 0 else "%dx" % sp, func(): set_timer_speed(sp),
			"Timer off   [0]" if sp == 0 else "Presses E %d times a second   [%d]" % [int(TIMER_RATE) * sp, k])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = sp == timer_speed
		h.add_child(b)
		_timer_btns.append(b)
	var sep := VSeparator.new()
	h.add_child(sep)
	var rl := _label("Rounds", 14, UITheme.MUTED)
	rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(rl)
	var rgroup := ButtonGroup.new()
	_round_btns.clear()
	for rsp in ROUND_SPEEDS:
		var sp: int = rsp
		var b := _button("%dx" % sp if sp > 0 else "Max", func(): set_round_speed(sp),
			("Runs %d rounds a second (pistons, Relays, Blinkers...)" % (10 * sp)) if sp > 0
			else "Runs rounds as fast as this computer can")
		b.toggle_mode = true
		b.button_group = rgroup
		b.button_pressed = sp == round_speed
		h.add_child(b)
		_round_btns.append(b)


func _timer_on() -> bool:
	return timer_speed > 0 and bool(level.get("infinite", false))


func _round_speed() -> int:
	return round_speed if bool(level.get("infinite", false)) else 1


func set_round_speed(sp: int) -> void:
	round_speed = sp
	_piston_clock = 0.0
	for k in _round_btns.size():
		_round_btns[k].set_pressed_no_signal(ROUND_SPEEDS[k] == sp)
	_toast("Rounds %dx: %d a second" % [sp, 10 * sp] if sp > 0 else "Rounds Max: as fast as it goes")
	if timer_bar:
		timer_bar.reset_size()


func set_timer_speed(sp: int) -> void:
	timer_speed = sp
	_timer_clock = 0.0
	for k in _timer_btns.size():
		_timer_btns[k].set_pressed_no_signal(TIMER_SPEEDS[k] == sp)
	_toast("Timer off" if sp == 0 else "Timer %dx: %d E a second" % [sp, int(TIMER_RATE) * sp])


func _build_top_bar(root: Control) -> void:
	top_bar = PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.custom_minimum_size.y = TOP_H
	top_bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 0, UITheme.BORDER, 0, Vector4(20, 10, 20, 10)))
	root.add_child(top_bar)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	top_bar.add_child(bar)
	var menu_b := _button("◂ Menu", go_to_menu, "Back to the main menu")
	_menu_btn = menu_b
	menu_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(menu_b)

	# Brand
	var logo := TextureRect.new()
	logo.texture = Board.HOLD_TEX[LevelState.HOLD_WILD]
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(44, 44)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(logo)
	var brand := VBoxContainer.new()
	brand.alignment = BoxContainer.ALIGNMENT_CENTER
	brand.add_theme_constant_override("separation", -2)
	bar.add_child(brand)
	brand.add_child(_label("TESERRA", 19, UITheme.TEXT))
	brand.add_child(_label("LEVEL EDITOR", 12, UITheme.ACCENT))

	bar.add_child(_vsep())
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Name your level…"
	name_edit.custom_minimum_size = Vector2(170, 44)
	name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_edit.max_length = 40
	name_edit.text_changed.connect(_on_name_changed)
	name_edit.text_submitted.connect(func(_t): get_viewport().gui_release_focus())
	bar.add_child(name_edit)

	var spacer_l := Control.new()
	spacer_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer_l)

	# Edit / Play switch
	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(seg)
	edit_btn = _segment("✎  Edit", true)
	play_btn = _segment("▶  Play", false)
	edit_btn.tooltip_text = "Edit the level   [Tab]"
	play_btn.tooltip_text = "Play-test the level   [Tab]"
	edit_btn.pressed.connect(func(): _set_mode(Mode.EDIT))
	play_btn.pressed.connect(func():
		if mode == Mode.EDIT:
			toggle_play()
		else:
			play_btn.set_pressed_no_signal(true))
	seg.add_child(edit_btn)
	seg.add_child(play_btn)


	var spacer_r := Control.new()
	spacer_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer_r)

	file_actions = HBoxContainer.new()
	file_actions.add_theme_constant_override("separation", 8)
	file_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(file_actions)
	_board_btn = _button("Board", show_board_settings, "Board size, free roam and grid")
	file_actions.add_child(_board_btn)
	file_actions.add_child(_button("New", new_level, "Start a blank level   [Ctrl+N]"))
	file_actions.add_child(_button("Keys", show_keys, "Every keyboard shortcut"))
	file_actions.add_child(_button("Copy JSON", _copy_level, "Copy this level as JSON text, to share or paste anywhere"))
	file_actions.add_child(_button("Export JSON", export_level, "Save this level as a .json file on your computer"))
	file_actions.add_child(_button("Open", open_levels, "Your saved levels   [Ctrl+O]"))
	var save_b := _button("Save", save_level, "Save this level   [Ctrl+S]")
	save_b.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.ACCENT, 0.2), 9, UITheme.ACCENT, 1))
	file_actions.add_child(save_b)
	file_actions.add_child(_vsep())
	file_actions.add_child(_button("↶  Undo", edit_undo_action, "Undo   [Ctrl+Z]"))
	file_actions.add_child(_button("↷  Redo", edit_redo_action, "Redo   [Ctrl+Y]"))

	play_actions = HBoxContainer.new()
	play_actions.add_theme_constant_override("separation", 8)
	play_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(play_actions)
	solution_btn = _button("Show solution", toggle_solution, "Watch a known solution play out")
	solution_btn.add_theme_color_override("font_color", UITheme.SPECIAL)
	play_actions.add_child(solution_btn)
	play_actions.add_child(_button("↶  Undo", play_undo_action, "Undo a move   [Z]"))
	play_actions.add_child(_button("Restart", play_restart, "Restart the level   [R]"))
	play_actions.add_child(_button("■  Stop", func(): _set_mode(Mode.EDIT), "Back to the editor   [Esc]"))


func _build_left_panel(root: Control) -> void:
	left_panel = _side_panel(root, true)
	# Scrolls when the tools don't fit (down the side, or along the bottom row).
	_tool_scroll = ScrollContainer.new()
	_tool_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_panel.add_child(_tool_scroll)
	tool_grid_root = VBoxContainer.new()
	tool_grid_root.add_theme_constant_override("separation", 8)
	tool_grid_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_scroll.add_child(tool_grid_root)


func _build_right_panel(root: Control) -> void:
	board_popup = PopupPanel.new()
	board_popup.theme = UITheme.build()
	board_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 12, UITheme.BORDER, 1, Vector4(16, 16, 16, 16)))
	root.add_child(board_popup)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.custom_minimum_size.x = RIGHT_W - 32
	board_popup.add_child(col)

	# Board size
	var size_card := _card(col, "BOARD")
	var size_row := VBoxContainer.new()
	size_row.add_theme_constant_override("separation", 8)
	size_card.add_child(size_row)
	var wbox := VBoxContainer.new()
	wbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wbox.add_child(_label("Width", 14, UITheme.MUTED))
	var wst := _stepper(func(): resize_board(int(level["width"]) - 1, int(level["height"])),
		func(): resize_board(int(level["width"]) + 1, int(level["height"])))
	width_value = wst[1]
	wbox.add_child(wst[0])
	size_row.add_child(wbox)
	var hbox := VBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(_label("Height", 14, UITheme.MUTED))
	var hst := _stepper(func(): resize_board(int(level["width"]), int(level["height"]) - 1),
		func(): resize_board(int(level["width"]), int(level["height"]) + 1))
	height_value = hst[1]
	hbox.add_child(hst[0])
	size_row.add_child(hbox)

	roam_toggle = CheckButton.new()
	roam_toggle.text = "Free roam"
	roam_toggle.tooltip_text = "The board has no edges: paint anywhere, and in play it grows as things move"
	roam_toggle.focus_mode = Control.FOCUS_NONE
	roam_toggle.toggled.connect(_on_roam_toggled)
	size_card.add_child(roam_toggle)

	# View
	var view_card := _card(col, "VIEW")
	grid_toggle = CheckButton.new()
	grid_toggle.text = "Show grid  [G]"
	grid_toggle.button_pressed = true
	grid_toggle.focus_mode = Control.FOCUS_NONE
	grid_toggle.toggled.connect(_on_grid_toggled)
	view_card.add_child(grid_toggle)

	# Misc: experimental blocks, editor only
	var misc_card := _card(col, "MISC")
	misc_toggle = CheckButton.new()
	misc_toggle.text = "Misc blocks"
	misc_toggle.tooltip_text = "Experimental blocks (the Life block) in the palette. Editor only: not part of the game"
	misc_toggle.focus_mode = Control.FOCUS_NONE
	misc_toggle.button_pressed = misc_blocks
	misc_toggle.toggled.connect(func(on: bool):
		misc_blocks = on
		_rebuild_tools()
		_save_settings()
		_toast("Misc blocks on: the Life block is in the palette" if on else "Misc blocks off"))
	misc_card.add_child(misc_toggle)


func _build_status_bar(root: Control) -> void:
	status_bar = PanelContainer.new()
	status_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_bar.offset_top = -STATUS_H
	status_bar.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 0, UITheme.BORDER, 0, Vector4(20, 0, 20, 0)))
	root.add_child(status_bar)
	var h := HBoxContainer.new()
	status_bar.add_child(h)
	status_left = _label("", 14, UITheme.MUTED)
	status_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_left.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_left.clip_text = true
	h.add_child(status_left)
	status_right = _label("", 14, UITheme.TEXT)
	status_right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(status_right)


func _build_toast(root: Control) -> void:
	var anchor := CenterContainer.new()
	anchor.set_anchors_preset(Control.PRESET_TOP_WIDE)
	anchor.offset_top = TOP_H + 14
	anchor.offset_bottom = TOP_H + 64
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(anchor)
	toast = PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_theme_stylebox_override("panel", UITheme.box(Color("15141a", 0.95), 20, Color(UITheme.ACCENT, 0.6), 1, Vector4(20, 8, 20, 8)))
	toast.visible = false
	anchor.add_child(toast)
	toast_label = _label("", 16, UITheme.TEXT)
	toast.add_child(toast_label)


func _build_open_dialog(root: Control) -> void:
	open_dialog = _overlay(root)
	var box := _dialog_box(open_dialog, 640)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := _label("Open a level", 28, UITheme.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_button("✕", func(): open_dialog.visible = false, "Close   [Esc]"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	open_list = VBoxContainer.new()
	open_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_list.add_theme_constant_override("separation", 8)
	scroll.add_child(open_list)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	box.add_child(foot)
	foot.add_child(_button("Copy current level", _copy_level, "Copy this level as JSON text to share it"))
	foot.add_child(_button("Paste level", _paste_level, "Open a level someone shared with you"))
	box.add_child(_hint("Levels are saved as JSON in %s" % ProjectSettings.globalize_path(LevelData.LEVEL_DIR)))


func _build_win_overlay(root: Control) -> void:
	win_overlay = _overlay(root)
	var box := _dialog_box(win_overlay, 440)
	var t := _label("Solved!", 46, UITheme.TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sub := _label("The prism is lit.", 16, UITheme.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	row.add_child(_button("Back to editor", func(): _set_mode(Mode.EDIT), "[Esc]"))
	row.add_child(_button("Play again", func(): _set_mode(Mode.PLAY)))
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 10)
	box.add_child(row2)
	row2.add_child(_button("Copy solution", _copy_solution, "Copy every move you made (U D L R E, ~N = piston ticks in between)"))
	row2.add_child(_button("Copy level + solution", _copy_level_with_solution, "Copy the level as text, with your solution in it"))
	# Like Geometry Dash: you can only publish a level you've just beaten.
	var pub := _button("Publish Online", _show_publish, "Share this level in Online levels (you just beat it, so it's solvable)")
	pub.add_theme_color_override("font_color", UITheme.SPECIAL)
	pub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(pub)
	# Asks for your name, then publishes.
	_publish_box = HBoxContainer.new()
	_publish_box.add_theme_constant_override("separation", 10)
	_publish_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_publish_box.visible = false
	box.add_child(_publish_box)
	_author_edit = LineEdit.new()
	_author_edit.placeholder_text = "Your name"
	_author_edit.max_length = 24
	_author_edit.custom_minimum_size = Vector2(220, 42)
	_author_edit.text_submitted.connect(func(_t): _publish())
	_publish_box.add_child(_author_edit)
	_publish_box.add_child(_button("Publish", _publish))


var _publish_box: HBoxContainer
var _author_edit: LineEdit


func _show_publish() -> void:
	var cfg := ConfigFile.new()
	cfg.load(LevelData.SETTINGS_PATH)
	_author_edit.text = str(cfg.get_value("community", "author", ""))
	_publish_box.visible = true
	_author_edit.grab_focus()


func _publish() -> void:
	var author := _author_edit.text.strip_edges()
	var cfg := ConfigFile.new()
	cfg.load(LevelData.SETTINGS_PATH)
	cfg.set_value("community", "author", author)
	cfg.save(LevelData.SETTINGS_PATH)
	var path := Community.publish(level, author, _solution_text())
	_publish_box.visible = false
	get_viewport().gui_release_focus()
	_toast("Published \"%s\" to Online levels" % str(level["name"]) if path != "" else "Couldn't publish the level")


## Back to the main menu (the level is autosaved).
var _menu_btn: Button


func go_to_menu() -> void:
	if not Campaign.edit_return.is_empty():
		Campaign.write_level(str(Campaign.edit_return["path"]), level)  # then the game opens the map again
	LevelData.autosave(level)
	WaveTransition.play(get_tree(), func(): get_tree().change_scene_to_file("res://scenes/game.tscn"))


func _solution_text() -> String:
	var out := play_log.duplicate()
	if _ticks_since > 0:
		out.append("~%d" % _ticks_since)
	return " ".join(out)


func _copy_solution() -> void:
	DisplayServer.clipboard_set(_solution_text())
	_toast("Solution copied: %d inputs" % play_log.filter(func(k): return not k.begins_with("~")).size())


func _copy_level_with_solution() -> void:
	var l := LevelData.copy(level)
	l["solution"] = _solution_text()
	DisplayServer.clipboard_set(LevelData.to_json(l))
	_toast("Level copied with your solution")


# ------------------------------------------------------------ widget helpers

func _side_panel(root: Control, left: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 16, UITheme.BORDER, 1, Vector4(16, 16, 16, 16)))
	p.anchor_top = 0
	p.anchor_bottom = 1
	p.offset_top = TOP_H + GAP
	p.offset_bottom = -STATUS_H - GAP
	if left:
		p.anchor_left = 0
		p.anchor_right = 0
		p.offset_left = GAP
		p.offset_right = GAP + LEFT_W
	else:
		p.anchor_left = 1
		p.anchor_right = 1
		p.offset_left = -GAP - RIGHT_W
		p.offset_right = -GAP
	root.add_child(p)
	return p


func _card(parent: Control, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.035), 12, Color(UITheme.BORDER, 0.7), 1, Vector4(14, 12, 14, 14)))
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_section_label(title))
	return v


func _section_label(text: String) -> Label:
	return _label(text, 13, UITheme.ACCENT)


func _hint(text: String) -> Label:
	var l := _label(text, 14, UITheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


## Returns [container, value_label].
func _stepper(on_minus: Callable, on_plus: Callable) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var minus := _button("−", on_minus)
	minus.custom_minimum_size = Vector2(44, 40)
	var plus := _button("+", on_plus)
	plus.custom_minimum_size = Vector2(44, 40)
	var value_bg := PanelContainer.new()
	value_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_bg.add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.25), 8, Color(UITheme.BORDER, 0.7), 1, Vector4(8, 4, 8, 4)))
	var value := _label("0", 20, UITheme.TEXT)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_bg.add_child(value)
	h.add_child(minus)
	h.add_child(value_bg)
	h.add_child(plus)
	return [h, value]


func _segment(text: String, left: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(124, 46)
	b.add_theme_font_size_override("font_size", 16)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var on: bool = st == "pressed" or st == "hover_pressed"
		var bg := UITheme.ACCENT if on else (UITheme.RAISED_HOVER if st == "hover" else UITheme.RAISED)
		# The two halves join in the middle: square corners on the inside.
		var sq := [false, true, true, false] if left else [true, false, false, true]
		b.add_theme_stylebox_override(st, UITheme.box(bg, 12, UITheme.ACCENT if on else UITheme.BORDER, 2, Vector4(14, 8, 14, 8), sq))
	return b


func _vsep() -> Control:
	var c := ColorRect.new()
	c.color = Color(UITheme.BORDER, 0.9)
	c.custom_minimum_size = Vector2(1, 34)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


func _swatch(tex: Texture2D, px: int, tip: String) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.tooltip_text = tip
	tr.mouse_filter = Control.MOUSE_FILTER_PASS
	return tr


## Small two-colour dot used as the icon for each background preset.
func _dot_icon(a: Color, b: Color) -> ImageTexture:
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	for y in 18:
		for x in 18:
			if Vector2(x - 8.5, y - 8.5).length() <= 8.5:
				img.set_pixel(x, y, a if x + y < 18 else b)
	return ImageTexture.create_from_image(img)


func _overlay(root: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.03, 0.06, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	root.add_child(dim)
	return dim


func _dialog_box(parent: Control, width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", UITheme.box(Color("1f1e26", 0.98), 18, UITheme.BORDER, 1, Vector4(28, 24, 28, 24)))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	return box


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UITheme.px(font_size))
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size.y = 42
	if cb.is_valid():
		b.pressed.connect(cb)
	b.pressed.connect(func(): Sfx.play("50-menu-pick"))
	return b


func _on_won() -> void:
	won = true
	win_overlay.visible = true
	_publish_box.visible = false


# ---------------------------------------------------------------- kill blocks

## Tool icon: the kill block's stripes on a light tile so they show on a button.
func _kill_icon() -> Texture2D:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.72, 0.7, 0.78))
	for y in 12:
		for x in 12:
			if posmod(x + y, 4) < 2:
				img.set_pixel(x, y, Color(0, 0, 0))
	img.resize(96, 96, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------- tool bar dock

## Where the tools live: "left" (a full-height sidebar, like vertical browser
## tabs) or "bottom" (one row along the bottom of the screen).
var dock := "left"
const BOTTOM_H := 80.0


func set_dock(where: String) -> void:
	dock = where
	_rebuild_tools()
	_place_tool_bar()
	_layout()
	_save_settings()


const BAR_ICONS := {
	"down": ["..##..", "..##..", "..##..", "######", ".####.", "..##.."],
	"left": ["..#...", ".##...", "######", "######", ".##...", "..#..."],
}


## A small pixel-icon button for the tool bar itself.
func _bar_button(icon: String, cb: Callable, tip: String) -> Button:
	var b := _button("", cb, tip)
	b.icon = UITheme.pixel_icon(BAR_ICONS[icon], {"#": UITheme.TEXT}, 3)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(38, 34)
	return b


## The tools sit flush against the screen edge, from the top bar to the
## status bar (left), or across the full width above the status bar (bottom).
func _place_tool_bar() -> void:
	if left_panel == null:
		return
	var s := StyleBoxFlat.new()
	s.bg_color = UITheme.PANEL
	s.border_color = UITheme.BORDER
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	if _tool_scroll:
		var bottom := dock == "bottom"
		_tool_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if bottom else ScrollContainer.SCROLL_MODE_DISABLED
		_tool_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # it all fits
	if dock == "bottom":
		s.border_width_top = 2
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		left_panel.anchor_left = 0
		left_panel.anchor_right = 1
		left_panel.anchor_top = 1
		left_panel.anchor_bottom = 1
		left_panel.offset_left = 0
		left_panel.offset_right = 0
		left_panel.offset_bottom = -STATUS_H
		left_panel.offset_top = -STATUS_H - BOTTOM_H
	else:
		s.border_width_right = 2
		left_panel.anchor_left = 0
		left_panel.anchor_right = 0
		left_panel.anchor_top = 0
		left_panel.anchor_bottom = 1
		left_panel.offset_left = 0
		left_panel.offset_right = LEFT_W
		left_panel.offset_top = TOP_H
		left_panel.offset_bottom = -STATUS_H
	left_panel.add_theme_stylebox_override("panel", s)


## The Board button: size, free roam and grid, in a drop-down.
func show_board_settings() -> void:
	var at := _board_btn.global_position + Vector2(0, _board_btn.size.y + 6)
	board_popup.reset_size()
	var w := board_popup.size.x
	var vp := get_viewport_rect().size
	at.x = clampf(at.x + _board_btn.size.x - w, 8, vp.x - w - 8)
	board_popup.popup(Rect2i(Vector2i(at), Vector2i(board_popup.size)))


var _keys_popup: PopupPanel

## The Keys button: every shortcut in a small window.
func show_keys() -> void:
	if _keys_popup == null:
		_keys_popup = PopupPanel.new()
		_keys_popup.theme = UITheme.build()
		_keys_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, 12, UITheme.BORDER, 1, Vector4(18, 16, 18, 16)))
		add_child(_keys_popup)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		_keys_popup.add_child(col)
		col.add_child(_section_label("SHORTCUTS"))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 24)
		grid.add_theme_constant_override("v_separation", 6)
		col.add_child(grid)
		var keys := [["P", "player (place as many as you like: one input moves them all)"], ["O", "prism"], ["1 – 3", "grey, red, blue block"], ["Shift+1 – 3", "black, red, blue junction"],
			["H", "wild junction"], ["N", "power block"], ["M", "null block"], ["B", "black block"], ["K", "kill block"],
			["I", "piston"], ["S", "select"], ["X", "eraser"], ["Q / E", "rotate"], ["Ctrl+C / V", "copy / paste"],
			["Ctrl+Z / Y", "undo / redo"], ["Ctrl+S", "save"], ["Wheel", "zoom"], ["Middle-drag", "pan"], ["F", "fit"],
			["[  ]", "cycle tools"], ["G", "grid"], ["Tab", "play"]]
		for k in keys:
			grid.add_child(_label(k[0], 16, UITheme.ACCENT))
			grid.add_child(_label(k[1], 16, UITheme.TEXT))
	_keys_popup.popup_centered()
