extends SceneTree
## Replays every campaign level's stored solution the way the game runs it
## (pistons ticking between moves). Checks that every push is made from a cell
## the player can walk to, that the player can't reach the prism before the
## last move, and can after it.
##   godot --headless --path . -s res://tools/prism_lab/verify_campaign.gd

func _reach(s: LevelState) -> bool:
	return LevelSolver._touches(s, LevelSolver._region(s))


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
			var problem := ""
			for t in 10:
				s.step_round()
				if _reach(s):
					problem = "won at the start"
			var moves := str(lvl.get("solution", "")).split(" ", false)
			for k in moves.size():
				var mv := moves[k]
				if mv.begins_with("E"):
					if mv.length() > 2:  # E@x,y: press E standing on x,y
						var exy: PackedStringArray = mv.substr(2).split(",")
						var eat := Vector2i(int(exy[0]), int(exy[1]))
						if LevelSolver._region(s)[s.idx(eat)] != 1:
							problem = "can't walk to move %d" % (k + 1)
						s.player = eat
					s.interact()
				else:
					var d: Vector2i = {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}[mv[0]]
					var xy: PackedStringArray = mv.substr(2).split(",")
					var at := Vector2i(int(xy[0]), int(xy[1]))
					if LevelSolver._region(s)[s.idx(at)] != 1:
						problem = "can't walk to move %d" % (k + 1)
					s.player = at
					if not s.try_move(d):
						problem = "move %d blocked" % (k + 1)
				for t in 64:
					var early := k < moves.size() - 1 and _reach(s)
					if early and problem == "":
						problem = "won early, move %d" % (k + 1)
					if not s.step_round():
						break
				if k < moves.size() - 1 and _reach(s) and problem == "":
					problem = "won early, move %d" % (k + 1)
			if problem == "" and not _reach(s):
				problem = "not won"
			if problem != "":
				bad += 1
			print("%s  %-14s %-20s %s" % ["ok " if problem == "" else "BAD", n["id"], lvl["name"], problem])
	print("%d levels, %d bad" % [total, bad])
	quit()
