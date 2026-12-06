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
	["farewell", "Farewell"],
	["summit", "Summit"],
]

## Set by the game before it opens the editor for a map's level, read by the
## editor (Back to map) and then by the game again: {map, node, path}.
static var edit_return := {}


static func path_of(m: Dictionary) -> String:
	return DIR.path_join("%d-%s.json" % [int(m["order"]), str(m["id"])])


## Every map, in order. Missing ones are created (start and end only).
static func load_maps() -> Array:
	DirAccess.make_dir_recursive_absolute(DIR)
	var maps := []
	for k in DEFAULTS.size():
		var id: String = DEFAULTS[k][0]
		var m := {"id": id, "order": k + 1, "title": DEFAULTS[k][1], "theme": id,
			"nodes": [{"id": "start", "kind": "start", "slot": [0, 4]}, {"id": "end", "kind": "end", "slot": [7, 4]}],
			"roads": []}
		var path := path_of(m)
		if FileAccess.file_exists(path):
			var data = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(data) == TYPE_DICTIONARY:
				for key in data:
					m[key] = data[key]
		else:
			save_map(m)
		_clean(m)
		maps.append(m)
	return maps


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
