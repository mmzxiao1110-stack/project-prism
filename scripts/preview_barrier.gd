class_name PreviewBarrier
extends Node2D
## A white line around a level preview you can't play yet. When the level
## unlocks, the line shortens away: a gap opens at the top and both ends
## retract around the sides into the bottom middle.

var rect := Rect2()
var width := 6.0
var amount := 1.0:          # how much of the outline is drawn (1 = all, 0 = gone)
	set(v):
		amount = v
		queue_redraw()


func _draw() -> void:
	if amount <= 0.001:
		return
	# the outline, starting and ending at the top middle, clockwise
	var r := rect
	var tc := Vector2(r.get_center().x, r.position.y)
	var path := PackedVector2Array([tc, Vector2(r.end.x, r.position.y), r.end,
		Vector2(r.position.x, r.end.y), r.position, tc])
	var total := 2.0 * (r.size.x + r.size.y)
	var from := total * (1.0 - amount) * 0.5
	var to := total - from
	var pts := PackedVector2Array()
	var at := 0.0
	for k in path.size() - 1:
		var a := path[k]
		var b := path[k + 1]
		var len := a.distance_to(b)
		var s0 := clampf((from - at) / len, 0.0, 1.0)
		var s1 := clampf((to - at) / len, 0.0, 1.0)
		if s1 > s0:
			var p0 := a.lerp(b, s0)
			if pts.is_empty() or pts[pts.size() - 1] != p0:
				pts.append(p0)
			pts.append(a.lerp(b, s1))
		at += len
	if pts.size() >= 2:
		draw_polyline(pts, Color(1, 1, 1, 0.95), width)
