class_name Overworld
extends Node2D
## A campaign map (see Campaign): a 22 x 22 grid of level spots (an invisible
## 44 x 44 grid, levels on every other square), joined by roads. You travel a
## whole road at once, stop to stop. Pixel perfect: one art pixel is 2 screen
## pixels; a level is a 12 x 12 art-pixel block (the black block's tile style).
##
## Who's open: the start always; a main / side level or the end once a road
## joins it to the start or to a completed level; a hard level once a level
## linked to it (the end of its branch) is completed. Looks: completed green,
## open blue; locked main grey; locked side glass, or dark grey once its branch
## has opened; locked hard glass. Hard levels are bigger. Start and end are
## small white squares.

const PX := 4                 # screen pixels per art pixel (same size as the editor's blocks)
const CELL := 12 * PX         # one grid square (a level block fills one)
const GRID := 22
const TRAVEL_SPEED := 900.0   # screen pixels per second along a road

const WHITE := Color(1, 1, 1)
const ROAD := Color(1, 1, 1, 0.9)
const ROAD_DIM := Color(1, 1, 1, 0.28)
const BLUE := Color8(74, 134, 232)
const GREEN := Color8(86, 190, 98)
const GREY := Color8(128, 128, 140)
const DARK := Color8(62, 62, 72)
const GLASS := Color(1, 1, 1, 0.16)

var map: Dictionary = {}
var completed: Dictionary = {}    # "map id/node id" -> true
var player := Vector2i.ZERO       # slot of the stop the cat is at
var editing := false
var hover_slot := Vector2i(-1, -1)
var selected := -1                # editing: a node picked (road start)

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _t := 1.0
var _dur := 0.0
var _face := Vector2i.DOWN
var _time := 0.0


func setup(m: Dictionary, done: Dictionary, at: Vector2i) -> void:
	map = m
	completed = done
	var i := Campaign.node_at(map, at)
	if i < 0 or not is_open(i):
		i = Campaign.node_index(map, "start")
	player = slot_of(i) if i >= 0 else Vector2i(0, 5)
	_from = slot_center(player)
	_to = _from
	_t = 1.0
	queue_redraw()


func nodes() -> Array:
	return map.get("nodes", [])


func slot_of(i: int) -> Vector2i:
	var s: Array = nodes()[i]["slot"]
	return Vector2i(int(s[0]), int(s[1]))


func kind(i: int) -> String:
	return str(nodes()[i].get("kind", "main"))


func slot_center(s: Vector2i) -> Vector2:
	return Vector2(2 * s.x * CELL + CELL / 2, 2 * s.y * CELL + CELL / 2)


func slot_at(local: Vector2) -> Vector2i:
	var g := Vector2i(floori(local.x / CELL), floori(local.y / CELL))
	if g.x < 0 or g.y < 0 or g.x >= GRID or g.y >= GRID or g.x % 2 == 1 or g.y % 2 == 1:
		return Vector2i(-1, -1)
	return Vector2i(g.x / 2, g.y / 2)


func is_done(i: int) -> bool:
	return completed.has("%s/%s" % [map["id"], nodes()[i]["id"]])


## Nodes joined to node i by a road (hard levels' links count too).
func linked(i: int) -> Array[int]:
	var out: Array[int] = []
	var id := str(nodes()[i]["id"])
	for r in map.get("roads", []):
		var other := ""
		if r["a"] == id:
			other = r["b"]
		elif r["b"] == id:
			other = r["a"]
		if other != "":
			var j := Campaign.node_index(map, other)
			if j != -1:
				out.append(j)
	return out


## The levels whose roads were drawn INTO level i (road from them to it).
func incoming(i: int) -> Array[int]:
	var out: Array[int] = []
	var id := str(nodes()[i]["id"])
	for r in map.get("roads", []):
		if r["b"] == id:
			var j := Campaign.node_index(map, r["a"])
			if j != -1 and kind(j) != "hard":
				out.append(j)
	return out


## A level where two or more roads come in: it opens only once ALL of them
## are reached (every level they come from is done).
func is_merge(i: int) -> bool:
	return kind(i) != "hard" and incoming(i).size() >= 2


func is_open(i: int) -> bool:
	if i < 0 or i >= nodes().size():
		return false
	if editing:
		return true
	var k := kind(i)
	if k == "start" or is_done(i):
		return true
	if is_merge(i):
		for j in incoming(i):
			if not (kind(j) == "start" or is_done(j)):
				return false
		return true
	for j in linked(i):
		if k == "hard":
			if kind(j) != "hard" and is_done(j):
				return true
		elif kind(j) != "hard" and (kind(j) == "start" or is_done(j)):
			return true
	return false


