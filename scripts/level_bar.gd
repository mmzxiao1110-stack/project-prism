class_name LevelBar
extends Node2D
## Under a level's preview (no line here: the status shows in the screen's
## corners instead), on the level you're on (fading in and out as you travel), your
## record for the level in white: the fewest moves you beat it
## in, and your attempts (times started from the beginning), resets, undos and
## inputs. Drawn in the board's own space.

const SOLVED := Color("8ccda0")   # light green: the slime block's
const UNSOLVED := Color("6aaeff")
const GAP := 9.0              # art pixels between the board and the bar
const STEPS := 32
const COL_W := 196.0          # each stat's column

var width := 0.0              # the board's width
var top := 0.0                # the board's bottom edge
var solved := false
var best := -1                # fewest moves, -1 if none recorded
var stats := {}               # attempts, resets, undos, inputs
## The stats' size in the board's space: set against the board's scale so
## they're the same size on screen whatever the level's size.
var stats_scale := 1.0
## How much the stats show (0..1): only the level you're on shows them, and
## they fade in and out as you travel (LevelBar.fade).
var stats_a := 0.0:
	set(v):
		stats_a = v
		queue_redraw()
var _fade: Tween
## How much thicker the bar is drawn (the zoomed out map thickens it so it
## still reads small).
var bold := 1.0:
	set(v):
		if not is_equal_approx(v, bold):
			bold = v
			queue_redraw()
var _font: Font


func _ready() -> void:
	_font = UITheme.font()


func _draw() -> void:
	var px := float(Board.ART_PX)
	var y := top + px * _gap()
	if not solved or stats_a <= 0.001:
		return
	var items := [
		[str(best) if best >= 0 else "-", "best moves"],
		[str(int(stats.get("attempts", 0))), "attempts"],
		[str(int(stats.get("resets", 0))), "resets"],
		[str(int(stats.get("undos", 0))), "undos"],
		[str(int(stats.get("inputs", 0))), "inputs"],
	]
	# drawn from the bar's middle at stats_scale
	draw_set_transform(Vector2(width * 0.5, y), 0.0, Vector2(stats_scale, stats_scale))
	var x0 := -COL_W * items.size() * 0.5
	# centre the row by what's actually drawn (the first and last columns'
	# words are different widths), not just by the columns
	var wl := _width(items[0])
	var wr := _width(items[-1])
	x0 -= ((x0 + COL_W * 0.5 - wl * 0.5) + (x0 + COL_W * (items.size() - 0.5) + wr * 0.5)) * 0.5
	for i in items.size():
		var cx := x0 + COL_W * (i + 0.5)
		_text(str(items[i][0]), Vector2(cx, 76.0), 48, Color(1, 1, 1, stats_a))
		_text(str(items[i][1]).to_upper(), Vector2(cx, 112.0), 24, Color(1, 1, 1, 0.65 * stats_a))
	draw_set_transform(Vector2.ZERO)


## Where the stats are drawn, in the bar's own space: from the numbers' tops
## to the labels' baseline, across all five columns.
func stats_rect() -> Rect2:
	var y := top + float(Board.ART_PX) * _gap()
	var k := stats_scale
	return Rect2(width * 0.5 - COL_W * 2.5 * k, y + 40.0 * k, COL_W * 5.0 * k, 74.0 * k)


## Art pixels down to the bar.
func _gap() -> float:
	var b := get_parent() as Board
	return GAP


## How wide a stat's column is drawn: its number or its label, the wider.
func _width(item: Array) -> float:
	var a := _font.get_string_size(str(item[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 48).x
	var b := _font.get_string_size(str(item[1]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	return maxf(a, b)


func _text(s: String, at: Vector2, size: int, col: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(_font, Vector2(roundf(at.x - w * 0.5), roundf(at.y)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Fades the stats in (to 1) or out (to 0) over `time` seconds.
func fade(to: float, time: float) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "stats_a", to, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
