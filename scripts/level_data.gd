class_name LevelData
extends RefCounted
## Editor levels: creating, resizing, saving and loading.
##
## A level is a Dictionary that saves as JSON. The board is two number
## matrices (one row per line), -1 meaning empty:
##   {
##     "name": "My level", "width": 16, "height": 10,
##     "colors": 3,              # colours in the cycle (1..6), not counting OFF
##     "player": [8, 5],         # start cell, [-1, -1] if not placed
##     "goal": [1, 2, 3],        # the chain to build (colour numbers)
##     "blocks": [[-1, 0, 2, ...], ...],   # block colour per cell
##     "holds":  [[-1, -1, 100, ...], ...] # hold colour per cell (100 = wild)
##     "pistons": [[-1, 0, ...], ...]       # piston direction per cell:
##                                          # 0 right, 1 left, 2 down, 3 up
##     "sticky_pistons": true,              # optional, defaults to true
##     "lamps_stick_grey": true,            # optional: lamps stick to grey blocks
##     "player_sticky": true,               # optional: the player pushes same-colour blobs together
##     "infinite": true,                    # optional: free roam, the board has no edges
##     "origin": [-3, 2],                   # optional: world cell of matrix cell [0][0]
##     "solution": "RRUE..."     # optional: a known solution (U D L R move, E shift)
##   }
## Colour numbers: 0 grey, 1 red, 2 blue, 3 yellow, 4 green, 5 purple, 6 orange.
## In the holds matrix, 200-203 are diodes and 210-213 gauges, facing right,
## left, down, up; 300 is the Prism (the goal).
## Block 7 is the power block: red/blue blobs touching it are on (others are
## off). Block 9 is the null block: it stops the same-colour blobs touching it
## from changing colour on E (see LevelState).

const LEVEL_DIR := "user://levels"
const BUNDLED_DIR := "res://levels"   # puzzles that ship with the game
const AUTOSAVE_PATH := "user://autosave.json"
const SETTINGS_PATH := "user://settings.cfg"
const MIN_W := 4
const MAX_W := 24
const MIN_H := 3
const MAX_H := 14
const MAX_GOAL := 10
const MAX_ROAM := 256   # largest free-roam level that can be saved or loaded


static func create(w := 16, h := 10, colors := 3) -> Dictionary:
	return {
		"name": "Untitled",
		"width": w,
		"height": h,
		"colors": colors,
		"sticky_pistons": true,
		"player": [w / 2, h / 2],
		"goal": [],
		"blocks": matrix(w, h, -1),
		"holds": matrix(w, h, -1),
		"pistons": matrix(w, h, -1),
	}


static func matrix(w: int, h: int, value: int) -> Array:
	var rows := []
	for y in h:
		var row := []
		row.resize(w)
		row.fill(value)
		rows.append(row)
	return rows


static func copy(level: Dictionary) -> Dictionary:
	return level.duplicate(true)


## A copy of `level` at a new size. Content stays anchored to the top-left.
static func resized(level: Dictionary, w: int, h: int) -> Dictionary:
	var out := copy(level)
	out["width"] = w
	out["height"] = h
	for key in ["blocks", "holds", "pistons"]:
		var m := matrix(w, h, -1)
		var old: Array = level.get(key, matrix(int(level["width"]), int(level["height"]), -1))
		for y in mini(h, int(level["height"])):
			for x in mini(w, int(level["width"])):
				m[y][x] = old[y][x]
		out[key] = m
	var p: Array = out["player"]
	if int(p[0]) >= w or int(p[1]) >= h:
		out["player"] = [-1, -1]
	return out


## A copy of `level` with empty cells added on each side. In free roam the
## origin moves too, so everything keeps its world position.
static func grown(level: Dictionary, left: int, top: int, right: int, bottom: int) -> Dictionary:
	var out := copy(level)
	var w := int(level["width"])
	var h := int(level["height"])
	var nw := w + left + right
	var nh := h + top + bottom
	out["width"] = nw
	out["height"] = nh
	for key in ["blocks", "holds", "pistons"]:
		var m := matrix(nw, nh, -1)
		var old: Array = level.get(key, matrix(w, h, -1))
		for y in h:
			for x in w:
				m[y + top][x + left] = old[y][x]
		out[key] = m
	var p: Array = level["player"]
	if int(p[0]) >= 0 and int(p[1]) >= 0:
		out["player"] = [int(p[0]) + left, int(p[1]) + top]
	var org: Array = level.get("origin", [0, 0])
	out["origin"] = [int(org[0]) - left, int(org[1]) - top]
	return out


