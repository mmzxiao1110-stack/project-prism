extends SceneTree
## Searches for the hardest small level with every block in the game, through
## the real rules (LevelState). Simulated annealing over layouts; each layout
## is scored by a full search of its states (moves R L D U and E; after each,
## everything settles, like a player who waits between inputs).
##   godot --headless --path . --script res://tools/prism_lab/hardest.gd -- <seed> <seconds> <out.json> [size] [players]
## Hard = a long shortest solution, many states that can no longer win
## (wrong turns), every block type actually changing on the way, and many
## different block pairs side by side.

const SIZE_DEFAULT := 5
const CAP := 25000
const MOVES := ["R", "L", "D", "U", "E"]
const DIRV := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}

# Main-layer tokens: block codes, 1000 + hold code, 2000 + piston direction.
const T_PRISM := 1300
const RIDERS := [-1, 12, 1000, 1001, 1002, 1100, 1300]
# Every block type in the game: name -> [layer, token(s)]
const TYPES := {
	"black": 8, "red": 1, "blue": 2, "small": 12, "power": 7, "grey": 0, "slime": 19,
	"teleport": 13, "null": 9, "blinker": 11, "switch": 17, "index": 18, "kill": 10,
	"jblack": 1000, "jred": 1001, "jblue": 1002, "jwild": 1100, "prism": 1300,
	"piston": 2000, "belt": -100, "toggle": -105,
}

var N := SIZE_DEFAULT
var NP := 2
var rng := RandomNumberGenerator.new()


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	rng.seed = int(a[0]) if a.size() > 0 else 1
	var secs := float(a[1]) if a.size() > 1 else 60.0
	var out: String = a[2] if a.size() > 2 else "user://hardest.json"
	if a.size() > 3:
		N = int(a[3])
	if a.size() > 4:
		NP = int(a[4])
	var cur := _random_layout()
	var cf := _score(cur)
	var best := cur.duplicate(true)
	var bf := cf
	var t0 := Time.get_ticks_msec()
	var it := 0
	var last_save := 0
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		it += 1
		var frac := float(Time.get_ticks_msec() - t0) / (secs * 1000.0)
		var temp := 6.0 * (1.0 - frac) + 0.1
		var nxt := _mutate(cur)
		if nxt.is_empty():
			continue
		var nf := _score(nxt)
		if nf["f"] >= cf["f"] or rng.randf() < exp((nf["f"] - cf["f"]) / temp):
			cur = nxt
			cf = nf
			if cf["f"] > bf["f"]:
				best = cur.duplicate(true)
				bf = cf
				print("it %d  f %.1f  moves %d  states %d  dead %d (%.0f%%)  used %d/21  pairs %d" % [it, bf["f"], bf["moves"], bf["states"], bf["dead"], bf["ratio"] * 100.0, bf["used"], bf["pairs"]])
		if Time.get_ticks_msec() - last_save > 20000:
			last_save = Time.get_ticks_msec()
			_save(out, best, bf, it)
	_save(out, best, bf, it)
	quit()


func _save(path: String, lay: Dictionary, sc: Dictionary, it: int) -> void:
	var level := _level(lay)
	level["name"] = "Hardest"
	var info := sc.duplicate()
	info.erase("f_raw")
	level["search"] = info
	level["search"]["iterations"] = it
	level["solution"] = sc.get("solution", "")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(level, "\t") + "\n")
	f.close()


# ------------------------------------------------------------------ layouts

func _random_layout() -> Dictionary:
	while true:
		var lay := {"main": [], "floor": [], "players": []}
		for i in N * N:
			lay["main"].append(-1)
			lay["floor"].append(-1)
		var cells := range(N * N)
		_shuffle(cells)
		var k := 0
		for t in TYPES:
			var tok: int = TYPES[t]
			if tok == -100:
				lay["floor"][cells[k]] = rng.randi_range(0, 3)
			elif tok == -105:
				lay["floor"][cells[k]] = 5
			elif tok == 2000:
				lay["main"][cells[k]] = 2000 + rng.randi_range(0, 3)
			else:
				lay["main"][cells[k]] = tok
			k += 1
		for p in NP:
			lay["players"].append(cells[k])
			k += 1
		if _valid(lay):
			return lay
	return {}


func _valid(lay: Dictionary) -> bool:
	for i in N * N:
		var m: int = lay["main"][i]
		if lay["floor"][i] != -1 and not RIDERS.has(m):
			return false
	var seen := {}
	for p in lay["players"]:
		if lay["main"][p] != -1 or seen.has(p):
			return false
		seen[p] = true
	# every type present
	for t in TYPES:
		if _count(lay, TYPES[t]) == 0:
			return false
	return true


