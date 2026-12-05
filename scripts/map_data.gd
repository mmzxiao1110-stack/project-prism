class_name MapData
extends RefCounted
## The campaign maps (levels/campaign/maps.json): loading, saving and helpers.
##
##   {"maps": [{
##       "id": "dream", "name": "Dream", "subtitle": "where the light first gathers",
##       "theme": "dream",               # background preset (PixelSky.PRESETS)
##       "road_style": "dotted",         # or "dashed"
##       "show_names": true,             # draw level names under the squares
##       "nodes": [
##           {"id": "start", "kind": "start", "cell": [1, 3]},
##           {"id": "n1", "kind": "level", "name": "First Light",
##            "file": "res://levels/campaign/dream/n1.json", "cell": [3, 3]},
##           {"id": "end", "kind": "end", "to": "farewell", "cell": [6, 3]}
##       ],
##       "links": [[0, 1], [1, 2]]       # roads, as pairs of node indexes
##   }]}
##
## Kinds: "start" (where you appear, one per map), "level" (a square you enter;
## numbered in the order they appear in "nodes"), "end" (the way out, optionally
## to another map). Older files may still have "gate" nodes: they act as ends.

const PATH := "res://levels/campaign/maps.json"
## A copy in your user folder too, so maps survive even where the game folder
## can't be written (an exported game). Whichever is newer is loaded.
const USER_PATH := "user://maps.json"
const LEVEL_ROOT := "res://levels/campaign"
const STYLES := ["dotted", "dashed"]


static func load_all() -> Array:
	var path := PATH
	if FileAccess.file_exists(USER_PATH) and (not FileAccess.file_exists(PATH)
			or FileAccess.get_modified_time(USER_PATH) > FileAccess.get_modified_time(PATH)):
		path = USER_PATH
	if not FileAccess.file_exists(path):
		return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return []
	var maps: Array = data.get("maps", [])
	for m in maps:
		normalize(m)
		var links := []
		for l in m["links"]:
			links.append([int(l[0]), int(l[1])])
		m["links"] = links
	return maps


## Fills in defaults so every map has every key.
static func normalize(m: Dictionary) -> void:
	if not m.has("id"):
		m["id"] = "map"
	for key in ["name", "subtitle"]:
		if not m.has(key):
			m[key] = ""
	if not m.has("theme"):
		m["theme"] = "dream"
	if not STYLES.has(str(m.get("road_style", ""))):
		m["road_style"] = "dotted"
	if not m.has("show_names"):
		m["show_names"] = true
	if not m.has("nodes"):
		m["nodes"] = []
	if not m.has("links"):
		m["links"] = []
	for n in m["nodes"]:
		# JSON numbers load as floats: keep cells as whole numbers.
		var c: Array = n.get("cell", [0, 0])
		n["cell"] = [int(c[0]), int(c[1])]
		if n.has("needs"):
			n["needs"] = int(n["needs"])
		if str(n.get("kind", "level")) == "gate":
			n["kind"] = "end"
		if not n.has("kind"):
			n["kind"] = "level"


static func new_map(id: String, name: String) -> Dictionary:
	var m := {"id": id, "name": name, "subtitle": "", "theme": "dream", "road_style": "dotted",
		"show_names": true, "nodes": [], "links": []}
	return m


## Saves every map. Levels picked from your own saved levels (user://) are
## copied next to the map (levels/campaign/<map id>/<node id>.json) so the game
## can ship them. Returns "" on success, or an error message.
static func save_all(maps: Array) -> String:
	var copy := FileAccess.open(USER_PATH, FileAccess.WRITE)
	if copy:
		copy.store_string(JSON.stringify({"maps": maps}, "\t"))
		copy.close()
	for m in maps:
		for n in m["nodes"]:
			var file := str(n.get("file", ""))
			if file.begins_with("user://"):
				var level := LevelData.load_file(file)
				if level.is_empty():
					continue
				var dir := LEVEL_ROOT.path_join(str(m["id"]))
				DirAccess.make_dir_recursive_absolute(dir)
				var dest := dir.path_join("%s.json" % str(n["id"]))
				var f := FileAccess.open(dest, FileAccess.WRITE)
				if f == null:
					return "Couldn't copy levels into the game folder (is it read-only?)"
				f.store_string(LevelData.to_json(level))
				f.close()
				n["file"] = dest
	var out := FileAccess.open(PATH, FileAccess.WRITE)
	if out == null:
		return "Couldn't write %s" % PATH
	out.store_string(JSON.stringify({"maps": maps}, "\t"))
	out.close()
	# Refresh the user copy too (level paths may have changed above).
	var again := FileAccess.open(USER_PATH, FileAccess.WRITE)
	if again:
		again.store_string(JSON.stringify({"maps": maps}, "\t"))
		again.close()
	return ""


static func cell_of(n: Dictionary) -> Vector2i:
	var c: Array = n.get("cell", [0, 0])
	return Vector2i(int(c[0]), int(c[1]))


## Level numbers in map order: node index -> 1, 2, 3...
static func numbers(m: Dictionary) -> Dictionary:
	var out := {}
	var k := 1
	var nodes: Array = m["nodes"]
	for i in nodes.size():
		if str(nodes[i].get("kind", "level")) == "level":
			out[i] = k
			k += 1
	return out


static func start_index(m: Dictionary) -> int:
	var nodes: Array = m["nodes"]
	for i in nodes.size():
		if str(nodes[i].get("kind", "")) == "start":
			return i
	return 0 if not nodes.is_empty() else -1


## Indexes of the nodes joined to node i by a road.
static func neighbours(m: Dictionary, i: int) -> Array[int]:
	var out: Array[int] = []
	for l in m["links"]:
		if int(l[0]) == i:
			out.append(int(l[1]))
		elif int(l[1]) == i:
			out.append(int(l[0]))
	return out


static func has_link(m: Dictionary, a: int, b: int) -> bool:
	for l in m["links"]:
		if (int(l[0]) == a and int(l[1]) == b) or (int(l[0]) == b and int(l[1]) == a):
			return true
	return false


## Removes node i and every road touching it, renumbering the rest.
static func remove_node(m: Dictionary, i: int) -> void:
	m["nodes"].remove_at(i)
	var links := []
	for l in m["links"]:
		var a := int(l[0])
		var b := int(l[1])
		if a == i or b == i:
			continue
		links.append([a - (1 if a > i else 0), b - (1 if b > i else 0)])
	m["links"] = links


## Moves node `from` to position `to` in the node list, keeping roads attached.
static func move_node(m: Dictionary, from: int, to: int) -> void:
	var nodes: Array = m["nodes"]
	if from == to or to < 0 or to >= nodes.size():
		return
	var order := range(nodes.size())
	var item = order.pop_at(from)
	order.insert(to, item)
	var remap := {}
	for k in order.size():
		remap[order[k]] = k
	var new_nodes := []
	for k in order:
		new_nodes.append(nodes[k])
	m["nodes"] = new_nodes
	var links := []
	for l in m["links"]:
		links.append([remap[int(l[0])], remap[int(l[1])]])
	m["links"] = links


static func unique_id(m: Dictionary, prefix: String) -> String:
	var used := {}
	for n in m["nodes"]:
		used[str(n.get("id", ""))] = true
	var k := 1
	while used.has("%s%d" % [prefix, k]):
		k += 1
	return "%s%d" % [prefix, k]
