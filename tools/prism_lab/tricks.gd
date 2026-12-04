extends SceneTree
## The aha miner, part 2: replays every level's solution with the real rules
## and tags the tricks it relies on. prism_sim's "mine" mode finds the levels
## (one solution, every piece essential); this sorts them by idea.
##
##   godot --headless --path . -s res://tools/prism_lab/tricks.gd -- IN.jsonl OUT.jsonl
##
## IN: one {"level": {...}} per line (prism_sim output).
## OUT: the same lines plus "tricks": [names] and "pieces": count.

const DIRS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}


static func _settle(s: LevelState) -> Dictionary:
	## Runs the pistons to rest, noting what they did on the way.
	var info := {"rounds": 0, "pushed_player": false, "moved_prism": false, "moved_hold": false, "pulled": false}
	var prism := s.hold_map.find(LevelState.PRISM)
	for r in LevelState.MAX_SETTLE_ROUNDS:
		var before := s.snapshot()
		var p0 := s.player
		var heads0 := s.head_map.duplicate()
		if not s.step_round():
			break
		info["rounds"] += 1
		if s.player != p0:
			info["pushed_player"] = true
		if s.hold_map.find(LevelState.PRISM) != prism:
			info["moved_prism"] = true
			prism = s.hold_map.find(LevelState.PRISM)
		var holds_before: PackedInt32Array = before["hold"]
		for i in s.hold_map.size():
			if s.hold_map[i] != holds_before[i] and s.hold_map[i] != LevelState.PRISM and holds_before[i] != LevelState.PRISM:
				info["moved_hold"] = true
		# A retraction that dragged something back with it.
		var retracted := false
		for i in heads0.size():
			if heads0[i] != LevelState.EMPTY and s.head_map[i] == LevelState.EMPTY:
				retracted = true
		var colors_before: PackedInt32Array = before["color"]
		if retracted and (s.color_map != colors_before or s.hold_map != holds_before):
			info["pulled"] = true
	return info


static func _bedrock_count(s: LevelState) -> int:
	var k := 0
	for i in s.color_map.size():
		if s.is_immovable(i):
			k += 1
	return k


static func _powered_count(s: LevelState) -> int:
	var k := 0
	for i in s.color_map.size():
		if s.block_powered(i):
			k += 1
	return k


static func _on_holds(s: LevelState) -> int:
	var k := 0
	for i in s.hold_map.size():
		if s.hold_on(i):
			k += 1
	return k


static func tag(level: Dictionary) -> Array:
	var tricks := {}
	var s := LevelState.from_level(level, false)
	s.auto_settle = false
	_settle(s)
	var prism_start := s.hold_map.find(LevelState.PRISM)
	for mv in str(level.get("solution", "")).split(" ", false):
		var xy: PackedStringArray = mv.substr(2).split(",")
		var at := Vector2i(int(xy[0]), int(xy[1]))
		var rock0 := _bedrock_count(s)
		var pow0 := _powered_count(s)
		var on0 := _on_holds(s)
		if mv.begins_with("E"):
			tricks["E: colour flip"] = true
			s.player = at
			if not s.frozen_cells().is_empty():
				tricks["null block freezes a group"] = true
			# Would E from somewhere else have done the same thing?
			var region := LevelSolver._region(s)
			var other := LevelState.from_level(level, false)
			other.restore(s.snapshot())
			other.auto_settle = false
			var differs := false
			s.interact()
			var info := _settle(s)
			for i in region.size():
				if region[i] == 1 and other.hold_map[i] != LevelState.PRISM and i != s.idx(at):
					var o := LevelState.from_level(level, false)
					o.restore(other.snapshot())
					o.auto_settle = false
					o.player = o.cell(i)
					o.interact()
					_settle(o)
					if o.color_map != s.color_map or o.hold_map != s.hold_map or o.piston_map != s.piston_map:
						differs = true
						break
			if differs:
				tricks["E: where you stand matters"] = true
			if info["rounds"] > 0:
				tricks["E fires a piston"] = true
			_note_settle(info, tricks)
		else:
			var d: Vector2i = DIRS[mv[0]]
			s.player = at
			var t := at + d
			var group := s._push_group(s.idx(t), LevelState.DIRS.find(d), false)
			var straight := 0
			var c := t
			while s.in_bounds(c) and s.occupied(s.idx(c)):
				straight += 1
				c += d
			if group.size() > straight:
				tricks["grey lever (grey drags what it sticks to)"] = true
			for a in group:
				if a < 0:
					continue
				if s.color_map[a] == LevelState.OFF:
					for dd in LevelState.DIRS:
						var nb := s.cell(a) + dd
						if s.in_bounds(nb) and s.hold_map[s.idx(nb)] != LevelState.EMPTY and not group.has(s.idx(nb)):
							tricks["grey comes away from a hold"] = true
				if s.piston_map[a] != LevelState.EMPTY:
					tricks["push a piston"] = true
					if s.head_map[s.idx(t)] != LevelState.EMPTY:
						tricks["push a piston by its head"] = true
				if s.color_map[a] == LevelState.POWER:
					tricks["move a power block"] = true
				if s.color_map[a] == LevelState.NULL_BLOCK:
					tricks["move a null block"] = true
				if s.color_map[a] == LevelState.BLACK:
					tricks["push black blocks"] = true
			s.try_move(d)
			var info2 := _settle(s)
			if info2["rounds"] > 0:
				tricks["a push fires a piston"] = true
			_note_settle(info2, tricks)
		var rock1 := _bedrock_count(s)
		if rock1 < rock0:
			tricks["free a bedrock wall"] = true
		elif rock1 > rock0:
			tricks["make a bedrock wall"] = true
		if _powered_count(s) != pow0:
			tricks["power a group on/off"] = true
		if _on_holds(s) < on0:
			tricks["switch a hold off"] = true
	if s.hold_map.find(LevelState.PRISM) != prism_start:
		tricks["prism carried by pistons"] = true
	return tricks.keys()


static func _note_settle(info: Dictionary, tricks: Dictionary) -> void:
	if info["pushed_player"]:
		tricks["a piston shoves the player"] = true
	if info["moved_prism"]:
		tricks["a piston pushes the prism"] = true
	if info["moved_hold"]:
		tricks["a piston moves a hold"] = true
	if info["pulled"]:
		tricks["sticky retraction pulls something back"] = true
	if info["rounds"] >= 3:
		tricks["chain reaction (pistons set off pistons)"] = true


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var inp := FileAccess.open(a[0], FileAccess.READ)
	var out := FileAccess.open(a[1], FileAccess.WRITE)
	var n := 0
	while not inp.eof_reached():
		var line := inp.get_line().strip_edges()
		if line == "":
			continue
		var d = JSON.parse_string(line)
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var lvl := LevelData.from_json(JSON.stringify(d["level"]))
		if lvl.is_empty():
			continue
		d["tricks"] = tag(lvl)
		d["pieces"] = LevelSolver.pieces(lvl).size()
		out.store_line(JSON.stringify(d))
		n += 1
	print("tagged %d levels" % n)
	quit()