## The smallest rectangle [x, y, w, h] holding every block, hold, piston and
## the player, or [] if the level is empty.
static func content_rect(level: Dictionary) -> Array:
	var x0 := 1 << 30
	var y0 := 1 << 30
	var x1 := -1
	var y1 := -1
	for key in ["blocks", "holds", "pistons"]:
		var rows: Array = level.get(key, [])
		for y in rows.size():
			for x in rows[y].size():
				if int(rows[y][x]) != -1:
					x0 = mini(x0, x); y0 = mini(y0, y); x1 = maxi(x1, x); y1 = maxi(y1, y)
	var p: Array = level["player"]
	if int(p[0]) >= 0 and int(p[1]) >= 0:
		x0 = mini(x0, int(p[0])); y0 = mini(y0, int(p[1]))
		x1 = maxi(x1, int(p[0])); y1 = maxi(y1, int(p[1]))
	if x1 < 0:
		return []
	return [x0, y0, x1 - x0 + 1, y1 - y0 + 1]


## A copy of `level` cut down to the w × h cells starting at (x, y).
## Anything outside is dropped; the origin moves so the rest stays put.
static func cropped(level: Dictionary, x: int, y: int, w: int, h: int) -> Dictionary:
	var out := copy(level)
	var lw := int(level["width"])
	var lh := int(level["height"])
	out["width"] = w
	out["height"] = h
	for key in ["blocks", "holds", "pistons"]:
		var m := matrix(w, h, -1)
		var old: Array = level.get(key, matrix(lw, lh, -1))
		for yy in h:
			for xx in w:
				var sx := xx + x
				var sy := yy + y
				if sx >= 0 and sy >= 0 and sx < lw and sy < lh:
					m[yy][xx] = old[sy][sx]
		out[key] = m
	var p: Array = level["player"]
	var px := int(p[0]) - x
	var py := int(p[1]) - y
	out["player"] = [px, py] if int(p[0]) >= 0 and px >= 0 and py >= 0 and px < w and py < h else [-1, -1]
	var org: Array = level.get("origin", [0, 0])
	out["origin"] = [int(org[0]) + x, int(org[1]) + y]
	return out


# ------------------------------------------------------------------- JSON

## Pretty JSON with each matrix row on one line, so saved files are readable.
static func to_json(level: Dictionary) -> String:
	var lines := ["{"]
	lines.append('\t"name": %s,' % JSON.stringify(str(level["name"])))
	for key in ["width", "height", "colors"]:
		lines.append('\t"%s": %d,' % [key, int(level[key])])
	if not bool(level.get("sticky_pistons", true)):
		lines.append('\t"sticky_pistons": false,')
	if not bool(level.get("lamps_stick_grey", true)):
		lines.append('\t"lamps_stick_grey": false,')
	if bool(level.get("player_sticky", false)):
		lines.append('\t"player_sticky": true,')
	if bool(level.get("infinite", false)):
		lines.append('\t"infinite": true,')
	var org: Array = level.get("origin", [0, 0])
	if int(org[0]) != 0 or int(org[1]) != 0:
		lines.append('\t"origin": [%d, %d],' % [int(org[0]), int(org[1])])
	lines.append('\t"player": %s,' % JSON.stringify(level["player"]))
	lines.append('\t"goal": %s,' % JSON.stringify(level["goal"]))
	if level.has("solution"):
		lines.append('\t"solution": %s,' % JSON.stringify(str(level["solution"])))
	var keys := ["blocks", "holds", "pistons"]
	for key in keys:
		lines.append('\t"%s": [' % key)
		var rows: Array = level[key]
		for y in rows.size():
			var cells := []
			for v in rows[y]:
				cells.append("%3d" % int(v))
			lines.append("\t\t[%s]%s" % [", ".join(cells), "," if y < rows.size() - 1 else ""])
		lines.append("\t]%s" % ("," if key != keys[-1] else ""))
	lines.append("}")
	return "\n".join(lines)


