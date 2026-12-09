class_name BgLines
extends Node2D
## A pattern for the flat grey background (Settings → Background pattern),
## a shade lighter than the grey, on an invisible grid:
##   - random dots on the grid's points;
##   - between levels joined by a road, a line along the grid from one to
##     the other (dashed for the dotted side roads).
## It lives in map space, not on the screen, so it scrolls and zooms with
## the map, as if the whole background were part of it.
##
## The dots are procedural: a hash of each grid point decides whether it
## holds one. Nothing is stored, so they're endless and the same every time
## you come back to a spot.

const GRID := 56.0           # map pixels between the grid's points
const CHANCE := 0.16         # how many points hold a dot
const PX := 4.0              # one art pixel
const DASH := 3              # a dashed line: grid steps on, then off
const COLOR := Color("#1C1B25")   # a shade over the dark grey (#15141C)
const MAX_POINTS := 40000    # zoomed far out: skip the dots rather than draw too many

var view := Transform2D.IDENTITY:   # map space -> screen
	set(v):
		if v != view:
			view = v
			queue_redraw()
var strength := 0.0:                # 0..1, fades the pattern in and out
	set(v):
		strength = v
		visible = v > 0.001
		queue_redraw()
## The roads, in map space: [from: Vector2, to: Vector2, dashed: bool], each
## already on the grid and clear of the levels at both ends.
var segments: Array = []:
	set(v):
		segments = v
		queue_redraw()


func _draw() -> void:
	var screen := get_viewport_rect()
	var inv := view.affine_inverse()
	var a := inv * screen.position
	var b := inv * screen.end
	var x0 := floori(minf(a.x, b.x) / GRID) - 1
	var x1 := ceili(maxf(a.x, b.x) / GRID)
	var y0 := floori(minf(a.y, b.y) / GRID) - 1
	var y1 := ceili(maxf(a.y, b.y) / GRID)
	var col := Color(COLOR, strength)
	draw_set_transform_matrix(view)
	if (x1 - x0) * (y1 - y0) <= MAX_POINTS:
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var h := _hash(gy, gx)
				if h.x > CHANCE:
					continue
				var size := PX * (3.0 if h.y < 0.2 else 2.0)   # now and then a bigger dot
				draw_rect(Rect2(Vector2(gx, gy) * GRID - Vector2(size, size) * 0.5, Vector2(size, size)), col)
	for s in segments:
		_draw_segment(s[0], s[1], s[2], col)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## A straight line along the grid from p to q, one art pixel thick; dashed
## lines step DASH grid points on, DASH off.
func _draw_segment(p: Vector2, q: Vector2, dashed: bool, col: Color) -> void:
	var half := Vector2(PX, PX) * 0.5
	if not dashed:
		var r := Rect2(p, Vector2.ZERO).expand(q)
		draw_rect(Rect2(r.position - half, r.size + half * 2.0), col)
		return
	var steps := roundi(p.distance_to(q) / GRID)
	var d := (q - p) / maxf(1.0, steps)
	for k in steps:
		if (k / DASH) % 2 == 1:
			continue
		var r := Rect2(p + d * k, Vector2.ZERO).expand(p + d * (k + 1))
		draw_rect(Rect2(r.position - half, r.size + half * 2.0), col)


## Three numbers in 0..1 from a grid point: always the same for the same one.
static func _hash(r: int, s: int) -> Vector3:
	var n := (r * 73856093) ^ (s * 19349663) ^ 0x5bd1e995
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return Vector3(float(n & 1023) / 1023.0, float((n >> 10) & 1023) / 1023.0, float((n >> 20) & 1023) / 1023.0)
