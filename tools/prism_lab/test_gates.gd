extends SceneTree
## Checks the logic gates in levels/gates against their truth tables using the
## real game rules. Each gate level holds all four input cases; its "cases"
## list says where each case's output piston is and what it should do.
## The gates use wild holds, so a signal stays on while its block is in place.
## A case passes if, once the gate has settled (the last SETTLED ticks), its
## output piston is extended exactly when the truth table says 1. A NAND output
## starts at 1 and drops to 0 once both inputs arrive, like a real gate settling.
##   godot --headless --path . --script res://tools/prism_lab/test_gates.gd

const FOLDER := "res://levels/gates"
const TICKS := 8
const SETTLED := 3


func _init() -> void:
	var all_ok := true
	for f in DirAccess.get_files_at(FOLDER):
		if not f.ends_with(".json"):
			continue
		var text := FileAccess.get_file_as_string(FOLDER.path_join(f))
		var raw: Dictionary = JSON.parse_string(text)
		var s := LevelState.from_level(LevelData.from_json(text))
		var history := []  # per tick, per case: output extended?
		for tick in range(0, TICKS + 1):
			if tick > 0:
				s.interact()
			var row := []
			for c in raw["cases"]:
				var base := s.idx(Vector2i(int(c["output"][0]), int(c["output"][1])))
				row.append(int(s.piston_map[base] != LevelState.EMPTY and s.is_extended(base)))
			history.append(row)
		var lines := []
		var ok := true
		for k in raw["cases"].size():
			var c: Dictionary = raw["cases"][k]
			var trace := ""
			for row in history:
				trace += str(row[k])
			var good := true
			for t in range(TICKS + 1 - SETTLED, TICKS + 1):
				good = good and history[t][k] == int(c["expect"])
			ok = ok and good
			lines.append("  A=%d B=%d -> %d (expected %d; output by tick: %s) %s" % [c["A"], c["B"], history[TICKS][k], c["expect"], trace, "ok" if good else "WRONG"])
		all_ok = all_ok and ok
		print("%s: %s" % [raw["name"], "PASS" if ok else "FAIL"])
		for l in lines:
			print(l)
	quit(0 if all_ok else 1)
