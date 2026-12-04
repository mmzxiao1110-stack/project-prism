extends SceneTree
## Checks prism_sim (C++) against the real rules: solves random levels with
## blocks, holds, lamps, pistons and gauges using both, and compares
## solvable / length / count / ends.
##   godot --headless --path . -s res://tools/prism_lab/prism_parity.gd -- /path/to/prism_sim COUNT [SEED]

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var exe: String = a[0]
	var count := int(a[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a[2]) if a.size() > 2 else 7
	var bad := 0
	var solvable := 0
	for t in count:
		var w := rng.randi_range(4, 6)
		var h := rng.randi_range(3, 5)
		var lvl := LevelData.create(w, h, 2)
		var cells := []
		for i in w * h:
			cells.append(i)
		cells.shuffle()
		var used := {}
		var put := func(layer: String, v: int) -> int:
			while not cells.is_empty():
				var i: int = cells.pop_back()
				if used.has(i):
					continue
				used[i] = true
				lvl[layer][i / w][i % w] = v
				return i
			return -1
		put.call("holds", 300)
		for i in rng.randi_range(1, 2):
			# a piston with a hold behind it
			var d := rng.randi() % 4
			var pc: int = put.call("pistons", d)
			if pc < 0:
				break
			var dv: Vector2i = LevelState.DIRS[d]
			var b := Vector2i(pc % w, pc / w) - dv
			if b.x >= 0 and b.y >= 0 and b.x < w and b.y < h and not used.has(b.y * w + b.x):
				used[b.y * w + b.x] = true
				lvl["holds"][b.y][b.x] = [1, 2, 100, 0][rng.randi() % 4]
		for i in rng.randi_range(0, 2):
			put.call("holds", [1, 2, 100, 0, 210, 211, 212, 213, 200][rng.randi() % 9])
		for i in rng.randi_range(1, 4):
			put.call("blocks", [1, 2, 8, 7, 9, 0, 1, 2, 7][rng.randi() % 9])
		var p: int = put.call("blocks", -1)
		var sticky := rng.randi() % 2 == 1
		if sticky:
			lvl["player_sticky"] = true
		var sticky_p := rng.randi() % 3 != 0
		if not sticky_p:
			lvl["sticky_pistons"] = false
		lvl["player"] = [p % w, p / w]
		var r := LevelSolver.solve(lvl, 60000, 25)
		var txt := "%d %d\n" % [w, h]
		for y in h:
			for x in w:
				txt += "%d/%d/%d " % [int(lvl["blocks"][y][x]), int(lvl["holds"][y][x]), int(lvl["pistons"][y][x])]
			txt += "\n"
		txt += "%d %d %d %d\n" % [p % w, p / w, 1 if sticky else 0, 1 if sticky_p else 0]
		var f := FileAccess.open("user://parity_level.txt", FileAccess.WRITE)
		f.store_string(txt)
		f.close()
		var out := []
		OS.execute("bash", ["-c", "%s solve < '%s'" % [exe, ProjectSettings.globalize_path("user://parity_level.txt")]], out)
		var parts: PackedStringArray = str(out[0]).strip_edges().split(" ")
		var c_solvable := parts[0] == "1"
		if r["capped"]:
			continue
		if r["solvable"]:
			solvable += 1
		var same: bool = c_solvable == r["solvable"] and (not c_solvable or (int(parts[1]) == int(r["length"]) and int(parts[2]) == int(r["count"]) and int(parts[3]) == int(r["ends"])))
		if not same:
			bad += 1
			if bad <= 5:
				print("MISMATCH level %d: godot %s/%d/%d/%d %s\n  c++ %s\n%s" % [t, r["solvable"], r["length"], r["count"], r["ends"], r["path"], out[0], txt])
	print("parity: %d levels (%d solvable), %d mismatches" % [count, solvable, bad])
	quit()
