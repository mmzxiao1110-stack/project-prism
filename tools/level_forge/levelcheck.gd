extends SceneTree
## Checks hand-made levels with the game's own rules (every piece).
##   godot --headless --path . -s tools/level_forge/levelcheck.gd -- <set.txt> <out dir>
## The set file: "= id Name" then rows (gen.gd's piece letters), "> note" lines ignored.
## Prints each level's shortest solution, how many shortest solutions, and
## writes <out dir>/<id>.json with the solution.

var W := 0
var H := 0
var CAP := 200000
const ACTS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.ZERO]
const NAMES := ["U", "D", "L", "R", "E"]
const PIECES := {
	"k": ["blocks", 8], "r": ["blocks", 1], "b": ["blocks", 2], "P": ["blocks", 7], "N": ["blocks", 9],
	"K": ["blocks", 10], "O": ["blocks", 11], "o": ["blocks", 12], "T": ["blocks", 13], "S": ["blocks", 17],
	"I": ["blocks", 18], "L": ["blocks", 19], "g": ["blocks", 0],
	"J": ["holds", 0], "1": ["holds", 1], "2": ["holds", 2], "w": ["holds", 100],
	">": ["pistons", 0], "<": ["pistons", 1], "v": ["pistons", 2], "^": ["pistons", 3],
	"}": ["floor", 0], "{": ["floor", 1], "!": ["floor", 2], "~": ["floor", 3], "f": ["floor", 5],
}
const WALLS := ["k", "J"]   # structure: never pruned



func make(g: Array, name := "") -> Dictionary:
	var L := LevelData.create(W, H)
	L["name"] = name
	L["colors"] = 2
	var players := []
	for y in H:
		for x in W:
			var ch: String = g[y][x]
			if ch == "@":
				players.append([x, y])
			elif ch == "*":
				L["holds"][y][x] = 300
			elif PIECES.has(ch):
				L[PIECES[ch][0]][y][x] = PIECES[ch][1]
	L["players"] = players
	return L


func keyof(s: LevelState) -> int:
	return [s.color_map, s.floor_map, s.hold_map, s.piston_map, s.head_map, s.players, s.dead,
		s._pulsing.keys(), s._index_bits.values()].hash()


## Breadth-first over every action. {} when unsolvable (or too big).
func analyse(L: Dictionary, full := true) -> Dictionary:
	var s := LevelState.from_level(L)
	if s.players.is_empty() or s.is_won():
		return {}
	var snaps := [s.snapshot()]
	var keys := {keyof(s): 0}
	var depth := [0]
	var ways := [1]
	var parent := [-1]
	var pmove := [""]
	var rev := [[]]
	var win := []
	var q := 0
	while q < snaps.size():
		var cur := q
		q += 1
		if snaps[cur] == null:
			continue
		if not full and not win.is_empty():
			break
		for a in 5:
			s.restore(snaps[cur])
			var ok := true
			if a == 4:
				s.interact()
			else:
				ok = s.try_move(ACTS[a])
			if not ok or s.dead:
				continue
			var k := keyof(s)
			var j: int = keys.get(k, -1)
			if j == -1:
				j = snaps.size()
				keys[k] = j
				var won := s.is_won()
				snaps.append(null if won else s.snapshot())
				depth.append(depth[cur] + 1)
				ways.append(ways[cur])
				parent.append(cur)
				pmove.append(NAMES[a])
				rev.append([cur])
				if won:
					win.append(j)
				if snaps.size() > CAP:
					return {"big": true}
			else:
				rev[j].append(cur)
				if depth[j] == depth[cur] + 1:
					ways[j] += ways[cur]
	if win.is_empty():
		return {}
	var best: int = win[0]
	var total := 0
	for w in win:
		if depth[w] == depth[best]:
			total += ways[w]
	var good := {}
	var st: Array = win.duplicate()
	for w in win:
		good[w] = true
	while not st.is_empty():
		var j: int = st.pop_back()
		for p in rev[j]:
			if not good.has(p):
				good[p] = true
				st.append(p)
	var path := []
	var c := best
	while parent[c] != -1:
		path.push_front(pmove[c])
		c = parent[c]
	return {"moves": depth[best], "dead": snaps.size() - good.size(), "ways": total,
		"states": snaps.size(), "path": " ".join(path)}




func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var levels := []
	var cur = null
	for line in FileAccess.get_file_as_string(args[0]).split("\n"):
		if line.begins_with("= "):
			var p := line.substr(2).split(" ", true, 1)
			cur = {"id": p[0], "name": p[1] if p.size() > 1 else p[0], "rows": []}
			levels.append(cur)
		elif cur != null and line.strip_edges() != "" and not line.begins_with(">"):
			cur["rows"].append(line.rstrip(" "))
	for lv in levels:
		H = lv["rows"].size()
		W = 0
		for r in lv["rows"]:
			W = maxi(W, r.length())
		var g := []
		for r in lv["rows"]:
			var row := []
			for x in W:
				var ch: String = r[x] if x < r.length() else "."
				row.append("" if ch == "." else ch)
			g.append(row)
		var r := analyse(make(g, lv["name"]))
		if not r.has("moves"):
			print("%s %s: %s" % [lv["id"], lv["name"], "TOO BIG" if r.has("big") else "NO SOLUTION"])
			continue
		print("%s %s: %d moves, %d shortest solutions, %d states  %s" % [lv["id"], lv["name"], r["moves"], r["ways"], r["states"], r["path"]])
		var L := make(g, lv["name"])
		L["solution"] = r["path"]
		var f := FileAccess.open(args[1].path_join(lv["id"] + ".json"), FileAccess.WRITE)
		f.store_string(LevelData.to_json(L))
		f.close()
	quit()
