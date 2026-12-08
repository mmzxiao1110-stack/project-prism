extends SceneTree
## Breadth-first solver: finds a shortest solution for each level through the
## real game rules (LevelState), so a level it solves is solvable in the game.
##   godot --headless --path . --script res://tools/prism_lab/solve.gd -- [--write] [--e] [--max=N] <level.json> ...
## --write stores the solution in the level file ("solution"), --e also tries
## E (only useful with colours or belts), --max caps the states searched.

const MOVES := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}


func _init() -> void:
	var write := false
	var use_e := false
	var cap := 400000
	var files: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a == "--write":
			write = true
		elif a == "--e":
			use_e = true
		elif a.begins_with("--max="):
			cap = int(a.substr(6))
		else:
			files.append(a)
	var ok := true
	for f in files:
		var level := LevelData.load_file(f)
		if level.is_empty():
			print("%s: can't load" % f)
			ok = false
			continue
		var t0 := Time.get_ticks_msec()
		var r := solve(level, use_e, cap)
		var ms := Time.get_ticks_msec() - t0
		if r["solution"] == null:
			print("%s: NO SOLUTION (%d states%s, %d ms)" % [f.get_file(), r["states"], ", capped" if r["capped"] else "", ms])
			ok = false
			continue
		print("%s: %d moves  %s  (%d states, %d ms)" % [f.get_file(), str(r["solution"]).length(), r["solution"], r["states"], ms])
		if write:
			var raw = JSON.parse_string(FileAccess.get_file_as_string(f))
			raw["solution"] = r["solution"]
			var fa := FileAccess.open(f, FileAccess.WRITE)
			fa.store_string(JSON.stringify(raw, "\t") + "\n")
			fa.close()
	quit(0 if ok else 1)


static func _key(s: LevelState) -> String:
	return "%s|%s|%s|%s|%s|%s" % [s.players, s.color_map, s.hold_map, s.floor_map, s.piston_map, s.head_map]


static func solve(level: Dictionary, use_e: bool, cap: int) -> Dictionary:
	var s := LevelState.from_level(level)
	if s.is_won():
		return {"solution": "", "states": 1, "capped": false}
	var keys: Array = MOVES.keys()
	if use_e:
		keys.append("E")
	var seen := {_key(s): true}
	var queue: Array = [[s.snapshot(), ""]]
	var head := 0
	while head < queue.size():
		if seen.size() > cap:
			return {"solution": null, "states": seen.size(), "capped": true}
		var item: Array = queue[head]
		head += 1
		for k in keys:
			s.restore(item[0])
			var moved := true
			if k == "E":
				s.interact()
			else:
				moved = s.try_move(MOVES[k])
			if not moved or s.dead:
				continue
			if s.is_won():
				return {"solution": item[1] + k, "states": seen.size(), "capped": false}
			var key := _key(s)
			if seen.has(key):
				continue
			seen[key] = true
			queue.append([s.snapshot(), item[1] + k])
	return {"solution": null, "states": seen.size(), "capped": false}
