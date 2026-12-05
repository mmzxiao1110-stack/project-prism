class_name Community
extends RefCounted
## Community levels: levels players make in the editor, beat, and publish.
##
## For now "published" means saved into the community folder on this
## computer (user://community), plus any levels shipped with the game in
## res://levels/community. Levels are plain JSON text, so they can also be
## shared by copy and paste: the Community screen's "Paste level" button adds
## one from the clipboard. An online server (upload, browse, ratings) can
## replace list() / publish() later without changing the screens.
##
## A published level is an ordinary level file (see LevelData) with a few
## extra fields: "author", "published" (date), "id" and "solution" (the
## moves its author beat it with, so every published level is solvable).

const DIR := "user://community"
const BUNDLED := "res://levels/community"


## Publishes a level its author has just beaten with `solution`. Returns the
## file's path, or "" if it couldn't be written.
static func publish(level: Dictionary, author: String, solution: String) -> String:
	var l := LevelData.copy(level)
	l["author"] = author.strip_edges() if author.strip_edges() != "" else "Anonymous"
	l["published"] = Time.get_date_string_from_system()
	l["solution"] = solution
	l["id"] = "%s-%d" % [LevelData.slug(str(l["name"])), int(Time.get_unix_time_from_system())]
	return _write(l)


## Adds a level pasted as JSON text. Returns its path, or "" if the text
## isn't a level.
static func import_text(text: String) -> String:
	var l := LevelData.from_json(text)
	if l.is_empty():
		return ""
	if not l.has("author"):
		l["author"] = "Unknown"
	if not l.has("published"):
		l["published"] = Time.get_date_string_from_system()
	if not l.has("id"):
		l["id"] = "%s-%d" % [LevelData.slug(str(l["name"])), int(Time.get_unix_time_from_system())]
	return _write(l)


static func _write(l: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := DIR.path_join("%s.json" % str(l["id"]))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(LevelData.to_json(l))
	f.close()
	return path


## Every community level, newest first: [{path, id, name, author,
## published, width, height, bundled}].
static func list() -> Array:
	var out := []
	for folder in [DIR, BUNDLED]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for fn in DirAccess.get_files_at(folder):
			if not fn.ends_with(".json"):
				continue
			var path: String = folder.path_join(fn)
			var l := LevelData.load_file(path)
			if l.is_empty():
				continue
			out.append({
				"path": path,
				"id": str(l.get("id", fn.get_basename())),
				"name": str(l.get("name", "Untitled")),
				"author": str(l.get("author", "Unknown")),
				"published": str(l.get("published", "")),
				"width": int(l["width"]),
				"height": int(l["height"]),
				"bundled": folder == BUNDLED,
			})
	out.sort_custom(func(a, b): return a["published"] > b["published"])
	return out


## Removes one of your own community levels (not ones shipped with the game).
static func remove(path: String) -> void:
	if path.begins_with(DIR):
		DirAccess.remove_absolute(path)
