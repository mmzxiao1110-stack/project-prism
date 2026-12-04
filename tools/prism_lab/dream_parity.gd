extends SceneTree
## Checks dream_lab (C++) against the real rules: solves random Dream-map
## levels with both and compares shortest length and uniqueness.
##   godot --headless --path . -s res://tools/prism_lab/dream_parity.gd -- /path/to/dream_lab COUNT

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var exe: String = a[0]
	var count := int(a[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var bad := 0
	var solvable := 0
	for t in count:
		var w := rng.randi_range(4, 5)
		var h := rng.randi_range(3, 4)
		var lvl := LevelData.create(w, h, 2)
		var cells := []
		for i in w * h:
			cells.append(i)
		cells.shuffle()
		var put := func(layer: String, v: int) -> void:
			var i: int = cells.pop_back()
			lvl[layer][i / w][i % w] = v
		put.call("holds", 300)
		for i in rng.randi_range(1, 2):
			put.call("holds", [1, 2, 100, 0][rng.randi() % 4])
		for i in rng.randi_range(1, 3):
			put.call("blocks", [1, 2, 8, 7, 0][rng.randi() % 5])
		var p: int = cells.pop_back()
		lvl["player"] = [p % w, p / w]
		var r := LevelSolver.solve(lvl, 100000, 30)
		var txt := "%d %d\n" % [w, h]
		for y in h:
			for x in w:
				txt += "%d/%d " % [int(lvl["blocks"][y][x]), int(lvl["holds"][y][x])]
			txt += "\n"
		txt += "%d %d\n" % [p % w, p / w]
		var f := FileAccess.open("user://parity_level.txt", FileAccess.WRITE)
		f.store_string(txt)
		f.close()
		var out := []
		OS.execute("bash", ["-c", "%s solve < '%s'" % [exe, ProjectSettings.globalize_path("user://parity_level.txt")]], out)
		var parts: PackedStringArray = str(out[0]).strip_edges().split(" ")
		var c_solvable := parts[0] == "1"
		var c_len := int(parts[1])
		var c_count := int(parts[2])
		if r["solvable"]:
			solvable += 1
		var same: bool = c_solvable == r["solvable"] and (not c_solvable or (c_len == int(r["length"]) and c_count == int(r["count"])))
		if not same:
			bad += 1
			if bad <= 5:
				print("MISMATCH level %d: godot %s/%d/%d  c++ %s/%d/%d\n%s" % [t, r["solvable"], r["length"], r["count"], c_solvable, c_len, c_count, txt])
	print("parity: %d levels (%d solvable), %d mismatches" % [count, solvable, bad])
	quit()
