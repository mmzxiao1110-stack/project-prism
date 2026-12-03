extends SceneTree
## Pre-simulation check: times the game rules (LevelState) and records exactly
## what they do, so a speed-up can be proven not to change behaviour.
## Replays case_1..case_400 (.json level + .keys) from a folder, writes a
## fingerprint of the whole board after every step to <out>, and prints the
## time per step. Run once before and once after a change, then compare the
## two fingerprint files: they must be identical.
##   godot --headless --path . --script res://tools/prism_lab/bench_rules.gd -- <folder> <out>
##   (add a third argument, e.g. "fast", to time the rules alone without recording)
## Make the cases with prism_lab:  prism_lab random <folder>/case_N.json N [w h]
## plus a line of random U/D/L/R/E keys in <folder>/case_N.keys.
const DIRS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}
func board(s: LevelState) -> String:
	return "%s|%s|%s|%s|%s|%s|%s" % [s.player, s.color_map, s.hold_map, s.piston_map, s.head_map, s.lock_mask, s.lock_map]
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var folder: String = args[0]
	var levels := []
	var keys := []
	for i in range(1, 401):
		var base := folder.path_join("case_%d" % i)
		levels.append(LevelData.load_file(base + ".json"))
		keys.append(FileAccess.get_file_as_string(base + ".keys").strip_edges())
	var record := args.size() < 3
	var lines := PackedStringArray()
	var t0 := Time.get_ticks_usec()
	var steps := 0
	for k in levels.size():
		var s := LevelState.from_level(levels[k])
		if record:
			lines.append(board(s))
		for c in keys[k]:
			if c == "E":
				s.interact()
			else:
				s.try_move(DIRS[c])
			s.is_won()
			if record:
				lines.append(board(s))
			steps += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if record:
		var f := FileAccess.open(args[1], FileAccess.WRITE)
		f.store_string("\n".join(lines))
	print("%d steps in %.0f ms (%.1f us/step%s)" % [steps, ms, ms * 1000.0 / steps, ", recording" if record else ", rules only"])
	quit()
