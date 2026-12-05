class_name Overworld
extends Node2D
## A map you walk around as the slime. Levels are squares joined by white
## roads (dotted or dashed, per map). You always travel a whole road at once,
## from one stop to the next, so you never stop halfway along a road.
##
## A level opens once it's joined by a road to the start or to a solved level;
## roads appear between open stops. The end opens the same way and leads on to
## another map. The map creator uses this too (editing = true shows everything).
## Map format: see MapData.

const CELL := 96.0
const SQUARE := 0.62          # level square size, as a fraction of a cell
const ROAD_W := 6.0
const TRAVEL_SPEED := 1100.0  # pixels per second along a road
const ROAD := Color(1, 1, 1, 0.92)
const ACCENT := Color("7cc7bf")

var map: Dictionary = {}          # one map (see MapData)
var completed: Dictionary = {}    # level id -> true
var player := Vector2i.ZERO       # the cell of the stop the slime is at (or heading to)
var editing := false              # map creator: draw every stop and road
var all_open := false             # test option: every stop is open
var selected := -1                # map creator: highlighted stop
var road_from := -1               # map creator: first end of a road being drawn
var hover_cell := Vector2i(-99999, -99999)

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _t := 1.0
var _dur := 0.0
var _face := Vector2i.DOWN
var _time := 0.0
var _font: Font


func setup(m: Dictionary, done: Dictionary, at: Vector2i) -> void:
	map = m
	completed = done
	_font = UITheme.font()
	var i := index_at(at)
	if i < 0 or not is_open(i):
		i = MapData.start_index(map)
	player = MapData.cell_of(nodes()[i]) if i >= 0 else Vector2i.ZERO
	_from = cell_center(player)
	_to = _from
	_t = 1.0
	queue_redraw()


func nodes() -> Array:
	return map.get("nodes", [])


func node_cell(n: Dictionary) -> Vector2i:
	return MapData.cell_of(n)


func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL


func cell_at(local: Vector2) -> Vector2i:
	return Vector2i(floori(local.x / CELL), floori(local.y / CELL))


## The stop on cell c, or -1.
func index_at(c: Vector2i) -> int:
	for i in nodes().size():
		if node_cell(nodes()[i]) == c:
			return i
	return -1


func kind(i: int) -> String:
	return str(nodes()[i].get("kind", "level"))


func solved_count() -> int:
	var k := 0
	for n in nodes():
		if str(n.get("kind", "level")) == "level" and completed.has(n.get("id", "")):
			k += 1
	return k


## Is stop i open (visible and reachable)?
func is_open(i: int) -> bool:
	if i < 0 or i >= nodes().size():
		return false
	if editing or all_open:
		return true
	var k := kind(i)
	if k == "start":
		return true
	if k == "level" and completed.has(nodes()[i].get("id", "")):
		return true
	if k == "end" and solved_count() < int(nodes()[i].get("needs", 0)):
		return false
	for j in MapData.neighbours(map, i):
		var kj := kind(j)
		if kj == "start" or (kj == "level" and completed.has(nodes()[j].get("id", ""))):
			return true
	return false


## Cells the slime can stand on: the open stops (never the roads between them).
func walkable() -> Dictionary:
	var cells := {}
	for i in nodes().size():
		if is_open(i):
			cells[node_cell(nodes()[i])] = true
	return cells


func moving() -> bool:
	return _t < 1.0


## Travels along the road that best matches direction d, all the way to the
## next stop. Returns false if there's no open road that way.
func try_step(d: Vector2i) -> bool:
	if moving():
		return false
	_face = d
	var here := index_at(player)
	if here < 0:
		return false
	var best := -1
	var best_dot := 0.35
	for j in MapData.neighbours(map, here):
		if not is_open(j):
			continue
		var v := Vector2(node_cell(nodes()[j]) - player).normalized()
		var dot := v.dot(Vector2(d))
		if dot > best_dot:
			best_dot = dot
			best = j
	if best < 0:
		return false
	_from = cell_center(player)
	player = node_cell(nodes()[best])
	_to = cell_center(player)
	_dur = clampf(_from.distance_to(_to) / TRAVEL_SPEED, 0.12, 0.6)
	_t = 0.0
	return true


## Jumps straight to a stop (map creator).
func place_at(i: int) -> void:
	player = node_cell(nodes()[i])
	_from = cell_center(player)
	_to = _from
	_t = 1.0


## The stop the slime is standing on, or {} while travelling.
func node_here() -> Dictionary:
	if moving():
		return {}
	var i := index_at(player)
	return nodes()[i] if i >= 0 and is_open(i) else {}


func bounds() -> Rect2:
	var r := Rect2(Vector2(player) * CELL, Vector2(CELL, CELL))
	for n in nodes():
		r = r.merge(Rect2(Vector2(node_cell(n)) * CELL, Vector2(CELL, CELL)))
	return r


func fit(area: Rect2) -> void:
	var b := bounds().grow(CELL * 0.8)
	var s: float = minf(area.size.x / b.size.x, area.size.y / b.size.y)
	s = minf(s, 1.2)
	scale = Vector2(s, s)
	position = (area.get_center() - b.get_center() * s).round()


func _ready() -> void:
	_font = UITheme.font()


func _process(delta: float) -> void:
	_time += delta
	if _t < 1.0:
		_t = minf(1.0, _t + delta / maxf(_dur, 0.001))
	queue_redraw()


# ------------------------------------------------------------------- drawing

