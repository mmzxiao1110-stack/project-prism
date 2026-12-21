extends SceneTree
# Plays move lists through the game's own rules and prints the board after
# every move, for crosscheck.py and build.py:
#   godot --headless --path . -s tools/level_forge/hand/play.gd -- <in.json> <out.txt>
const D := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
const CODE := {8: 1, 0: 3, 19: 4, 13: 5, 7: 6, 12: 7, 40: 10, 41: 11, 42: 12, 43: 13, 1: 14, 2: 15, 44: 18}
func _init():
	var a := OS.get_cmdline_user_args()
	var out := FileAccess.open(a[1], FileAccess.WRITE)
	for c in JSON.parse_string(FileAccess.get_file_as_string(a[0])):
		var s := LevelState.from_level(c["level"])
		out.store_line("= " + key(s))
		for m in c["moves"]:
			if m == "E": s.interact()
			else: s.try_move(D[m])
			out.store_line(key(s) + (" W" if s.is_won() else ""))
			if s.is_won(): break
	quit()
func key(s: LevelState) -> String:
	var o := ""
	for i in s.width * s.height:
		var p := 0
		if s.color_map[i] >= 0: p = CODE.get(s.color_map[i], 9)
		elif s.hold_map[i] == 300: p = 8
		elif s.hold_map[i] == 0: p = 2
		elif s.hold_map[i] == 1: p = 16
		elif s.hold_map[i] == 2: p = 17
		o += "%02x" % (p | ((mini(s.floor_map[i], 4) + 1) << 5))
	var pl := s.idx(s.players[0])
	return o + "%02x%02x" % [pl & 255, pl >> 8]
