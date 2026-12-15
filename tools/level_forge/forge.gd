extends SceneTree
## Level forge: checks ONE hand-made map-1 level against the quality bar.
##
##   godot --headless --path . -s tools/level_forge/forge.gd -- <level.txt> [out.json] [name] [fast]
## ("fast" skips the slow per-cell ablation: check.py does those quickly.)
##
## The level is ASCII, one row per line (map-1 pieces only):
##   .  empty         @  Nano (player)     *  prism
##   k  black block   J  black junction    t  teleport
##   g  grey          s  green slime
## Optional last line: "solution: U R R ..." is ignored (the tool finds it).
##
## It reports:
##   - the shortest solution (fewest pushes, then fewest steps), as moves
##   - how many different push sequences solve it in the fewest pushes, and
##     how many in up to 2 more ("one main solution" wants 1 and few)
##   - for every grey / slime / teleport: is the level still solvable with it
##     turned into a plain black block, or removed? (it must not be: each
##     special piece has to be needed for what it does, not as a push box)
##   - for every loose black block: still solvable without it? (then cut it)
##   - structure: lone single pieces, how much of the board is open floor
## With out.json it also writes the level file (with the solution).

const DIRS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DN := ["U", "D", "L", "R"]
const CHARS := {".": [-1, -1], "k": [8, -1], "J": [-1, 0], "t": [13, -1],
	"g": [0, -1], "s": [19, -1], "*": [-1, 300], "@": [-1, -1]}
const NAMES := {8: "black", 0: "grey", 19: "slime", 13: "teleport"}

var cap := 400000


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: forge.gd -- <level.txt> [out.json] [name]")
		quit()
		return
	var rows := _read(args[0])
	var level := _level(rows, args[2] if args.size() > 2 else "Forge")
	print(_ascii(level))
	var r := solve(level, true)
	if r.is_empty():
		print("NO SOLUTION (or over %d states)" % cap)
		quit()
		return
	print("SOLUTION  %s" % r["moves"])
	print("  %d pushes, %d steps, %d positions searched" % [r["pushes"], r["steps"], r["states"]])
	print("  push sequences: %d at the fewest pushes, %d within +1, %d within +2"
		% [r["ways"][0], r["ways"][1], r["ways"][2]])
	print("  pieces that never move: %s" % ", ".join(r["idle"]) if not r["idle"].is_empty() else "  every loose piece moves")
	if args.size() > 3 and args[3] == "fast":
		_write(args, level, r)
		quit()
		return
	print("ABLATION (each must say NEEDED)")
	var w: int = level["width"]
	var h: int = level["height"]
	for y in h:
		for x in w:
			var b: int = level["blocks"][y][x]
			if b < 0:
				continue
			var tests := []
			if b == 8:
				if _bedrock(level, x, y):
					continue
				tests = [["removed", -1]]
			else:
				tests = [["as black", 8], ["removed", -1]]
			for t in tests:
				var l2: Dictionary = level.duplicate(true)
				l2["blocks"][y][x] = t[1]
				var r2 := solve(l2, false)
				print("  %-8s (%d,%d) %-9s %s" % [NAMES[b], x, y, t[0],
					"NEEDED" if r2.is_empty() else "still solvable (%d pushes)" % r2["pushes"]])
	print("STRUCTURE")
	print("  lone pieces: %d   open floor: %d%%" % [_singletons(level), _open(level)])
	_write(args, level, r)
	quit()


func _write(args: Array, level: Dictionary, r: Dictionary) -> void:
	if args.size() > 1:
		level["solution"] = r["moves"]
		var f := FileAccess.open(args[1], FileAccess.WRITE)
		f.store_string(JSON.stringify(level, "\t", false))
		print("wrote ", args[1])


func _read(path: String) -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l := line.strip_edges()
		if l == "" or l.begins_with("solution") or l.begins_with("#"):
			continue
		out.append(l)
	return out


func _level(rows: Array, name: String) -> Dictionary:
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, r.length())
	var blocks := []
	var holds := []
	var pistons := []
	var players := []
	for y in h:
		var br := []
		var hr := []
		var pr := []
		for x in w:
			var ch: String = rows[y][x] if x < rows[y].length() else "."
			var v: Array = CHARS.get(ch, [-1, -1])
			br.append(v[0])
			hr.append(v[1])
			pr.append(-1)
			if ch == "@":
				players.append([x, y])
		blocks.append(br)
		holds.append(hr)
		pistons.append(pr)
	return {"name": name, "width": w, "height": h, "colors": 2, "players": players,
		"goal": [], "blocks": blocks, "holds": holds, "pistons": pistons}


