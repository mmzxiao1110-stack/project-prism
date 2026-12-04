extends SceneTree
## Checks every level in a folder with the real rules: exactly one solution,
## it matches the stored one, and every piece is essential.
##   godot --headless --path . -s res://tools/prism_lab/verify_folder.gd -- res://levels/mechanics [MAX_STATES]

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var folder: String = a[0]
	var cap := int(a[1]) if a.size() > 1 else 200000
	var bad := 0
	var files := Array(DirAccess.get_files_at(folder)).filter(func(f): return f.ends_with(".json"))
	files.sort()
	for f in files:
		var lvl := LevelData.load_file(folder.path_join(f))
		var t := Time.get_ticks_msec()
		var r := LevelSolver.solve(lvl, cap, 60)
		var problem := ""
		if not r["solvable"]:
			problem = "not solvable" + (" (search limit)" if r["capped"] else "")
		elif int(r["ends"]) != 1:
			problem = "%d solutions" % int(r["ends"])
		elif " ".join(r["path"]) != str(lvl.get("solution", "")):
			problem = "solution differs: " + " ".join(r["path"])
		else:
			var e := LevelSolver.essential(lvl, r, cap)
			if not e["all"]:
				problem = "pieces not needed: %s" % str(e["inessential"])
		if problem != "":
			bad += 1
		print("%s  %-44s len %2d  %s  (%ds)" % ["ok " if problem == "" else "BAD", f, int(r["length"]), problem, (Time.get_ticks_msec() - t) / 1000])
	print("%d levels, %d bad" % [files.size(), bad])
	quit()
