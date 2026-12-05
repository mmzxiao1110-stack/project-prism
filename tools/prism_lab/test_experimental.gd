extends SceneTree
## Rule tests for the experimental pieces (docs/EXPERIMENTAL_RULES.txt). Run:
##   godot --headless --path . -s res://tools/prism_lab/test_experimental.gd

var fails := 0
func lvl(rows: Array, floor_rows: Array, player: Vector2i) -> Dictionary:
	var h := rows.size(); var w: int = rows[0].length()
	var L := LevelData.create(w, h)
	L["player"] = [player.x, player.y]
	var B := {"K": LevelState.KILL, "r": 1, "b": 2, "g": 0, "k": 8, "P": 7, "N": 9, "O": LevelState.SENSOR, "o": LevelState.BALL,
		"T": LevelState.TELEPORT, "X": LevelState.SPIKE, "G": LevelState.TOGGLE, "y": LevelState.KEY, "Y": LevelState.KEY_DOOR, "c": LevelState.COIN, "C": LevelState.COIN_DOOR,
		"z": LevelState.KEY + 1, "Z": LevelState.KEY_DOOR + 1}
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
			elif ch == "a": L["floor"][y][x] = LevelState.FLOOR_TOGGLE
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
					r += ("@" if Vector2i(x, y) == s.player else ("%3d" % s.color_map[i] if s.color_map[i] != -1 else ("  P" if s.piston_map[i] != -1 else ("  =" if s.head_map[i] != -1 else ("  f" if s.floor_map[i] != -1 else "  .")))))
				print(r)
