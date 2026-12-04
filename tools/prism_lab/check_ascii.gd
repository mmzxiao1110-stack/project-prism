extends SceneTree
## Solve and check levels drawn as text, for designing puzzles by hand.
##
##   godot --headless --path . -s res://tools/prism_lab/check_ascii.gd -- levels.txt [out_dir]
##
## levels.txt: a "# Name" line, then the board, one row per line, then a blank
## line. Legend:
##   .  empty        r b  red / blue block   g  grey   k  black   n  lamp
##   R U W K  red / blue / wild / black hold   *  prism   @  player
##   > < v ^  pistons (facing)                 } { ] [  gauges (right, left, down, up)
##   ) ( u m  diodes (right, left, down, up)
## With out_dir, levels that pass (unique + every piece essential) are saved
## there as JSON, numbered in order.

const BLOCK := {"r": 1, "b": 2, "g": 0, "k": 8, "n": 7}
const HOLD := {"R": 1, "U": 2, "W": 100, "K": 0, "*": 300,
	"}": 210, "{": 211, "]": 212, "[": 213, ")": 200, "(": 201, "u": 202, "m": 203}
const PISTON := {">": 0, "<": 1, "v": 2, "^": 3}


static func parse(name: String, rows: Array) -> Dictionary:
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, (r as String).length())
	var lvl := LevelData.create(w, h, 2)
	lvl["name"] = name
	lvl["player"] = [-1, -1]
	for y in h:
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if BLOCK.has(ch):
				lvl["blocks"][y][x] = BLOCK[ch]
			elif HOLD.has(ch):
				lvl["holds"][y][x] = HOLD[ch]
			elif PISTON.has(ch):
				lvl["pistons"][y][x] = PISTON[ch]
			elif ch == "@":
				lvl["player"] = [x, y]
	return lvl


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var text := FileAccess.get_file_as_string(a[0])
	var out_dir := a[1] if a.size() > 1 else ""
	var name := ""
	var rows := []
	var n := 0
	for line in (text + "\n\n").split("\n"):
		if line.begins_with("#"):
			name = line.substr(1).strip_edges()
		elif line.strip_edges() == "":
			if not rows.is_empty():
				n += 1
				_check(n, name, rows, out_dir)
				rows = []
		else:
			rows.append(line)
	quit()


func _check(n: int, name: String, rows: Array, out_dir: String) -> void:
	var lvl := parse(name, rows)
	var t0 := Time.get_ticks_msec()
	var r := LevelSolver.solve(lvl, 60000, 30)
	var msg := "%d. %s: " % [n, name]
	if not r["solvable"]:
		print(msg + "UNSOLVABLE (states %d%s)" % [r["states"], ", capped" if r["capped"] else ""])
		return
	var e := LevelSolver.essential(lvl, r, 60000)
	var ok: bool = int(r["ends"]) == 1 and e["all"]
	print(msg + "%s  len %d  %s  essential: %s  states %d  %d ms\n    %s" % [
		"OK" if ok else "--", r["length"], "unique" if int(r["ends"]) == 1 else "NOT UNIQUE",
		"all" if e["all"] else "not " + str(e["inessential"]), r["states"], Time.get_ticks_msec() - t0,
		" ".join(PackedStringArray(r["path"]))])
	if ok and out_dir != "":
		lvl["solution"] = " ".join(PackedStringArray(r["path"]))
		var f := FileAccess.open(out_dir.path_join("%02d.json" % n), FileAccess.WRITE)
		f.store_string(LevelData.to_json(lvl))
