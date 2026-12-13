class_name PreviewArrows
extends Node2D
## Pixel chevrons (> < left and right, doubled up and down) by the level you're on, one
## on each side a road leads to (with "Hide previews" on they stand in for
## the hidden levels, out by the screen's edges).
## Dim when the level that way is still locked.

const PX := 12.0             # one pixel of the chevrons, in screen pixels
const GREY := Color("8c8c99")   # the same grey as the map's corners on an unfinished level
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
var top_y := 0.0             # the up arrows' middle: level with the title
var bottom_y := 0.0          # the down arrows' middle: level with the Background button
var dirs := {}               # Vector2i direction -> true if open, false if locked
var at := {}                 # Vector2i direction -> a set place for its arrows (else the screen's edge)
var gates := {}              # Vector2i direction -> true where that way is a map's start or end page
var strength := 0.0:
	set(v):
		strength = v
		visible = v > 0.001


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var r := level_rect
	var vp := get_viewport_rect()
	var half := 5.0 * PX * 0.5   # half a side chevron's length
	for d: Vector2i in dirs:
		var open: bool = dirs[d]
		var a := strength * (0.85 if open else 0.3)
		var c: Vector2
		match d:
			Vector2i.RIGHT:
				c = Vector2(vp.end.x - PAD - half, r.get_center().y)
			Vector2i.LEFT:
				c = Vector2(vp.position.x + PAD + half, r.get_center().y)
			Vector2i.UP:
				c = Vector2(r.get_center().x, top_y)
			_:
				c = Vector2(r.get_center().x, bottom_y)
		if at.has(d):
			c = at[d]
		_chevrons(c, d, Color(GREY, a), 3 if gates.has(d) else -1)


## Chevrons centred on c, pointing along d: a single one for left and right
## (>), two next to each other for up and down (^^), so
## they stay flat enough to fit along the top and between the stats and the key hints.
func _chevrons(c: Vector2, d: Vector2i, col: Color, count := -1) -> void:
	var w := 5.0            # one chevron's width in pixels
	var gap := 1.0
	if count < 0:
		count = 1 if d.y == 0 else 2   # left and right: a single chevron (towards a start or end page: three)
	var total := w * count + gap * (count - 1)
	for k in count:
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
						q = Vector2(p.y + (k - (count - 1) * 0.5) * (w + gap) * 1.4, 1.0 - x) if count < 3 else Vector2(p.y, -p.x - 1.0)
					Vector2i.DOWN:
						q = Vector2(p.y + (k - (count - 1) * 0.5) * (w + gap) * 1.4, x - 2.0) if count < 3 else Vector2(p.y, p.x)
					_:
						q = p
				draw_rect(Rect2((c + q * PX).round(), Vector2(PX, PX)), col)