const R := Vector2i.RIGHT
const L := Vector2i.LEFT
const U := Vector2i.UP
const D := Vector2i.DOWN
func _init():
	var s: LevelState
	# ---- ball
	s = mk(["..o.."], [], Vector2i(0, 0))
	s.try_move(R); s.try_move(R)
	check("player pushes a ball", at(s, 3, 0) == LevelState.BALL and s.player == Vector2i(2, 0), s)
	s = mk([".go.."], [], Vector2i(0, 0))
	s.try_move(R)
	check("grey pushes the ball but doesn't stick to it", at(s, 2, 0) == 0 and at(s, 3, 0) == LevelState.BALL, s)
	# ---- belts
	s = mk([".o...", "....."], ["..>>.", "....."], Vector2i(0, 0))
	s.try_move(R)
	check("ball pushed onto a belt", at(s, 2, 0) == LevelState.BALL, s)
	s.interact()
	check("unpowered belt does nothing on E", at(s, 2, 0) == LevelState.BALL, s)
	s = mk([".r...", "....."], ["..>>.", "....."], Vector2i(0, 0))
	check("red can't be pushed onto a belt", not s.try_move(R) and at(s, 1, 0) == 1, s)
	s = mk(["..o..", "..P.."], ["..>>.", "....."], Vector2i(0, 0))
	s.interact()
	check("powered belt (power on its side) carries the ball on E", at(s, 3, 0) == LevelState.BALL, s)
	s.interact()
	check("ball rides off the end of the chain", at(s, 4, 0) == LevelState.BALL, s)
	s = mk([".Po..", "....."], ["..>>.", "....."], Vector2i(0, 4))
	s = mk(["o....", "P...."], [">>>..", "....."], Vector2i(4, 1))
	s.interact()
	check("power at a belt's end... (here at its side: (0,1) below (0,0))", at(s, 1, 0) == LevelState.BALL, s)
	s = mk([".o>..", "....."], [".>...", "....."], Vector2i(4, 1))
	var L2 := lvl([".o...", "....."], [".>...", "....."], Vector2i(4, 1)); L2["blocks"][0][2] = 7
	s = LevelState.from_level(L2)
	s.interact()
	check("power at the output end doesn't power the belt", at(s, 1, 0) == LevelState.BALL, s)
	s = mk(["......", "..P..."], [">>>>..", "......"], Vector2i(0, 0))
	s.try_move(R)
	check("riding a powered belt: 2 cells per press", s.player == Vector2i(2, 0), s)
	s = mk(["......", "..P..."], [">>>>..", "......"], Vector2i(4, 0))
	check("can't walk onto a powered belt against it", not s.try_move(L) and s.player == Vector2i(4, 0), s)
	s = mk(["......", "..P..."], ["<<<<..", "......"], Vector2i(2, 0))
	check("can't walk against a powered belt you're on", not s.try_move(R), s)
	s.interact()
	check("E carries the player along the belt", s.player == Vector2i(1, 0), s)
	# ---- coins and doors
	s = mk([".c.cC.", "......"], [], Vector2i(0, 0))
	s.try_move(R)
	check("coin collected on touch", at(s, 1, 0) == -1 and s.player == Vector2i(1, 0), s)
	check("door stays while a coin of its colour is left", at(s, 4, 0) == LevelState.COIN_DOOR, s)
	s.try_move(R); s.try_move(R)
	check("last coin opens the coin door", at(s, 4, 0) == -1 and at(s, 3, 0) == -1, s)
	s = mk(["..Y..", "....."], [], Vector2i(1, 0))
	check("player can't push a door", not s.try_move(R), s)
	s = mk([".yY.Y", "....."], [], Vector2i(0, 0))
	s.try_move(R)
	check("key pushed into its door: key and every door of that colour vanish", at(s, 1, 0) == -1 and at(s, 2, 0) == -1 and at(s, 4, 0) == -1 and s.player == Vector2i(1, 0), s)
	s = mk([".zY..", "....."], [], Vector2i(0, 0))
	check("red key can't open a gold door", not s.try_move(R) and at(s, 2, 0) == LevelState.KEY_DOOR, s)
	s = mk(["hrP..", "v....", "Y....", "....."], [], Vector2i(4, 3))
	check("a piston pushes a door", at(s, 0, 3) == LevelState.KEY_DOOR, s)
	# ---- teleport
	s = mk([".T....k", "......."], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport zooms until it touches something", at(s, 5, 0) == LevelState.TELEPORT and at(s, 6, 0) == 8 and s.player == Vector2i(1, 0), s)
	check("zoom trail recorded", s.zoom_trails.size() == 1, s)
	s = mk([".T....", "......"], [], Vector2i(0, 0))
	s.try_move(R)
	check("teleport stops at the board edge", at(s, 5, 0) == LevelState.TELEPORT, s)
	# ---- spike
	s = mk([".X...", "....."], [], Vector2i(0, 0))
	s.try_move(R)
	check("touching a spike pops you where you stand", s.dead and s.player == Vector2i(0, 0), s)
	s = mk([".gX..", "....."], [], Vector2i(0, 0))
	s.try_move(R)
	check("grey pushes a spike (only touching it hurts)", not s.dead and at(s, 3, 0) == LevelState.SPIKE, s)
	s = mk([".XX..", "....."], [], Vector2i(0, 0))
	check("spikes stick to each other", s._pieces_stick(1, 2), s)
	s = mk(["hrP..", "v....", "X....", "....."], [], Vector2i(0, 3))
	check("piston pushes a spike onto the player: pop", s.dead, s)
	# ---- toggle
	s = mk([".G...", "....."], [], Vector2i(0, 0))
	check("green toggle is solid (pushable)", s.try_move(R) and at(s, 2, 0) == LevelState.TOGGLE, s)
	s.interact()
	check("E: green turns off into the amethyst floor", at(s, 2, 0) == -1 and s.floor_map[2] == LevelState.FLOOR_TOGGLE, s)
	s.try_move(R)
	check("walk over an off toggle", s.player == Vector2i(2, 0), s)
	s.interact()
	check("can't turn on with you on it", s.floor_map[2] == LevelState.FLOOR_TOGGLE, s)
	s.try_move(R); s.interact()
	check("turns on once the cell is free", at(s, 2, 0) == LevelState.TOGGLE, s)
	s = mk([".o...", "....."], [".a...", "....."], Vector2i(4, 1))
	s.interact()
	check("an item on an off toggle keeps it off", s.floor_map[1] == LevelState.FLOOR_TOGGLE and at(s, 1, 0) == LevelState.BALL, s)
	s = mk(["..GG", "...."], [], Vector2i(0, 1))
	check("green sticks to green", s._pieces_stick(2, 3), s)
	# ---- sensor
	s = mk(["rPO..", "....."], [], Vector2i(4, 1), false)
	check("power touching a sensor is linked and off", s.power_linked(1) and not s.power_working(1) and not s.block_powered(0), s)
	check("sensor looks away from its power block", s.sensor_dir(2) == 0, s)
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
	check("piston fires on the pulse", at(s, 0, 3) == LevelState.BALL and s.is_extended(s.idx(Vector2i(0, 1))), s)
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
	s = mk([".T...k", "..PO..", "......"], [], Vector2i(0, 0), false)
	var L3 := lvl([".T...k", "...O..", "...P.."], [], Vector2i(0, 0))
	s = LevelState.from_level(L3); s.auto_settle = false
	check("sensor watching up", s.sensor_dir(s.idx(Vector2i(3, 1))) == 3, s)
	s.try_move(R)
	check("teleport zooming past the watched cell triggers it", s.power_pulsing(s.idx(Vector2i(3, 2))), s)
	# ---- kill + experimental
	s = mk(["hrP..", "Ko...", "....."], [], Vector2i(4, 2))
	check("setup: kill live", s.kill_live(s.idx(Vector2i(0, 1))), s)
	s = mk(["hrP...", "Ko....", "......"], [], Vector2i(2, 1))
	s.try_move(L)
	check("ball pushed into a live kill block burns", at(s, 1, 1) == -1 and at(s, 0, 1) == LevelState.KILL, s)
	s = mk(["hrP...C", "Kc.....", "......."], [], Vector2i(2, 1))
	s.try_move(L)
	check("last coin burned by a kill block: its coin doors open", at(s, 6, 0) == -1 and at(s, 1, 1) == -1, s)
	s = mk(["......", "..P...", "......"], ["......", ">>>...", "......"], Vector2i(4, 0))
	s.floor_map[s.idx(Vector2i(2, 1))] = 0
	var L4 := lvl(["..*...", "......"], [">>>...", "......"], Vector2i(5, 1)); L4["blocks"][1][1] = 7
	s = LevelState.from_level(L4)
	s.interact()
	check("the prism rides a belt", s.hold_map[s.idx(Vector2i(3, 0))] == LevelState.PRISM, s)
	s = mk(["hrP..", "v....", ".....", "c...."], [], Vector2i(0, 2))
	check("piston shoves the player into a coin: collected", at(s, 0, 3) == -1 and s.player == Vector2i(0, 3), s)
	# ---- Z-floor: belts and off toggle blocks take only the player, items and junctions
	s = mk([".r...", "....."], ["..a..", "....."], Vector2i(0, 0))
	check("a block can't be pushed onto an off toggle block", not s.try_move(R), s)
	s = mk([".o...", "....."], ["..a..", "....."], Vector2i(0, 0))
	check("an item can", s.try_move(R) and at(s, 2, 0) == LevelState.BALL, s)
	var L5 := lvl([".....", "..P..", "....."], [".>>>.", ".....", "....."], Vector2i(4, 2))
	L5["holds"][0][1] = 100
	s = LevelState.from_level(L5)
	s.interact()
	check("a junction rides a conveyor belt", s.hold_map[s.idx(Vector2i(2, 0))] == LevelState.HOLD_WILD, s)
	var L6 := lvl(["hrP..", "v....", "w....", "....."], ["....", "....", "....", ">..."], Vector2i(4, 3))
	L6["holds"][2][0] = 100
	s = LevelState.from_level(L6)
	check("a piston pushes a junction onto a belt", s.hold_map[s.idx(Vector2i(0, 3))] == LevelState.HOLD_WILD, s)
	# ---- snapshot/undo with floor
	s = mk([".G...", "....."], [], Vector2i(0, 0))
	var snap := s.snapshot()
	s.interact()
	s.restore(snap)
	check("undo brings a toggle back on", at(s, 1, 0) == LevelState.TOGGLE and s.floor_map[1] == -1, s)
	print("FAILS: %d" % fails)
	quit()