func _ascii(level: Dictionary) -> String:
	var inv := {8: "k", 13: "t", 0: "g", 19: "s"}
	var s := ""
	for y in level["height"]:
		var row := ""
		for x in level["width"]:
			var b: int = level["blocks"][y][x]
			var hd: int = level["holds"][y][x]
			var c := "."
			if b >= 0: c = inv.get(b, "?")
			elif hd == 300: c = "*"
			elif hd == 0: c = "J"
			if level["players"].has([x, y]): c = "@"
			row += c
		s += "  " + row + "\n"
	return s


# ------------------------------------------------------------------ search

## The cells the player can walk to (4-way through empty floor).
func _region(s: LevelState) -> Array:
	var start: Vector2i = s.players[0]
	var seen := {start: true}
	var q := [start]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = c + d
			if s.in_bounds(n) and not seen.has(n) and not s.cell_occupied(n):
				seen[n] = true
				q.append(n)
	return q


func _key(s: LevelState, region: Array) -> int:
	var m: Vector2i = region[0]
	for c in region:
		if c.y < m.y or (c.y == m.y and c.x < m.x):
			m = c
	return [s.color_map, s.hold_map, m].hash()


func _won(s: LevelState, region: Array) -> bool:
	var p := s.hold_map.find(LevelState.PRISM)
	if p < 0:
		return false
	var pc := s.cell(p)
	for c in region:
		if absi(c.x - pc.x) + absi(c.y - pc.y) == 1:
			return true
	return false


## Breadth-first over pushes (walking between pushes is free). Returns {} if
## unsolvable, else the solution and (if `full`) how many push sequences win.
func solve(level: Dictionary, full: bool) -> Dictionary:
	var s := LevelState.from_level(level)
	var region := _region(s)
	var k0 := _key(s, region)
	var nodes := [{"snap": s.snapshot(), "parent": -1, "cell": Vector2i.ZERO, "dir": -1, "depth": 0}]
	var index := {k0: 0}
	var edges := {}  # node -> [child ids] (for counting ways)
	var wins := []
	var head := 0
	var best := -1
	var limit := 1 << 30
	if _won(s, region):
		wins.append(0)
		best = 0
	while head < nodes.size():
		var nd: Dictionary = nodes[head]
		var id := head
		head += 1
		if nd["depth"] >= limit:
			break
		s.restore(nd["snap"])
		region = _region(s)
		var kids := []
		for c in region:
			for di in 4:
				var t: Vector2i = c + DIRS[di]
				if not s.in_bounds(t) or not s.cell_occupied(t):
					continue
				if s.hold_map[s.idx(t)] == LevelState.PRISM:
					continue
				s.restore(nd["snap"])
				s.players[0] = c
				s.player = c
				if not s.try_move(DIRS[di]) or s.dead:
					continue
				var r2 := _region(s)
				var k := _key(s, r2)
				var cid: int
				if index.has(k):
					cid = index[k]
				else:
					cid = nodes.size()
					index[k] = cid
					nodes.append({"snap": s.snapshot(), "parent": id, "cell": c, "dir": di,
						"depth": nd["depth"] + 1})
					if _won(s, r2):
						wins.append(cid)
						if best < 0:
							best = nd["depth"] + 1
							limit = best + 2 if full else best
							if not full:
								return _result(level, nodes, cid, 0, [0, 0, 0], [])
				if not kids.has(cid):
					kids.append(cid)
		edges[id] = kids
		if nodes.size() > cap:
			return {}
	if best < 0:
		return {}
	# ways: count paths that only go one push deeper each step, by final depth
	var ways := [0, 0, 0]
	var count := {0: 1}
	var order := range(nodes.size())
	order.sort_custom(func(a, b): return nodes[a]["depth"] < nodes[b]["depth"])
	for id in order:
		if not count.has(id):
			continue
		for cid in edges.get(id, []):
			if nodes[cid]["depth"] == nodes[id]["depth"] + 1:
				count[cid] = count.get(cid, 0) + count[id]
	for wid in wins:
		var dd: int = nodes[wid]["depth"] - best
		if dd >= 0 and dd <= 2:
			for j in range(dd, 3):
				ways[j] += count.get(wid, 0)
	return _result(level, nodes, wins[0], nodes.size(), ways, _idle(level, nodes, wins[0]))


