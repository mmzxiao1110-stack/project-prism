extends SceneTree
## Generates one campaign level from a spec, through the real rules
## (LevelState). Simulated annealing over layouts; each layout is scored by a
## full search of its states (moves R L D U and E; after each, everything
## settles, like a patient player).
##   godot --headless --path . --script res://tools/prism_lab/gen_level.gd -- <spec.json> <out.json>
##
## Spec (JSON):
##   name       the level's name
##   w, h       size
##   players    number of cats (default 1)
##   palette    {type: weight}: the blocks that may appear (see TYPES); the
##              prism is always added
##   max        {type: n}: most of a type (default 3; the prism is always 1)
##   need       [types]: present at least once (default: every palette type)
##   use        [types]: each must change on the shortest solution
##   moves      [lo, hi]: the solution length aimed for
##   mode       "intro" (small, clean, one idea) or "deep" (long, many dead ends)
##   seconds    search time; seed: random seed; cap: most states searched

const MOVES := ["R", "L", "D", "U", "E"]
const DIRV := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}
# Main-layer tokens: block codes, 1000 + hold code, 2000 + piston direction.
const T_PRISM := 1300
const RIDERS := [-1, 12, 1000, 1001, 1002, 1100, 1300]
const TYPES := {
	"black": 8, "red": 1, "blue": 2, "small": 12, "power": 7, "grey": 0, "slime": 19,
	"teleport": 13, "null": 9, "blinker": 11, "switch": 17, "index": 18, "kill": 10,
	"jblack": 1000, "jred": 1001, "jblue": 1002, "jwild": 1100, "prism": 1300,
	"piston": 2000, "belt": -100, "toggle": -105,
}

var W := 6
var H := 5
var NP := 1
var spec := {}
var palette := {}     # type -> weight
var caps := {}
var need := []
var use := []
var lo := 6
var hi := 16
var deep := false
var cap := 8000
var rng := RandomNumberGenerator.new()


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	spec = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var out: String = a[1]
	W = int(spec.get("w", 6))
	H = int(spec.get("h", 5))
	NP = int(spec.get("players", 1))
	palette = spec["palette"]
	palette.erase("prism")
	caps = spec.get("max", {})
	need = spec.get("need", palette.keys())
	use = spec.get("use", [])
	var mv: Array = spec.get("moves", [6, 16])
	lo = int(mv[0])
	hi = int(mv[1])
	deep = str(spec.get("mode", "intro")) == "deep"
	cap = int(spec.get("cap", 8000))
	rng.seed = int(spec.get("seed", 1))
	var secs := float(spec.get("seconds", 120))
	var cur := {}
	while cur.is_empty():
		cur = _random_layout()
	var cf := _score(cur)
	var best := cur.duplicate(true)
	var bf := cf
	var t0 := Time.get_ticks_msec()
	var it := 0
	var last_save := 0
	var stuck := 0
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		it += 1
		var frac := float(Time.get_ticks_msec() - t0) / (secs * 1000.0)
		var temp := 5.0 * (1.0 - frac) + 0.1
		var nxt := _mutate(cur)
		if nxt.is_empty():
			# stuck on an unsolvable start: a fresh random layout now and then
			if cf["f"] < -5e4 and rng.randf() < 0.05:
				var r := _random_layout()
				if not r.is_empty():
					cur = r
					cf = _score(cur)
			continue
		if cf["f"] < -5e4:
			stuck += 1
			if stuck > 25:
				stuck = 0
				var r3 := _random_layout()
				if not r3.is_empty():
					cur = r3
					cf = _score(cur)
					continue
		else:
			stuck = 0
		var nf := _score(nxt)
		if nf["f"] >= cf["f"] or rng.randf() < exp((nf["f"] - cf["f"]) / temp):
			cur = nxt
			cf = nf
			if cf["f"] > bf["f"]:
				best = cur.duplicate(true)
				bf = cf
				print("it %d  f %.1f  moves %d  states %d  dead %d  ok %s" % [it, bf["f"], bf["moves"], bf["states"], bf["dead"], bf["ok"]])
		elif cf["f"] < -5e4 and rng.randf() < 0.02:
			var r2 := _random_layout()
			if not r2.is_empty():
				cur = r2
				cf = _score(cur)
		if Time.get_ticks_msec() - last_save > 15000:
			last_save = Time.get_ticks_msec()
			_save(out, best, bf, it)
	_save(out, best, bf, it)
	print("DONE ", out, " f ", bf["f"], " moves ", bf["moves"], " ok ", bf["ok"])
	quit()


