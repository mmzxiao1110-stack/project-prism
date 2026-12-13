class_name LevelBar
extends Node2D
## The bar under a level's preview, tapering off at both ends like the white
## barrier lines: green once you've solved it, blue while you haven't. Under a
## green bar, on the level you're on (fading in and out as you travel), your
## record for the level in white: the fewest moves you beat it
## in, and your attempts (times started from the beginning), resets, undos and
## inputs. Drawn in the board's own space.

const SOLVED := Color("8ccda0")   # light green: the slime block's
const UNSOLVED := Color("6aaeff")
const GAP := 9.0              # art pixels between the board and the bar
const GAP_RING := 20.0        # with the status outline on: the stats clear of it and its shadow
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
	var y := _y()
	var col := SOLVED if solved else UNSOLVED
	var thick := px * 2.0 * bold
	var a := Vector2(-px * 4.0, y)
	var b := Vector2(width + px * 4.0, y)
	var par := get_parent() as Board
	# with the status outline on, the level you're on has it instead of the bar
	var bar_a := 1.0 - par.lift * par.card_a if par != null and par.ring and par.card else 1.0
	for k in (STEPS if bar_a > 0.01 else 0):
		var t0 := float(k) / STEPS
		var t1 := float(k + 1) / STEPS
		var tm := absf((t0 + t1) - 1.0)                      # 0 in the middle, 1 at the ends
		var taper := sqrt(maxf(0.0, 1.0 - tm * tm))
		draw_line(a.lerp(b, t0), a.lerp(b, t1), Color(col, 0.95 * taper * bar_a), maxf(1.0, thick * taper))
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
	for i in items.size():
		var cx := x0 + COL_W * (i + 0.5)
		_text(str(items[i][0]), Vector2(cx, 76.0), 48, Color(1, 1, 1, stats_a))
		_text(str(items[i][1]).to_upper(), Vector2(cx, 112.0), 24, Color(1, 1, 1, 0.65 * stats_a))
	draw_set_transform(Vector2.ZERO)


## Where the stats are drawn, in the bar's own space: from the numbers' tops
## to the labels' baseline, across all five columns.
func stats_rect() -> Rect2:
	var y := _y()
	var k := stats_scale
	return Rect2(width * 0.5 - COL_W * 2.5 * k, y + 40.0 * k, COL_W * 5.0 * k, 74.0 * k)


## The bar's height: lower when the board has its status outline.
func _y() -> float:
	var b := get_parent() as Board
	var t := b.lift * b.card_a if b != null and b.ring and b.card else 0.0
	return top + float(Board.ART_PX) * lerpf(GAP, GAP_RING, t)


func _text(s: String, at: Vector2, size: int, col: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(_font, Vector2(roundf(at.x - w * 0.5), roundf(at.y)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Fades the stats in (to 1) or out (to 0) over `time` seconds.
func fade(to: float, time: float) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "stats_a", to, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