func _result(level: Dictionary, nodes: Array, win: int, states: int, ways: Array, idle: Array) -> Dictionary:
	var chain := []
	var c := win
	while c > 0:
		chain.push_front(c)
		c = nodes[c]["parent"]
	# replay: walk to each push cell, push, then walk onto the prism
	var s := LevelState.from_level(level)
	var moves := []
	for id in chain:
		var nd: Dictionary = nodes[id]
		moves.append_array(_walk(s, nd["cell"]))
		s.try_move(DIRS[nd["dir"]])
		moves.append(DN[nd["dir"]])
	var p := s.cell(s.hold_map.find(LevelState.PRISM))
	for d in 4:
		var n: Vector2i = p - DIRS[d]
		if _region(s).has(n):
			moves.append_array(_walk(s, n))
			s.try_move(DIRS[d])
			moves.append(DN[d])
			break
	return {"moves": " ".join(moves), "pushes": chain.size(), "steps": moves.size(),
		"states": states, "ways": ways, "idle": idle, "won": s.is_won()}


## Steps from the player to `to` through empty floor (and does them).
func _walk(s: LevelState, to: Vector2i) -> Array:
	var from: Vector2i = s.players[0]
	var prev := {from: from}
	var q := [from]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		if c == to:
			break
		for d in DIRS:
			var n: Vector2i = c + d
			if s.in_bounds(n) and not prev.has(n) and not s.cell_occupied(n):
				prev[n] = c
				q.append(n)
	var path := []
	var c2 := to
	while c2 != from:
		var pc: Vector2i = prev[c2]
		path.push_front(DN[DIRS.find(c2 - pc)])
		c2 = pc
	for m in path:
		s.try_move(DIRS[DN.find(m)])
	return path


## Loose pieces whose cell never changes along the solution.
func _idle(level: Dictionary, nodes: Array, win: int) -> Array:
	var s := LevelState.from_level(level)
	var moved := {}
	var ids0 := s.id_map.duplicate()
	var c := win
	while c >= 0:
		s.restore(nodes[c]["snap"])
		for i in s.id_map.size():
			var e: int = s.id_map[i]
			if e >= 0 and ids0.find(e) != i:
				moved[e] = true
		c = nodes[c]["parent"]
	var out := []
	var s0 := LevelState.from_level(level)
	for i in ids0.size():
		var e: int = ids0[i]
		var col: int = s0.color_map[i]
		if e >= 0 and col >= 0 and not moved.has(e) and not (col == 8 and _bedrock(level, i % s0.width, i / s0.width)):
			out.append("%s(%d,%d)" % [NAMES.get(col, str(col)), i % s0.width, i / s0.width])
	return out


## A black block joined (through black) to a black junction.
func _bedrock(level: Dictionary, x: int, y: int) -> bool:
	var w: int = level["width"]
	var h: int = level["height"]
	var seen := {Vector2i(x, y): true}
	var q := [Vector2i(x, y)]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
				continue
			if level["holds"][n.y][n.x] == 0:
				return true
			if level["blocks"][n.y][n.x] == 8 and not seen.has(n):
				seen[n] = true
				q.append(n)
	return false


func _singletons(level: Dictionary) -> int:
	var w: int = level["width"]
	var h: int = level["height"]
	var n := 0
	for y in h:
		for x in w:
			if level["blocks"][y][x] < 0 and level["holds"][y][x] != 0:
				continue
			var alone := true
			for d in DIRS:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and \
						(level["blocks"][q.y][q.x] >= 0 or level["holds"][q.y][q.x] == 0):
					alone = false
			if alone:
				n += 1
	return n


func _open(level: Dictionary) -> int:
	var e := 0
	for y in level["height"]:
		for x in level["width"]:
			if level["blocks"][y][x] < 0 and level["holds"][y][x] < 0:
				e += 1
	return 100 * e / (level["width"] * level["height"])