## Parses and validates a level. Returns {} if the text isn't a valid level.
static func from_json(text: String) -> Dictionary:
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var roam := bool(data.get("infinite", false))
	# A board bigger than a fixed level can be came from free roam: load it as
	# free roam instead of cutting off everything past MAX_W × MAX_H.
	if int(data.get("width", 0)) > MAX_W or int(data.get("height", 0)) > MAX_H:
		roam = true
	var w := clampi(int(data.get("width", 0)), MIN_W, MAX_ROAM if roam else MAX_W)
	var h := clampi(int(data.get("height", 0)), MIN_H, MAX_ROAM if roam else MAX_H)
	if not data.has("blocks") or not data.has("holds"):
		return {}
	var level := create(w, h, clampi(int(data.get("colors", 3)), 1, LevelState.MAX_COLORS))
	level["name"] = str(data.get("name", "Untitled"))
	level["sticky_pistons"] = bool(data.get("sticky_pistons", true))
	if not bool(data.get("lamps_stick_grey", true)):
		level["lamps_stick_grey"] = false
	if bool(data.get("player_sticky", false)):
		level["player_sticky"] = true
	if roam:
		level["infinite"] = true
	var org = data.get("origin", [0, 0])
	if typeof(org) == TYPE_ARRAY and org.size() == 2:
		level["origin"] = [int(org[0]), int(org[1])]
	for key in ["blocks", "holds", "pistons"]:
		if key == "pistons" and not data.has(key):
			continue  # levels from before pistons existed
		var src = data[key]
		if typeof(src) != TYPE_ARRAY:
			return {}
		for y in mini(h, src.size()):
			if typeof(src[y]) != TYPE_ARRAY:
				return {}
			for x in mini(w, src[y].size()):
				level[key][y][x] = int(src[y][x])
	var p = data.get("player", [-1, -1])
	if typeof(p) == TYPE_ARRAY and p.size() == 2:
		level["player"] = [int(p[0]), int(p[1])]
	var goal := []
	for c in data.get("goal", []):
		goal.append(int(c))
	level["goal"] = goal
	if typeof(data.get("solution")) == TYPE_STRING and data["solution"] != "":
		level["solution"] = data["solution"]
	return level


# ------------------------------------------------------------------ files

static func slug(name: String) -> String:
	var s := ""
	for ch in name.strip_edges().to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			s += ch
		elif not s.ends_with("-"):
			s += "-"
	s = s.trim_prefix("-").trim_suffix("-")
	return s if s != "" else "untitled"


static func save(level: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(LEVEL_DIR)
	var path := "%s/%s.json" % [LEVEL_DIR, slug(str(level["name"]))]
	_write(path, to_json(level))
	return path


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return from_json(FileAccess.get_file_as_string(path))


static func delete(path: String) -> void:
	DirAccess.remove_absolute(path)


## Saved levels, newest first: [{path, name, width, height, colors, modified}]
static func list() -> Array:
	return _list_dir(LEVEL_DIR)


## Puzzles (or another bundled folder, like "gates") that ship with the game,
## by file name.
static func list_bundled(sub := "") -> Array:
	var out := _list_dir(BUNDLED_DIR if sub == "" else BUNDLED_DIR.path_join(sub))
	out.sort_custom(func(a, b): return a["path"] < b["path"])
	return out


static func _list_dir(folder: String) -> Array:
	var out := []
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var path := "%s/%s" % [folder, f]
		var level := load_file(path)
		if level.is_empty():
			continue
		out.append({
			"path": path,
			"name": level["name"],
			"width": level["width"],
			"height": level["height"],
			"colors": level["colors"],
			"modified": FileAccess.get_modified_time(path),
		})
	out.sort_custom(func(a, b): return a["modified"] > b["modified"])
	return out


static func autosave(level: Dictionary) -> void:
	_write(AUTOSAVE_PATH, to_json(level))


static func load_autosave() -> Dictionary:
	return load_file(AUTOSAVE_PATH)


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)