class_name LevelSolver
extends RefCounted
## Breadth-first solver for puzzle levels, using the real game rules
## (LevelState). Walking is free: a "move" is a push (from anywhere the player
## can walk to) or an E press. After every move the pistons run tick by tick
## until they settle. The level is won once the player can walk up to the
## prism and step onto it.
##
##   solve(level)       -> {solvable, length, count, ends, path, states, capped}
##   essential(level)   -> per piece: does removing it change the puzzle?
##
## "count" is the number of different shortest move sequences, counted by the
## board states they pass through (capped at 2). "ends" is the number of
## different boards those shortest solutions end on: 1 means there's only one
## solution (the order of independent moves doesn't make a new one).

const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const DIR_LETTERS := ["R", "L", "D", "U"]


static func _region(s: LevelState) -> PackedByteArray:
	var n := s.width * s.height
	var seen := PackedByteArray()
	seen.resize(n)
	seen.fill(0)
	if not s.in_bounds(s.player):
		return seen
	var stack: Array[Vector2i] = [s.player]
	seen[s.idx(s.player)] = 1
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d in DIRS:
			var nb := c + d
			if s.in_bounds(nb) and seen[s.idx(nb)] == 0 and (not s.occupied(s.idx(nb)) or s.hold_map[s.idx(nb)] == LevelState.PRISM
					or (s.color_map[s.idx(nb)] == LevelState.KILL and not s.kill_live(s.idx(nb)))):
				seen[s.idx(nb)] = 1
				stack.append(nb)
	return seen


static func _key(s: LevelState, region: PackedByteArray) -> String:
	var first := region.find(1)
	var b := PackedByteArray()
	b.append_array(s.color_map.to_byte_array())
	b.append_array(s.hold_map.to_byte_array())
	b.append_array(s.piston_map.to_byte_array())
	b.append_array(s.head_map.to_byte_array())
	return b.hex_encode() + ":" + str(first)


static func _canonical(s: LevelState, region: PackedByteArray) -> void:
	var first := region.find(1)
	if first >= 0:
		s.player = s.cell(first)


## Solves `level`. Returns a Dictionary (see the top of this file).
## Runs the pistons tick by tick until nothing moves.
static func _settle(s: LevelState) -> void:
	for round in LevelState.MAX_SETTLE_ROUNDS:
		if not s.step_round():
			return


## Can the player walk onto the prism?
static func _touches(s: LevelState, region: PackedByteArray) -> bool:
	var p := s.hold_map.find(LevelState.PRISM)
	if p < 0:
		return s.is_won()
	return region[p] == 1


static func solve(level: Dictionary, max_states := 40000, max_depth := 40) -> Dictionary:
	var s := LevelState.from_level(level, false)
	s.auto_settle = false
	_settle(s)
	var out := {"solvable": false, "length": -1, "count": 0, "ends": 0, "path": [], "states": 0, "capped": false}
	var reg := _region(s)
	var won_at_start := _touches(s, reg)
	_canonical(s, reg)
	if won_at_start:
		out["solvable"] = true
		out["length"] = 0
		out["count"] = 1
		out["ends"] = 1
		return out
	var start_key := _key(s, reg)
	var info := {start_key: {"depth": 0, "count": 1, "parent": "", "move": ""}}
	var frontier: Array = [[start_key, s.snapshot(), reg]]
	var depth := 0
	var winners: Array = []
	while not frontier.is_empty() and depth < max_depth and winners.is_empty():
		depth += 1
		var next_frontier: Array = []
		for item in frontier:
			var key: String = item[0]
			var snap: Dictionary = item[1]
			var region: PackedByteArray = item[2]
			var parent_count: int = info[key]["count"]
			var seen_children := {}
			for move in _moves(s, snap, region):
				var child_key: String = move[0]
				if seen_children.has(child_key):
					continue  # two pushes that end in the same state are the same move
				seen_children[child_key] = true
				if not info.has(child_key):
					info[child_key] = {"depth": depth, "count": parent_count, "parent": key, "move": move[1]}
					if move[3]:
						winners.append(child_key)
					else:
						next_frontier.append([child_key, move[2], move[4]])
				elif info[child_key]["depth"] == depth:
					info[child_key]["count"] = mini(2, int(info[child_key]["count"]) + parent_count)
			if info.size() > max_states:
				out["capped"] = true
				break
		if out["capped"]:
			break
		frontier = next_frontier
	out["states"] = info.size()
	if winners.is_empty():
		return out
	var total := 0
	for w in winners:
		total += int(info[w]["count"])
	out["solvable"] = true
	out["length"] = depth
	out["count"] = mini(total, 2)
	var ends := {}
	for w in winners:
		ends[(w as String).get_slice(":", 0)] = true
	out["ends"] = ends.size()
	var path := []
	var k: String = winners[0]
	while info[k]["parent"] != "":
		path.push_front(info[k]["move"])
		k = info[k]["parent"]
	out["path"] = path
	return out


