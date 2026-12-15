extends SceneTree
## Level generator for any map's pieces (the game's own rules, LevelState).
##
##   godot --headless --path . -s tools/level_forge/gen.gd -- <config.json>
##
## Config: {"w": 7, "h": 6, "secs": 300, "cap": 6000, "seed": 1,
##          "bag": {"": 14, "k": 6, "r": 2, ...},   piece -> weight
##          "req": ["K", "T"],                        must be in the level, each one needed
##          "name": "...", "out": "path.json", "theme": "dream"}
## Pieces (one char each):
##   k black  J black junction  1 red junction  2 blue junction  w wild junction
##   r red  b blue  P power  N null  K kill  O blinker  S switch  I index
##   o small  T teleport  g grey  L slime  > < v ^ pistons
##   } { ! ~ belts (right left down up)  f toggle (off)   @ Nano  * prism
##
## It hill-climbs for: a long shortest solution, many dead-end positions, few
## different shortest solutions. A candidate only counts if every required
## piece is in it and needed for what it does (the level is unsolvable with
## that piece turned into its plain version: a black block, a black junction,
## or bare floor). At the end every other piece that isn't needed is
## removed (cleaner levels), and the level is written with its solution.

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

var rng := RandomNumberGenerator.new()
var W := 7
var H := 6
var CAP := 6000
var BAG := []
var REQ := []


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


func solvable(g: Array) -> bool:
	var r := analyse(make(g), false)
	return r.has("moves") or r.has("big")   # too big counts as maybe solvable


func score(r: Dictionary) -> float:
	if not r.has("moves"):
		return -1.0
	return 10.0 * r["moves"] - 8.0 * log(float(r["ways"])) / log(2.0)


func count(g: Array, ch: String) -> int:
	var n := 0
	for row in g:
		for c in row:
			if c == ch:
				n += 1
	return n


## How far from "every required kind of piece is there and matters for what
## it does": 0 is fine; a missing kind counts 3, a kind that doesn't matter
## (see kind_matters) counts 1.
func required_miss(g: Array) -> int:
	var miss := 0
	var base := analyse(make(g), false)
	var moves: int = base.get("moves", 0)
	for ch in REQ:
		if count(g, ch) == 0:
			miss += 3
			continue
		if not kind_matters(g, ch, moves):
			miss += 1
	return miss


## Does this kind's ability matter? Every cell of it turned into its plain
## version (see plain()): the level must not solve any more, or solve in
## fewer moves (it made the puzzle what it is: a hazard, a tool).
func kind_matters(g: Array, ch: String, moves: int) -> bool:
	var h := copy(g)
	for y in H:
		for x in W:
			if h[y][x] == ch:
				h[y][x] = plain(ch)
	var r := analyse(make(h), false)
	if r.has("big"):
		return false
	return not r.has("moves") or r["moves"] < moves


## The required kinds the level can do without (for the log).
func missed(g: Array) -> String:
	var out := []
	var moves: int = analyse(make(g), false).get("moves", 0)
	for ch in REQ:
		if count(g, ch) == 0 or not kind_matters(g, ch, moves):
			out.append(ch)
	return "" if out.is_empty() else "unneeded: " + ",".join(out)


func plain(ch: String) -> String:
	match PIECES[ch][0]:
		"holds": return "J"
		"floor": return ""
	return "k"


func required_ok(g: Array) -> bool:
	return required_miss(g) == 0


func copy(g: Array) -> Array:
	var h := []
	for row in g:
		h.append(row.duplicate())
	return h


func place(g: Array, ch: String) -> void:
	for t in 200:
		var x := rng.randi() % W
		var y := rng.randi() % H
		if not g[y][x] in ["@", "*"]:
			g[y][x] = ch
			return


## A small working setup for a piece that needs one (a live kill block, a lit
## toggle, a piston with a lit junction behind it, a running belt, an
## observer with its output, a null on a blob), as [dx, dy, piece].
func motif(ch: String) -> Array:
	var j := "1"
	var c := "r"
	if REQ.has("2"):
		j = "2"
		c = "b"
	elif REQ.has("w"):
		j = "w"
	match ch:
		"K", "f":
			return [[0, 0, j], [1, 0, c], [2, 0, "P"], [0, 1, ch]]
		">":
			return [[1, 0, ">"], [0, 0, j], [0, 1, c], [1, 1, "P"]]
		"<":
			return [[0, 0, "<"], [1, 0, j], [1, 1, c], [0, 1, "P"]]
		"^":
			return [[0, 0, "^"], [0, 1, j], [1, 1, c], [2, 1, "P"]]
		"v":
			return [[0, 1, "v"], [0, 0, j], [1, 0, c], [2, 0, "P"]]
		"}", "{":
			return [[0, 0, ch], [1, 0, ch], [0, 1, "P"]]
		"!", "~":
			return [[0, 0, ch], [0, 1, ch], [1, 0, "P"]]
		"O", "S", "I":
			# its output power block drives a blob, a junction and a kill block
			return [[0, 0, ch], [1, 0, "P"], [2, 0, c], [3, 0, j], [3, 1, "K"]]
		"N":
			return [[0, 0, "N"], [1, 0, c], [2, 0, "P"]]
	return [[0, 0, ch]]


