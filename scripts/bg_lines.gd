class_name BgLines
extends Node2D
## A pattern for the flat grey background (Settings → Background lines):
## random horizontal lines, a shade lighter than the grey. They live in map
## space, not on the screen, so they scroll and zoom with the map, as if the
## whole background were part of it.
##
## Procedural: space is cut into rows and, along each row, into stretches;
## a hash of (row, stretch) decides whether a stretch holds a line, and where
## it starts and ends. Nothing is stored, so the pattern is endless and the
## same every time you come back to a spot.

const ROW := 28.0            # map pixels between rows
const STRETCH := 360.0       # each row is cut into stretches this long
const CHANCE := 0.42         # how many stretches hold a line
const THICK := 4.0           # one art pixel
const COLOR := Color("#1C1B25")   # a shade over the dark grey (#15141C)
const MAX_ROWS := 260        # zoomed far out: skip rows rather than draw thousands

var view := Transform2D.IDENTITY:   # map space -> screen
	set(v):
		if v != view:
			view = v
			queue_redraw()
var strength := 0.0:                # 0..1, fades the lines in and out
	set(v):
		strength = v
		visible = v > 0.001
		queue_redraw()


func _draw() -> void:
	var screen := get_viewport_rect()
	var inv := view.affine_inverse()
	var a := inv * screen.position
	var b := inv * screen.end
	var top := minf(a.y, b.y)
	var bottom := maxf(a.y, b.y)
	var left := minf(a.x, b.x)
	var right := maxf(a.x, b.x)
	var r0 := floori(top / ROW)
	var r1 := ceili(bottom / ROW)
	var step := maxi(1, ceili(float(r1 - r0) / MAX_ROWS))
	var col := Color(COLOR, strength)
	draw_set_transform_matrix(view)
	var r := r0 - posmod(r0, step)
	while r <= r1:
		var s0 := floori(left / STRETCH) - 1
		var s1 := ceili(right / STRETCH)
		for s in range(s0, s1 + 1):
			var h := _hash(r, s)
			if h.x > CHANCE:
				continue
			var x := (s + h.y * 0.6) * STRETCH
			var w := STRETCH * (0.15 + h.z * 0.75)
			draw_rect(Rect2(x, r * ROW, w, THICK), col)
		r += step
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Three numbers in 0..1 from a row and a stretch: always the same for the
## same pair.
static func _hash(r: int, s: int) -> Vector3:
	var n := (r * 73856093) ^ (s * 19349663) ^ 0x5bd1e995
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return Vector3(float(n & 1023) / 1023.0, float((n >> 10) & 1023) / 1023.0, float((n >> 20) & 1023) / 1023.0)
