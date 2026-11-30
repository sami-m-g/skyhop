class_name JsonUtil
extends RefCounted
## Type-safe helpers for reading JSON-decoded dictionaries and for atomic file I/O.
## JSON numbers always decode as float, so the getters accept both int and float.


static func get_float(data: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = data.get(key, fallback)
	if value is float:
		var f: float = value
		return f
	if value is int:
		var i: int = value
		return float(i)
	return fallback


static func get_int(data: Dictionary, key: String, fallback: int) -> int:
	var value: Variant = data.get(key, fallback)
	if value is int:
		var i: int = value
		return i
	if value is float:
		var f: float = value
		return roundi(f)
	return fallback


static func get_bool(data: Dictionary, key: String, fallback: bool) -> bool:
	var value: Variant = data.get(key, fallback)
	if value is bool:
		var b: bool = value
		return b
	return fallback


static func get_string(data: Dictionary, key: String, fallback: String) -> String:
	var value: Variant = data.get(key, fallback)
	if value is String or value is StringName:
		return str(value)
	return fallback


## Returns the nested dictionary (by reference) or an empty, detached one.
static func get_dict(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key, null)
	if value is Dictionary:
		var d: Dictionary = value
		return d
	return {}


## Returns the nested array (by reference) or an empty, detached one.
static func get_array(data: Dictionary, key: String) -> Array:
	var value: Variant = data.get(key, null)
	if value is Array:
		var a: Array = value
		return a
	return []


## Reads a JSON object from disk. Returns {} if the file is missing or invalid.
static func read_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("JsonUtil: cannot open %s (%s)" % [path, FileAccess.get_open_error()])
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		var d: Dictionary = parsed
		return d
	push_warning("JsonUtil: %s does not contain a JSON object" % path)
	return {}


## Writes data as pretty JSON. Writes a temp file first, then renames it (atomic save).
static func write_json_file(path: String, data: Dictionary) -> bool:
	var dir_path := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var tmp_path := path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("JsonUtil: cannot write %s (%s)" % [tmp_path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var err := DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_warning("JsonUtil: rename to %s failed (%s)" % [path, error_string(err)])
		return false
	return true
