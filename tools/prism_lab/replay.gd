extends SceneTree
## Parity check helper for the fuzz test (fuzz_parity.sh).
## For every case_*.json in a folder, replays the keys in case_*.keys through
## the real game rules (LevelState) and writes the board after each key to
## case_*.godot.txt, in the same format as `prism_lab replay`.
##   godot --headless --path <project> --script res://tools/prism_lab/replay.gd -- <folder>

const DIRS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}


func _init() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	var dir := DirAccess.open(folder)
	for f in dir.get_files():
		if not (f.begins_with("case_") and f.ends_with(".json")):
			continue
		var base := folder.path_join(f.get_basename())
		var level := LevelData.load_file(base + ".json")
		var keys := FileAccess.get_file_as_string(base + ".keys").strip_edges()
		var s := LevelState.from_level(level)
		var lines := [board(s)]
		for k in keys:
			if k == "E":
				s.interact()
			else:
				s.try_move(DIRS[k])
			lines.append(board(s) + (" WIN" if s.is_won() else ""))
		var out := FileAccess.open(base + ".godot.txt", FileAccess.WRITE)
		out.store_string("\n".join(lines) + "\n")
	quit()


## Same cell codes as prism_lab: 0 empty, 1..7 block colour+1, 8..14 hold
## colour+8, 15 wild hold, plus 16 * (lock direction + 1) for held blocks;
## 16 * (8 + direction) for a piston, 16 * (4 + direction) for a piston head.
## P = the player.
func board(s: LevelState) -> String:
	var cells := []
	for i in s.color_map.size():
		var v := 0
		if s.color_map[i] != LevelState.EMPTY:
			v = s.color_map[i] + 1 + 16 * (s.lock_dir[i] + 1)
		elif s.hold_map[i] != LevelState.EMPTY:
			v = 15 if s.hold_map[i] == LevelState.HOLD_WILD else s.hold_map[i] + 8
		elif s.piston_map[i] != LevelState.EMPTY:
			v = 16 * (8 + s.piston_map[i])
		elif s.head_map[i] != LevelState.EMPTY:
			v = 16 * (4 + s.head_map[i])
		cells.append("P" if s.cell(i) == s.player else str(v))
	return ",".join(cells)
