extends GutTest
## The Music/SFX buses must come from res://default_bus_layout.tres, not be created at runtime.
## On the Web export, Godot plays sounds through the browser's own audio system ("samples"),
## which only mirrors the static bus layout; runtime-added buses produce silence there.

const LAYOUT_PATH: String = "res://default_bus_layout.tres"


func test_default_bus_layout_exists() -> void:
	assert_true(ResourceLoader.exists(LAYOUT_PATH), "default_bus_layout.tres must ship")


func test_layout_defines_music_and_sfx_buses() -> void:
	var layout := load(LAYOUT_PATH) as AudioBusLayout
	assert_not_null(layout)
	var names: Array[String] = []
	for i: int in range(1, 3):
		names.append(str(layout.get("bus/%d/name" % i)))
	assert_has(names, "Music")
	assert_has(names, "SFX")
