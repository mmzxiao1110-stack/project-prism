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
	if _group:
		var sc := get_viewport().get_final_transform().get_scale() * get_global_transform_with_canvas().get_scale()
		(_group.material as ShaderMaterial).set_shader_parameter("step_px", sc * PX)
		_blob.queue_redraw()
	queue_redraw()


# ------------------------------------------------------------------- drawing

func _draw() -> void:
	if map.is_empty():
		return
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


## The bubble: a see-through shape under the levels and roads that hugs
## them, rounded on the outside and inside corners. Built on art pixels.
const BUBBLE_R := 16     # art pixels from a level's centre / a road's line
const BUBBLE_ROUND := 22  # how round the inside corners are
const BUBBLE_CORNER := 12 # how round the outside corners are
const BUBBLE_PAD := 48   # room around the grid so the bubble isn't cut off
const PLAYER_BUBBLE := 21  # half the size of the bubble around the cat
const BUBBLE_FILL := Color(0.05, 0.07, 0.12, 0.24)
const BUBBLE_RIM := Color(0.62, 0.72, 0.88, 0.34)

## The bubbles (the map's and the cat's) are drawn solid into one layer, and
## this shader turns that layer into one see-through shape with a 1 art pixel
## rim, so where the two overlap they merge.
const BUBBLE_SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 step_px = vec2(4.0);
uniform vec4 fill : source_color;
uniform vec4 rim : source_color;
void fragment() {
	float a = textureLod(screen_texture, SCREEN_UV, 0.0).a;
	if (a < 0.5) {
		COLOR = vec4(0.0);
	} else {
		vec2 o = step_px * SCREEN_PIXEL_SIZE;
		float m = min(min(textureLod(screen_texture, SCREEN_UV + vec2(o.x, 0.0), 0.0).a,
			textureLod(screen_texture, SCREEN_UV - vec2(o.x, 0.0), 0.0).a),
			min(textureLod(screen_texture, SCREEN_UV + vec2(0.0, o.y), 0.0).a,
			textureLod(screen_texture, SCREEN_UV - vec2(0.0, o.y), 0.0).a));
		COLOR = m < 0.5 ? rim : fill;
	}
}
"""
var _group: CanvasGroup
var _blob: Node2D


func _ready() -> void:
	_group = CanvasGroup.new()
	_group.show_behind_parent = true
	_group.fit_margin = 0.0
	_group.clear_margin = 8.0 * PX
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BUBBLE_SHADER
	mat.set_shader_parameter("fill", BUBBLE_FILL)
	mat.set_shader_parameter("rim", BUBBLE_RIM)
	_group.material = mat
	add_child(_group)
	_blob = Node2D.new()
	_blob.draw.connect(_draw_bubbles)
	_group.add_child(_blob)


## Solid shapes; the group's shader gives them their look.
func _draw_bubbles() -> void:
	if map.is_empty():
		return
	_blob.draw_texture(_bubble_tex(), -Vector2(BUBBLE_PAD, BUBBLE_PAD) * PX)
	if editing:
		return
	# The cat's bubble: it follows the cat, breathes, and stretches as it hops.
	var pos := _from.lerp(_to, _t) / PX
	var hop := sin(_t * PI) if _t < 1.0 else 0.0
	var d := (_to - _from).normalized().abs()
	var h := Vector2(PLAYER_BUBBLE, PLAYER_BUBBLE) + Vector2.ONE * roundf(sin(_time * 2.4))
	h += d * roundf(4.0 * hop) - (Vector2.ONE - d) * roundf(2.0 * hop)
	_box(pos.round(), h, PLAYER_BUBBLE - 2)


## A solid box (art pixels: centre, half size) with rounded corners, drawn
## row by row on whole art pixels.
func _box(c: Vector2, h: Vector2, r: int) -> void:
	for y in range(int(-h.y), int(h.y)):
		var dy := maxf(0.0, absf(y + 0.5) - (h.y - r))
		var inset := 0.0
		if dy > 0.0:
			inset = roundf(r - sqrt(maxf(0.0, r * r - dy * dy)))
		var x0 := -h.x + inset
		_blob.draw_rect(Rect2((c + Vector2(x0, y)) * PX, Vector2(2.0 * (h.x - inset), 1.0) * PX), Color.WHITE)
var _bubble: Texture2D
var _bubble_key := ""


func _bubble_tex() -> Texture2D:
	var segs := []   # [a, b, how far out] in art pixels
	for i in nodes().size():
		if kind(i) == "hard":
			continue   # boss levels stand outside the bubble
		var c := slot_center(slot_of(i)) / PX
		if kind(i) == "start" or kind(i) == "end":
			segs.append([c, c, PLAYER_BUBBLE, PLAYER_BUBBLE])   # a big round bulb
		else:
			segs.append([c, c, BUBBLE_R, BUBBLE_CORNER])
	for r in map.get("roads", []):
		var a := Campaign.node_index(map, r["a"])
		var b := Campaign.node_index(map, r["b"])
		if a < 0 or b < 0 or kind(a) == "hard" or kind(b) == "hard":
			continue
		var p := slot_center(slot_of(a)) / PX
		var q := slot_center(slot_of(b)) / PX
		var corner := Vector2(q.x, p.y)
		segs.append([p, corner, BUBBLE_R, BUBBLE_CORNER])
		segs.append([corner, q, BUBBLE_R, BUBBLE_CORNER])
	var key := str(segs)
	if _bubble and key == _bubble_key:
		return _bubble
	_bubble_key = key
	var n := GRID * 12 + 2 * BUBBLE_PAD
	# The skeleton: the road lines, and a disc at start and end ...
	var free := PackedByteArray()
	free.resize(n * n)
	free.fill(1)
	var pad := Vector2(BUBBLE_PAD, BUBBLE_PAD)
	for sg in segs:
		var a: Vector2 = (sg[0] + pad).floor()
		var b: Vector2 = (sg[1] + pad).floor()
		var r: int = sg[2] - BUBBLE_R
		var lo := a.min(b) - Vector2(r, r)
		var hi := a.max(b) + Vector2(r, r)
		for y in range(maxi(0, int(lo.y)), mini(n, int(hi.y) + 1)):
			for x in range(maxi(0, int(lo.x)), mini(n, int(hi.x) + 1)):
				var pt := Vector2(x, y)
				if pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, a, b)) <= r:
					free[y * n + x] = 0
	# ... grown into a round blob, R + ROUND out from it ...
	var from_skel := _edt(free, n)
	var inside := PackedByteArray()
	inside.resize(n * n)
	var g2 := float((BUBBLE_R + BUBBLE_ROUND) * (BUBBLE_R + BUBBLE_ROUND))
	for idx in n * n:
		if from_skel[idx] <= g2:
			inside[idx] = 1
	# ... then shrink it by ROUND (keep what's further than ROUND from the
	# outside), which rounds the inside corners and smooths zig-zags.
	var dist := _edt(inside, n)
	var keep := PackedByteArray()
	keep.resize(n * n)
	var k2 := float(BUBBLE_ROUND * BUBBLE_ROUND)
	for idx in n * n:
		if dist[idx] > k2:
			keep[idx] = 1
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			if keep[y * n + x] == 1:
				img.set_pixel(x, y, Color.WHITE)   # the look comes from BUBBLE_SHADER
	img.resize(n * PX, n * PX, Image.INTERPOLATE_NEAREST)
	_bubble = ImageTexture.create_from_image(img)
	return _bubble


## Squared distance from each pixel to the nearest pixel that's outside
## (exact, Felzenszwalb's two-pass method).
static func _edt(inside: PackedByteArray, n: int) -> PackedFloat32Array:
	var big := 1e9
	var f := PackedFloat32Array()
	f.resize(n * n)
	for idx in n * n:
		f[idx] = big if inside[idx] == 1 else 0.0
	var line := PackedFloat32Array()
	line.resize(n)
	for pass_ in 2:
		for a in n:
			for t in n:
				line[t] = f[t * n + a] if pass_ == 0 else f[a * n + t]
			var d := _edt_1d(line, n)
			for t in n:
				if pass_ == 0:
					f[t * n + a] = d[t]
				else:
					f[a * n + t] = d[t]
	return f


static func _edt_1d(g: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(n)
	var v := PackedInt32Array()
	v.resize(n)
	var z := PackedFloat32Array()
	z.resize(n + 1)
	var k := 0
	v[0] = 0
	z[0] = -1e20
	z[1] = 1e20
	for q in range(1, n):
		var s := ((g[q] + q * q) - (g[v[k]] + v[k] * v[k])) / (2.0 * q - 2.0 * v[k])
		while s <= z[k]:
			k -= 1
			s = ((g[q] + q * q) - (g[v[k]] + v[k] * v[k])) / (2.0 * q - 2.0 * v[k])
		k += 1
		v[k] = q
		z[k] = s
		z[k + 1] = 1e20
	k = 0
	for q in n:
		while z[k + 1] < q:
			k += 1
		d[q] = (q - v[k]) * (q - v[k]) + g[v[k]]
	return d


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
