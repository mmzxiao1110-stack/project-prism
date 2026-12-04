extends SceneTree
## Random level search. Places pieces for one mechanic set on a small board,
## then keeps a level only if the solver says: solvable, exactly one shortest
## solution, and every piece essential (removing any piece changes the puzzle).
##
##   godot --headless --path . -s res://tools/prism_lab/gen_levels.gd -- KIND SEED SECONDS OUT.jsonl
## KIND: basic | colour | lamp | piston | gauge

const WILD := 100
const PRISM := 300
const GAUGE_R := 210

var rng := RandomNumberGenerator.new()


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "climb":
		_climb(a[1], int(a[2]), float(a[3]), a[4])
		quit()
		return
	var kind: String = a[0]
	rng.seed = int(a[1])
	var seconds := float(a[2])
	var out := FileAccess.open(a[3], FileAccess.WRITE)
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var tried := 0
	var kept := 0
	var why := {"unsolvable": 0, "capped": 0, "not_unique": 0, "short": 0, "no_mechanic": 0, "inessential": 0}
	while Time.get_ticks_msec() < t_end:
		var lvl := _random_level(kind)
		if lvl.is_empty():
			continue
		tried += 1
		var r := LevelSolver.solve(lvl, 6000, 16)
		if r["capped"]:
			why["capped"] += 1
			continue
		if not r["solvable"]:
			why["unsolvable"] += 1
			continue
		var length := int(r["length"])
		if length < _min_len(kind):
			why["short"] += 1
			continue
		if int(r["ends"]) != 1:
			why["not_unique"] += 1
			continue
		if not _uses_mechanic(kind, r):
			why["no_mechanic"] += 1
			continue
		var e := LevelSolver.essential(lvl, r, 6000)
		if not e["all"]:
			why["inessential"] += 1
			continue
		kept += 1
		lvl["solution"] = " ".join(PackedStringArray(r["path"]))
		out.store_line(JSON.stringify({"kind": kind, "length": length, "states": r["states"], "level": lvl}))
		out.flush()
	print("%s: tried %d, kept %d  %s" % [kind, tried, kept, why])
	quit()


func _min_len(kind: String) -> int:
	return {"basic": 3, "colour": 4, "lamp": 4, "piston": 3, "gauge": 3}[kind]


## The level's trick should actually use its new piece.
func _uses_mechanic(kind: String, r: Dictionary) -> bool:
	var path: Array = r["path"]
	if kind == "colour" or kind == "lamp":
		return path.any(func(m): return str(m).begins_with("E"))
	return true


func _random_level(kind: String) -> Dictionary:
	var w := rng.randi_range(4, 6)
	var h := rng.randi_range(4, 5)
	var lvl := LevelData.create(w, h, 2)
	lvl["name"] = "gen"
	var free: Array[Vector2i] = []
	for y in h:
		for x in w:
			free.append(Vector2i(x, y))
	free.shuffle()
	var take := func() -> Vector2i: return free.pop_back()
	# Every level: one prism and the player.
	var p: Vector2i = take.call()
	lvl["holds"][p.y][p.x] = PRISM
	match kind:
		"basic":
			_holds(lvl, take, rng.randi_range(1, 2), true)
			_blocks(lvl, take, rng.randi_range(1, 3), [0, 1, 2, 8])
		"colour":
			_holds(lvl, take, rng.randi_range(1, 2), false)
			_blocks(lvl, take, rng.randi_range(1, 3), [1, 2, 8])
		"lamp":
			_holds(lvl, take, rng.randi_range(1, 2), false)
			_blocks(lvl, take, rng.randi_range(1, 3), [1, 2])
			var l: Vector2i = take.call()
			lvl["blocks"][l.y][l.x] = LevelState.LAMP
		"piston":
			_piston(lvl, free)
			_holds(lvl, take, rng.randi_range(0, 1), true)
			_blocks(lvl, take, rng.randi_range(1, 3), [1, 2, 0])
		"gauge":
			_gauge(lvl, free)
			_blocks(lvl, take, rng.randi_range(1, 3), [1, 2])
	var pl: Vector2i = take.call()
	lvl["player"] = [pl.x, pl.y]
	return lvl


