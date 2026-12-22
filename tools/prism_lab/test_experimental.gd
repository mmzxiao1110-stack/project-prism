extends SceneTree
## Rule tests for the experimental pieces (docs/EXPERIMENTAL_RULES.txt). Run:
##   godot --headless --path . -s res://tools/prism_lab/test_experimental.gd

var fails := 0
func lvl(rows: Array, floor_rows: Array, player: Vector2i) -> Dictionary:
	var h := rows.size(); var w: int = rows[0].length()
	var L := LevelData.create(w, h)
	L["players"] = [[player.x, player.y]]
	var B := {"A": LevelState.LAMP_BLOCK, "Z": LevelState.RELAY, "W": LevelState.LIFE, "K": LevelState.KILL, "r": 1, "b": 2, "g": 0, "k": 8, "P": 7, "N": 9, "O": LevelState.SENSOR, "o": LevelState.SMALL,
		"T": LevelState.TELEPORT, "S": LevelState.SWITCH, "I": LevelState.INDEX, "L": LevelState.SLIME}
	var PI_ := {">": 0, "<": 1, "v": 2, "^": 3}
	for y in h:
		for x in w:
			var ch: String = rows[y][x]
			if B.has(ch): L["blocks"][y][x] = B[ch]
			elif ch == "h": L["holds"][y][x] = 1
			elif ch == "*": L["holds"][y][x] = 300
			elif PI_.has(ch): L["pistons"][y][x] = PI_[ch]
	for y in floor_rows.size():
		for x in floor_rows[y].length():
			var ch: String = floor_rows[y][x]
			if PI_.has(ch): L["floor"][y][x] = PI_[ch]
			elif ch == "#": L["floor"][y][x] = LevelState.FLOOR_TOGGLE
	return L
func mk(rows, floor_rows, p, settle := true) -> LevelState:
	var s := LevelState.from_level(lvl(rows, floor_rows, p))
	s.auto_settle = settle
	return s
func at(s: LevelState, x: int, y: int) -> int:
	return s.color_map[s.idx(Vector2i(x, y))]
func check(name: String, ok: bool, s: LevelState = null) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1
		if s:
			for y in s.height:
				var r := ""
				for x in s.width:
					var i := s.idx(Vector2i(x, y))
					r += ("@" if s.players.has(Vector2i(x, y)) else ("%3d" % s.color_map[i] if s.color_map[i] != -1 else ("  P" if s.piston_map[i] != -1 else ("  =" if s.head_map[i] != -1 else ("  f" if s.floor_map[i] != -1 else "  .")))))
				print(r)
