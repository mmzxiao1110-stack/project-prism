class_name LevelBar
extends Node2D
## The bar under a level's preview: green once you've solved it (with the
## fewest moves you've taken to beat it under it), blue while you haven't.
## Drawn in the board's own space, on its art-pixel grid.

const SOLVED := Color("6fe08a")
const UNSOLVED := Color("6aaeff")

var width := 0.0              # the board's width
var top := 0.0                # the board's bottom edge
var solved := false
var best := -1                # fewest moves, -1 if none recorded
var _font: Font


func _ready() -> void:
	_font = UITheme.font()


func _draw() -> void:
	var px := float(Board.ART_PX)
	var y := top + px * 2.0
	var col := SOLVED if solved else UNSOLVED
	draw_rect(Rect2(Vector2(0, y), Vector2(width, px * 2.0)), col)
	draw_rect(Rect2(Vector2(0, y + px * 2.0), Vector2(width, px)), col.darkened(0.45))   # a pixel of shade under it
	if solved and best >= 0:
		var s := "BEST  %d MOVE%s" % [best, "" if best == 1 else "S"]
		var size := 16
		var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		draw_string(_font, Vector2(roundf((width - w) * 0.5), y + px * 3.0 + 24.0), s,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(SOLVED, 0.95))