## Has the branch of side level i opened (any side level joined to it, through
## side levels, open)? A merge level splits branches: what hangs off it opens
## only once the merge level itself is open.
func branch_open(i: int) -> bool:
	var seen := {i: true}
	var stack: Array[int] = [i]
	while not stack.is_empty():
		var j: int = stack.pop_back()
		if is_open(j):
			return true
		if j != i and is_merge(j):
			continue
		for o in linked(j):
			if kind(o) == "side" and not seen.has(o):
				seen[o] = true
				stack.append(o)
	return false


func moving() -> bool:
	return _t < 1.0


## Travels the road (or a hard level's jump) best matching direction d.
func try_step(d: Vector2i) -> bool:
	if moving():
		return false
	_face = d
	var here := Campaign.node_at(map, player)
	if here < 0:
		return false
	var best := -1
	var best_dot := 0.35
	for j in linked(here):
		if not is_open(j):
			continue
		var v := Vector2(slot_of(j) - player).normalized()
		var dot := v.dot(Vector2(d))
		if dot > best_dot:
			best_dot = dot
			best = j
	if best < 0:
		return false
	_from = slot_center(player)
	player = slot_of(best)
	_to = slot_center(player)
	_dur = clampf(_from.distance_to(_to) / TRAVEL_SPEED, 0.12, 0.6)
	_t = 0.0
	return true


func node_here() -> Dictionary:
	if moving():
		return {}
	var i := Campaign.node_at(map, player)
	return nodes()[i] if i >= 0 and is_open(i) else {}


## Centres the 22 x 22 grid on the screen, on whole art pixels.
func center_on(vp: Vector2) -> void:
	scale = Vector2.ONE
	var size := float(GRID * CELL)
	position = ((vp - Vector2(size, size)) / 2.0).snapped(Vector2(PX, PX))


func _process(delta: float) -> void:
	_time += delta
	if _t < 1.0:
		_t = minf(1.0, _t + delta / maxf(_dur, 0.001))
	queue_redraw()


# ------------------------------------------------------------------- drawing

func _draw() -> void:
	if map.is_empty():
		return
	draw_texture(_gaps_tex(), Vector2.ZERO)
	if editing:
		_draw_grid()
	for r in map.get("roads", []):
		var a := Campaign.node_index(map, r["a"])
		var b := Campaign.node_index(map, r["b"])
		if a < 0 or b < 0:
			continue
		if kind(a) == "hard" or kind(b) == "hard":
			continue  # a hard level's link is a jump, not a road (not drawn)
		var lit := is_open(a) and is_open(b)
		_draw_road(slot_center(slot_of(a)), slot_center(slot_of(b)), str(r["style"]) == "dotted",
			ROAD if lit else ROAD_DIM, 8 * PX, 8 * PX)
	if editing and selected >= 0 and selected < nodes().size() and hover_slot.x >= 0:
		_draw_road(slot_center(slot_of(selected)), slot_center(hover_slot), false, ROAD_DIM, 8 * PX, 8 * PX)
	for i in nodes().size():
		_draw_node(i)
	if editing and selected >= 0 and selected < nodes().size():
		var c := slot_center(slot_of(selected))
		var h := _half(selected) + 3 * PX
		_frame(Rect2(c - Vector2(h, h), Vector2(h, h) * 2), Color(1, 1, 1, 0.5 + 0.5 * sin(_time * 6.0)))
	if not editing:
		_draw_cat()


## The gaps: empty squares the routes close in (you can't get to them from
## the edge of the grid without crossing a level or a road) get a see-through
## panel with a 1 art pixel rim, kept 2 art pixels clear of what's around.
const GAP_INSET := 2
const GAP_FILL := Color(0.05, 0.07, 0.12, 0.24)
const GAP_RIM := Color(0.62, 0.72, 0.88, 0.34)
var _gaps: Texture2D
var _gaps_key := ""