func _count(lay: Dictionary, tok: int) -> int:
	var c := 0
	for i in N * N:
		if tok == -100:
			if lay["floor"][i] >= 0 and lay["floor"][i] < 4: c += 1
		elif tok == -105:
			if lay["floor"][i] == 5: c += 1
		elif tok == 2000:
			if lay["main"][i] >= 2000: c += 1
		elif lay["main"][i] == tok:
			c += 1
	return c


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


func _mutate(lay: Dictionary) -> Dictionary:
	for attempt in 30:
		var m := lay.duplicate(true)
		var op := rng.randi_range(0, 6)
		var a := rng.randi_range(0, N * N - 1)
		var b := rng.randi_range(0, N * N - 1)
		match op:
			0, 1:  # swap main tokens
				var t = m["main"][a]
				m["main"][a] = m["main"][b]
				m["main"][b] = t
				# players follow nothing: a player on a now-occupied cell swaps too
				for k in m["players"].size():
					if m["players"][k] == a: m["players"][k] = b
					elif m["players"][k] == b: m["players"][k] = a
			2:  # swap floor tokens
				var t = m["floor"][a]
				m["floor"][a] = m["floor"][b]
				m["floor"][b] = t
			3:  # turn a piston or a belt
				if m["main"][a] >= 2000:
					m["main"][a] = 2000 + rng.randi_range(0, 3)
				elif m["floor"][a] >= 0 and m["floor"][a] < 4:
					m["floor"][a] = rng.randi_range(0, 3)
				else:
					continue
			4:  # move a player
				m["players"][rng.randi_range(0, NP - 1)] = a
			5:  # add a duplicate on an empty cell
				if m["main"][a] != -1 or m["players"].has(a):
					continue
				var keys := TYPES.keys()
				var tok: int = TYPES[keys[rng.randi_range(0, keys.size() - 1)]]
				if tok == T_PRISM:
					continue
				if tok == -100: m["floor"][a] = rng.randi_range(0, 3)
				elif tok == -105: m["floor"][a] = 5
				elif tok == 2000: m["main"][a] = 2000 + rng.randi_range(0, 3)
				else: m["main"][a] = tok
			6:  # remove something (the check keeps one of each type)
				if rng.randf() < 0.5: m["main"][a] = -1
				else: m["floor"][a] = -1
		if _valid(m):
			return m
	return {}


func _level(lay: Dictionary) -> Dictionary:
	var L := LevelData.create(N, N)
	L["colors"] = 2
	var pl := []
	for p in lay["players"]:
		pl.append([p % N, p / N])
	L["players"] = pl
	for i in N * N:
		var x := i % N
		var y := i / N
		var m: int = lay["main"][i]
		if m >= 2000: L["pistons"][y][x] = m - 2000
		elif m >= 1000: L["holds"][y][x] = m - 1000
		elif m >= 0: L["blocks"][y][x] = m
		L["floor"][y][x] = lay["floor"][i]
	return L


# ------------------------------------------------------------------ scoring

static func _key(s: LevelState) -> String:
	return "%s|%s|%s|%s|%s|%s|%s|%s" % [s.players, s.color_map, s.hold_map, s.floor_map, s.piston_map, s.head_map, s._index_bits.keys(), s.dead]


func _pairs(lay: Dictionary) -> int:
	var names := []
	for i in N * N:
		var here := []
		var m: int = lay["main"][i]
		for t in TYPES:
			var tok: int = TYPES[t]
			if (tok == 2000 and m >= 2000) or (tok >= 0 and tok < 2000 and m == tok):
				here.append(t)
		var f: int = lay["floor"][i]
		if f >= 0 and f < 4: here.append("belt")
		if f == 5: here.append("toggle")
		if lay["players"].has(i): here.append("nano")
		names.append(here)
	var pairs := {}
	for i in N * N:
		for a in names[i]:
			for b in names[i]:
				if a < b: pairs[a + "+" + b] = true
		for nb in [i + 1, i + N]:
			if (nb == i + 1 and i % N == N - 1) or nb >= N * N:
				continue
			for a in names[i]:
				for b in names[nb]:
					if a != b:
						pairs[(a + "+" + b) if a < b else (b + "+" + a)] = true
	return pairs.size()


func _stable(s: LevelState) -> bool:
	var snap := s.snapshot()
	var moved := s.step_round()
	s.restore(snap)
	return not moved


