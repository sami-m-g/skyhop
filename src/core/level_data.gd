class_name LevelData
extends Resource
## Metadata for one level. Saved as res://src/levels/data/<id>.tres (see LevelCatalog).
## The layout is ASCII rows (see LevelLegend), loaded from layout_path or, if that is empty,
## from the inline `layout` string.

## Matches the file name, e.g. &"level_01".
@export var id: StringName = &""
@export var display_name: String = ""
## Seconds on the level timer.
@export var time_limit: float = 300.0
## AudioService music id, e.g. &"level_grass".
@export var music_id: StringName = &"level_grass"
## Visual theme: &"grass" or &"sky" (see ArtRegistry.get_theme_background).
@export var theme: StringName = &"grass"
## res:// path to the ASCII layout, e.g. "res://src/levels/data/level_01.txt".
@export_file("*.txt") var layout_path: String = ""
## Inline fallback layout used when layout_path is empty.
@export_multiline var layout: String = ""
## Tutorial prompt templates for digit chars '1'..'9' in the layout (index = digit - 1).
## Use {action} tokens, e.g. "Press {jump} to jump"; format with InputDevice.format_prompt.
@export var prompts: Array[String] = []


## Returns layout rows top to bottom. Lines starting with ';' are comments.
## Trailing blank rows are removed; rows may have different lengths.
func get_rows() -> PackedStringArray:
	var text := layout
	if not layout_path.is_empty():
		var file := FileAccess.open(layout_path, FileAccess.READ)
		if file == null:
			push_error("LevelData: cannot open layout %s" % layout_path)
		else:
			text = file.get_as_text()
			file.close()
	return parse_rows(text)


## Pure parser used by get_rows (unit-testable).
static func parse_rows(text: String) -> PackedStringArray:
	var rows := PackedStringArray()
	for line: String in text.split("\n"):
		var clean := line.trim_suffix("\r")
		if clean.begins_with(";"):
			continue
		rows.append(clean)
	while rows.size() > 0 and rows[rows.size() - 1].strip_edges().is_empty():
		rows.remove_at(rows.size() - 1)
	return rows


## Returns the prompt template for a digit char ('1'..'9'), or "" if missing.
func get_prompt(digit_char: String) -> String:
	if not digit_char.is_valid_int():
		return ""
	var index := digit_char.to_int() - 1
	if index < 0 or index >= prompts.size():
		return ""
	return prompts[index]
