extends SceneTree
## Plays a level on a bare board (no UI, no background) for make_gif.py.
##   godot --path . --fixed-fps 30 -s tools/gif/gif_scene.gd -- \
##         <level.json> <steps> <hold frames> <margin px> <grid 0/1> <out dir>
## The board draws into its own exact-size viewport; every frame is saved as
## <out dir>/f00000.png, whatever the window size is.
## steps: space-separated actions: E, U, D, L, R (a step), _ (a pause of one beat).
## Every action is followed by <hold frames> frames so it can animate.

var board: Board
var state: LevelState
var steps: PackedStringArray
var hold := 15
var f := 0
var next_at := 0
var k := 0
var done_at := -1
var vp: SubViewport
var out_dir := ""
var saved := 0

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var level := LevelData.load_file(a[0])
	steps = a[1].split(" ", false)
	hold = int(a[2])
	var margin := float(a[3])
	out_dir = a[5]
	state = LevelState.from_level(level)
	var px := Vector2i(state.width * Board.CELL - (Board.CELL - Board.TILE), state.height * Board.CELL - (Board.CELL - Board.TILE))
	vp = SubViewport.new()
	vp.size = px + Vector2i(int(margin) * 2, int(margin) * 2)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color("15141c")
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	board = Board.new()
	board.show_grid = a[4] == "1"
	board.position = Vector2(margin, margin) - Vector2(state.origin * Board.CELL)
	vp.add_child(board)
	board.set_state(state, true)
	next_at = hold   # a beat before the first action

func _process(_d: float) -> bool:
	if f > 0:   # the frame drawn last tick
		vp.get_texture().get_image().save_png("%s/f%05d.png" % [out_dir, saved])
		saved += 1
	f += 1
	if done_at < 0 and f >= next_at:
		if k < steps.size():
			var s := steps[k]
			k += 1
			var moved := false
			match s:
				"E": state.interact()
				"U": moved = state.try_move(Vector2i.UP)
				"D": moved = state.try_move(Vector2i.DOWN)
				"L": moved = state.try_move(Vector2i.LEFT)
				"R": moved = state.try_move(Vector2i.RIGHT)
			board.on_state_changed(moved)
			next_at = f + hold
		else:
			done_at = f
	return done_at >= 0 and f >= done_at
