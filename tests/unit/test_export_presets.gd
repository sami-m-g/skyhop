extends GutTest
## Export guard: level layouts are plain .txt files read with FileAccess, so Godot only
## packs them when an export preset's include_filter matches. Without this, every exported
## build (Web, desktop) would load empty levels.

const PRESETS_PATH: String = "res://export_presets.cfg"
const LAYOUT_DIR: String = "res://src/levels/data/"


func test_every_preset_includes_the_level_layouts() -> void:
	var config := ConfigFile.new()
	assert_eq(config.load(PRESETS_PATH), OK, "export_presets.cfg loads")
	var layouts := _layout_files()
	assert_gt(layouts.size(), 0, "there are .txt layouts to export")
	var preset_count := 0
	for section: String in config.get_sections():
		if not (section.begins_with("preset.") and section.count(".") == 1):
			continue
		preset_count += 1
		var preset_name := str(config.get_value(section, "name", section))
		var filters := str(config.get_value(section, "include_filter", "")).split(",", false)
		for layout: String in layouts:
			assert_true(_matches_any(layout, filters), "%s exports %s" % [preset_name, layout])
	assert_gt(preset_count, 0, "at least one export preset")


func _layout_files() -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(LAYOUT_DIR):
		if file.get_extension() == "txt":
			out.append((LAYOUT_DIR + file).trim_prefix("res://"))
	return out


func _matches_any(path: String, filters: PackedStringArray) -> bool:
	for raw: String in filters:
		var pattern := raw.strip_edges().trim_prefix("res://")
		if path.match(pattern) or path.get_file().match(pattern):
			return true
	return false
