class_name LevelData
extends RefCounted
## Editor levels: creating, resizing, saving and loading.
##
## A level is a Dictionary that saves as JSON. The board is two number
## matrices (one row per line), -1 meaning empty:
##   {
##     "name": "My level", "width": 16, "height": 10,
##     "colors": 3,              # colours in the cycle (1..6), not counting OFF
##     "players": [[8, 5], [3, 2]],  # every character's start cell (any number; one
##                                   # input moves them all). Older files have
##                                   # "player": [x, y] (one character) and still load.
##     "goal": [1, 2, 3],        # the chain to build (colour numbers)
##     "blocks": [[-1, 0, 2, ...], ...],   # block colour per cell
##     "holds":  [[-1, -1, 100, ...], ...] # hold colour per cell (100 = wild)
##     "pistons": [[-1, 0, ...], ...]       # piston direction per cell:
##                                          # 0 right, 1 left, 2 down, 3 up
##     "floor": [[-1, 2, ...], ...]         # optional (experimental): conveyor
##                                          # belt direction 0..3
##     "infinite": true,                    # optional: free roam, the board has no edges
##     "origin": [-3, 2],                   # optional: world cell of matrix cell [0][0]
##     "solution": "RRUE..."     # optional: a known solution (U D L R move, E shift)
##   }
## Colour numbers: 0 grey, 1 red, 2 blue, 3 yellow, 4 green, 5 purple, 6 orange.
## Holds: 0 black, 1 red, 2 blue, 100 wild, 300 the Prism (the goal).
## Block 7 is the power block: red/blue blobs touching it are on (others are
## off). Block 9 is the null block: it stops the same-colour blobs touching it
## from changing colour on E. Block 10 is the kill block (see LevelState).

const LEVEL_DIR := "user://levels"
const BUNDLED_DIR := "res://levels"   # puzzles that ship with the game
const AUTOSAVE_PATH := "user://autosave.json"
const SETTINGS_PATH := "user://settings.cfg"
const MIN_W := 4
const MAX_W := 24
const MIN_H := 3
const MAX_H := 14
const MAX_GOAL := 10
const MAX_ROAM := 4096   # largest free-roam level that can be saved or loaded
## Every board layer. "floor" is optional in files (only written when used).
const LAYERS := ["blocks", "holds", "pistons", "floor"]


static func create(w := 16, h := 10, colors := 2) -> Dictionary:
	return {
		"name": "Untitled",
		"width": w,
		"height": h,
		"colors": colors,
		"players": [[w / 2, h / 2]],
		"goal": [],
		"blocks": matrix(w, h, -1),
		"holds": matrix(w, h, -1),
		"pistons": matrix(w, h, -1),
		"floor": matrix(w, h, -1),
	}


## The level as it's played. A free-roam level becomes a fixed board: the
## smallest rectangle holding everything placed in it. Its edges are walls
## (for the characters and everything else), and it's what the screen frames.
static func for_play(level: Dictionary) -> Dictionary:
	if level.is_empty() or not bool(level.get("infinite", false)):
		return level
	if _has_life(level):
		return level   # Life blocks (misc) grow past any edge: the board keeps growing in play
	var r := content_rect(level)
	if r.is_empty():
		return level
	var out := cropped(level, int(r[0]), int(r[1]), int(r[2]), int(r[3]))
	out["infinite"] = false
	return out


static func _has_life(level: Dictionary) -> bool:
	for row in level.get("blocks", []):
		if row.has(LevelState.LIFE):
			return true
	return false