func _draw() -> void:
	if map.is_empty():
		return
	if editing:
		_draw_grid()
	var nums := MapData.numbers(map)
	for l in map.get("links", []):
		var a := int(l[0])
		var b := int(l[1])
		if a >= nodes().size() or b >= nodes().size():
			continue
		if is_open(a) and is_open(b):
			_draw_road(a, b, 1.0)
	if editing and road_from >= 0 and road_from < nodes().size():
		# The road being drawn follows the mouse.
		var p := cell_center(node_cell(nodes()[road_from]))
		var q := cell_center(hover_cell)
		_draw_road_line(p, q, 0.45, 0.0, 0.0)
	for i in nodes().size():
		if is_open(i):
			_draw_stop(i, nums.get(i, 0))
	if editing and selected >= 0 and selected < nodes().size():
		var r := _stop_rect(selected).grow(10.0)
		var pulse := 0.6 + 0.4 * sin(_time * 5.0)
		draw_rect(r, Color(ACCENT, pulse), false, 4.0)
	if not editing or all_open:
		_draw_slime()


func _draw_grid() -> void:
	var b := bounds().grow(CELL * 12.0)
	var x0 := floori(b.position.x / CELL)
	var y0 := floori(b.position.y / CELL)
	for y in range(y0, y0 + ceili(b.size.y / CELL)):
		for x in range(x0, x0 + ceili(b.size.x / CELL)):
			var c := cell_center(Vector2i(x, y))
			draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), Color(1, 1, 1, 0.14))
	if hover_cell.x > -99999:
		draw_rect(Rect2(Vector2(hover_cell) * CELL + Vector2(6, 6), Vector2(CELL - 12, CELL - 12)), Color(1, 1, 1, 0.18), false, 3.0)


func _stop_half(i: int) -> float:
	match kind(i):
		"start":
			return CELL * 0.2
		_:
			return CELL * SQUARE * 0.5


func _stop_rect(i: int) -> Rect2:
	var c := cell_center(node_cell(nodes()[i]))
	var h := _stop_half(i)
	return Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0)


## A road from stop a to stop b, starting and ending just outside each stop.
func _draw_road(a: int, b: int, alpha: float) -> void:
	var p := cell_center(node_cell(nodes()[a]))
	var q := cell_center(node_cell(nodes()[b]))
	_draw_road_line(p, q, alpha, _stop_half(a) + 10.0, _stop_half(b) + 10.0)


func _draw_road_line(p: Vector2, q: Vector2, alpha: float, trim_a: float, trim_b: float) -> void:
	var length := p.distance_to(q)
	if length <= trim_a + trim_b + 2.0:
		return
	var dir := (q - p) / length
	var a := p + dir * trim_a
	var b := q - dir * trim_b
	var span := a.distance_to(b)
	var col := Color(ROAD, ROAD.a * alpha)
	if str(map.get("road_style", "dotted")) == "dashed":
		var dash := 22.0
		var gap := 14.0
		var s := 0.0
		while s < span:
			var e := minf(s + dash, span)
			draw_line(a + dir * s, a + dir * e, col, ROAD_W)
			s += dash + gap
	else:
		var step := 18.0
		var n := maxi(1, floori(span / step))
		var pad := (span - n * step) * 0.5
		for k in n + 1:
			var c := a + dir * (pad + k * step)
			draw_rect(Rect2(c - Vector2(ROAD_W, ROAD_W) * 0.5, Vector2(ROAD_W, ROAD_W)), col)


func _draw_stop(i: int, number: int) -> void:
	var n: Dictionary = nodes()[i]
	var c := cell_center(node_cell(n))
	match kind(i):
		"start":
			# A small ring where the slime starts.
			draw_arc(c, CELL * 0.16, 0.0, TAU, 24, ROAD, 5.0)
		"end":
			var frame := int(_time * Board.PRISM_FPS) % 12
			draw_texture_rect_region(Board.PRISM_LIT, _stop_rect(i), Rect2(frame * Board.TILE, 0, Board.TILE, Board.TILE))
		_:
			var r := _stop_rect(i)
			var solved := completed.has(n.get("id", ""))
			draw_rect(r, Color(1, 1, 1, 0.95) if solved else Color(0.06, 0.06, 0.12, 0.55))
			draw_rect(r, ROAD, false, 6.0)
			if _font and number > 0:
				var txt := str(number)
				var size := 32
				var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				var col := Color("1d1b26") if solved else ROAD
				draw_string(_font, c + Vector2(-w * 0.5, size * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	var label := str(n.get("name", ""))
	if editing and label == "" and kind(i) == "level":
		label = "(no name)"
	if _font and bool(map.get("show_names", true)) and label != "":
		var fs := 16
		var w2 := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_font, c + Vector2(-w2 * 0.5, _stop_half(i) + 30.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.75))


func _draw_slime() -> void:
	var t := _t
	var pos := _from.lerp(_to, t)
	var hop := -18.0 * sin(t * PI) if t < 1.0 else 2.0 * sin(_time * 3.0)
	var size := CELL * 0.5
	var body := Rect2(pos - Vector2(size * 0.5, size * 0.78) + Vector2(0, hop), Vector2(size, size))
	draw_texture_rect(Board.TEX_PLAYER, body, false)
	# Eyes, as the board draws them (2 x 3 art pixels), looking the way you go.
	var px := size / 24.0
	var look := Vector2(_face) * px
	for ex in [7, 14]:
		var r := Rect2(body.position + Vector2(ex * px, 11 * px) + look, Vector2(2 * px, 3 * px))
		draw_rect(r, Board.EYE_COLOR)
		draw_rect(Rect2(r.position, Vector2(px, px)), Color.WHITE)
