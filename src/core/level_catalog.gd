class_name LevelCatalog
extends RefCounted
## Ordered list of levels. LevelData resources live at res://src/levels/data/<id>.tres.

const LEVEL_IDS: Array[StringName] = [&"level_01", &"level_02"]
const DATA_DIR: String = "res://src/levels/data/"


static func first_level_id() -> StringName:
	return LEVEL_IDS[0]


static func data_path(level_id: StringName) -> String:
	return DATA_DIR + String(level_id) + ".tres"


## Loads the LevelData for an id, or null if it does not exist.
static func load_data(level_id: StringName) -> LevelData:
	var path := data_path(level_id)
	if not ResourceLoader.exists(path):
		push_error("LevelCatalog: missing level data %s" % path)
		return null
	return load(path) as LevelData


## The id after level_id, or &"" if it is the last level.
static func next_level_id(level_id: StringName) -> StringName:
	var index := LEVEL_IDS.find(level_id)
	if index == -1 or index + 1 >= LEVEL_IDS.size():
		return &""
	return LEVEL_IDS[index + 1]


## 1-based level number for display, or 0 if unknown.
static func level_number(level_id: StringName) -> int:
	return LEVEL_IDS.find(level_id) + 1
