extends SceneTree
## Headless level checker. Breadth-first searches every level using the real
## game rules and prints the shortest solution (or reports it unsolvable).
##   godot --headless --path . --script res://tools/solve_levels.gd
## Optional: -- <level_number> to check a single level.

const MAX_STATES := 400000
const ACTIONS := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP, "E": Vector2i.ZERO}


func _init() -> void:
	var only := -1
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		only = int(args[0])
	var all_ok := true
	for i in Levels.LEVELS.size():
		if only != -1 and i + 1 != only:
			continue
		var data: Dictionary = Levels.LEVELS[i]
		var result := solve(Levels.make_state(i))
		if result.solved:
			print("Level %d '%s': solved in %d steps (%d states)  %s" % [i + 1, data.name, result.path.length(), result.states, result.path])
		else:
			all_ok = false
			print("Level %d '%s': NO SOLUTION (%d states explored)" % [i + 1, data.name, result.states])
	quit(0 if all_ok else 1)


func solve(start: LevelState) -> Dictionary:
	if start.is_won():
		return {"solved": true, "path": "", "states": 1}
	var seen := {start.state_key(): true}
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
			var key := s.state_key()
			if seen.has(key):
				continue
			seen[key] = true
			var path: String = item[1] + a
			if s.is_won():
				return {"solved": true, "path": path, "states": seen.size()}
			var snap := s.snapshot()
			snap["facing"] = Vector2i.DOWN
			queue.append([snap, path])
	return {"solved": false, "path": "", "states": seen.size()}
