class_name PreviewArrows
extends Node2D
## With "Hide previews" on, the map shows only the level you're on; these
## pixel double chevrons (>> << and up and down) stand in for the hidden
## levels beside it, one on each side a road leads to, nudging that way.
## Dim when the level that way is still locked.

const PX := 12.0             # one pixel of the chevrons, in screen pixels
const PAD := 150.0           # from the screen's edge to the chevrons (left and right)
# One chevron pointing right, as rows of pixels (2 thick).
const SHAPE := [
	"XX...",
	".XX..",
	"..XX.",
	".XX..",
	"XX...",
]

var level_rect := Rect2()    # the level you're on, on screen
var below := 0.0             # room under it (its bar and stats), on screen
var dirs := {}               # Vector2i direction -> true if open, false if locked
var strength := 0.0:
	set(v):
		strength = v
		visible = v > 0.001
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	if visible:
		queue_redraw()


func _draw() -> void:
	var r := level_rect
	var vp := get_viewport_rect()
	var half := 11.0 * PX * 0.5  # half a pair's length
	for d: Vector2i in dirs:
		var open: bool = dirs[d]
		var a := strength * (0.85 if open else 0.3)
		# nudging that way and back, centred on its place over a whole nudge
		var nudge := Vector2(d) * (sin(_t * 3.0) * 0.5) * PX * 1.5
		var c: Vector2
		match d:
			Vector2i.RIGHT:
				c = Vector2(vp.end.x - PAD - half, r.get_center().y)
			Vector2i.LEFT:
				c = Vector2(vp.position.x + PAD + half, r.get_center().y)
			Vector2i.UP:
				# halfway between the screen's top and the level
				c = Vector2(r.get_center().x, (vp.position.y + r.position.y) * 0.5)
			_:
				# halfway between the stats and the screen's bottom
				c = Vector2(r.get_center().x, (r.end.y + below + vp.end.y) * 0.5)
		_chevrons(c + nudge, d, Color(1, 1, 1, a))


## Two chevrons side by side, centred on c, pointing along d: one after the
## other for left and right (>>), next to each other for up and down (^^), so
## they stay flat enough to fit along the top and between the stats and the key hints.
func _chevrons(c: Vector2, d: Vector2i, col: Color) -> void:
	var w := 5.0            # one chevron's width in pixels
	var gap := 1.0
	var total := w * 2.0 + gap
	for k in 2:
		for y in SHAPE.size():
			for x in SHAPE[y].length():
				if SHAPE[y][x] != "X":
					continue
				# pixel in a right-pointing pair, centred on (0, 0)
				var p := Vector2(x + k * (w + gap) - total * 0.5, y - SHAPE.size() * 0.5)
				var q: Vector2
				match d:
					Vector2i.LEFT:
						q = Vector2(-p.x - 1.0, p.y)
					Vector2i.UP:
						q = Vector2(p.y + (k - 0.5) * (w + gap) * 1.4, 1.0 - x)
					Vector2i.DOWN:
						q = Vector2(p.y + (k - 0.5) * (w + gap) * 1.4, x - 2.0)
					_:
						q = p
				draw_rect(Rect2((c + q * PX).round(), Vector2(PX, PX)), col)