func _holds(lvl: Dictionary, take: Callable, n: int, allow_wild: bool) -> void:
	for i in n:
		var c: Vector2i = take.call()
		var kinds := [1, 2] + ([WILD, WILD] if allow_wild else [])
		lvl["holds"][c.y][c.x] = kinds[rng.randi() % kinds.size()]


func _blocks(lvl: Dictionary, take: Callable, n: int, colours: Array) -> void:
	for i in n:
		var c: Vector2i = take.call()
		lvl["blocks"][c.y][c.x] = colours[rng.randi() % colours.size()]


## A piston with its hold behind it (both from the free list, if they fit).
func _piston(lvl: Dictionary, free: Array[Vector2i]) -> void:
	for attempt in 20:
		var c: Vector2i = free[rng.randi() % free.size()]
		var d := rng.randi() % 4
		var back := c - LevelState.DIRS[d]
		if back in free and back != c:
			free.erase(c)
			free.erase(back)
			lvl["pistons"][c.y][c.x] = d
			lvl["holds"][back.y][back.x] = [1, 2, WILD][rng.randi() % 3]
			return


## A gauge with a hold behind it, and maybe one at a side.
func _gauge(lvl: Dictionary, free: Array[Vector2i]) -> void:
	for attempt in 30:
		var c: Vector2i = free[rng.randi() % free.size()]
		var d := rng.randi() % 4
		var back := c - LevelState.DIRS[d]
		var front := c + LevelState.DIRS[d]
		var side := c + LevelState.DIRS[2 if d < 2 else 0]
		if back in free and front in free and side in free:
			free.erase(c)
			free.erase(back)
			free.erase(front)
			free.erase(side)
			lvl["holds"][c.y][c.x] = GAUGE_R + d
			lvl["holds"][back.y][back.x] = [1, 2, WILD][rng.randi() % 3]
			lvl["holds"][front.y][front.x] = WILD          # the gauge powers this hold
			lvl["holds"][side.y][side.x] = [1, 2, WILD][rng.randi() % 3]
			return


# ------------------------------------------------------------ hill climbing

func _pieces_of(lvl: Dictionary) -> Array[Vector2i]:
	return LevelSolver.pieces(lvl)


func _count_kind(lvl: Dictionary, layer: String, pred: Callable) -> int:
	var k := 0
	for row in lvl[layer]:
		for v in row:
			if pred.call(int(v)):
				k += 1
	return k