## Every move from a state: [child_key, label, child_snapshot, won, child_region].
static func _moves(s: LevelState, snap: Dictionary, region: PackedByteArray) -> Array:
	var out := []
	var n := region.size()
	for i in n:
		if region[i] == 0:
			continue
		var c := Vector2i(i % s.width, i / s.width)
		for d in 4:
			var t := c + DIRS[d]
			if not s.in_bounds(t):
				continue
			s.restore(snap)
			if not s.occupied(s.idx(t)) or s.hold_map[s.idx(t)] != LevelState.EMPTY or s.color_map[s.idx(t)] == LevelState.KILL:
				continue  # nothing there, a hold (the player can't push holds), or a kill block (walk / pop)
			s.player = c
			if not s.try_move(DIRS[d]):
				continue
			_settle(s)
			if s.dead:
				continue  # popped on a kill block: not a way forward
			var r := _region(s)
			var won := _touches(s, r)
			_canonical(s, r)
			out.append([_key(s, r), "%s@%d,%d" % [DIR_LETTERS[d], c.x, c.y], s.snapshot(), won, r])
	# E, from every cell the player can reach: where they stand matters (a
	# piston can push them, or be blocked by them).
	for i in n:
		if region[i] == 0 or s.hold_map[i] == LevelState.PRISM:
			continue
		s.restore(snap)
		s.player = Vector2i(i % s.width, i / s.width)
		var before := s.color_map.duplicate()
		s.interact()
		_settle(s)
		if s.dead:
			continue
		var r2 := _region(s)
		var won_e := _touches(s, r2)
		if s.color_map != before or r2 != region:
			_canonical(s, r2)
			out.append([_key(s, r2), "E@%d,%d" % [i % s.width, i / s.width], s.snapshot(), won_e, r2])
	return out


## Cells of every piece in the level (blocks, holds, pistons), world-local.
static func pieces(level: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in int(level["height"]):
		for x in int(level["width"]):
			if int(level["blocks"][y][x]) != -1 or int(level["holds"][y][x]) != -1 or int(level["pistons"][y][x]) != -1:
				out.append(Vector2i(x, y))
	return out


static func without(level: Dictionary, c: Vector2i) -> Dictionary:
	var l := LevelData.copy(level)
	l["blocks"][c.y][c.x] = -1
	l["holds"][c.y][c.x] = -1
	l["pistons"][c.y][c.x] = -1
	return l


## Removes each piece in turn. A piece is essential if, without it, the level
## can't be solved, stops having only one solution, or is solved differently.
## Returns {all: bool, inessential: [cells]}.
static func essential(level: Dictionary, base: Dictionary, max_states := 40000) -> Dictionary:
	var bad: Array[Vector2i] = []
	for c in pieces(level):
		var r := solve(without(level, c), max_states, int(base["length"]) + 2)
		# Still the same puzzle without it: one solution, and the same one.
		if r["solvable"] and int(r["ends"]) == 1 and r["path"] == base["path"]:
			bad.append(c)
	return {"all": bad.is_empty(), "inessential": bad}
