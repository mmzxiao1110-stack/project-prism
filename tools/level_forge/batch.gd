extends SceneTree
# Plays move lists through the game's own rules, for crosscheck.py:
#   godot --headless --path . -s tools/level_forge/batch.gd -- <in.txt> <out.txt>
const D := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
func _init():
	var a := OS.get_cmdline_user_args()
	var out := FileAccess.open(a[1], FileAccess.WRITE)
	for line in FileAccess.get_file_as_string(a[0]).split("\n", false):
		var parts := line.split(";")
		var s := LevelState.from_level(level(Array(parts[0].split("|"))))
		var res := []
		for m in parts[1].split(" ", false):
			s.try_move(D[m])
			res.append(show(s).replace("\n", "|").replace(" ", "") + ("W" if s.is_won() else ""))
		out.store_line(";".join(res))
	quit()
func show(s: LevelState) -> String:
	var inv := {8: "k", 13: "t", 0: "g", 19: "s"}
	var o := ""
	for y in s.height:
		var r := ""
		for x in s.width:
			var i := y * s.width + x
			var c := "."
			if s.color_map[i] >= 0: c = inv.get(s.color_map[i], "?")
			elif s.hold_map[i] == 300: c = "*"
			elif s.hold_map[i] == 0: c = "J"
			if s.players.has(Vector2i(x, y)): c = "@"
			r += c
		o += "  " + r + "\n"
	return o

func level(rows: Array) -> Dictionary:
	const CH := {".": [-1, -1], "k": [8, -1], "J": [-1, 0], "t": [13, -1], "g": [0, -1], "s": [19, -1], "*": [-1, 300], "@": [-1, -1]}
	var b := []; var h := []; var p := []; var pl := []
	for y in rows.size():
		var br := []; var hr := []; var pr := []
		for x in rows[y].length():
			var v: Array = CH[rows[y][x]]
			br.append(v[0]); hr.append(v[1]); pr.append(-1)
			if rows[y][x] == "@": pl.append([x, y])
		b.append(br); h.append(hr); p.append(pr)
	return {"name": "t", "width": rows[0].length(), "height": rows.size(), "colors": 2, "players": pl, "goal": [], "blocks": b, "holds": h, "pistons": p}