## Every character's start cell, [[x, y], ...]: from "players", or an older
## file's single "player" ([-1, -1] = none).
static func players_of(level: Dictionary) -> Array:
	var out := []
	var src = level.get("players", null)
	if typeof(src) == TYPE_ARRAY:
		for p in src:
			if typeof(p) == TYPE_ARRAY and p.size() == 2 and int(p[0]) >= 0 and int(p[1]) >= 0:
				out.append([int(p[0]), int(p[1])])
		return out
	var one = level.get("player", null)
	if typeof(one) == TYPE_ARRAY and one.size() == 2 and int(one[0]) >= 0 and int(one[1]) >= 0:
		out.append([int(one[0]), int(one[1])])
	return out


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
	for key in LAYERS:
		var m := matrix(w, h, -1)
		var old: Array = level.get(key, matrix(int(level["width"]), int(level["height"]), -1))
		for y in mini(h, int(level["height"])):
			for x in mini(w, int(level["width"])):
				m[y][x] = old[y][x]
		out[key] = m
	out["players"] = players_of(out).filter(func(p): return int(p[0]) < w and int(p[1]) < h)
	out.erase("player")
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
	for key in LAYERS:
		var m := matrix(nw, nh, -1)
		var old: Array = level.get(key, matrix(w, h, -1))
		for y in h:
			for x in w:
				m[y + top][x + left] = old[y][x]
		out[key] = m
	out["players"] = players_of(level).map(func(p): return [int(p[0]) + left, int(p[1]) + top])
	out.erase("player")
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
	for key in LAYERS:
		var rows: Array = level.get(key, [])
		for y in rows.size():
			# whole rows at once (native): big machines are mostly full rows
			var row := PackedInt32Array(rows[y])
			var n := row.size()
			if row.count(-1) == n:
				continue
			var a := 0
			while row[a] == -1:
				a += 1
			var b := n - 1
			while row[b] == -1:
				b -= 1
			x0 = mini(x0, a); y0 = mini(y0, y); x1 = maxi(x1, b); y1 = maxi(y1, y)
	for p in players_of(level):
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
	for key in LAYERS:
		var m := matrix(w, h, -1)
		var old: Array = level.get(key, matrix(lw, lh, -1))
		for yy in h:
			var sy := yy + y
			if sy < 0 or sy >= lh or sy >= old.size():
				continue
			var src: Array = old[sy]
			if x >= 0 and x + w <= src.size() and x + w <= lw:
				m[yy] = src.slice(x, x + w)   # the common case: one native copy
				continue
			for xx in w:
				var sx := xx + x
				if sx >= 0 and sx < lw and sx < src.size():
					m[yy][xx] = src[sx]
		out[key] = m
	var kept := []
	for p in players_of(level):
		var px := int(p[0]) - x
		var py := int(p[1]) - y
		if px >= 0 and py >= 0 and px < w and py < h:
			kept.append([px, py])
	out["players"] = kept
	out.erase("player")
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
	if bool(level.get("infinite", false)):
		lines.append('\t"infinite": true,')
	var org: Array = level.get("origin", [0, 0])
	if int(org[0]) != 0 or int(org[1]) != 0:
		lines.append('\t"origin": [%d, %d],' % [int(org[0]), int(org[1])])
	lines.append('\t"players": %s,' % JSON.stringify(players_of(level)))
	lines.append('\t"goal": %s,' % JSON.stringify(level["goal"]))
	for key in ["author", "published", "id"]:
		if level.has(key):
			lines.append('\t"%s": %s,' % [key, JSON.stringify(str(level[key]))])
	if level.has("solution"):
		lines.append('\t"solution": %s,' % JSON.stringify(str(level["solution"])))
	var keys := ["blocks", "holds", "pistons"]
	if has_floor(level):
		keys.append("floor")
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
	var level := create(w, h, clampi(int(data.get("colors", 2)), 1, LevelState.MAX_COLORS))
	level["name"] = str(data.get("name", "Untitled"))
	if roam:
		level["infinite"] = true
	var org = data.get("origin", [0, 0])
	if typeof(org) == TYPE_ARRAY and org.size() == 2:
		level["origin"] = [int(org[0]), int(org[1])]
	for key in LAYERS:
		if (key == "pistons" or key == "floor") and not data.has(key):
			continue  # levels from before pistons (or the floor layer) existed
		var src = data[key]
		if typeof(src) != TYPE_ARRAY:
			return {}
		for y in mini(h, src.size()):
			if typeof(src[y]) != TYPE_ARRAY:
				return {}
			for x in mini(w, src[y].size()):
				var v := int(src[y][x])
				if key == "holds" and v >= 200 and v < 300:
					v = -1  # diodes and gauges were removed from the game
				if key == "floor" and (v < -1 or v == 4 or v > 5):  # 4 was the old purple toggle tile
					v = -1
				if key == "blocks" and (v == 14 or v == 15 or (v >= 20 and v <= 35)):
					v = -1  # spikes, green toggle blocks, keys, coins and doors were removed
				if key == "blocks" and v == 16:
					v = 11  # the AND Blinker is now just a Blinker: power on two opposite sides makes it AND
				level[key][y][x] = v
	level["players"] = players_of(data)
	var goal := []
	for c in data.get("goal", []):
		goal.append(int(c))
	level["goal"] = goal
	if typeof(data.get("solution")) == TYPE_STRING and data["solution"] != "":
		level["solution"] = data["solution"]
	for key in ["author", "published", "id"]:
		if typeof(data.get(key)) == TYPE_STRING and data[key] != "":
			level[key] = data[key]
	return level


## Does the level use the floor layer (conveyor belts, off toggle blocks)?
static func has_floor(level: Dictionary) -> bool:
	for row in level.get("floor", []):
		for v in row:
			if int(v) != -1:
				return true
	return false


## The floor layer, added if an older level doesn't have one yet.
static func floor_of(level: Dictionary) -> Array:
	if not level.has("floor"):
		level["floor"] = matrix(int(level["width"]), int(level["height"]), -1)
	return level["floor"]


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


## Saves into a folder of your levels ("" = the top, "Puzzles/Hard" = nested).
static func save(level: Dictionary, folder := "") -> String:
	var dir := folder_path(folder)
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.json" % [dir, slug(str(level["name"]))]
	_write(path, to_json(level))
	return path