func _save(path: String, lay: Dictionary, sc: Dictionary, it: int) -> void:
	var level := _level(lay)
	level["name"] = str(spec.get("name", "Level"))
	level["search"] = {"moves": sc["moves"], "states": sc["states"], "dead": sc["dead"], "ok": sc["ok"], "iterations": it, "f": sc["f"]}
	level["solution"] = sc.get("solution", "")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(level, "\t") + "\n")
	f.close()


# ------------------------------------------------------------------ layouts

func _tok_of(t: String) -> int:
	var tok: int = TYPES[t]
	if tok == -100:
		return -100 - rng.randi_range(0, 3)   # belt: -100..-103 (direction)
	if tok == 2000:
		return 2000 + rng.randi_range(0, 3)
	return tok


func _pick() -> String:
	var total := 0.0
	for t in palette:
		total += float(palette[t])
	var r := rng.randf() * total
	for t in palette:
		r -= float(palette[t])
		if r <= 0.0:
			return t
	return palette.keys()[0]


func _put(lay: Dictionary, i: int, tok: int) -> void:
	if tok <= -100 and tok >= -103:
		lay["floor"][i] = -100 - tok
	elif tok == -105:
		lay["floor"][i] = 5
	else:
		lay["main"][i] = tok


func _random_layout() -> Dictionary:
	for attempt in 200:
		var lay := {"main": [], "floor": [], "players": []}
		for i in W * H:
			lay["main"].append(-1)
			lay["floor"].append(-1)
		var cells := range(W * H)
		_shuffle(cells)
		var k := 0
		lay["main"][cells[k]] = T_PRISM
		k += 1
		for t in need:
			if t == "prism":
				continue
			_put(lay, cells[k], _tok_of(t))
			k += 1
		var extra := rng.randi_range(0, maxi(1, W * H / 10))   # start sparse; mutations add
		for e in extra:
			if k >= cells.size() - NP:
				break
			_put(lay, cells[k], _tok_of(_pick()))
			k += 1
		for p in NP:
			lay["players"].append(cells[k])
			k += 1
		if _valid(lay):
			return lay
	return {}


func _valid(lay: Dictionary) -> bool:
	for i in W * H:
		var m: int = lay["main"][i]
		if lay["floor"][i] != -1 and not RIDERS.has(m):
			return false
	var seen := {}
	for p in lay["players"]:
		if lay["main"][p] != -1 or seen.has(p):
			return false
		seen[p] = true
	if _count(lay, "prism") != 1:
		return false
	for t in need:
		if _count(lay, t) == 0:
			return false
	for t in palette:
		if _count(lay, t) > int(caps.get(t, 3)):
			return false
	for t in TYPES:   # nothing outside the palette
		if t != "prism" and not palette.has(t) and _count(lay, t) > 0:
			return false
	return true


