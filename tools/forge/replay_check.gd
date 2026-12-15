extends SceneTree
## Plays move strings through the real game rules (LevelState) and prints where
## everything ends up, in the forge's one-char-per-cell grid, so the forge's
## model can be checked against the game.
##   godot --headless --path . -s res://tools/forge/replay_check.gd -- cases.json
## cases.json: [{"grid": ["..@", ...], "moves": "RRDL"}, ...]

const TO_BLOCK := {"b": 8, "g": 0, "s": 19, "t": 13, "x": 12}
const TO_HOLD := {"#": 0, "*": 300}


static func level_of(grid: Array) -> Dictionary:
	var h := grid.size()
	var w := str(grid[0]).length()
	var l := LevelData.create(w, h, 2)
	l["players"] = []
	for y in h:
		for x in w:
			var c := str(grid[y])[x]
			if TO_BLOCK.has(c):
				l["blocks"][y][x] = TO_BLOCK[c]
			elif TO_HOLD.has(c):
				l["holds"][y][x] = TO_HOLD[c]
			elif c == "@":
				l["players"].append([x, y])
	return l


static func grid_of(s: LevelState) -> String:
	var out := ""
	var back := {8: "b", 0: "g", 19: "s", 13: "t", 12: "x"}
	for y in s.height:
		for x in s.width:
			var i := y * s.width + x
			var c := "."
			if s.hold_map[i] == 0:
				c = "#"
			elif s.hold_map[i] == 300:
				c = "*"
			elif s.color_map[i] != -1:
				c = back.get(s.color_map[i], "?")
			if s.players.has(Vector2i(x, y)):
				c = "@"
			out += c
	return out


func _init() -> void:
	var cases = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var moves := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}
	for i in cases.size():
		var s := LevelState.from_level(level_of(cases[i]["grid"]))
		var won := false
		for m in str(cases[i]["moves"]):
			s.try_move(moves[m])
			if s.is_won():
				won = true
				break
		print("%d %s" % [i, "won" if won else "grid=" + grid_of(s)])
	quit()