func _gaps_tex() -> Texture2D:
	# Squares taken by a level, or by a road between two levels.
	var wall := PackedByteArray()
	wall.resize(GRID * GRID)
	for i in nodes().size():
		if kind(i) != "hard":
			var c := slot_of(i) * 2
			wall[c.y * GRID + c.x] = 1
	for r in map.get("roads", []):
		var a := Campaign.node_index(map, r["a"])
		var b := Campaign.node_index(map, r["b"])
		if a < 0 or b < 0 or kind(a) == "hard" or kind(b) == "hard":
			continue
		var p := slot_of(a) * 2
		var q := slot_of(b) * 2
		var at := p
		for target in [Vector2i(q.x, p.y), q]:
			while at != target:
				at += (target - at).sign()
				wall[at.y * GRID + at.x] = 1
	var key := wall.hex_encode()
	if _gaps and key == _gaps_key:
		return _gaps
	_gaps_key = key
	# Everything reachable from the edge is outside.
	var out := PackedByteArray()
	out.resize(GRID * GRID)
	var stack: Array[Vector2i] = []
	for k in GRID:
		for c in [Vector2i(k, 0), Vector2i(k, GRID - 1), Vector2i(0, k), Vector2i(GRID - 1, k)]:
			stack.append(c)
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
			continue
		var idx := c.y * GRID + c.x
		if wall[idx] == 1 or out[idx] == 1:
			continue
		out[idx] = 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			stack.append(c + d)
	var n := GRID * 12
	var keep := PackedByteArray()
	keep.resize(n * n)
	var k := GAP_INSET
	for y in n:
		for x in n:
			var ok := true
			for corner in [Vector2i(x - k, y - k), Vector2i(x + k, y - k), Vector2i(x - k, y + k), Vector2i(x + k, y + k)]:
				var c: Vector2i = corner / 12
				if corner.x < 0 or corner.y < 0 or c.x >= GRID or c.y >= GRID:
					ok = false
				elif wall[c.y * GRID + c.x] == 1 or out[c.y * GRID + c.x] == 1:
					ok = false
			if ok:
				keep[y * n + x] = 1
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			if keep[y * n + x] == 0:
				continue
			var rim := false
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var xx: int = x + dx
					var yy: int = y + dy
					if xx < 0 or yy < 0 or xx >= n or yy >= n or keep[yy * n + xx] == 0:
						rim = true
			img.set_pixel(x, y, GAP_RIM if rim else GAP_FILL)
	img.resize(n * PX, n * PX, Image.INTERPOLATE_NEAREST)
	_gaps = ImageTexture.create_from_image(img)
	return _gaps


## Half the size of node i's square, in screen pixels.
func _half(i: int) -> int:
	match kind(i):
		"start", "end":
			return 3 * PX
	return 6 * PX


func _draw_grid() -> void:
	for y in Campaign.SLOTS:
		for x in Campaign.SLOTS:
			var s := Vector2i(x, y)
			if Campaign.node_at(map, s) != -1:
				continue
			var c := slot_center(s)
			# An empty spot: a small grey square.
			draw_rect(Rect2(c - Vector2(2, 2) * PX, Vector2(4, 4) * PX), Color8(150, 150, 160, 170))
	if hover_slot.x >= 0:
		var c2 := slot_center(hover_slot)
		_frame(Rect2(c2 - Vector2(7, 7) * PX, Vector2(14, 14) * PX), Color(1, 1, 1, 0.7))


func _frame(r: Rect2, col: Color) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, PX)), col)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - PX), Vector2(r.size.x, PX)), col)
	draw_rect(Rect2(r.position, Vector2(PX, r.size.y)), col)
	draw_rect(Rect2(r.position + Vector2(r.size.x - PX, 0), Vector2(PX, r.size.y)), col)


## A road (an L when the two ends aren't in a row or column: across, then
## down), solid or dotted, 2 art pixels thick, on whole art pixels.
func _draw_road(p: Vector2, q: Vector2, dotted: bool, col: Color, trim_a: int, trim_b: int) -> void:
	if p.x != q.x and p.y != q.y:
		var corner := Vector2(q.x, p.y)
		_draw_road(p, corner, dotted, col, trim_a, -PX)
		_draw_road(corner, q, dotted, col, -PX, trim_b)  # the corner square overlaps
		return
	var length := roundi(p.distance_to(q))
	if length <= 0:
		return
	var dir := ((q - p) / float(length)).round()
	var w := 2 * PX
	# Between two boxes, 2 art pixels clear of each.
	var start := trim_a
	var stop := length - trim_b
	if dotted:
		# 2 x 2 art-pixel dots, one every 6 art pixels, centred in the gap.
		var n := (stop - start - w) / (6 * PX) + 1
		var s := start + (stop - start - ((n - 1) * 6 * PX + w)) / 2
		s = s / PX * PX
		while s + w <= stop:
			_seg(p, dir, s, s + w, w, col)
			s += 6 * PX
	elif stop > start:
		_seg(p, dir, start, stop, w, col)


