class_name Campaign
extends RefCounted
## The campaign maps: one JSON file per map in levels/campaign/maps/.
##
##   {
##     "id": "aquarium", "order": 1, "title": "Aquarium", "theme": "aquarium",
##     "nodes": [
##       {"id": "start", "kind": "start", "slot": [0, 4]},
##       {"id": "n1", "kind": "main", "slot": [1, 5], "file": "res://levels/campaign/aquarium/n1.json"},
##       {"id": "n2", "kind": "side", "slot": [1, 4], "file": "..."},
##       {"id": "n3", "kind": "hard", "slot": [1, 2], "file": "..."},
##       {"id": "end", "kind": "end", "slot": [7, 4]}
##     ],
##     "roads": [{"a": "start", "b": "n1", "style": "solid"}, ...],
##     "panels": [[x, y, w, h], ...]   (see-through backdrop panels, in grid squares)
##   }
##
## The layout is a 16 x 16 grid with a level spot on every other square:
## 8 x 8 spots, "slot" is [0..7, 0..7]. Kinds: start, end
## (leads to the next map), main (the main route: solid roads), side (branches:
## dotted roads) and hard (no road: a link to the end of a branch unlocks it
## once that level is done, and you jump to it from there).

const DIR := "res://levels/campaign/maps"
const LEVEL_ROOT := "res://levels/campaign"
const SLOTS := 8
const DEFAULTS := [
	["aquarium", "Aquarium"],
	["dream", "Dream"],
	["forest", "Forest"],
	["mono", "Mono"],
	["farewell", "Farewell"],
	["summit", "Summit"],
]

## Set by the game before it opens the editor for a map's level, read by the
## editor (Back to map) and then by the game again: {map, node, path}.
static var edit_return := {}


static func path_of(m: Dictionary) -> String:
	return DIR.path_join("%d-%s.json" % [int(m["order"]), str(m["id"])])


## A new, empty map (start and end only).
static func blank(id: String, title: String, order: int, theme: String) -> Dictionary:
	return {"id": id, "order": order, "title": title, "theme": theme,
		"nodes": [{"id": "start", "kind": "start", "slot": [0, 4]}, {"id": "end", "kind": "end", "slot": [SLOTS - 1, 4]}],
		"roads": [], "panels": []}


## Every map in the folder, in order. The first time (no maps yet) the
## six default maps are made.
static func load_maps() -> Array:
	if not OS.has_feature("template"):   # (an exported game can't write its own files)
		DirAccess.make_dir_recursive_absolute(DIR)
	var maps := []
	for file in DirAccess.get_files_at(DIR):
		if not file.ends_with(".json"):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(file)))
		if typeof(data) != TYPE_DICTIONARY or not data.has("id"):
			continue
		var m := blank(str(data["id"]), str(data["id"]).capitalize(), 1, "dream")
		for key in data:
			m[key] = data[key]
		_clean(m)
		maps.append(m)
	if maps.is_empty():
		for k in DEFAULTS.size():
			var m := blank(DEFAULTS[k][0], DEFAULTS[k][1], k + 1, DEFAULTS[k][0])
			save_map(m)
			maps.append(m)
	maps.sort_custom(func(x, y): return int(x["order"]) < int(y["order"]))
	return maps


## After maps were added, removed or moved: numbers them 1, 2, 3 ... in the
## array's order and renames their files to match.
static func renumber(maps: Array) -> void:
	for k in maps.size():
		var m: Dictionary = maps[k]
		if int(m["order"]) != k + 1:
			var old := path_of(m)
			m["order"] = k + 1
			if FileAccess.file_exists(old):
				DirAccess.remove_absolute(old)
		save_map(m)


## A map id not used yet ("map6", "map7", ...).
static func new_map_id(maps: Array) -> String:
	var k := maps.size() + 1
	while maps.any(func(m): return str(m["id"]) == "map%d" % k):
		k += 1
	return "map%d" % k


static func delete_map(m: Dictionary) -> void:
	if FileAccess.file_exists(path_of(m)):
		DirAccess.remove_absolute(path_of(m))


static func _clean(m: Dictionary) -> void:
	m["order"] = int(m.get("order", 1))
	for n in m["nodes"]:
		var s: Array = n.get("slot", [0, 0])
		n["slot"] = [clampi(int(s[0]), 0, SLOTS - 1), clampi(int(s[1]), 0, SLOTS - 1)]
	var roads := []
	for r in m.get("roads", []):
		roads.append({"a": str(r["a"]), "b": str(r["b"]), "style": "dotted" if str(r.get("style", "solid")) == "dotted" else "solid"})
	m["roads"] = roads
	var panels := []
	for p in m.get("panels", []):
		panels.append([int(p[0]), int(p[1]), int(p[2]), int(p[3])])
	m["panels"] = panels


static func save_map(m: Dictionary) -> void:
	if not OS.has_feature("template"):   # (an exported game can't write its own files)
		DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(path_of(m), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(m, "\t"))
		f.close()


static func node_index(m: Dictionary, id: String) -> int:
	var nodes: Array = m["nodes"]
	for i in nodes.size():
		if str(nodes[i]["id"]) == id:
			return i
	return -1


static func node_at(m: Dictionary, slot: Vector2i) -> int:
	var nodes: Array = m["nodes"]
	for i in nodes.size():
		if Vector2i(nodes[i]["slot"][0], nodes[i]["slot"][1]) == slot:
			return i
	return -1


static func new_id(m: Dictionary) -> String:
	var k := 1
	while node_index(m, "n%d" % k) != -1:
		k += 1
	return "n%d" % k


## Where a map's level is kept: levels/campaign/<map id>/<node id>.json.
static func level_path(m: Dictionary, node_id: String) -> String:
	return LEVEL_ROOT.path_join(str(m["id"])).path_join("%s.json" % node_id)


static func write_level(path: String, level: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(LevelData.to_json(level))
		f.close()
