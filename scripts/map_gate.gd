class_name MapGate
extends Node2D
## The card in a map's start or end spot on the level previews: where that
## spot leads. The end shows the next map (its name, its layout like the
## minimap with the start you'll arrive at ringed, how much of it is solved)
## and the route of maps with your way on to it; the start shows the map
## before, which E goes back to (on the first map, just where you are).
## Drawn in whole pixels, white on the sky, like the minimap.

const LINE := 4.0
const FAINT := 0.3

var mode := "next"            # next | back | first | last
var maps: Array = []
var index := 0                # the map you're on
var completed: Dictionary = {}
var open := true              # can you reach this spot yet
var size := Vector2(960, 600)

var _time := 0.0
var _font: Font


func _ready() -> void:
	_font = UITheme.font()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


## The map the card is about.
func target() -> int:
	match mode:
		"next":
			return index + 1
		"back":
			return index - 1
	return index


func _draw() -> void:
	if maps.is_empty():
		return
	var a := 1.0 if open else 0.45
	var white := Color(1, 1, 1, a)
	var t: Dictionary = maps[target()]
	var header := ""
	var title := str(t.get("title", ""))
	match mode:
		"next":
			header = "next map" if open else "next map  -  locked"
		"back":
			header = "previous map"
		"first":
			header = "the first map"
		"last":
			header = "the last map"
			title = "The End"
	_text(header.to_upper(), Vector2(size.x * 0.5, 64), 24, Color(1, 1, 1, a * 0.55))
	var tw := _text(title.to_upper(), Vector2(size.x * 0.5, 148), 80, white)
	# chevrons by the title, flowing the way you'd go
	if mode in ["next", "back"]:
		var dir := 1.0 if mode == "next" else -1.0
		var x0 := size.x * 0.5 + dir * (tw * 0.5 + 40.0)
		for k in 3:
			var wave := fmod(_time * 1.6 - k * 0.33 + 3.0, 1.0)
			_chevron(Vector2(x0 + dir * k * 22.0, 124), dir, Color(1, 1, 1, a * (0.25 + 0.75 * (1.0 - wave))))
	# the map it leads to, like the minimap
	var hl := -1
	if mode == "next" or mode == "first":
		hl = Campaign.node_index(t, "start")
	else:
		hl = Campaign.node_index(t, "end")
	_diagram(t, Rect2(Vector2(size.x * 0.2, 196), Vector2(size.x * 0.6, 224)), hl, a)
	var solved := 0
	var total := 0
	for n in t.get("nodes", []):
		if str(n.get("kind", "")) in ["start", "end"] or str(n.get("file", "")) == "":
			continue
		total += 1
		if completed.has("%s/%s" % [t["id"], n["id"]]):
			solved += 1
	var count := "%d of %d solved" % [solved, total] if total > 0 else "no levels yet"
	_text(count.to_upper(), Vector2(size.x * 0.5, 456), 16, Color(1, 1, 1, a * 0.55))
	_route(Rect2(Vector2(size.x * 0.12, 520), Vector2(size.x * 0.76, 0)), a)