## The stretch of road from `from` to `to` (distances along dir from p), w wide.
func _seg(p: Vector2, dir: Vector2, from: int, to: int, w: int, col: Color) -> void:
	var a := p + dir * from
	var b := p + dir * to
	var lo := a.min(b)
	var r: Rect2
	if dir.y == 0:
		r = Rect2(lo.x, p.y - w / 2, absf(b.x - a.x), w)
	else:
		r = Rect2(p.x - w / 2, lo.y, w, absf(b.y - a.y))
	draw_rect(r, col)


func _draw_node(i: int) -> void:
	var c := slot_center(slot_of(i))
	var h := _half(i)
	var k := kind(i)
	if k == "start" or k == "end":
		draw_rect(Rect2(c - Vector2(h, h), Vector2(h, h) * 2), WHITE)
		return
	var look := "grey"
	if is_done(i):
		look = "green"
	elif editing:
		look = {"main": "black", "side": "grey", "hard": "red"}.get(k, "grey")
	elif is_open(i):
		look = "red" if k == "hard" else "blue"
	elif k == "main":
		look = "black"
	elif k == "side":
		look = "grey" if branch_open(i) else "glass"
	else:
		look = "glass"
	draw_texture(tile(look), c - Vector2(h, h))
	if editing and str(nodes()[i].get("file", "")) == "":
		# No level picked yet: a small dot in the middle.
		draw_rect(Rect2(c - Vector2(PX, PX), Vector2(PX, PX) * 2), Color(1, 1, 1, 0.9))


## The level block: the black block's tile pattern (outline, a bright frame
## with a lit corner, a flat middle, corners cut), 12 x 12 art pixels, in
## different colours. "glass" is see-through.
const TILE_PALETTES := {
	"black": [Color8(22, 22, 26), Color8(76, 76, 84), Color8(50, 50, 56), Color8(104, 104, 112), Color8(132, 132, 140)],
	"grey": [Color8(64, 64, 72), Color8(176, 176, 186), Color8(140, 140, 150), Color8(204, 204, 212), Color8(228, 228, 236)],
	"blue": [Color8(24, 52, 110), Color8(112, 170, 250), Color8(74, 134, 232), Color8(152, 196, 255), Color8(204, 226, 255)],
	"green": [Color8(30, 90, 40), Color8(122, 220, 132), Color8(86, 190, 98), Color8(162, 236, 168), Color8(206, 250, 208)],
	"red": [Color8(110, 20, 30), Color8(240, 92, 102), Color8(210, 50, 62), Color8(250, 142, 150), Color8(255, 196, 200)],
	"glass": [Color(1, 1, 1, 0.38), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.42)],
}
static var _tiles := {}


static func tile(look: String) -> Texture2D:
	if not _tiles.has(look):
		var p: Array = TILE_PALETTES[look]
		var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
		for y in 12:
			for x in 12:
				var c: Color = p[2]
				if x in [0, 11] or y in [0, 11]:
					c = p[0]
				elif x in [1, 2, 9, 10] or y in [1, 2, 9, 10]:
					c = p[1]
				img.set_pixel(x, y, c)
		img.set_pixel(1, 1, p[4])
		img.set_pixel(2, 1, p[3])
		img.set_pixel(1, 2, p[3])
		for q in [Vector2i(0, 0), Vector2i(11, 0), Vector2i(0, 11), Vector2i(11, 11)]:
			img.set_pixelv(q, Color(0, 0, 0, 0))
		img.resize(12 * PX, 12 * PX, Image.INTERPOLATE_NEAREST)
		_tiles[look] = ImageTexture.create_from_image(img)
	return _tiles[look]


func _draw_cat() -> void:
	var t := _t
	var pos := _from.lerp(_to, t)
	var hop := -4.0 * PX * sin(t * PI) if t < 1.0 else 0.0
	var tex := Board.cat_tex(_face, false, false)
	var sz := Vector2(tex.get_width(), tex.get_height()) * (PX / 8.0)   # one cat pixel = one art pixel
	var at := (pos - Vector2(sz.x * 0.5, sz.y - 6 * PX) + Vector2(0, hop)).snapped(Vector2(PX, PX))
	draw_texture_rect(tex, Rect2(at, sz), false)