const R := Vector2i.RIGHT
const L := Vector2i.LEFT
const U := Vector2i.UP
const D := Vector2i.DOWN
func _init():
	var s: LevelState
	# ---- small block
	s = mk(["..o.."], [], Vector2i(0, 0))
	s.try_move(R); s.try_move(R)
	check("player pushes a small block", at(s, 3, 0) == LevelState.SMALL and s.players[0] == Vector2i(2, 0), s)
	s = mk([".go.."], [], Vector2i(0, 0))
	s.try_move(R)
	check("grey pushes the small block but doesn't stick to it", at(s, 2, 0) == 0 and at(s, 3, 0) == LevelState.SMALL, s)
	# ---- belts
	s = mk([".o...", "....."], ["..>..", "....."], Vector2i(0, 0))
	check("an off belt stands up as a block", at(s, 2, 0) == LevelState.BELT_BLOCK, s)
	s.try_move(R)
	check("pushing into an off belt pushes it", at(s, 2, 0) == LevelState.SMALL and at(s, 3, 0) == LevelState.BELT_BLOCK, s)
	s = mk([".....", "..P.."], [".>...", "....."], Vector2i(0, 0))
	s.try_move(R)
	check("pushed next to a power block (from its side), it lies down and turns on", at(s, 2, 0) == -1 and s.belt_on(s.idx(Vector2i(2, 0))), s)
	s = mk(["..o..", "..PN."], ["..>>.", "....."], Vector2i(0, 0))
	check("a null block touching a powered chain pauses it", s.belt_on(2) and s.belt_paused(2), s)
	s.interact()
	check("a paused belt carries nothing on E", at(s, 2, 0) == LevelState.SMALL, s)
	s = mk([".r...", "..P.."], ["..>>.", "....."], Vector2i(0, 0))
	check("red can't be pushed onto a belt", not s.try_move(R) and at(s, 1, 0) == 1, s)
	s = mk(["..o..", "..P.."], ["..>>.", "....."], Vector2i(0, 0))
	s.interact()
	check("powered belt (power on its side) carries the small block on E", at(s, 3, 0) == LevelState.SMALL, s)
	s.interact()
	check("small block rides off the end of the chain", at(s, 4, 0) == LevelState.SMALL, s)
	s = mk([".Po..", "....."], ["..>>.", "....."], Vector2i(0, 4))
	s = mk(["o....", "P...."], [">>>..", "....."], Vector2i(4, 1))
	s.interact()
	check("power at a belt's end... (here at its side: (0,1) below (0,0))", at(s, 1, 0) == LevelState.SMALL, s)
	s = mk([".o>..", "....."], [".>...", "....."], Vector2i(4, 1))
	var L2 := lvl([".o...", "....."], [".>...", "....."], Vector2i(4, 1)); L2["blocks"][0][2] = 7
	s = LevelState.from_level(L2)
	s.interact()
	check("power at the output end doesn't power the belt", at(s, 1, 0) == LevelState.SMALL, s)
	s = mk(["......", "..P..."], [">>>>..", "......"], Vector2i(0, 0))
	s.try_move(R)
	check("walking along a powered belt: 1 cell per press (no double step)", s.players[0] == Vector2i(1, 0), s)
	s = mk(["......", "..P..."], [">>>>..", "......"], Vector2i(4, 0))
	check("can't walk onto a powered belt against it", not s.try_move(L) and s.players[0] == Vector2i(4, 0), s)
	s = mk(["......", "..P..."], ["<<<<..", "......"], Vector2i(2, 0))
	check("can't walk against a powered belt you're on", not s.try_move(R), s)
	s.interact()
	check("E carries the player along the belt", s.players[0] == Vector2i(1, 0), s)
	# ---- teleport: zooms until it touches something
	s = mk([".T....k", "......."], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport zooms until it touches something", at(s, 5, 0) == LevelState.TELEPORT and at(s, 6, 0) == 8 and s.players[0] == Vector2i(1, 0), s)
	check("zoom trail recorded", s.zoom_trails.size() == 1, s)
	s = mk([".T....", "......"], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport stops at the board edge", at(s, 5, 0) == LevelState.TELEPORT, s)
	s = mk([".T..", "...."], [], Vector2i(0, 0))
	s.try_move(R)
	s.restore(s.snapshot())
	check("undo clears the trail", s.zoom_trails.is_empty(), s)
	s = mk(["..TT", "...."], [], Vector2i(0, 1))
	check("teleport sticks to nothing (not even teleport)", not s._pieces_stick(2, 3), s)
	var LT := lvl([".T...k", "...O..", "...P.."], [], Vector2i(0, 0))
	s = LevelState.from_level(LT); s.auto_settle = false
	s.try_move(R)
	check("teleport zooming past a Blinker's watched cell fires it", s.power_pulsing(s.idx(Vector2i(3, 2))), s)
	s = mk([".oT..k", ".P...."], [".>....", "......"], Vector2i(5, 1))
	s.interact()
	check("small block carried into a teleport block pushes it (it zooms)", at(s, 2, 0) == LevelState.SMALL and at(s, 4, 0) == LevelState.TELEPORT, s)
	# ---- Blinker (the sensor)
	s = mk(["rPO..", "....."], [], Vector2i(4, 1), false)
	check("power touching a sensor is linked and off", s.power_linked(1) and not s.power_working(1) and not s.block_powered(0), s)
	check("sensor looks away from its power block", s.sensor_sides(2) == [0], s)
	s.try_move(U)
	check("nothing seen yet", s._pulsing.is_empty(), s)
	s.try_move(L)
	check("player enters the watched cell: pulse", s.power_pulsing(1) and s.block_powered(0), s)
	s.step_round()
	check("pulse lasts one piston round", not s.power_pulsing(1), s)
	s.try_move(R)
	check("player leaves the watched cell: pulse", s.power_pulsing(1), s)
	s = mk(["hrPO.", "v....", "o....", "....."], [], Vector2i(4, 1), false)
	s.try_move(U)
	check("pulse armed", s.power_pulsing(2), s)
	s.step_round()
	check("piston fires on the pulse", at(s, 0, 3) == LevelState.SMALL and s.is_extended(s.idx(Vector2i(0, 1))), s)
	s.step_round()
	check("and retracts after it", not s.is_extended(s.idx(Vector2i(0, 1))), s)
	s = mk([".PO...", "......"], [], Vector2i(0, 0), false)
	s.try_move(R)
	check("a sensor pushed from its power side sends no pulse", s._pulsing.is_empty(), s)
	s = LevelState.from_level(lvl([".....", ".PO..", "....."], [], Vector2i(3, 1))); s.auto_settle = false
	s.try_move(L)
	check("a sensor pushed from its sensor side sends no pulse", s._pulsing.is_empty(), s)
	s = mk(["....", ".PO.", "...."], [], Vector2i(2, 2), false)
	s.try_move(U)
	check("sensor pushed sideways away from its power: no pulse (unlinked)", s._pulsing.is_empty(), s)
	# ---- an off kill block kills nothing
	for c in [["b", 2], ["o", LevelState.SMALL], ["P", LevelState.POWER]]:
		s = mk(["Prh>K%s..." % c[0], "........."], [], Vector2i(8, 1))
		check("off kill block driven by a piston pushes %s, burns nothing" % c[0], at(s, 5, 0) == LevelState.KILL and at(s, 6, 0) == c[1], s)
	s = mk(["Prh>Kk", "......"], [], Vector2i(5, 1))
	check("off kill block driven into a block at the edge: blocked", at(s, 4, 0) == LevelState.KILL and at(s, 5, 0) == LevelState.BLACK, s)
	# ---- teleport + kill block (T8)
	s = mk(["hrP....", "K......", "......."], [], Vector2i(6, 1))
	check("setup: T8 kill live", s.kill_live(s.idx(Vector2i(0, 1))), s)
	s = mk(["hrP....", "K..T...", "......."], [], Vector2i(4, 1))
	s.try_move(L)
	check("teleport zooming into a live kill block: both pop", at(s, 0, 1) == -1 and at(s, 3, 1) == -1 and at(s, 1, 1) == -1 and at(s, 2, 1) == -1, s)
	s = mk(["hrP....", "KT.....", "......."], [], Vector2i(2, 1))
	s.try_move(L)
	check("teleport pushed into a live kill block right next to it: both pop", at(s, 0, 1) == -1 and at(s, 1, 1) == -1 and s.players[0] == Vector2i(1, 1), s)
	s = mk(["hrP....", "KTb....", "......."], [], Vector2i(3, 1))
	s.try_move(L)
	check("teleport pushed by a block into a live kill block: both pop", at(s, 0, 1) == -1 and at(s, 1, 1) == 2 and at(s, 2, 1) == -1, s)
	s = mk([".T.K...", "......."], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport steps over an off kill block and zooms on", at(s, 3, 0) == LevelState.KILL and at(s, 6, 0) == LevelState.TELEPORT, s)
	s = mk([".T.Kk..", "......."], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport stops in front of an off kill block when the cell beyond is taken", at(s, 2, 0) == LevelState.TELEPORT and at(s, 3, 0) == LevelState.KILL, s)
	s = mk([".T.KK..", "......."], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport steps over a row of off kill blocks", at(s, 6, 0) == LevelState.TELEPORT, s)
	# ---- kill + experimental
	s = mk(["hrP..", "Ko...", "....."], [], Vector2i(4, 2))
	check("setup: kill live", s.kill_live(s.idx(Vector2i(0, 1))), s)
	s = mk(["hrP...", "Ko....", "......"], [], Vector2i(2, 1))
	s.try_move(L)
	check("small block pushed into a live kill block burns", at(s, 1, 1) == -1 and at(s, 0, 1) == LevelState.KILL, s)
	s = mk(["......", "..P...", "......"], ["......", ">>>...", "......"], Vector2i(4, 0))
	s.floor_map[s.idx(Vector2i(2, 1))] = 0
	var L4 := lvl(["..*...", "......"], [">>>...", "......"], Vector2i(5, 1)); L4["blocks"][1][1] = 7
	s = LevelState.from_level(L4)
	s.interact()
	check("the prism rides a belt", s.hold_map[s.idx(Vector2i(3, 0))] == LevelState.PRISM, s)
	var L5 := lvl([".....", "..P..", "....."], [".>>>.", ".....", "....."], Vector2i(4, 2))
	L5["holds"][0][1] = 100
	s = LevelState.from_level(L5)
	s.interact()
	check("a junction rides a conveyor belt", s.hold_map[s.idx(Vector2i(2, 0))] == LevelState.HOLD_WILD, s)
	var L6 := lvl(["hrP..", "v....", "w....", ".....", "P...."], ["....", "....", "....", ">..."], Vector2i(4, 3))
	L6["holds"][2][0] = 100
	s = LevelState.from_level(L6)
	check("a piston pushes a junction onto a belt", s.hold_map[s.idx(Vector2i(0, 3))] == LevelState.HOLD_WILD, s)
	# ---- a full loop of belts keeps turning
	var L7 := lvl([".P..", ".oo.", ".oo.", "...."], ["....", ".>v.", ".^<.", "...."], Vector2i(3, 3))
	L7["blocks"][2][1] = -1
	L7["holds"][2][1] = 100
	s = LevelState.from_level(L7)
	s.interact()
	check("a full belt loop turns: every rider moves one step round", at(s, 2, 1) == LevelState.SMALL and at(s, 2, 2) == LevelState.SMALL and at(s, 1, 2) == LevelState.SMALL and s.hold_map[s.idx(Vector2i(1, 1))] == LevelState.HOLD_WILD, s)
	s.interact()
	check("and keeps turning", s.hold_map[s.idx(Vector2i(2, 1))] == LevelState.HOLD_WILD, s)
	var L8 := lvl([".P..", ".oo.", "...."], ["....", ".><.", "...."], Vector2i(3, 2))
	s = LevelState.from_level(L8)
	check("setup: the head-on belts are on", s.belt_on(s.idx(Vector2i(1, 1))) and s.belt_on(s.idx(Vector2i(2, 1))), s)
	s.interact()
	check("two riders heading into each other just block", at(s, 1, 1) == LevelState.SMALL and at(s, 2, 1) == LevelState.SMALL, s)
	# ---- sensors with 2, 3, 4 power blocks
	s = mk([".....", ".PO..", "..P..", "....."], [], Vector2i(4, 3), false)
	check("2 power blocks side by side: it watches the other 2 sides", s.sensor_sides(s.idx(Vector2i(2, 1))) == [0, 3], s)
	s = mk([".....", ".POP.", ".....", "....."], [], Vector2i(4, 3), false)
	check("2 opposite: it watches the other 2 sides", s.sensor_sides(s.idx(Vector2i(2, 1))) == [2, 3], s)
	s = mk([".....", ".POP.", "..P..", "....."], [], Vector2i(4, 0), false)
	check("3: it watches the last side", s.sensor_sides(s.idx(Vector2i(2, 1))) == [3], s)
	s.try_move(L); s.try_move(L)
	check("a change there pulses only the opposite power block", s._pulsing.size() == 1 and s.power_pulsing(s.idx(Vector2i(2, 2))), s)
	s = mk([".....", ".PO..", "..P..", "....."], [], Vector2i(4, 1), false)
	s.try_move(L)
	check("side by side (no gate): a change on the right pulses only the left power block", s._pulsing.size() == 1 and s.power_pulsing(s.idx(Vector2i(1, 1))) and not s.power_pulsing(s.idx(Vector2i(2, 2))), s)
	s = mk(["..P..", ".POP.", "..P..", "....."], [], Vector2i(4, 3), false)
	check("4: it watches nothing", s.sensor_sides(s.idx(Vector2i(2, 1))).is_empty(), s)
	# ---- a small block carried into a kill block, a Blinker
	s = mk([".oK..", ".P..."], [".>...", "....."], Vector2i(4, 1))
	s.interact()
	check("small block carried into an OFF kill block: nothing is destroyed", at(s, 1, 0) == LevelState.SMALL and at(s, 2, 0) == LevelState.KILL, s)
	var LK := lvl(["Pr..", ".oK.", ".P.."], ["....", ".>..", "...."], Vector2i(3, 2))
	LK["holds"][0][2] = 100
	s = LevelState.from_level(LK)
	check("setup: that kill block is on", s.kill_live(s.idx(Vector2i(2, 1))), s)
	s.interact()
	check("small block carried into a LIVE kill block: both destroyed", at(s, 1, 1) == -1 and at(s, 2, 1) == -1, s)
	s = mk(["....", ".oO.", ".PP."], ["....", ".>..", "...."], Vector2i(3, 0), false)
	s.color_map[s.idx(Vector2i(3, 1))] = 7
	s.id_map[s.idx(Vector2i(3, 1))] = 999
	s.update_locks()
	s.interact()
	check("small block carried against a sensor it can't push triggers it (only the opposite power block)", s._pulsing.size() == 1 and s.power_pulsing(s.idx(Vector2i(3, 1))), s)
	s.step_round()
	s.interact()
	check("only on first contact", s._pulsing.is_empty(), s)
	s = mk([".N...", "..r.."], [], Vector2i(4, 1))
	check("setup: a null away from anything is dark", not s.lamp_lit(1), s)
	# ---- junctions on belts push kill blocks; kill switching fires sensors
	var L9 := lvl([".K...", "P....", "....."], [">....", ".....", "....."], Vector2i(4, 2))
	L9["holds"][0][0] = 100
	s = LevelState.from_level(L9)
	s.interact()
	check("a junction on a belt pushes a kill block and follows", at(s, 2, 0) == LevelState.KILL and s.hold_map[1] == LevelState.HOLD_WILD, s)
	var L10 := lvl([".k...", "P....", "....."], [">....", ".....", "....."], Vector2i(4, 2))
	L10["holds"][0][0] = 1
	s = LevelState.from_level(L10)
	s.interact()
	check("a junction on a belt pushes a block in its way and follows", at(s, 2, 0) == 8 and s.hold_map[1] == 1, s)
	var L11 := lvl([".k...", "P....", "....."], [">....", ".....", "....."], Vector2i(4, 2))
	L11["holds"][0][0] = 100
	s = LevelState.from_level(L11)
	s.interact()
	check("...but not a pinned one (black locked as bedrock by the wild junction): it stays", at(s, 1, 0) == 8 and s.hold_map[0] == 100, s)
	var L12 := lvl(["..*..", "..P..", "....."], ["..>..", ".....", "....."], Vector2i(1, 0))
	s = LevelState.from_level(L12)
	s.try_move(R)
	check("stepping onto the prism on a belt wins", s.is_won(), s)
	s = mk(["hrP..", "KOP..", "....."], [], Vector2i(4, 2), false)
	check("setup: kill live, sensor watching it", s.kill_live(s.idx(Vector2i(0, 1))) and s.sensor_sides(s.idx(Vector2i(1, 1))) == [1], s)
	s.interact()
	check("the kill block switching off fires the sensor", not s.kill_live(s.idx(Vector2i(0, 1))) and s._pulsing.size() > 0, s)
	# ---- several characters: one input moves them all, each on its own
	var M := lvl([".....", ".....", "....k"], [], Vector2i(0, 0))
	M["players"] = [[0, 0], [0, 2]]
	s = LevelState.from_level(M)
	s.try_move(R)
	check("one input moves every character", s.players.has(Vector2i(1, 0)) and s.players.has(Vector2i(1, 2)), s)
	s.try_move(R); s.try_move(R); s.try_move(R)
	check("a blocked character stays; the other keeps going", s.players.has(Vector2i(4, 0)) and s.players.has(Vector2i(3, 2)), s)
	M = lvl([".....", "....."], [], Vector2i(0, 0))
	M["players"] = [[0, 0], [1, 0]]
	s = LevelState.from_level(M)
	s.try_move(R)
	check("a line of characters walks like cars following", s.players.has(Vector2i(1, 0)) and s.players.has(Vector2i(2, 0)), s)
	M = lvl(["...*", "...."], [], Vector2i(0, 0))
	M["players"] = [[2, 0], [0, 1]]
	s = LevelState.from_level(M)
	s.try_move(R)
	check("one character on the prism wins", s.is_won(), s)
	M = lvl(["hrP..", "K....", "....."], [], Vector2i(0, 0))
	M["players"] = [[1, 1], [1, 2]]
	s = LevelState.from_level(M)
	s.try_move(L)
	check("one pops on a live kill block, the other carries on", s.players.size() == 1 and not s.dead and s.players[0] == Vector2i(0, 2), s)
	M = lvl(["hrP..", "v....", ".....", ".....", "....."], [], Vector2i(0, 0))
	M["players"] = [[0, 2], [0, 3]]
	s = LevelState.from_level(M)
	check("a piston shoves a line of characters", s.players.has(Vector2i(0, 3)) and s.players.has(Vector2i(0, 4)), s)
	s = mk([".....", "....."], [".>...", "....."], Vector2i(1, 0))
	check("an off belt with you on it stays down", s.is_belt(1), s)
	s.try_move(R)
	check("step off it and it stands up as a pushable block", at(s, 1, 0) == LevelState.BELT_BLOCK + 0, s)
	s.try_move(L)
	check("and you can push it", at(s, 0, 0) == LevelState.BELT_BLOCK + 0 and s.players[0] == Vector2i(1, 0), s)
	s = mk([".ooN.", ".P..."], [".>...", "....."], Vector2i(4, 1))
	s.interact()
	check("a small block on a belt pushes the row ahead (small, null)", at(s, 2, 0) == LevelState.SMALL and at(s, 3, 0) == LevelState.SMALL and at(s, 4, 0) == LevelState.NULL_BLOCK, s)
	for code in [7, 1, 2, 8, LevelState.SENSOR]:
		var LP := lvl([".o...", ".P..."], [".>...", "....."], Vector2i(4, 1))
		LP["blocks"][0][2] = code
		s = LevelState.from_level(LP)
		s.interact()
		# (the same E flips red <-> blue)
		var there := at(s, 3, 0) != -1
		check("a small block on a belt pushes block %d" % code, at(s, 2, 0) == LevelState.SMALL and there and at(s, 2, 0) != code, s)
	# ---- a small block pushed by a piston pushes like the player: no sticking
	s = mk(["hrP..", "v....", "o....", "rg...", ".....", "....."], [], Vector2i(4, 5))
	check("a small block pushes red, and red brings its sticky cluster when it can", at(s, 0, 3) == LevelState.SMALL and at(s, 0, 4) == 1 and at(s, 1, 4) == 0, s)
	s = mk(["hrP..", "v....", "o....", "gr...", ".....", "....."], [], Vector2i(4, 5))
	check("a small block pushes grey, and grey brings what's stuck to it", at(s, 0, 3) == LevelState.SMALL and at(s, 0, 4) == 0 and at(s, 1, 4) == 1, s)
	s = mk(["hrP..", "v....", "r....", "rg...", ".....", "....."], [], Vector2i(4, 5))
	check("(without a small block, a piston still pushes the sticky cluster)", at(s, 0, 4) == 1 and at(s, 1, 4) == 0, s)
	# ---- a retracting piston pulls its chain back, or just its block if the chain is stuck
	s = mk(["rP....", "h>.rr.", "...krk", "......"], [], Vector2i(5, 3))
	check("(setup: piston out, red on its face)", s.is_extended(s.idx(Vector2i(1, 1))) and at(s, 3, 1) == 1, s)
	s.interact()
	check("chain stuck: the face block lets go and comes back alone", not s.is_extended(s.idx(Vector2i(1, 1))) and at(s, 2, 1) == 2 and at(s, 3, 1) == -1 and at(s, 4, 1) == 2 and at(s, 4, 2) == 2, s)
	s = mk(["rP....", "h>.rr.", "....r.", "......"], [], Vector2i(5, 3))
	s.interact()
	check("chain free: the whole chain comes back", at(s, 2, 1) == 2 and at(s, 3, 1) == 2 and at(s, 3, 2) == 2, s)
	# ---- sensors with power on two opposite sides are AND gates (both sides)
	var LA := lvl([".....", ".....", ".POP.", ".....", "....."], [], Vector2i(2, 0))
	LA["players"] = [[2, 0], [4, 4]]
	check("setup: power on two opposite sides is an AND gate", LevelState.from_level(LA).sensor_and(LevelState.from_level(LA).idx(Vector2i(2, 2))), null)
	LA["blocks"][2][2] = LevelState.SENSOR_AND
	check("an old AND Blinker (16) loads as a plain Blinker", int(LevelData.from_json(JSON.stringify(LA))["blocks"][2][2]) == LevelState.SENSOR, null)
	LA["blocks"][2][2] = LevelState.SENSOR
	s = LevelState.from_level(LA)
	s.auto_settle = false
	s.try_move(D)
	check("AND sensor: only one watched side changes, nothing pulses", s._pulsing.is_empty(), s)
	LA["players"] = [[1, 1], [1, 3]]
	s = LevelState.from_level(LA)
	s.auto_settle = false
	s.try_move(R)
	check("AND sensor: both watched sides change on the same move, both pulse", s.power_pulsing(s.idx(Vector2i(1, 2))) and s.power_pulsing(s.idx(Vector2i(3, 2))), s)
	# ---- inverted sensors (a null block on a side)
	s = mk([".....", "..N..", ".POP.", ".....", "....."], [], Vector2i(2, 4), false)
	check("power on both sides + null on one other side: both power blocks are on (inverted)", s.power_working(s.idx(Vector2i(1, 2))) and s.power_working(s.idx(Vector2i(3, 2))), s)
	s.try_move(U)
	check("...a change on the last side: both get an off pulse", not s.power_working(s.idx(Vector2i(1, 2))) and not s.power_working(s.idx(Vector2i(3, 2))) and s.power_pulsing(s.idx(Vector2i(1, 2))), s)
	s.step_round()
	check("...and are back on after it", s.power_working(s.idx(Vector2i(1, 2))) and s.power_working(s.idx(Vector2i(3, 2))), s)
	s = mk([".....", "..P..", ".PO..", "..N..", "....."], [], Vector2i(1, 3), false)
	check("side by side + a null: only the axis not ending in the null is inverted (on)", s.power_working(s.idx(Vector2i(1, 2))) and not s.power_working(s.idx(Vector2i(2, 1))), s)
	s.try_move(R)
	check("pushing the null off: normal again, and the null leaving the watched side pulses only the power block opposite it", at(s, 3, 3) == LevelState.NULL_BLOCK and s.power_pulsing(s.idx(Vector2i(2, 1))) and not s.power_pulsing(s.idx(Vector2i(1, 2))), s)
	s.step_round()
	check("...then both are off", not s.power_working(s.idx(Vector2i(1, 2))) and not s.power_working(s.idx(Vector2i(2, 1))), s)
	# ---- Switch and Index: opposite power blocks are an AND gate, side by side is no gate
	var SW := LevelState.SWITCH
	var LS := lvl([".....", ".....", ".POP.", ".....", "....."], [], Vector2i(0, 1))
	LS["blocks"][2][2] = SW
	LS["players"] = [[2, 1], [0, 3]]
	s = LevelState.from_level(LS)
	check("AND Switch: one watched side occupied, power stays off", not s.power_working(s.idx(Vector2i(1, 2))) and not s.power_working(s.idx(Vector2i(3, 2))), s)
	LS["players"] = [[2, 1], [2, 3]]
	s = LevelState.from_level(LS)
	check("W5 AND Switch: both sides occupied at the start: ON", s.power_working(s.idx(Vector2i(1, 2))) and s.power_working(s.idx(Vector2i(3, 2))), s)
	LS["players"] = [[1, 1], [1, 3]]
	s = LevelState.from_level(LS)
	s.try_move(R)
	check("AND Switch: both watched sides become occupied, both power blocks on", s.power_working(s.idx(Vector2i(1, 2))) and s.power_working(s.idx(Vector2i(3, 2))), s)
	var LO := lvl([".....", "..P..", ".PO..", ".....", "....."], [], Vector2i(4, 2))
	LO["blocks"][2][2] = SW
	s = LevelState.from_level(LO)
	s.try_move(L)
	check("side by side Switch: one watched side occupied, only the power block opposite it is on", s.power_working(s.idx(Vector2i(1, 2))) and not s.power_working(s.idx(Vector2i(2, 1))), s)
	s = mk([".....", ".....", ".PIP.", "...k.", "....."], [], Vector2i(4, 3), false)
	s.try_move(L)
	check("AND Index: only one side filled, no flip", at(s, 2, 3) == 8 and not s.power_working(s.idx(Vector2i(1, 2))), s)
	s = mk([".....", "..k..", ".PIP.", "...k.", "....."], [], Vector2i(4, 3), false)
	s.try_move(L)
	check("AND Index: the second side fills, it flips both on", at(s, 2, 3) == 8 and s.power_working(s.idx(Vector2i(1, 2))) and s.power_working(s.idx(Vector2i(3, 2))), s)
	# ---- a Nano popping during another Nano's move doesn't break the move
	var LPOP := lvl(["..rhK", "@P..."], [], Vector2i(0, 1))
	LPOP["players"] = [[4, 0], [0, 1]]
	s = LevelState.from_level(LPOP)
	s.try_move(R)
	check("the second Nano powers the kill block under the first: it pops, and the mover still moves", s.players.size() == 1 and s.players[0] == Vector2i(1, 1) and at(s, 2, 1) == 7, s)
	# ---- a kill block that pops a Nano goes with it
	var LKP := lvl(["hrP..", "K....", "....."], [], Vector2i(1, 1))
	LKP["players"] = [[1, 1], [4, 2]]
	s = LevelState.from_level(LKP)
	s.try_move(Vector2i.LEFT)
	check("a Nano pops on a live kill block, and the kill block is gone", s.players.size() == 1 and at(s, 0, 1) == -1, s)
	# ---- pieces two pistons act on at once aren't sticky
	s = mk(["..hrP.", "..v...", ".bbb..", ".^.^..", ".h.h..", ".r.r..", ".P.P.."], [], Vector2i(5, 6))
	check("contested blue row splits: middle down, sides up", at(s, 2, 3) == 2 and at(s, 1, 1) == 2 and at(s, 3, 1) == 2 and at(s, 2, 2) == -1, s)
	s = mk(["..hrP.", "..v...", ".bbb..", "......", "......", "......", "......"], [], Vector2i(5, 6))
	check("(one piston alone still pushes the whole sticky row)", at(s, 1, 3) == 2 and at(s, 2, 3) == 2 and at(s, 3, 3) == 2, s)
	# ---- Blinker: moving up to something that doesn't move with it fires it
	s = mk(["......", ".PO.k.", "......"], [], Vector2i(0, 1), false)
	s.try_move(R)
	check("Blinker pushed up to a block in front of it pulses", s._pulsing.size() == 1, s)
	s = mk(["......", ".POk..", "......"], [], Vector2i(0, 1), false)
	s.try_move(R)
	check("Blinker pushing a block in front of it (moving with it): no pulse", s._pulsing.is_empty() and at(s, 4, 1) == 8, s)
	# ---- Switch: holds its power block on while a watched side is occupied
	s = mk(["rPS..", "....."], [], Vector2i(4, 1), false)
	check("Switch: power linked and off while nothing is there", s.power_linked(1) and not s.power_working(1) and s.sensor_sides(2) == [0], s)
	s.try_move(U); s.try_move(L)
	check("Switch: on while the player stands on the watched side", s.power_working(1) and s.block_powered(0), s)
	s.step_round(); s.step_round()
	check("Switch: stays on over piston rounds", s.power_working(1), s)
	s.try_move(R)
	check("Switch: off once the side is empty", not s.power_working(1), s)
	s = mk(["rPS.o.", "......"], [], Vector2i(5, 0), false)
	s.try_move(L)
	check("Switch: a block pushed onto the watched side holds it on", at(s, 3, 0) == LevelState.SMALL and s.power_working(1), s)
	# ---- Index: a T flip-flop on its watched side
	s = mk(["rPI..", "....."], [], Vector2i(4, 1), false)
	check("Index starts at 0", not s.power_working(1), s)
	s.try_move(U); s.try_move(L)
	check("Index: arriving on the watched side flips it to 1", s.power_working(1), s)
	s.step_round()
	s.try_move(R)
	check("Index: leaving doesn't flip it back", s.power_working(1), s)
	s.try_move(L)
	check("Index: arriving again flips it to 0", not s.power_working(1), s)
	var snap := s.snapshot()
	s.try_move(R); s.try_move(L)
	check("Index: and to 1 again", s.power_working(1), s)
	s.restore(snap)
	check("undo restores the Index's bit", not s.power_working(1), s)
	# ---- Index: a block on the watched side changing colour (red <-> blue on E) flips it
	s = mk(["rPIrP", "....."], [], Vector2i(4, 1), false)
	check("Index: a red block in front, starts at 0", not s.power_working(1), s)
	s.interact()
	check("Index: E turns it blue, the colour change flips it to 1", at(s, 3, 0) == 2 and s.power_working(1), s)
	s.interact()
	check("Index: E turns it red again, it flips back to 0", at(s, 3, 0) == 1 and not s.power_working(1), s)
	# ---- O1: only ON red / blue blocks trigger the Blinker, the Switch and the Index
	s = mk(["rPIr.", "....."], [], Vector2i(4, 1), false)
	s.interact()
	check("O1 Index: an OFF block in front changing colour on E does nothing", at(s, 3, 0) == 2 and not s.power_working(1), s)
	s.interact()
	check("O1 Index: ...nor on the next E", not s.power_working(1), s)
	s = mk(["rPOr.", "....."], [], Vector2i(4, 1), false)
	s.interact()
	check("O1 Blinker: an OFF block in front changing colour on E: no pulse", not s.power_working(1), s)
	s = mk(["rPOrP", "....."], [], Vector2i(4, 1), false)
	s.interact()
	check("O1 Blinker: an ON block in front changing colour on E: pulse", s.power_working(1), s)
	s = mk(["rPSr.", "....."], [], Vector2i(4, 1), false)
	check("O1 Switch: an OFF block in front doesn't hold it on", not s.power_working(1), s)
	s = mk(["rPS.P", "...r.", "....."], [], Vector2i(3, 2), false)
	s.try_move(U)
	check("O1 Switch: an ON block pushed in front turns it on", at(s, 3, 0) == 1 and s.power_working(1), s)
	s = mk(["rPS..", "....."], [], Vector2i(3, 1), false)
	s.try_move(U)
	check("O1 Switch: the player on the watched side still holds it on", s.power_working(1), s)
	s = mk(["rPS..", "...g.", "....."], [], Vector2i(3, 2), false)
	s.try_move(U)
	check("O1 Switch: a grey block still counts", at(s, 3, 0) == 0 and s.power_working(1), s)
	# ---- W4: a Switch flips when an ON red / blue block on its watched side changes colour
	s = mk(["rPSrP", "....."], [], Vector2i(4, 1), false)
	check("W5 Switch: an ON block in front at the start: ON", s.power_working(1), s)
	s = mk(["rPSgP", "..N..", "....."], [], Vector2i(4, 2), false)
	check("W5 Switch with a null: something in front at the start: OFF (inverted)", not s.power_working(1), s)
	s = mk(["rPS..", "..N..", "....."], [], Vector2i(4, 2), false)
	check("W5 Switch with a null: nothing in front: ON (inverted)", s.power_working(1), s)
	s = mk(["rPS.P", "...r.", "....."], [], Vector2i(3, 2), false)
	s.try_move(U)
	check("W4 Switch: an ON block pushed in front turns it on", s.power_working(1), s)
	s.interact()
	check("W4 Switch: E changes its colour: the Switch flips off", at(s, 3, 0) == 2 and not s.power_working(1), s)
	var wsnap := s.snapshot()
	s.interact()
	check("W4 Switch: E again: it flips back on", at(s, 3, 0) == 1 and s.power_working(1), s)
	s.restore(wsnap)
	check("W4 Switch: undo brings the flip back", not s.power_working(1), s)
	s = mk(["rPSr.", "....."], [], Vector2i(4, 1), false)
	s.interact()
	check("W4 Switch: an OFF block changing colour does nothing", not s.power_working(1), s)
	s = mk(["rPS..", "....."], [], Vector2i(3, 1), false)
	s.try_move(U)
	check("W4 Switch: the player arriving still turns it on", s.power_working(1), s)
	s.try_move(D)
	check("W4 Switch: the player leaving still turns it off", not s.power_working(1), s)
	s = mk([".....", "rPS.P", "...rP", "....."], [], Vector2i(3, 3), false)
	s.try_move(U)
	check("W5 Switch: an ON block pushed in front turns it on", at(s, 3, 1) == 1 and s.power_working(6), s)
	s.interact()
	check("W5 Switch: E flips it off with the block still there", not s.power_working(6), s)
	s.try_move(U)
	check("W5 Switch: block pushed on, the player in front: ON", s.power_working(6), s)
	s.try_move(D)
	check("W5 Switch: nothing in front: OFF, no flip left behind", not s.power_working(6), s)
	# ---- O2: an observer sees a wire another observer switches: a 3-bit E counter, no pistons
	s = mk(["......N.......N.....", "PrIPrrZPrrIPrrZPrrIP", "........N.......N...", "...................."], [], Vector2i(0, 3))
	var cbits := [3, 11, 19]
	var cok := true
	for t in 10:
		var v := 0
		for k in 3:
			if s.power_working(s.idx(Vector2i(cbits[k], 1))):
				v |= 1 << k
		cok = cok and v == t % 8
		s.interact()
	check("O2: an Index / Relay chain counts E presses in binary", cok, s)
	# ---- Blinker sharing a power block with a Switch: its sides shift green
	s = mk([".....", "rPO..", ".S...", ".....", ".k...", "....."], [], Vector2i(1, 5), false)
	var sp := s.idx(Vector2i(1, 1))
	s.try_move(U)
	check("Switch holds the shared power on: the Blinker rests on (green)", s.power_held(sp) and s.power_resting(sp) and s.power_working(sp), s)
	s.try_move(R); s.try_move(R); s.try_move(U); s.try_move(U); s.try_move(U)
	check("...and a Blinker pulse turns it off for a round", s.power_pulsing(sp) and not s.power_working(sp), s)
	s.step_round()
	check("...then it's back on", s.power_working(sp), s)
	# ---- a running belt lights the power block touching it
	s = mk(["....", "..P.", "...."], ["..>.", "....", "...."], Vector2i(0, 2))
	check("a powered belt lights its power block", s.belt_on(s.idx(Vector2i(2, 0))) and s.lamp_lit(s.idx(Vector2i(2, 1))), s)
	s = mk(["....", "..P.", "...."], [], Vector2i(0, 2))
	check("(a power block with nothing to power stays dark)", not s.lamp_lit(s.idx(Vector2i(2, 1))), s)
	# ---- green slime: glue like grey, but grey and green never stick
	s = mk(["gLLr", "...."], [], Vector2i(0, 1))
	check("grey and green slime don't stick", not s._pieces_stick(0, 1), s)
	check("green slime sticks to green slime", s._pieces_stick(1, 2), s)
	check("green slime sticks to red", s._pieces_stick(2, 3), s)
	s = mk([".gL..", ".....", "....."], [], Vector2i(0, 0))
	s.try_move(R)
	check("pushing grey leaves green slime behind (they slide past)", at(s, 2, 0) == 0 and at(s, 3, 0) == LevelState.SLIME, s)
	# ---- a small block a piston pushes into a stuck cluster breaks one block off
	for w in ["r", "b", "g", "L"]:
		s = mk(["hrP..", "v....", "o....", w + w + w + "..", ".kk.."], [], Vector2i(4, 0))
		var code := at(s, 1, 3)
		check("small block into a stuck %s wall: the touched block breaks off" % w, at(s, 0, 3) == LevelState.SMALL and at(s, 0, 4) == code and at(s, 1, 3) == code and at(s, 2, 3) == code, s)
	var LB := lvl(["hrP..", "v....", "o....", "kkk..", "....."], [], Vector2i(4, 0))
	LB["holds"][4][1] = 0
	s = LevelState.from_level(LB)
	check("small block into black locked by a black junction: the touched block breaks off", at(s, 0, 3) == LevelState.SMALL and at(s, 0, 4) == 8 and at(s, 1, 3) == 8 and at(s, 2, 3) == 8, s)
	s = mk(["hrP..", "v....", "r....", "rrr..", ".kk.."], [], Vector2i(4, 0))
	check("(without a small block, the stuck wall blocks the piston)", at(s, 0, 2) == 1 and at(s, 0, 3) == 1 and at(s, 0, 4) == -1, s)
	# ---- observers sharing one power block: each one flips it
	s = mk([".....", "..r..", ".SPSo", ".....", "....."], [], Vector2i(0, 3), false)
	var shp := s.idx(Vector2i(2, 2))
	check("two Switches share a power: one occupied at the start -> on (W5)", s.power_working(shp), s)
	s.try_move(U)
	check("...the other becomes occupied too -> two flips cancel: off", not s.power_working(shp), s)
	s.try_move(D)
	check("...it leaves -> on again", s.power_working(shp), s)
	s = mk([".....", "..r..", ".SPI.", ".....", "....."], [], Vector2i(4, 3), false)
	shp = s.idx(Vector2i(2, 2))
	s.try_move(U)
	check("Switch + Index share a power: Index flips it on", s.power_working(shp), s)
	s.try_move(D); s.try_move(L); s.try_move(L); s.try_move(L); s.try_move(L); s.try_move(U)
	check("...Switch occupied flips it off", not s.power_working(shp), s)
	# ---- toggle block: off = dark green floor, on (touching an on junction) = green block
	var TG := LevelState.TOGGLE
	var FT := LevelState.FLOOR_TOGGLE
	s = mk([".....", "....."], ["..#..", "....."], Vector2i(1, 0))
	check("toggle: it starts off (floor)", s.floor_map[s.idx(Vector2i(2, 0))] == FT and at(s, 2, 0) == -1, s)
	s.try_move(R)
	check("toggle: the player walks onto an off toggle", s.players[0] == Vector2i(2, 0), s)
	s = mk([".r..."], ["..#.."], Vector2i(0, 0))
	s.try_move(R)
	check("toggle: the player can't push a block onto an off toggle", at(s, 1, 0) == 1 and s.players[0] == Vector2i(0, 0), s)
	s = mk([".o..."], ["..#.."], Vector2i(0, 0))
	s.try_move(R)
	check("toggle: a small block goes onto an off toggle", at(s, 2, 0) == LevelState.SMALL and s.floor_map[s.idx(Vector2i(2, 0))] == FT, s)
	s = mk(["hrP..", ".....", "....."], [".....", "###..", "....."], Vector2i(4, 2))
	check("toggle: touching an on junction, its whole chain turns on (green blocks)",
		at(s, 0, 1) == TG and at(s, 1, 1) == TG and at(s, 2, 1) == TG and s.floor_map[s.idx(Vector2i(2, 1))] == -1, s)
	s = mk(["hrP..", ".....", "....."], [".....", "#....", "....."], Vector2i(1, 1))
	s.try_move(L)
	check("toggle: the player can't push an on toggle", at(s, 0, 1) == TG and s.players[0] == Vector2i(1, 1), s)
	s.interact()
	check("toggle: E doesn't switch it, but the junction letting go turns it off", at(s, 0, 1) == -1 and s.floor_map[s.idx(Vector2i(0, 1))] == FT, s)
	s = mk(["hbP..", ".....", "....."], [".....", "##...", "....."], Vector2i(1, 1))
	s.interact()
	check("toggle: one with you on it stays off while the rest turn on", at(s, 0, 1) == TG and s.floor_map[s.idx(Vector2i(1, 1))] == FT, s)
	s.try_move(D)
	check("toggle: step off and it turns on", at(s, 1, 1) == TG, s)
	# toggle chains are wires: what stands on a tile cuts the power past it
	s = mk(["hrP..", ".....", "....."], [".....", "####.", "....."], Vector2i(2, 1))
	check("toggle wire: tiles between the junction and you turn on",
		at(s, 0, 1) == TG and at(s, 1, 1) == TG, s)
	check("toggle wire: your tile and the tiles past you stay off",
		s.floor_map[s.idx(Vector2i(2, 1))] == FT and s.floor_map[s.idx(Vector2i(3, 1))] == FT, s)
	s.try_move(D)
	check("toggle wire: step off and the rest turns on", at(s, 2, 1) == TG and at(s, 3, 1) == TG, s)
	s = mk(["hrPrh", ".....", "....."], [".....", "#####", "....."], Vector2i(2, 1))
	check("toggle wire: fed from both ends, only the tile you're on stays off",
		at(s, 0, 1) == TG and at(s, 1, 1) == TG and at(s, 3, 1) == TG and at(s, 4, 1) == TG
		and s.floor_map[s.idx(Vector2i(2, 1))] == FT, s)
	var lv2 := lvl(["hrP..", ".o...", "....."], [".....", "####.", "....."], Vector2i(4, 2))
	s = LevelState.from_level(lv2)
	check("toggle wire: a small block on a tile cuts it too (only the tile next to the junction is on)",
		at(s, 0, 1) == TG and s.floor_map[s.idx(Vector2i(2, 1))] == FT and s.floor_map[s.idx(Vector2i(3, 1))] == FT, s)
	s = mk([".....", ".....", "....."], [".....", "..#..", "....."], Vector2i(0, 0))
	s.interact()
	check("toggle: E does nothing to an off toggle", s.floor_map[s.idx(Vector2i(2, 1))] == FT, s)
	s = mk(["Pr....", "rh>...", "......"], ["......", "...#..", "......"], Vector2i(5, 2))
	check("toggle: a piston pushes an off toggle", s.floor_map[s.idx(Vector2i(4, 1))] == FT and s.floor_map[s.idx(Vector2i(3, 1))] == -1 and s.is_extended(s.idx(Vector2i(2, 1))), s)
	s = mk(["Pr.hrP", "rh>...", "......"], ["......", "...#..", "...#.."], Vector2i(0, 2))
	check("toggle: a piston pushes an on toggle and the toggle stuck to it, then they're off (away from the junction)",
		s.floor_map[s.idx(Vector2i(4, 1))] == FT and s.floor_map[s.idx(Vector2i(4, 2))] == FT and s.floor_map[s.idx(Vector2i(3, 1))] == -1, s)
	s = mk(["Pr..hrP", "rh>o...", "......."], [".......", "....#..", "....#.."], Vector2i(4, 2))
	check("toggle: a small block + piston breaks an on toggle off its chain (held down by you)",
		at(s, 4, 1) == LevelState.SMALL and s.floor_map[s.idx(Vector2i(5, 1))] == FT and s.floor_map[s.idx(Vector2i(4, 2))] == FT, s)
	s = mk(["Pr..hrP", "rh>r...", "......."], [".......", "....#..", "....#.."], Vector2i(4, 2))
	check("toggle: without the small block nothing moves (red doesn't stick, the chain is held down)",
		at(s, 3, 1) == 1 and at(s, 4, 1) == TG and not s.is_extended(s.idx(Vector2i(2, 1))), s)
	# ---- misc: the Life block (Game of Life, one generation per E)
	s = mk([".....", ".WWW.", "....."], [], Vector2i(0, 0))
	s.interact()
	check("life: a blinker turns upright on E", at(s, 2, 0) == LevelState.LIFE and at(s, 2, 1) == LevelState.LIFE and at(s, 2, 2) == LevelState.LIFE and at(s, 1, 1) == -1 and at(s, 3, 1) == -1, s)
	s.interact()
	check("life: and back on the next E", at(s, 1, 1) == LevelState.LIFE and at(s, 3, 1) == LevelState.LIFE and at(s, 2, 0) == -1, s)
	s = mk(["....", ".WW.", ".WW.", "...."], [], Vector2i(0, 0))
	s.interact()
	check("life: a 2x2 square never changes", at(s, 1, 1) == LevelState.LIFE and at(s, 2, 2) == LevelState.LIFE and at(s, 0, 0) == -1, s)
	s = mk(["..b..", ".WWW.", "....."], [], Vector2i(0, 0))
	s.interact()
	check("life: a block blocks a birth (only Life blocks count, only empty cells)", at(s, 2, 0) == 2 or at(s, 2, 0) == 1, s)
	check("life: the birth below still happens", at(s, 2, 2) == LevelState.LIFE, s)
	s = mk(["@W..."], [], Vector2i(0, 0))
	s.try_move(R)
	check("life: the player pushes a Life block", at(s, 2, 0) == LevelState.LIFE, s)
	s.interact()
	check("life: a lone Life block dies on E", at(s, 2, 0) == -1, s)
	s = mk([".W.....", "..W....", "WWW....", ".......", ".......", "......."], [], Vector2i(6, 5))
	for t in 4: s.interact()
	check("life: a glider moves one cell down-right in 4 generations", at(s, 2, 1) == LevelState.LIFE and at(s, 3, 2) == LevelState.LIFE and at(s, 1, 3) == LevelState.LIFE and at(s, 2, 3) == LevelState.LIFE and at(s, 3, 3) == LevelState.LIFE and at(s, 1, 0) == -1, s)
	# ---- misc: the Relay (reads powered wires)
	var pw := func(st: LevelState, x: int, y: int) -> bool: return st.block_powered(st.idx(Vector2i(x, y)))
	s = mk(["PrrrZPrrr"], [], Vector2i(0, 0))
	check("sensor: a relay carries a powered wire on", pw.call(s, 7, 0), s)
	s = mk([".rrrZPrrr"], [], Vector2i(0, 0))
	check("sensor: an unpowered wire: output off", not pw.call(s, 7, 0), s)
	s = LevelState.from_level(lvl(["PrrrZPrrr"], [], Vector2i(0, 0)), false)
	s.auto_settle = false
	s.update_locks()
	var before: bool = pw.call(s, 7, 0)
	s.step_round()
	check("sensor: one round of delay (off before the round, on after it)", not before and pw.call(s, 7, 0), s)
	s = mk(["....N....", ".rrrZPrrr"], [], Vector2i(0, 0))
	check("sensor + null: NOT (no input -> on)", pw.call(s, 7, 1), s)
	s = mk(["....N....", "PrrrZPrrr"], [], Vector2i(0, 0))
	check("sensor + null: NOT (input -> off)", not pw.call(s, 7, 1), s)
	s = mk(["...b...", "...b...", "PrrZPrr", "...P...", "...b...", "...b..."], [], Vector2i(6, 5))
	check("sensor: crossing, left wire on -> right output on", pw.call(s, 5, 2), s)
	check("sensor: crossing, top wire off -> bottom output off", not pw.call(s, 3, 4), s)
	s = mk(["..Pb...", "...b...", ".rrZPrr", "...P...", "...b...", "...b..."], [], Vector2i(6, 5))
	check("sensor: crossing, top wire on -> bottom on", pw.call(s, 3, 4), s)
	check("sensor: crossing, left wire off -> right off (no mixing)", not pw.call(s, 5, 2), s)
	s = mk(["...P...", "...b...", "rrPZPrr", "...r...", "...P..."], [], Vector2i(6, 4))
	check("sensor: AND, both wires on -> outputs on", pw.call(s, 0, 2) and pw.call(s, 6, 2), s)
	s = mk(["...P...", "...b...", "rrPZPrr", "...r...", "......."], [], Vector2i(6, 4))
	check("sensor: AND, one wire off -> outputs off", not pw.call(s, 0, 2) and not pw.call(s, 6, 2), s)
	# NAND = two inverters whose outputs merge into one wire (OR is free)
	s = mk(["..N....", "PrZPr..", "....r..", "..N.rrr", ".rZPr..", "......."], [], Vector2i(6, 5))
	check("sensor: NAND from two NOTs, one input on -> out on", pw.call(s, 6, 3), s)
	s = mk(["..N....", "PrZPr..", "....r..", "..N.rrr", "PrZPr..", "......."], [], Vector2i(6, 5))
	check("sensor: NAND from two NOTs, both inputs on -> out off", not pw.call(s, 6, 3), s)
	# a clock: three inverters in a loop keep flipping in play
	s = mk([".N..N..N..", "rZPrZPrZPr", "r........r", "rrrrrrrrrr", ".........."], [], Vector2i(0, 4), false)
	var flips := 0
	for t in 40:
		if s.step_round(): flips += 1
	check("sensor: a loop of inverters ticks forever in play (a clock)", flips >= 30, s)
	# ---- misc: the Lamp
	var lit := func(st: LevelState, x: int, y: int) -> bool: return st.block_powered(st.idx(Vector2i(x, y)))
	s = mk(["PAAA.", "..A..", "..A.A"], [], Vector2i(0, 2))
	check("lamp: a blob of lamps touching a power block is on, all of it", lit.call(s, 1, 0) and lit.call(s, 3, 0) and lit.call(s, 2, 2), s)
	check("lamp: a lamp not joined to it stays off", not lit.call(s, 4, 2), s)
	s.interact()
	check("lamp: E doesn't change it (still a lamp, still on)", at(s, 2, 1) == LevelState.LAMP_BLOCK and lit.call(s, 2, 1), s)
	s = mk([".AA..", "....."], [], Vector2i(0, 0))
	s.try_move(R)
	check("lamp: lamps don't stick for the player: it pushes the row", at(s, 2, 0) == LevelState.LAMP_BLOCK and at(s, 3, 0) == LevelState.LAMP_BLOCK, s)
	s = mk(["Prh>AA..", "........"], [], Vector2i(7, 1))
	check("lamp: a piston pushes a lamp blob as one (lamps stick to each other)", at(s, 5, 0) == LevelState.LAMP_BLOCK and at(s, 6, 0) == LevelState.LAMP_BLOCK, s)
	s = mk(["PAw"], [], Vector2i(0, 0))
	check("lamp: no junction holds a lamp", not s.hold_on(s.idx(Vector2i(2, 0))), s)
	print("FAILS: %d" % fails)
	quit()