func put_motif(g: Array, ch: String) -> void:
	var m := motif(ch)
	var mw := 0
	var mh := 0
	for p in m:
		mw = maxi(mw, p[0] + 1)
		mh = maxi(mh, p[1] + 1)
	var x0 := rng.randi() % maxi(1, W - mw + 1)
	var y0 := rng.randi() % maxi(1, H - mh + 1)
	for p in m:
		g[y0 + p[1]][x0 + p[0]] = p[2]


func rand_grid() -> Array:
	var g := []
	for y in H:
		var row := []
		for x in W:
			row.append(BAG[rng.randi() % BAG.size()])
		g.append(row)
	for ch in REQ:
		put_motif(g, ch)
	for ch in REQ:
		if count(g, ch) == 0:
			place(g, ch)
	place(g, "@")
	place(g, "*")
	return g


func mutate(g: Array) -> Array:
	var h := copy(g)
	for k in rng.randi_range(1, 3):
		var x := rng.randi() % W
		var y := rng.randi() % H
		if h[y][x] in ["@", "*"]:
			var ch: String = h[y][x]
			h[y][x] = ""
			place(h, ch)
		else:
			h[y][x] = BAG[rng.randi() % BAG.size()]
	return h


## Removes every piece (not walls, not required, not the Nano or prism) the
## level doesn't need: if it still solves the same way, it goes.
func prune(g: Array, r: Dictionary) -> Array:
	var changed := true
	while changed:
		changed = false
		for y in H:
			for x in W:
				var ch: String = g[y][x]
				if ch == "" or ch in ["@", "*"]:
					continue   # (walls and required pieces too, if the level stays the same without them)
				var h := copy(g)
				h[y][x] = ""
				var r2 := analyse(make(h))
				if r2.has("moves") and r2["moves"] >= r["moves"] and r2["ways"] <= r["ways"] and required_ok(h):
					g = h
					r = r2
					changed = true
	return g


func _init() -> void:
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	W = int(cfg.get("w", 7))
	H = int(cfg.get("h", 6))
	CAP = int(cfg.get("cap", 6000))
	rng.seed = int(cfg.get("seed", 1))
	REQ = cfg.get("req", [])
	var bag: Dictionary = cfg["bag"]
	for k in bag:
		for i in int(bag[k]):
			BAG.append(k)
	var secs := float(cfg.get("secs", 300))
	var t0 := Time.get_ticks_msec()
	var best_g := []
	var best_s := -1e9
	var best_r := {}
	var best_miss := 99
	var ok_g := []      # the best level so far with every required piece needed
	var ok_s := -1e9
	var ok_r := {}
	var tries := 0
	var stale := 0
	while (Time.get_ticks_msec() - t0) < secs * 1000.0:
		tries += 1
		var g := rand_grid() if (best_g.is_empty() or rng.randf() < 0.03) else mutate(best_g)
		if best_miss > 0:
			# still looking for a level where every required kind is needed:
			# the quick search (stops at the first win) is enough to compare
			var q := analyse(make(g), false)
			if not q.has("moves"):
				continue
			var m := required_miss(g)
			var qs: float = 10.0 * q["moves"]
			if m > best_miss or (m == best_miss and qs < best_s):
				stale += 1
				if stale > 400:
					best_g = []
					best_miss = 99
					best_s = -1e9
					stale = 0
				continue
			stale = 0
			best_g = g
			best_s = qs
			best_miss = m
			print("%4.0fs tries %d miss %d moves %d %s" % [(Time.get_ticks_msec() - t0) / 1000.0, tries, m, q["moves"], missed(g)])
			if m == 0:
				var full := analyse(make(g))
				if full.has("moves"):
					best_s = score(full)
					best_r = full
					ok_g = g
					ok_s = best_s
					ok_r = full
				else:
					best_miss = 1   # too big to check fully: keep looking
			continue
		var r := analyse(make(g))
		var base := score(r)
		if base < 0.0:
			continue
		# fewer unneeded required pieces first, then the better score
		if best_miss == 0 and base < best_s:
			stale += 1
			continue
		var miss := required_miss(g)
		if miss > best_miss or (miss == best_miss and base < best_s):
			stale += 1
			if stale > 250 and best_miss > 0:
				best_g = []   # stuck: start again from a fresh random level
				best_miss = 99
				best_s = -1e9
				stale = 0
			continue
		if miss < best_miss or base > best_s:
			stale = 0
			print("%4.0fs tries %d miss %d score %.1f moves %d ways %d states %d %s" % [
				(Time.get_ticks_msec() - t0) / 1000.0, tries, miss, base, r["moves"], r["ways"], r["states"], missed(g)])
		best_g = g
		best_s = base
		best_r = r
		best_miss = miss
		if miss == 0 and base >= ok_s:
			ok_g = g
			ok_s = base
			ok_r = r
	best_g = ok_g
	best_r = ok_r
	if best_g.is_empty():
		print("NOTHING FOUND")
		quit()
		return
	best_g = prune(best_g, best_r)
	best_r = analyse(make(best_g))
	var L := make(best_g, str(cfg.get("name", "Level")))
	L["solution"] = best_r["path"]
	var f := FileAccess.open(str(cfg["out"]), FileAccess.WRITE)
	f.store_string(LevelData.to_json(L))
	f.close()
	print("WROTE %s moves %d ways %d dead %d states %d tries %d" % [cfg["out"], best_r["moves"], best_r["ways"],
		best_r["dead"], best_r["states"], tries])
	for y in H:
		var row := ""
		for x in W:
			row += best_g[y][x] if best_g[y][x] != "" else "."
		print("  ", row)
	quit()
