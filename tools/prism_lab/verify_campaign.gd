extends SceneTree
## Replays every campaign level's stored solution the way the game runs it
## (pistons ticking between moves) and checks that the prism lights, and that
## the level isn't already won at the start.
##   godot --headless --path . -s res://tools/prism_lab/verify_campaign.gd

func _init() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://levels/campaign/maps.json"))
	var bad := 0
	var total := 0
	for m in data["maps"]:
		for n in m["nodes"]:
			if n.get("kind", "level") != "level":
				continue
			total += 1
			var lvl := LevelData.load_file(str(n["file"]))
			var s := LevelState.from_level(lvl, false)
			s.auto_settle = false
			var won_early := false
			for t in 10:
				s.step_round()
				won_early = won_early or s.is_won()
			var won := false
			for mv in str(lvl.get("solution", "")).split(" ", false):
				if mv == "E":
					s.interact()
				else:
					var d: Vector2i = {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}[mv[0]]
					var xy: PackedStringArray = mv.substr(2).split(",")
					s.player = Vector2i(int(xy[0]), int(xy[1]))
					s.try_move(d)
				won = won or s.is_won()
				for t in 10:
					s.step_round()
					won = won or s.is_won()
			var ok := won and not won_early
			if not ok:
				bad += 1
			print("%s  %-14s %-16s %s" % ["ok " if ok else "BAD", n["id"], lvl["name"], "(won at start!)" if won_early else ("" if won else "(not won)")])
	print("%d levels, %d bad" % [total, bad])
	quit()