func _empty_cells(lvl: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in int(lvl["height"]):
		for x in int(lvl["width"]):
			if int(lvl["blocks"][y][x]) == -1 and int(lvl["holds"][y][x]) == -1 and int(lvl["pistons"][y][x]) == -1 \
					and not (int(lvl["player"][0]) == x and int(lvl["player"][1]) == y):
				out.append(Vector2i(x, y))
	return out


func _mutate(src: Dictionary, kind: String) -> Dictionary:
	var lvl := LevelData.copy(src)
	var pieces := _pieces_of(lvl)
	var empty := _empty_cells(lvl)
	if empty.is_empty():
		return lvl
	var op := rng.randi() % 7
	var e: Vector2i = empty[rng.randi() % empty.size()]
	match op:
		0, 1:  # move a piece
			var p: Vector2i = pieces[rng.randi() % pieces.size()]
			for layer in ["blocks", "holds", "pistons"]:
				lvl[layer][e.y][e.x] = lvl[layer][p.y][p.x]
				lvl[layer][p.y][p.x] = -1
		2:  # move the player
			lvl["player"] = [e.x, e.y]
		3:  # recolour a block or retype a hold, or turn a piston
			var p: Vector2i = pieces[rng.randi() % pieces.size()]
			if int(lvl["blocks"][p.y][p.x]) != -1:
				lvl["blocks"][p.y][p.x] = [1, 2, 8, 0][rng.randi() % 4]
			elif int(lvl["pistons"][p.y][p.x]) != -1:
				lvl["pistons"][p.y][p.x] = rng.randi() % 4
			elif int(lvl["holds"][p.y][p.x]) in [1, 2, WILD]:
				lvl["holds"][p.y][p.x] = [1, 2, WILD][rng.randi() % 3]
			elif int(lvl["holds"][p.y][p.x]) >= GAUGE_R and int(lvl["holds"][p.y][p.x]) < PRISM:
				lvl["holds"][p.y][p.x] = GAUGE_R + rng.randi() % 4
		4:  # add a block
			if pieces.size() < 9:
				lvl["blocks"][e.y][e.x] = [1, 2, 8][rng.randi() % 3]
		5:  # add a hold
			if pieces.size() < 9:
				lvl["holds"][e.y][e.x] = [1, 2, WILD][rng.randi() % 3]
		6:  # remove a piece (not the prism, the last piston or the last gauge)
			var p: Vector2i = pieces[rng.randi() % pieces.size()]
			var hv := int(lvl["holds"][p.y][p.x])
			var last_piston := int(lvl["pistons"][p.y][p.x]) != -1 and _count_kind(lvl, "pistons", func(v): return v != -1) <= 1
			var last_gauge := kind == "gauge" and hv >= GAUGE_R and hv < PRISM and _count_kind(lvl, "holds", func(v): return v >= GAUGE_R and v < PRISM) <= 1
			if hv != PRISM and not last_piston and not last_gauge and pieces.size() > 3:
				for layer in ["blocks", "holds", "pistons"]:
					lvl[layer][p.y][p.x] = -1
	return lvl


func _climb(kind: String, seed: int, seconds: float, out_path: String) -> void:
	rng.seed = seed
	var out := FileAccess.open(out_path, FileAccess.WRITE)
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var printed := {}
	var kept := 0
	while Time.get_ticks_msec() < t_end:
		var cur := _random_level(kind)
		var cr := LevelSolver.solve(cur, 4000, 14)
		if not cr["solvable"] or cr["capped"]:
			continue
		var cs := _score(cur, cr, kind, -1)
		for it in 120:
			if Time.get_ticks_msec() >= t_end:
				break
			var nx := _mutate(cur, kind)
			var nr := LevelSolver.solve(nx, 4000, 14)
			if not nr["solvable"] or nr["capped"]:
				continue
			var candidate: bool = int(nr["ends"]) == 1 and int(nr["length"]) >= _min_len(kind)
			var ine := -1
			if candidate:
				ine = LevelSolver.essential(nx, nr, 4000)["inessential"].size()
			var ns := _score(nx, nr, kind, ine)
			if ns >= cs:
				cur = nx
				cr = nr
				cs = ns
				if candidate and ine == 0:
					var key := JSON.stringify([cur["blocks"], cur["holds"], cur["pistons"]])
					if not printed.has(key):
						printed[key] = true
						kept += 1
						cur["solution"] = " ".join(PackedStringArray(cr["path"]))
						out.store_line(JSON.stringify({"kind": kind, "length": cr["length"], "states": cr["states"], "level": cur}))
						out.flush()
	print("%s climb: kept %d" % [kind, kept])


func _score(lvl: Dictionary, r: Dictionary, kind: String, inessential: int) -> float:
	var s := float(r["length"]) * 10.0
	if int(r["ends"]) == 1:
		s += 25.0
	s -= LevelSolver.pieces(lvl).size() * 2.0
	if inessential >= 0:
		s -= inessential * 8.0
	else:
		s -= 12.0
	return s
