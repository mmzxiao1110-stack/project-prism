extends SceneTree
## Checks the logic gates in levels/gates against their truth tables using the
## real game rules. Each gate level holds all four input cases; its "cases"
## list says where each case's output piston is and what it should do.
## A case passes if its output piston ends up extended exactly when the truth
## table says 1, and an output that should stay 0 never fires at any tick.
##   godot --headless --path . --script res://tools/prism_lab/test_gates.gd

const FOLDER := "res://levels/gates"
const TICKS := 6


func _init() -> void:
	var all_ok := true
	for f in DirAccess.get_files_at(FOLDER):
		if not f.ends_with(".json"):
			continue
		var text := FileAccess.get_file_as_string(FOLDER.path_join(f))
		var raw: Dictionary = JSON.parse_string(text)
		var s := LevelState.from_level(LevelData.from_json(text))
		var fired_at := {}  # case index -> first tick its output was extended
		for tick in range(0, TICKS + 1):
			if tick > 0:
				s.interact()
			for k in raw["cases"].size():
				var out: Array = raw["cases"][k]["output"]
				var base := s.idx(Vector2i(int(out[0]), int(out[1])))
				if s.piston_map[base] != LevelState.EMPTY and s.is_extended(base) and not fired_at.has(k):
					fired_at[k] = tick
		var lines := []
		var ok := true
		for k in raw["cases"].size():
			var c: Dictionary = raw["cases"][k]
			var out: Array = c["output"]
			var base := s.idx(Vector2i(int(out[0]), int(out[1])))
			var got := int(s.piston_map[base] != LevelState.EMPTY and s.is_extended(base))
			var good: bool = got == int(c["expect"]) and (int(c["expect"]) == 1 or not fired_at.has(k))
			ok = ok and good
			lines.append("  A=%d B=%d -> %d (expected %d%s) %s" % [c["A"], c["B"], got, c["expect"],
				", fired on tick %d" % fired_at[k] if fired_at.has(k) else "", "ok" if good else "WRONG"])
		all_ok = all_ok and ok
		print("%s: %s" % [raw["name"], "PASS" if ok else "FAIL"])
		for l in lines:
			print(l)
	quit(0 if all_ok else 1)
