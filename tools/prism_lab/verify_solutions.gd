extends SceneTree
## Replays the stored "solution" of every level in a folder through the real
## game rules and reports whether it wins (and only at the very last step).
##   godot --headless --path . --script res://tools/prism_lab/verify_solutions.gd [-- <folder>]
## The folder defaults to res://levels (the puzzles that ship with the game).

const DIRS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0] if args.size() > 0 else LevelData.BUNDLED_DIR
	var ok := true
	var dir := DirAccess.open(folder)
	if dir == null:
		print("Can't open ", folder)
		quit(1)
		return
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var level := LevelData.load_file(folder.path_join(f))
		var keys: String = str(level.get("solution", "")).replace(" ", "")
		if keys == "":
			print("%s: no stored solution" % f)
			continue
		var s := LevelState.from_level(level)
		var won_at := -1
		var blocked := 0
		for i in keys.length():
			var k := keys[i]
			if k == "E":
				s.interact()
			elif not s.try_move(DIRS[k]):
				blocked += 1
			if s.is_won():
				won_at = i + 1
				break
		var good := won_at == keys.length() and blocked == 0
		ok = ok and good
		print("%s: %s (%d keys, won at key %d, %d blocked moves)" % [f, "OK" if good else "FAILED", keys.length(), won_at, blocked])
	quit(0 if ok else 1)
