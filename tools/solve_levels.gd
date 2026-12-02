extends SceneTree
## Headless level checker, using the real game rules.
##   godot --headless --path . --script res://tools/solve_levels.gd
## For each level it replays the stored "solution" and checks that it wins.
## Levels without a solution are searched breadth-first (fine for small
## levels; big open levels can take a long time).
## Optional: -- <level_number> to check one level.

const MAX_STATES := 300000
const ACTIONS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP, "E": Vector2i.ZERO}


func _init() -> void:
	var only := -1
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		only = int(args[0])
	var all_ok := true
	for i in Levels.count():
		if only != -1 and i + 1 != only:
			continue
		var data: Dictionary = Levels.LEVELS[i]
		var sol: String = data.get("solution", "")
		var ok := false
		if sol != "":
			ok = replay(Levels.make_state(i), sol)
			print("Level %d '%s': stored solution (%d moves) %s" % [i + 1, data.name, sol.length(), "WINS" if ok else "DOES NOT WIN"])
		else:
			var result := solve(Levels.make_state(i))
			ok = result.solved
			if ok:
				print("Level %d '%s': solved in %d moves  %s" % [i + 1, data.name, result.path.length(), result.path])
			else:
				print("Level %d '%s': NO SOLUTION FOUND (%d states)" % [i + 1, data.name, result.states])
		all_ok = all_ok and ok
	quit(0 if all_ok else 1)


func replay(s: LevelState, moves: String) -> bool:
	for a in moves:
		if a == "E":
			s.interact()
		elif not s.try_move(ACTIONS[a]):
			push_warning("Move %s was blocked" % a)
		if s.is_won():
			return true
	return false


func key(s: LevelState) -> String:
	return "%s%s" % [s.player, s.color_map]


func solve(start: LevelState) -> Dictionary:
	if start.is_won():
		return {"solved": true, "path": "", "states": 1}
	var seen := {key(start): true}
	var queue: Array = [[start.snapshot(), ""]]
	var head := 0
	var s := start
	while head < queue.size() and seen.size() < MAX_STATES:
		var item: Array = queue[head]
		head += 1
		for a in ACTIONS:
			s.restore(item[0])
			if a == "E":
				s.interact()
			elif not s.try_move(ACTIONS[a]):
				continue
			var k := key(s)
			if seen.has(k):
				continue
			seen[k] = true
			var path: String = item[1] + a
			if s.is_won():
				return {"solved": true, "path": path, "states": seen.size()}
			queue.append([s.snapshot(), path])
	return {"solved": false, "path": "", "states": seen.size()}
