class_name BgLines
extends Node2D
## A pattern for the flat grey background (Settings → Background pattern):
## random squares, a shade lighter than the grey. They live in map space,
## not on the screen, so they scroll and zoom with the map, as if the whole
## background were part of it.
##
## Procedural: space is cut into a grid of cells, and a hash of each cell
## decides whether it holds a square, how big it is and where it sits, on
## the art-pixel grid. Nothing is stored, so the pattern is endless and the
## same every time you come back to a spot.

const CELL := 112.0          # map pixels per grid cell
const CHANCE := 0.30         # how many cells hold a square
const PX := 4.0              # one art pixel: sizes and places snap to it
const COLOR := Color("#1C1B25")   # a shade over the dark grey (#15141C)
const MAX_CELLS := 9000      # zoomed far out: skip the pattern rather than draw too much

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


func _draw() -> void:
	var screen := get_viewport_rect()
	var inv := view.affine_inverse()
	var a := inv * screen.position
	var b := inv * screen.end
	var x0 := floori(minf(a.x, b.x) / CELL) - 1
	var x1 := ceili(maxf(a.x, b.x) / CELL)
	var y0 := floori(minf(a.y, b.y) / CELL) - 1
	var y1 := ceili(maxf(a.y, b.y) / CELL)
	if (x1 - x0) * (y1 - y0) > MAX_CELLS:
		return
	var col := Color(COLOR, strength)
	draw_set_transform_matrix(view)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var h := _hash(cy, cx)
			if h.x > CHANCE:
				continue
			# 3 to 12 art pixels a side, anywhere in its cell
			var side := PX * (3.0 + floorf(h.y * 10.0))
			var room := (CELL - side) / PX
			var off := Vector2(floorf(h.z * room), floorf(fposmod(h.z * 7.31 + h.y * 3.7, 1.0) * room)) * PX
			draw_rect(Rect2(Vector2(cx, cy) * CELL + off, Vector2(side, side)), col)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Three numbers in 0..1 from a cell: always the same for the same cell.
static func _hash(r: int, s: int) -> Vector3:
	var n := (r * 73856093) ^ (s * 19349663) ^ 0x5bd1e995
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return Vector3(float(n & 1023) / 1023.0, float((n >> 10) & 1023) / 1023.0, float((n >> 20) & 1023) / 1023.0)
