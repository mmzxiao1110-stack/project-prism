class_name Minimap
extends Control
## The level previews' minimap, top right: the map as white dots and lines,
## like the traces on a chip. Solved levels are green dots, the ones you can
## play next blue rings, locked ones faint rings; roads between finished
## levels are green. The start is an open ring,
## the end a filled dot; roads are solid or dotted lines (hard levels' jumps
## aren't drawn). Locked levels and roads are faint. A ring marks where you
## are: as you travel it shrinks away at the level you left and grows at the
## one you're going to.

const SPACING := 30.0       # between neighbouring map squares
const DOT := 5.0            # a level's radius
const END := 8.0            # the start ring's and the end dot's radius
const RING := 11.5          # the "you are here" ring
const LINE := 3.0
const FAINT := 0.32
const HARD := Color8(240, 92, 102)   # an unlocked hard level
const MARGIN_X := 110.0     # from the screen's right edge

var map: Dictionary = {}
var world: Overworld
var cur := -1
var _from := -1
var _t := 1.0
var _travel_time := 0.34
## The prism counter, bottom right over the Background button and in line
## with the map above: collected and
## total across every map (one per level; solving collects it).
var all := Vector2i.ZERO
## Where the counter stands (its text's baseline), on screen: just over the
## Background button. It's centred under the map, whatever x this has.
var counter_at := Vector2.ZERO:
	set(v):
		if v != counter_at:
			counter_at = v
			queue_redraw()
var row_y := 145.0            # the map's top row: level with the title too
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	_font = UITheme.font()


## A map to show (and where you are on it), without animating.
func setup(m: Dictionary, ow: Overworld, at: int) -> void:
	map = m
	world = ow
	cur = at
	_from = -1
	_t = 1.0
	queue_redraw()


## You set off from the level you're at to level `to`, taking `time` seconds.
func travel(to: int, time: float) -> void:
	if to == cur:
		return
	_from = cur
	cur = to
	_t = 0.0
	_travel_time = maxf(0.01, time)


func _process(delta: float) -> void:
	if _t < 1.0:
		_t = minf(1.0, _t + delta / _travel_time)
		queue_redraw()


func _nodes() -> Array:
	return map.get("nodes", [])


## Screen position of every node, laid out to fit in the top right corner.
func _layout() -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for n in _nodes():
		var s := Vector2(float(n["slot"][0]), float(n["slot"][1]))
		lo = lo.min(s)
		hi = hi.max(s)
	var size_px := (hi - lo) * SPACING
	var origin := Vector2(size.x - MARGIN_X - size_px.x, row_y)
	var out := []
	for n in _nodes():
		var s := Vector2(float(n["slot"][0]), float(n["slot"][1]))
		out.append((origin + (s - lo) * SPACING).round())
	return out


func _open(i: int) -> bool:
	return world != null and world.is_open(i)


func _kind(i: int) -> String:
	return str(_nodes()[i].get("kind", "main"))


func _draw() -> void:
	if map.is_empty() or world == null or not is_instance_valid(world):
		return
	var at := _layout()
	for r in map.get("roads", []):
		var a := Campaign.node_index(map, r["a"])
		var b := Campaign.node_index(map, r["b"])
		if a < 0 or b < 0 or _kind(a) == "hard" or _kind(b) == "hard":
			continue
		var col := Color(1, 1, 1, 1.0 if _open(a) and _open(b) else FAINT)
		if _finished(a) and _finished(b):
			col = LevelBar.SOLVED   # a road between finished levels: green
		_road(at[a], at[b], str(r.get("style", "solid")) == "dotted", col, _gap(a), _gap(b))
	for i in _nodes().size():
		var col := Color(1, 1, 1, 1.0 if _open(i) else FAINT)
		match _kind(i):
			"start":
				draw_arc(at[i], END - LINE * 0.5, 0.0, TAU, 24, col, LINE, true)
			"end":
				draw_circle(at[i], END, col, true, -1.0, true)
			"hard":
				if world.is_done(i):
					draw_circle(at[i], END, LevelBar.SOLVED, true, -1.0, true)   # solved: a bigger green dot
				elif _open(i):
					draw_arc(at[i], DOT - 1.0, 0.0, TAU, 16, HARD, 2.5, true)   # unlocked: red
				else:
					draw_arc(at[i], DOT - 1.0, 0.0, TAU, 16, col, 2.5, true)
			_:
				if world.is_done(i):
					draw_circle(at[i], DOT, LevelBar.SOLVED, true, -1.0, true)   # solved: a green dot
				elif _open(i):
					draw_arc(at[i], DOT - 1.0, 0.0, TAU, 16, LevelBar.UNSOLVED, 2.5, true)  # playable next: blue
				else:
					draw_arc(at[i], DOT - 1.0, 0.0, TAU, 16, col, 2.5, true)  # locked: a faint ring
	_counter(at)
	# where you are: shrinking away behind you, growing where you're going
	var e := _t * _t * (3.0 - 2.0 * _t)
	if _from >= 0 and _from < at.size() and e < 1.0:
		draw_arc(at[_from], RING * (1.0 - e), 0.0, TAU, 32, Color(1, 1, 1, 1.0 - e * 0.5), LINE, true)
	if cur >= 0 and cur < at.size() and e > 0.0:
		draw_arc(at[cur], RING * e, 0.0, TAU, 32, Color(1, 1, 1, 0.5 + e * 0.5), LINE, true)