func _score(lay: Dictionary) -> Dictionary:
	var bad := {"f": -1e9, "moves": 0, "states": 0, "dead": 0, "ratio": 0.0, "used": 0, "pairs": 0}
	var s := LevelState.from_level(_level(lay))
	if s.is_won() or s.dead or not _stable(s):
		return bad
	var start := s.snapshot()
	var keys := {_key(s): 0}
	var keystr: Array = [_key(s)]
	var snaps: Array = [start]
	var parent: Array = [-1]
	var pmove: Array = [""]
	var edges: Array = [[]]
	var wins := {}
	var first_win := -1
	var first_move := ""
	var head := 0
	while head < snaps.size():
		if snaps.size() > CAP:
			return bad
		var cur := head
		head += 1
		for mv in MOVES:
			s.restore(snaps[cur])
			var moved := true
			if mv == "E":
				s.interact()
				moved = _key(s) != keystr[cur]
			else:
				moved = s.try_move(DIRV[mv])
			if not moved:
				continue
			if not _stable(s):
				return bad   # a machine that never settles: timing would matter
			if s.dead:
				continue
			if s.is_won():
				wins[cur] = true
				if first_win == -1:
					first_win = cur
					first_move = mv
				continue
			var k := _key(s)
			var j: int = keys.get(k, -1)
			if j == -1:
				j = snaps.size()
				keys[k] = j
				keystr.append(k)
				snaps.append(s.snapshot())
				parent.append(cur)
				pmove.append(mv)
				edges.append([])
			edges[j].append(cur)   # reverse edge: from cur we reach j
	if first_win == -1:
		return bad
	var path := first_move
	var x := first_win
	while x > 0:
		path = pmove[x] + path
		x = parent[x]
	# states that can still win
	var good := {}
	var stack: Array = wins.keys()
	for w in stack:
		good[w] = true
	while not stack.is_empty():
		var y: int = stack.pop_back()
		for p in edges[y]:
			if not good.has(p):
				good[p] = true
				stack.append(p)
	var total := snaps.size()
	var dead := total - good.size()
	var ratio := float(dead) / float(total)
	var used := _used_types(lay, path)
	var pairs := _pairs(lay)
	var f := 3.0 * path.length() + 15.0 * ratio + 3.0 * log(1.0 + dead) + 1.5 * used + 0.3 * pairs
	return {"f": f, "moves": path.length(), "states": total, "dead": dead, "ratio": ratio, "used": used, "pairs": pairs, "solution": path}


func _key_of(snap: Dictionary, s: LevelState) -> String:
	var keep := s.snapshot()
	s.restore(snap)
	var k := _key(s)
	s.restore(keep)
	return k


## How many block types change along the solution (move, change colour, power
## on or off, fire, go live, switch on, hold something, flip...).
func _used_types(lay: Dictionary, path: String) -> int:
	var s := LevelState.from_level(_level(lay))
	var used := {}
	var prev := _sig(s)
	for mv in path:
		if mv == "E":
			s.interact()
		else:
			s.try_move(DIRV[mv])
		var now := _sig(s)
		for i in now.size():
			if now[i] != prev[i]:
				for t in _types_at(prev[i]) + _types_at(now[i]):
					used[t] = true
		prev = now
	return used.size()


func _sig(s: LevelState) -> Array:
	var out := []
	for i in s.color_map.size():
		var c := s.color_map[i]
		var bits := 0
		if c == LevelState.POWER and s.power_working(i): bits |= 1
		if c == LevelState.KILL and s.kill_live(i): bits |= 2
		if s.is_belt(i) and s.belt_on(i): bits |= 4
		if s.hold_map[i] != -1 and s.hold_map[i] != LevelState.PRISM and s.hold_is_holding(i): bits |= 8
		if s.piston_map[i] != -1 and s.is_extended(i): bits |= 16
		if LevelState.is_observer(c):
			for p in s.sensor_powers(i):
				if s.power_working(p): bits |= 32
		out.append([c, s.hold_map[i], s.piston_map[i], s.floor_map[i], bits])
	return out


func _types_at(v: Array) -> Array:
	var out := []
	var c: int = v[0]
	for t in TYPES:
		var tok: int = TYPES[t]
		if tok >= 0 and tok < 1000 and c == tok: out.append(t)
	if c == LevelState.TOGGLE: out.append("toggle")
	if c >= LevelState.BELT_BLOCK and c < LevelState.BELT_BLOCK + 4: out.append("belt")
	var h: int = v[1]
	if h != -1:
		for t in TYPES:
			if TYPES[t] == 1000 + h: out.append(t)
	if v[2] != -1: out.append("piston")
	if v[3] >= 0 and v[3] < 4: out.append("belt")
	if v[3] == 5: out.append("toggle")
	return out