func _count(lay: Dictionary, t: String) -> int:
	var tok: int = TYPES[t]
	var c := 0
	for i in W * H:
		var f: int = lay["floor"][i]
		var m: int = lay["main"][i]
		if tok == -100:
			if f >= 0 and f < 4: c += 1
		elif tok == -105:
			if f == 5: c += 1
		elif tok == 2000:
			if m >= 2000: c += 1
		elif m == tok:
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
		var op := rng.randi_range(0, 7)
		var a := rng.randi_range(0, W * H - 1)
		var b := rng.randi_range(0, W * H - 1)
		match op:
			0, 1:  # swap two cells (both layers)
				var t = m["main"][a]
				m["main"][a] = m["main"][b]
				m["main"][b] = t
				var f = m["floor"][a]
				m["floor"][a] = m["floor"][b]
				m["floor"][b] = f
				for k in m["players"].size():
					if m["players"][k] == a: m["players"][k] = b
					elif m["players"][k] == b: m["players"][k] = a
			2:  # swap floor only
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
			4:  # move a cat
				m["players"][rng.randi_range(0, NP - 1)] = a
			5, 6:  # add a piece on an empty cell
				if m["main"][a] != -1 or m["players"].has(a):
					continue
				_put(m, a, _tok_of(_pick()))
			7:  # remove something (the checks keep what's needed)
				if m["main"][a] == T_PRISM:
					continue
				if rng.randf() < 0.5: m["main"][a] = -1
				else: m["floor"][a] = -1
		if _valid(m):
			return m
	return {}


func _level(lay: Dictionary) -> Dictionary:
	var L := LevelData.create(W, H)
	L["colors"] = 2
	var pl := []
	for p in lay["players"]:
		pl.append([p % W, p / W])
	L["players"] = pl
	for i in W * H:
		var x := i % W
		var y := i / W
		var m: int = lay["main"][i]
		if m >= 2000: L["pistons"][y][x] = m - 2000
		elif m >= 1000: L["holds"][y][x] = m - 1000
		elif m >= 0: L["blocks"][y][x] = m
		L["floor"][y][x] = lay["floor"][i]
	return L


# ------------------------------------------------------------------ scoring

static func _key(s: LevelState) -> int:
	# a hash, not the full state: far faster, and the solution is checked again
	# by solve.gd afterwards, so a rare collision can't slip through
	return [s.players, s.color_map, s.hold_map, s.floor_map, s.piston_map, s.head_map, s._index_bits.keys(), s.dead].hash()


func _stable(s: LevelState) -> bool:
	var snap := s.snapshot()
	var moved := s.step_round()
	s.restore(snap)
	return not moved


func _pieces(lay: Dictionary) -> int:
	var c := 0
	for i in W * H:
		if lay["main"][i] != -1: c += 1
		if lay["floor"][i] != -1: c += 1
	return c


func _score(lay: Dictionary) -> Dictionary:
	# Failures are graded, so the search can climb out of them: unsolvable
	# but small is closest to good, too big next, a machine that never
	# settles worst.
	var bad := {"f": -3e5, "moves": 0, "states": 0, "dead": 0, "ok": false}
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
		if snaps.size() > cap:
			bad["f"] = -2e5 - _pieces(lay)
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
			edges[j].append(cur)
	if first_win == -1:
		bad["f"] = -1e5 - _pieces(lay)
		bad["states"] = snaps.size()
		return bad
	var path := first_move
	var x := first_win
	while x > 0:
		path = pmove[x] + path
		x = parent[x]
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
	var missing := 0
	for t in use:
		if not used.has(t):
			missing += 1
	var n := path.length()
	var pc := _pieces(lay)
	var f := 0.0
	if deep:
		f = 3.0 * minf(n, hi) - 2.0 * maxf(0, n - hi) + 15.0 * ratio + 3.0 * log(1.0 + dead) + 1.0 * used.size() - 0.3 * pc
	else:
		f = 4.0 * minf(n, hi) - 3.0 * maxf(0, n - hi) + 8.0 * ratio + 1.5 * log(1.0 + dead) - 0.8 * pc
	if n < lo:
		f -= 6.0 * (lo - n)
	f -= 40.0 * missing
	return {"f": f, "moves": n, "states": total, "dead": dead, "ok": missing == 0 and n >= lo, "solution": path}


## Which block types change along the solution (move, change colour, power
## on or off, fire, go live, switch on, hold something, flip, carry a cat...).
func _used_types(lay: Dictionary, path: String) -> Dictionary:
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
	return used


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
		out.append([c, s.hold_map[i], s.piston_map[i], s.floor_map[i], bits, s.players.has(Vector2i(i % s.width, i / s.width))])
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
