class_name DataLoader
extends RefCounted
## Helpers for loading JSON data files and Resource folders (export-safe).


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("Data file missing: %s" % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("Invalid JSON: %s" % path)
	return parsed


## Loads every .tres in a folder. Handles the ".remap" files of exported builds.
static func load_resources(dir_path: String) -> Array:
	var result: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("Resource folder missing: %s" % dir_path)
		return result
	var files := dir.get_files()
	var seen := {}
	for f in files:
		var file: String = f
		if file.ends_with(".remap"):
			file = file.trim_suffix(".remap")
		if not (file.ends_with(".tres") or file.ends_with(".res")):
			continue
		if seen.has(file):
			continue
		seen[file] = true
		var res := load(dir_path.path_join(file))
		if res:
			result.append(res)
	return result
