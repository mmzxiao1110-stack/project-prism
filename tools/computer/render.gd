extends SceneTree
## Like harness.gd, plus {"op": "shot", "path": p, "rect": [x, y, w, h]}:
## writes the board as a PNG, one pixel per cell, each block in the average
## colour of its sprite (lit / unlit as the game draws it).

var s: LevelState
var ox := 0
var oy := 0
var avg := {}

func _avg(t: Texture2D, shade := 1.0) -> Color:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	var r := 0.0; var g := 0.0; var b := 0.0; var n := 0.0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			r += c.r; g += c.g; b += c.b; n += 1
	return Color(r / n * shade, g / n * shade, b / n * shade)

func _colour(i: int) -> Color:
	var c := s.color_map[i]
	if c == LevelState.EMPTY:
		return Color8(38, 38, 44)
	var on := s.power_working(i) if c == LevelState.POWER else s.block_powered(i)
	var key := "%d_%s" % [c, on]
	if not avg.has(key):
		var t: Texture2D
		if c == LevelState.LAMP_BLOCK:
			t = Board.LAMP_ON_BLOCK_TEX if on else Board.LAMP_OFF_BLOCK_TEX
		elif c == LevelState.POWER:
			t = Board.LAMP_ON_TEX if on else Board.BLOCK_TEX[LevelState.LAMP]
		elif Board.BLOCK_TEX.has(c):
			t = Board.BLOCK_TEX[c]
		else:
			t = Board.piece_tex(c)
		var shade := 1.0
		if (c == LevelState.RED or c == LevelState.BLUE) and not on:
			shade = 0.62
		avg[key] = _avg(t, shade)
	return avg[key]

func _init():
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PLAN")))
	var level := LevelData.from_json(FileAccess.get_file_as_string(plan["level"]))
	var r := LevelData.content_rect(level)
	ox = int(plan["origin"][0]) + int(r[0])
	oy = int(plan["origin"][1]) + int(r[1])
	s = LevelState.from_level(LevelData.for_play(level), false)
	s.auto_settle = false
	for st in plan["steps"]:
		match str(st["op"]):
			"settle":
				var n := 0
				while n < int(st.get("max", 400)) and s.step_round():
					n += 1
				print("SETTLE %d" % n)
			"E":
				s.interact()
			"shot":
				var rc: Array = st.get("rect", [0, 0, s.width, s.height])
				var img := Image.create(int(rc[2]), int(rc[3]), false, Image.FORMAT_RGB8)
				for y in int(rc[3]):
					for x in int(rc[2]):
						var c := Vector2i(int(rc[0]) + x - ox, int(rc[1]) + y - oy)
						if s.in_bounds(c):
							img.set_pixel(x, y, _colour(s.idx(c)))
				img.save_png(str(st["path"]))
				print("SHOT ", st["path"])
	quit()
