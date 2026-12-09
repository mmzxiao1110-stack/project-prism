class_name PreviewBarrier
extends Node2D
## A white line by a level preview you can't play yet, across the way in
## (the side facing the level that leads to it). It tapers off at both ends.
## When the level unlocks, the line shortens away into its middle.

var a := Vector2()          # the line's ends
var b := Vector2()
var width := 6.0            # thickness in the middle
var amount := 1.0:          # how much of the line is drawn (1 = all, 0 = gone)
	set(v):
		amount = v
		queue_redraw()

const STEPS := 32


func _draw() -> void:
	if amount <= 0.001:
		return
	var mid := (a + b) * 0.5
	var half := (b - a) * 0.5 * amount
	for k in STEPS:
		var t0 := -1.0 + 2.0 * k / STEPS
		var t1 := -1.0 + 2.0 * (k + 1) / STEPS
		var tm := absf((t0 + t1) * 0.5)
		var taper := sqrt(maxf(0.0, 1.0 - tm * tm))   # full in the middle, to nothing at the ends
		draw_line(mid + half * t0, mid + half * t1, Color(1, 1, 1, 0.95 * taper), maxf(1.0, width * taper))