## Text centred on x with its baseline at y; returns its width.
func _text(s: String, at: Vector2, px: int, col: Color) -> float:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(_font, (at - Vector2(w * 0.5, 0)).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return w


## A pixel arrowhead pointing along dir (+1 right, -1 left), its tip at c.
func _chevron(c: Vector2, dir: float, col: Color) -> void:
	for k in 4:
		var x := c.x - dir * k * LINE - LINE * 0.5
		draw_rect(Rect2(Vector2(x, c.y - k * LINE - LINE * 0.5).round(), Vector2(LINE, LINE)), col)
		if k > 0:
			draw_rect(Rect2(Vector2(x, c.y + k * LINE - LINE * 0.5).round(), Vector2(LINE, LINE)), col)


## Map m's spots and roads fitted into r: solved levels filled, the rest
## open rings, the start a ring, the end a dot; spot hl ringed, pulsing.
func _diagram(m: Dictionary, r: Rect2, hl: int, a: float) -> void:
	var nodes: Array = m.get("nodes", [])
	if nodes.is_empty():
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for n in nodes:
		var s := Vector2(float(n["slot"][0]), float(n["slot"][1]))
		lo = lo.min(s)
		hi = hi.max(s)
	var span := (hi - lo).max(Vector2.ONE)
	var sp := minf(40.0, minf(r.size.x / span.x, r.size.y / span.y))
	var origin := r.get_center() - (hi - lo) * sp * 0.5
	var at := []
	for n in nodes:
		var s := Vector2(float(n["slot"][0]), float(n["slot"][1]))
		at.append((origin + (s - lo) * sp).round())
	var done := func(i: int) -> bool:
		var k := str(nodes[i].get("kind", ""))
		return k == "start" or completed.has("%s/%s" % [m["id"], nodes[i]["id"]])
	for road in m.get("roads", []):
		var i := Campaign.node_index(m, road["a"])
		var j := Campaign.node_index(m, road["b"])
		if i < 0 or j < 0 or "hard" in [str(nodes[i].get("kind", "")), str(nodes[j].get("kind", ""))]:
			continue
		var lit: bool = done.call(i) and done.call(j)
		Minimap.draw_road(self, at[i], at[j], str(road.get("style", "solid")) == "dotted",
			Color(1, 1, 1, a * (0.9 if lit else FAINT)), 9.0, 9.0, 2.0)
	for i in nodes.size():
		var k := str(nodes[i].get("kind", "main"))
		var col := Color(1, 1, 1, a * (1.0 if done.call(i) or k == "end" else 0.55))
		match k:
			"start":
				draw_arc(at[i], 6.0, 0.0, TAU, 24, col, 2.0, true)
			"end":
				draw_circle(at[i], 7.0, col, true, -1.0, true)
			"hard":
				pass
			_:
				if done.call(i):
					draw_circle(at[i], 5.0, col, true, -1.0, true)
				else:
					draw_arc(at[i], 4.0, 0.0, TAU, 16, col, 2.0, true)
	if hl >= 0 and hl < at.size():
		var p := fmod(_time * 0.8, 1.0)
		draw_arc(at[hl], 12.0, 0.0, TAU, 32, Color(1, 1, 1, a), 2.0, true)
		draw_arc(at[hl], 12.0 + p * 14.0, 0.0, TAU, 32, Color(1, 1, 1, a * (1.0 - p) * 0.7), 2.0, true)


## Every map in a row, joined up: the one you're on filled, the card's map
## ringed, with dashes running from one to the other; names under both.
func _route(r: Rect2, a: float) -> void:
	var n := maps.size()
	if n < 2:
		return
	var xs := []
	for k in n:
		xs.append(roundf(r.position.x + r.size.x * k / float(n - 1)))
	var y := r.position.y
	var tg := target()
	var lo := mini(index, tg)
	var hi := maxi(index, tg)
	for k in n - 1:
		if k >= lo and k < hi:
			continue
		Minimap.draw_road(self, Vector2(xs[k], y), Vector2(xs[k + 1], y), true, Color(1, 1, 1, a * FAINT), 10.0, 10.0, 2.0)
	if hi > lo:
		# the way you'd go: dashes running from here to there
		var x0: float = xs[index]
		var x1: float = xs[tg]
		var dir := signf(x1 - x0)
		var len := absf(x1 - x0) - 24.0
		var step := 16.0
		var off := fmod(_time * 40.0, step)
		var s := off
		while s < len:
			var x := x0 + dir * (12.0 + s)
			draw_rect(Rect2(Vector2(roundf(x - 4.0), y - 1.0), Vector2(8, 2)), Color(1, 1, 1, a))
			s += step
		_chevron(Vector2(x1 - dir * 14.0, y), dir, Color(1, 1, 1, a))
	for k in n:
		var p := Vector2(xs[k], y)
		if k == index:
			draw_circle(p, 7.0, Color(1, 1, 1, a), true, -1.0, true)
		elif k == tg:
			draw_arc(p, 8.0, 0.0, TAU, 32, Color(1, 1, 1, a), 2.0, true)
		else:
			draw_circle(p, 4.0, Color(1, 1, 1, a * (0.8 if k < index else FAINT)), true, -1.0, true)
	_text(str(maps[index].get("title", "")).to_upper(), Vector2(xs[index], y + 40), 16, Color(1, 1, 1, a * 0.75))
	if tg != index:
		_text(str(maps[tg].get("title", "")).to_upper(), Vector2(xs[tg], y + 40), 16, Color(1, 1, 1, a))
