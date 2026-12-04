class_name Overworld
extends Node2D
## A map you walk around, like Baba Is You: levels are little prisms joined by
## paths. A level opens once a level linked to it is solved; paths appear
## between open levels. Gates lead to the next map once enough levels on this
## one are solved.

const CELL := 96.0
const STEP_TIME := 0.11
const PATH_COLOR := Color(0.75, 0.86, 1.0, 0.32)

var map: Dictionary = {}          # one entry from levels/campaign/maps.json
var completed: Dictionary = {}    # level id -> true
var player := Vector2i.ZERO
var _vis_player := Vector2.ZERO
var _time := 0.0
var _hop := 0.0
var _font: Font


func setup(m: Dictionary, done: Dictionary, at: Vector2i) -> void:
	map = m
	completed = done
	player = at
	_vis_player = _cell_px(player)
	_font = UITheme.font()
	queue_redraw()


func _cell_px(c: Vector2i) -> Vector2:
	return Vector2(c) * CELL


func nodes() -> Array:
	return map.get("nodes", [])


func node_cell(n: Dictionary) -> Vector2i:
	return Vector2i(int(n["cell"][0]), int(n["cell"][1]))


func solved_count() -> int:
	var k := 0
	for n in nodes():
		if n.get("kind", "level") == "level" and completed.has(n["id"]):
			k += 1
	return k


## Is node i open (visible and enterable)?
func is_open(i: int) -> bool:
	var n: Dictionary = nodes()[i]
	if n.get("kind", "level") == "gate":
		if solved_count() < int(n.get("needs", 0)):
			return false
		if i == 0:
			return true
		# A gate appears once enough levels are solved, next to any open level.
		for l in map.get("links", []):
			var other := int(l[1]) if int(l[0]) == i else (int(l[0]) if int(l[1]) == i else -1)
			if other >= 0 and other != i and nodes()[other].get("kind", "level") == "level" and is_open(other):
				return true
		return false
	if i == 0 or completed.has(n["id"]):
		return true
	for l in map.get("links", []):
		var other := -1
		if int(l[0]) == i:
			other = int(l[1])
		elif int(l[1]) == i:
			other = int(l[0])
		if other >= 0 and (completed.has(nodes()[other]["id"]) or nodes()[other].get("kind", "level") == "gate" and other == 0):
			return true
	return false


## Cells of the path between two nodes: across first, then down/up.
func _path(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := a
	out.append(c)
	while c.x != b.x:
		c.x += signi(b.x - c.x)
		out.append(c)
	while c.y != b.y:
		c.y += signi(b.y - c.y)
		out.append(c)
	return out


## Every cell the player can stand on right now.
func walkable() -> Dictionary:
	var cells := {}
	for i in nodes().size():
		if is_open(i):
			cells[node_cell(nodes()[i])] = true
	for l in map.get("links", []):
		var a := int(l[0])
		var b := int(l[1])
		if is_open(a) and is_open(b):
			for c in _path(node_cell(nodes()[a]), node_cell(nodes()[b])):
				cells[c] = true
	return cells


func try_step(d: Vector2i) -> bool:
	var to := player + d
	if not walkable().has(to):
		return false
	player = to
	_hop = 1.0
	return true


## The node under the player, or {}.
func node_here() -> Dictionary:
	for i in nodes().size():
		if node_cell(nodes()[i]) == player and is_open(i):
			return nodes()[i]
	return {}


func bounds() -> Rect2:
	var r := Rect2(_cell_px(player), Vector2.ONE)
	for n in nodes():
		r = r.expand(_cell_px(node_cell(n)))
		r = r.expand(_cell_px(node_cell(n)) + Vector2(CELL, CELL))
	return r


func fit(area: Rect2) -> void:
	var b := bounds().grow(CELL * 0.6)
	var s: float = minf(area.size.x / b.size.x, area.size.y / b.size.y)
	s = minf(s, 1.1)
	scale = Vector2(s, s)
	position = area.get_center() - b.get_center() * s


func _process(delta: float) -> void:
	_time += delta
	_vis_player = _vis_player.lerp(_cell_px(player), 1.0 - exp(-18.0 * delta))
	_hop = maxf(0.0, _hop - delta * 7.0)
	queue_redraw()


func _draw() -> void:
	if map.is_empty():
		return
	var walk := walkable()
	# Paths: a faint line along each open link, with soft shimmering dots.
	for l in map.get("links", []):
		var la := int(l[0])
		var lb := int(l[1])
		if is_open(la) and is_open(lb):
			var cells := _path(node_cell(nodes()[la]), node_cell(nodes()[lb]))
			for k in cells.size() - 1:
				var p0 := _cell_px(cells[k]) + Vector2(CELL, CELL) * 0.5
				var p1 := _cell_px(cells[k + 1]) + Vector2(CELL, CELL) * 0.5
				draw_line(p0, p1, Color(PATH_COLOR, 0.14), 6.0)
	for c in walk:
		var p := _cell_px(c) + Vector2(CELL, CELL) * 0.5
		var a := 0.6 + 0.4 * sin(_time * 1.5 + c.x * 0.7 + c.y * 0.9)
		draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), Color(PATH_COLOR, PATH_COLOR.a * a))
	# Nodes.
	for i in nodes().size():
		if not is_open(i):
			continue
		var n: Dictionary = nodes()[i]
		var pos := _cell_px(node_cell(n))
		var center := pos + Vector2(CELL, CELL) * 0.5
		if n.get("kind", "level") == "gate":
			for k in 4:
				var r := CELL * (0.18 + 0.1 * k) + 4.0 * sin(_time * 2.0 + k)
				draw_arc(center, r, 0.0, TAU, 32, Color(0.8, 0.9, 1.0, 0.5 - 0.1 * k), 3.0)
			continue
		var lit := completed.has(n["id"])
		if lit:
			for k in 4:
				draw_circle(center, CELL * (0.38 + 0.1 * k), Color.from_hsv(fmod(_time * 0.1 + k * 0.08, 1.0), 0.25, 1.0, 0.06))
		var frame := int(_time * Board.PRISM_FPS + i * 3) % 12
		var sheet: Texture2D = Board.PRISM_LIT if lit else Board.PRISM_DARK
		var inset := CELL * 0.12
		draw_texture_rect_region(sheet, Rect2(pos + Vector2(inset, inset), Vector2(CELL, CELL) - Vector2(inset, inset) * 2.0),
			Rect2(frame * Board.TILE, 0, Board.TILE, Board.TILE))
		var label := str(n.get("number", ""))
		if label != "" and _font:
			draw_string(_font, pos + Vector2(CELL * 0.5 - 8, CELL + 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.55))
	# The player.
	var hop := -12.0 * sin(_hop * PI)
	var body := Rect2(_vis_player + Vector2(CELL * 0.18, CELL * 0.14 + hop), Vector2(CELL, CELL) * 0.64)
	draw_texture_rect(Board.TEX_PLAYER, body, false)
