extends GutTest
## Integration guard: every scene path in ScenePaths (and the main scene) exists and loads.

const SCENE_PATHS_SCRIPT: String = "res://src/core/scene_paths.gd"
const PATH_CONSTANTS: Array[StringName] = [
	&"TITLE",
	&"LEVEL_SELECT",
	&"HUD",
	&"PAUSE_MENU",
	&"SETTINGS_MENU",
	&"LEVEL_COMPLETE",
	&"GAME_OVER",
	&"LEVEL",
	&"PLAYER",
	&"BUMBLER",
	&"SHELLBACK",
	&"COIN",
	&"LOOT_BLOCK",
	&"BRICK_BLOCK",
	&"POWER_SEED",
	&"CHECKPOINT",
	&"GOAL_FLAG",
	&"SPRING",
	&"SPIKE",
]


func test_every_scene_path_exists_and_is_a_packed_scene() -> void:
	var script := load(SCENE_PATHS_SCRIPT) as Script
	var constants := script.get_script_constant_map()
	for constant: StringName in PATH_CONSTANTS:
		assert_true(constants.has(String(constant)), "ScenePaths.%s is defined" % constant)
		var path := JsonUtil.get_string(constants, String(constant), "")
		assert_true(ResourceLoader.exists(path), "%s exists (%s)" % [constant, path])
		if ResourceLoader.exists(path):
			assert_not_null(load(path) as PackedScene, "%s loads as a PackedScene" % path)


func test_main_scene_is_the_title_screen() -> void:
	var main_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	assert_eq(main_scene, ScenePaths.TITLE)


func test_every_level_in_the_catalog_has_data() -> void:
	for level_id: StringName in LevelCatalog.LEVEL_IDS:
		var path := LevelCatalog.data_path(level_id)
		assert_true(ResourceLoader.exists(path), "%s exists" % path)
