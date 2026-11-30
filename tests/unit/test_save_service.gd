extends GutTest
## SaveService: defaults, round-trip through a temp file, and v0 -> v1 migration.
## Uses fresh instances (not the autoload) so the player's real save is never touched.

# GUT asserts take untyped (Variant) arguments, and Godot 4.7 reports passing any
# Variant value (dictionary lookups, JSON data) as unsafe_call_argument.
@warning_ignore_start("unsafe_call_argument")

const SaveServiceScript := preload("res://src/autoload/save_service.gd")
const TEMP_DIR: String = "user://test_tmp/"

var service: SaveServiceScript
var temp_path: String


func before_each() -> void:
	service = _new_service()
	temp_path = "%ssave_%d.json" % [TEMP_DIR, Time.get_ticks_usec()]


func after_each() -> void:
	for path: String in [temp_path, temp_path + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _new_service() -> SaveServiceScript:
	var instance := SaveServiceScript.new()
	instance.autosave = false
	autofree(instance)
	return instance


func _write_raw(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(TEMP_DIR)
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_default_data_has_current_version_and_first_level_unlocked() -> void:
	var data := SaveServiceScript.default_data()
	assert_eq(data.get("version"), SaveServiceScript.SCHEMA_VERSION)
	var unlocked: Array = data.get("unlocked_levels", [])
	assert_has(unlocked, String(LevelCatalog.first_level_id()))


func test_missing_file_loads_defaults() -> void:
	var loaded := service.load_save(temp_path)
	assert_eq(loaded.get("version"), SaveServiceScript.SCHEMA_VERSION)
	assert_true(service.is_level_unlocked(LevelCatalog.first_level_id()))
	assert_eq(service.get_best_time(&"level_01"), -1.0)
	assert_false(FileAccess.file_exists(temp_path), "loading never writes")


func test_round_trip_through_disk() -> void:
	service.load_save(temp_path)
	assert_true(service.record_level_result(&"level_01", 42.5, 12))
	assert_true(service.save(temp_path))
	assert_true(FileAccess.file_exists(temp_path))

	var other := _new_service()
	other.load_save(temp_path)
	assert_almost_eq(other.get_best_time(&"level_01"), 42.5, 0.01)
	assert_eq(other.get_coins_for_level(&"level_01"), 12)
	assert_true(other.is_level_unlocked(&"level_02"), "completing a level unlocks the next")
	assert_eq(other.get_unlocked_levels(), service.get_unlocked_levels())


func test_record_keeps_best_time_and_best_coins() -> void:
	service.load_save(temp_path)
	assert_true(service.record_level_result(&"level_01", 50.0, 10))
	assert_false(service.record_level_result(&"level_01", 60.0, 30), "slower is not a best")
	assert_true(service.record_level_result(&"level_01", 40.0, 5))
	assert_almost_eq(service.get_best_time(&"level_01"), 40.0, 0.01)
	assert_eq(service.get_coins_for_level(&"level_01"), 30)


func test_unlock_level_is_idempotent() -> void:
	service.load_save(temp_path)
	service.unlock_level(&"level_02")
	service.unlock_level(&"level_02")
	var expected: Array[StringName] = [&"level_01", &"level_02"]
	assert_eq(service.get_unlocked_levels(), expected)


func test_migrates_v0_unlocked_count() -> void:
	_write_raw('{"unlocked": 2, "best_times": {"level_01": 61.0}}')
	var loaded := service.load_save(temp_path)
	assert_eq(loaded.get("version"), SaveServiceScript.SCHEMA_VERSION)
	assert_false(loaded.has("unlocked"), "legacy key removed")
	assert_eq(loaded.get("unlocked_levels"), ["level_01", "level_02"])
	assert_almost_eq(service.get_best_time(&"level_01"), 61.0, 0.01)
	assert_true(loaded.get("coins_per_level") is Dictionary, "missing section repaired")


func test_migrated_v0_save_round_trips_as_v1() -> void:
	_write_raw('{"unlocked": 1}')
	service.load_save(temp_path)
	assert_true(service.save(temp_path))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(temp_path))
	assert_true(parsed is Dictionary)
	var on_disk: Dictionary = parsed if parsed is Dictionary else {}
	assert_eq(JsonUtil.get_int(on_disk, "version", 0), SaveServiceScript.SCHEMA_VERSION)
	assert_false(on_disk.has("unlocked"))


func test_migrate_repairs_invalid_sections_and_keeps_first_level() -> void:
	var raw := {"version": 1, "best_times": "oops", "unlocked_levels": ["level_02"]}
	var out := service.migrate(raw)
	assert_true(out.get("best_times") is Dictionary)
	var unlocked: Array = out.get("unlocked_levels", [])
	assert_eq(unlocked[0], "level_01")
	assert_has(unlocked, "level_02")
	assert_eq(raw.get("best_times"), "oops", "migrate does not mutate its input")


func test_reset_wipes_progress() -> void:
	service.load_save(temp_path)
	service.record_level_result(&"level_01", 30.0, 3)
	service.reset(temp_path)
	assert_eq(service.get_best_time(&"level_01"), -1.0)
	assert_eq(service.data, SaveServiceScript.default_data())
