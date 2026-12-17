extends SceneTree
## Runs a machine level the way the editor plays it and reports what wires
## and power blocks are on. Plan (JSON, path in env PLAN):
##   {"level": path, "origin": [x0, y0], "steps": [op, ...]}
## ops: {"op": "drive", "at": [x, y], "on": bool}   a loose power block on/off
##      {"op": "rounds", "n": k}                      k piston rounds
##      {"op": "settle", "max": k}                    rounds until nothing changes
##      {"op": "E"}                                   press E
##      {"op": "move", "dir": [dx, dy]}               the player tries one step
##      {"op": "pos"}                                 prints the player's cell
##      {"op": "read", "name": s, "cells": [[x, y], ...]}  prints 1/0 per cell

var s: LevelState
var ox := 0
var oy := 0

func _c(a) -> Vector2i:
	return Vector2i(int(a[0]) - ox, int(a[1]) - oy)

func _on(c: Vector2i) -> bool:
	var i := s.idx(c)
	if s.color_map[i] == LevelState.POWER:
		return s.power_working(i)
	return s.block_powered(i)

func _init():
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PLAN")))
	var level := LevelData.from_json(FileAccess.get_file_as_string(plan["level"]))
	var r := LevelData.content_rect(level)
	ox = int(plan["origin"][0]) + int(r[0])
	oy = int(plan["origin"][1]) + int(r[1])
	s = LevelState.from_level(LevelData.for_play(level), false)
	s.auto_settle = false   # like the editor: rounds tick on their own
	for st in plan["steps"]:
		match str(st["op"]):
			"drive":
				var i := s.idx(_c(st["at"]))
				s._look_before_update()
				s.color_map[i] = LevelState.POWER if bool(st["on"]) else LevelState.EMPTY
				s.update_locks()
			"rounds":
				for k in int(st["n"]):
					s.step_round()
			"settle":
				var n := 0
				while n < int(st.get("max", 400)) and s.step_round():
					n += 1
				print("SETTLE %d" % n)
			"E":
				s.interact()
			"move":
				s.try_move(Vector2i(int(st["dir"][0]), int(st["dir"][1])))
			"pos":
				print("POS %d %d" % [s.player.x + ox, s.player.y + oy])
			"peek":
				var o := ""
				for a in st["cells"]:
					var c := _c(a)
					o += "%d/%d " % [s.color_map[s.idx(c)], s.hold_map[s.idx(c)]]
				print("PEEK %s" % o)
			"read":
				var out := ""
				for a in st["cells"]:
					out += "1" if _on(_c(a)) else "0"
				print("READ %s %s" % [st["name"], out])
	quit()