## Node i counts as finished for the roads: a solved level, the start, or
## an end you can go through.
func _finished(i: int) -> bool:
	match _kind(i):
		"start":
			return true
		"end":
			return _open(i)
	return world.is_done(i)


## How far a road stops short of node i.
func _gap(i: int) -> float:
	return (END if _kind(i) in ["start", "end"] else DOT) + 3.0


## A road from p to q: straight, or across then down around a corner, like
## the map's roads; solid or dotted.
func _road(p: Vector2, q: Vector2, dotted: bool, col: Color, trim_a: float, trim_b: float) -> void:
	draw_road(self, p, q, dotted, col, trim_a, trim_b, LINE)


## Draws that road on any canvas item (the map gates draw them too).
static func draw_road(ci: CanvasItem, p: Vector2, q: Vector2, dotted: bool, col: Color, trim_a: float, trim_b: float, line: float) -> void:
	if p.x != q.x and p.y != q.y:
		var corner := Vector2(q.x, p.y)
		draw_road(ci, p, corner, dotted, col, trim_a, -line * 0.5, line)
		draw_road(ci, corner, q, dotted, col, -line * 0.5, trim_b, line)
		return
	var length := p.distance_to(q)
	if length <= 0.0:
		return
	var dir := (q - p) / length
	var a := p + dir * trim_a
	var b := q - dir * trim_b
	var span := (b - a).dot(dir)
	if span <= 0.0:
		return
	if not dotted:
		ci.draw_line(a, b, col, line)
		return
	var step := line * 3.0
	var s := fmod(span, step) * 0.5
	while s <= span + 0.01:
		var c := a + dir * s
		ci.draw_rect(Rect2(c - Vector2(line, line) * 0.5, Vector2(line, line)), col)
		s += step


## The crystal count: a big prism with "x collected/total" (across every
## map) under it, centred under the map and standing on counter_at.
func _counter(at: Array) -> void:
	if all.y <= 0:
		return
	var lo := INF
	var hi := -INF
	for p in at:
		lo = minf(lo, (p as Vector2).x)
		hi = maxf(hi, (p as Vector2).x)
	var icon := 96.0
	var cx := roundf((lo + hi) * 0.5)           # the column's middle: the map's
	var top := roundf(counter_at.y - 60.0 - icon)
	var num := "%d/%d" % [all.x, all.y]
	var w_num := _font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x
	var w_x := _font.get_string_size("x", HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var gap := 16.0
	var x0 := roundf(cx - (w_x + gap + w_num) * 0.5)
	# bottom right: as far in from the screen's right edge as from its bottom
	var vp := get_viewport_rect().size
	var margin := vp.y - (top + icon + 60.0)
	x0 = roundf(vp.x - margin - (w_x + gap + w_num))
	# the prism over the numbers themselves (not the "x" before them)
	var icon_x := roundf(x0 + w_x + gap + w_num * 0.5 - icon * 0.5)
	draw_texture_rect(Board.PRISM_ICON, Rect2(Vector2(icon_x, top), Vector2(icon, icon)), false)
	var base := top + icon + 60.0
	draw_string(_font, Vector2(x0, base), "x", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(1, 1, 1, 0.7))
	draw_string(_font, Vector2(x0 + w_x + gap, base), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color(1, 1, 1))