# ---------------------------------------------------------------- folders

## The real directory of one of your level folders.
static func folder_path(folder: String) -> String:
	return LEVEL_DIR if folder == "" else LEVEL_DIR.path_join(folder)


## Subfolders of a folder, by name (sorted).
static func folders(folder := "") -> PackedStringArray:
	var dir := DirAccess.open(folder_path(folder))
	if dir == null:
		return PackedStringArray()
	var out := dir.get_directories()
	out.sort()
	return out


## A clean folder name: letters, digits, spaces, - and _ only.
static func clean_folder_name(name: String) -> String:
	var out := ""
	for ch in name.strip_edges():
		if ch.is_valid_identifier() or ch in " -_0123456789":
			out += ch
	return out.strip_edges().left(40)


static func make_folder(parent: String, name: String) -> String:
	var clean := clean_folder_name(name)
	if clean == "":
		return ""
	var rel := clean if parent == "" else parent.path_join(clean)
	DirAccess.make_dir_recursive_absolute(folder_path(rel))
	return rel


static func rename_folder(folder: String, new_name: String) -> String:
	var clean := clean_folder_name(new_name)
	if clean == "" or folder == "":
		return ""
	var rel := folder.get_base_dir().path_join(clean) if folder.contains("/") else clean
	if DirAccess.dir_exists_absolute(folder_path(rel)):
		return ""
	DirAccess.rename_absolute(folder_path(folder), folder_path(rel))
	return rel


## Deletes a folder and everything in it.
static func delete_folder(folder: String) -> void:
	if folder == "":
		return
	var dir := folder_path(folder)
	for sub in folders(folder):
		delete_folder(folder.path_join(sub))
	var d := DirAccess.open(dir)
	if d:
		for f in d.get_files():
			DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


## How many levels are in a folder, counting its subfolders.
static func count_levels(folder: String) -> int:
	var k := 0
	var d := DirAccess.open(folder_path(folder))
	if d == null:
		return 0
	for f in d.get_files():
		if f.ends_with(".json"):
			k += 1
	for sub in folders(folder):
		k += count_levels(folder.path_join(sub))
	return k


## Moves a level file into another folder. Returns the new path, or "".
static func move_level(path: String, folder: String) -> String:
	var dir := folder_path(folder)
	DirAccess.make_dir_recursive_absolute(dir)
	var dest := dir.path_join(path.get_file())
	if dest == path:
		return path
	if FileAccess.file_exists(dest):
		dest = dir.path_join("%s-%d.json" % [path.get_file().get_basename(), Time.get_ticks_msec() % 10000])
	if DirAccess.rename_absolute(path, dest) != OK:
		return ""
	return dest


## Every folder, as relative paths ("", "Puzzles", "Puzzles/Hard", ...).
static func all_folders(folder := "") -> Array:
	var out := [folder]
	for sub in folders(folder):
		out += all_folders(sub if folder == "" else folder.path_join(sub))
	return out


## Every one of your levels in every folder, each with its "folder".
static func list_all() -> Array:
	var out := []
	for folder in all_folders():
		for info in _list_dir(folder_path(folder)):
			info["folder"] = folder
			out.append(info)
	return out


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return from_json(FileAccess.get_file_as_string(path))


static func delete(path: String) -> void:
	DirAccess.remove_absolute(path)


## Saved levels, newest first: [{path, name, width, height, colors, modified}]
## Your levels in one folder ("" = the top).
static func list(folder := "") -> Array:
	return _list_dir(folder_path(folder))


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
		var head := _peek(path)
		if head.is_empty():
			continue
		head["path"] = path
		head["modified"] = FileAccess.get_modified_time(path)
		out.append(head)
	out.sort_custom(func(a, b): return a["modified"] > b["modified"])
	return out


## A level's name, width, height and colors, read from the start of its file
## only (they come first): lists stay quick with big machine levels around.
## Falls back to loading the whole file if they aren't there.
static func _peek(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var head := f.get_buffer(mini(f.get_length(), 4096)).get_string_from_utf8()
	f.close()
	var out := {}
	var re := RegEx.new()
	re.compile('"name"\\s*:\\s*("(?:[^"\\\\]|\\\\.)*")')
	var m := re.search(head)
	if m:
		out["name"] = str(JSON.parse_string(m.get_string(1)))
	for key in ["width", "height", "colors"]:
		re.compile('"%s"\\s*:\\s*(-?\\d+)' % key)
		m = re.search(head)
		if m:
			out[key] = int(m.get_string(1))
	if out.size() == 4:
		return out
	var level := load_file(path)
	if level.is_empty():
		return {}
	return {"name": level["name"], "width": level["width"], "height": level["height"], "colors": level["colors"]}


static func autosave(level: Dictionary) -> void:
	_write(AUTOSAVE_PATH, to_json(level))


static func load_autosave() -> Dictionary:
	return load_file(AUTOSAVE_PATH)


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)