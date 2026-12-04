extends SceneTree
## Rearranges a hand-made level (same pieces, moved around, plus the player)
## and prints every arrangement that has exactly one solution with every piece
## essential. Uses the real rules, so it works for pistons and gauges too.
##   godot --headless --path . -s res://tools/prism_lab/polish.gd -- level.txt SEED SECONDS [FIXED] > out.jsonl
## level.txt uses check_ascii.gd's legend. FIXED: letters that stay put.

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var rows := []
	for line in FileAccess.get_file_as_string(a[0]).split("\n"):
		if line.strip_edges() != "" and not line.begins_with("#"):
			rows.append(line)
	var base := load("res://tools/prism_lab/check_ascii.gd").parse("polish", rows) as Dictionary
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a[1])
	var seconds := float(a[2])
	var fixed: String = a[3] if a.size() > 3 else ""
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var seen := {}
	var found := 0
	while Time.get_ticks_msec() < t_end:
		var lvl := LevelData.copy(base)
		for k in rng.randi_range(1, 3):
			var empty := []
			var movable := []
			for y in int(lvl["height"]):
				for x in int(lvl["width"]):
					var occ: bool = int(lvl["blocks"][y][x]) != -1 or int(lvl["holds"][y][x]) != -1 or int(lvl["pistons"][y][x]) != -1
					var is_player: bool = int(lvl["player"][0]) == x and int(lvl["player"][1]) == y
					if occ:
						if not _letter(lvl, x, y) in fixed:
							movable.append(Vector2i(x, y))
					elif not is_player:
						empty.append(Vector2i(x, y))
			if empty.is_empty():
				break
			var e: Vector2i = empty[rng.randi() % empty.size()]
			if rng.randi() % 4 == 0 or movable.is_empty():
				lvl["player"] = [e.x, e.y]
			else:
				var p: Vector2i = movable[rng.randi() % movable.size()]
				for layer in ["blocks", "holds", "pistons"]:
					lvl[layer][e.y][e.x] = lvl[layer][p.y][p.x]
					lvl[layer][p.y][p.x] = -1
		var key := JSON.stringify([lvl["blocks"], lvl["holds"], lvl["pistons"], lvl["player"]])
		if seen.has(key):
			continue
		seen[key] = true
		var r := LevelSolver.solve(lvl, 6000, 16)
		if not r["solvable"] or r["capped"] or int(r["ends"]) != 1 or int(r["length"]) < 1:
			continue
		if not LevelSolver.essential(lvl, r, 6000)["all"]:
			continue
		found += 1
		lvl["solution"] = " ".join(PackedStringArray(r["path"]))
		print(JSON.stringify({"kind": "polish", "length": r["length"], "states": r["states"], "level": lvl}))
	printerr("polish: %d arrangements" % found)
	quit()


func _letter(lvl: Dictionary, x: int, y: int) -> String:
	var b := int(lvl["blocks"][y][x])
	var h := int(lvl["holds"][y][x])
	var p := int(lvl["pistons"][y][x])
	if p != -1:
		return ">"
	match b:
		1: return "r"
		2: return "b"
		0: return "g"
		8: return "k"
		7: return "n"
	match h:
		1: return "R"
		2: return "U"
		100: return "W"
		0: return "K"
		300: return "*"
	return "?"
