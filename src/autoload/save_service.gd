extends Node
## Progress persistence (autoload "SaveService"): versioned JSON at user://save.json.
## Schema (version 1):
##   {
##     "version": 1,
##     "best_times": {"level_01": 83.2},        # seconds, lower is better
##     "coins_per_level": {"level_01": 27},     # best coin count per level
##     "unlocked_levels": ["level_01", "level_02"]
##   }
## Every method that touches disk takes an optional path so tests can use a temp file.

const SCHEMA_VERSION: int = 1
const DEFAULT_PATH: String = "user://save.json"

const KEY_VERSION: String = "version"
const KEY_BEST_TIMES: String = "best_times"
const KEY_COINS: String = "coins_per_level"
const KEY_UNLOCKED: String = "unlocked_levels"

## The current save document. Read it through the accessors below.
var data: Dictionary = default_data()
## When false, record/unlock calls do not write to disk (tests).
var autosave: bool = true

var _path: String = DEFAULT_PATH


func _ready() -> void:
	load_save()


static func default_data() -> Dictionary:
	return {
		KEY_VERSION: SCHEMA_VERSION,
		KEY_BEST_TIMES: {},
		KEY_COINS: {},
		KEY_UNLOCKED: [String(LevelCatalog.first_level_id())],
	}


## Loads (and migrates) the save. An empty path reuses the last path.
## A missing or corrupt file yields default_data().
func load_save(path: String = "") -> Dictionary:
	if not path.is_empty():
		_path = path
	var raw := JsonUtil.read_json_file(_path)
	data = default_data() if raw.is_empty() else _migrate(raw)
	return data


## Writes the save. An empty path reuses the last path.
func save(path: String = "") -> bool:
	if not path.is_empty():
		_path = path
	return JsonUtil.write_json_file(_path, data)


## Wipes progress and writes the defaults.
func reset(path: String = "") -> void:
	data = default_data()
	save(path)


## Public entry to the migration hook (for tests).
func migrate(raw: Dictionary) -> Dictionary:
	return _migrate(raw)


## Upgrades older documents to SCHEMA_VERSION and repairs missing/invalid sections.
## Add a step per version bump:  if version < 2: ...rename keys...; version = 2
func _migrate(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	var version := JsonUtil.get_int(out, KEY_VERSION, 0)
	if version > SCHEMA_VERSION:
		push_warning("SaveService: save version %d is newer than %d" % [version, SCHEMA_VERSION])
	if version < 1:
		# Pre-release saves stored "unlocked" as a count of levels.
		if out.has("unlocked") and not out.has(KEY_UNLOCKED):
			var count := JsonUtil.get_int(out, "unlocked", 1)
			var ids: Array = []
			for i: int in mini(count, LevelCatalog.LEVEL_IDS.size()):
				ids.append(String(LevelCatalog.LEVEL_IDS[i]))
			out[KEY_UNLOCKED] = ids
		out.erase("unlocked")
		version = 1
	if not (out.get(KEY_BEST_TIMES) is Dictionary):
		out[KEY_BEST_TIMES] = {}
	if not (out.get(KEY_COINS) is Dictionary):
		out[KEY_COINS] = {}
	if not (out.get(KEY_UNLOCKED) is Array):
		out[KEY_UNLOCKED] = []
	var unlocked := JsonUtil.get_array(out, KEY_UNLOCKED)
	var first := String(LevelCatalog.first_level_id())
	if not unlocked.has(first):
		unlocked.push_front(first)
	out[KEY_VERSION] = SCHEMA_VERSION
	return out


## Best completion time in seconds, or -1.0 if the level was never completed.
func get_best_time(level_id: StringName) -> float:
	return JsonUtil.get_float(JsonUtil.get_dict(data, KEY_BEST_TIMES), String(level_id), -1.0)


## Most coins collected in a single completed run of the level.
func get_coins_for_level(level_id: StringName) -> int:
	return JsonUtil.get_int(JsonUtil.get_dict(data, KEY_COINS), String(level_id), 0)


func is_level_unlocked(level_id: StringName) -> bool:
	return JsonUtil.get_array(data, KEY_UNLOCKED).has(String(level_id))


func get_unlocked_levels() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Variant in JsonUtil.get_array(data, KEY_UNLOCKED):
		if entry is String:
			var text: String = entry
			ids.append(StringName(text))
	return ids


func unlock_level(level_id: StringName) -> void:
	if level_id == &"" or is_level_unlocked(level_id):
		return
	_section_array(KEY_UNLOCKED).append(String(level_id))
	if autosave:
		save()


## Records a completed run: keeps the best time and coin count and unlocks the next level.
## Returns true if time_taken is a new best.
func record_level_result(level_id: StringName, time_taken: float, coins: int) -> bool:
	var key := String(level_id)
	var best := get_best_time(level_id)
	var is_new_best := best < 0.0 or time_taken < best
	if is_new_best:
		_section_dict(KEY_BEST_TIMES)[key] = snappedf(time_taken, 0.01)
	if coins > get_coins_for_level(level_id):
		_section_dict(KEY_COINS)[key] = coins
	var next_id := LevelCatalog.next_level_id(level_id)
	if next_id != &"" and not is_level_unlocked(next_id):
		_section_array(KEY_UNLOCKED).append(String(next_id))
	if autosave:
		save()
	return is_new_best


func _section_dict(key: String) -> Dictionary:
	if not (data.get(key) is Dictionary):
		data[key] = {}
	return JsonUtil.get_dict(data, key)


func _section_array(key: String) -> Array:
	if not (data.get(key) is Array):
		data[key] = []
	return JsonUtil.get_array(data, key)
