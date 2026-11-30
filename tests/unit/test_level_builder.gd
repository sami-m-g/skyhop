extends GutTest
## LevelBuilder.parse (pure) + LevelData.parse_rows + LevelLegend on small ASCII samples,
## and a lint pass over every shipped level layout.

# GUT asserts take untyped (Variant) arguments, and Godot 4.7 reports passing any
# Variant value (dictionary lookups, JSON data) as unsafe_call_argument.
@warning_ignore_start("unsafe_call_argument")

const SAMPLE: String = """; a comment line is skipped
..~.......
.@..?P..F.
....==..o.
.b.s..^.S1
##########
"""


func _parse(text: String) -> LevelLayout:
	return LevelBuilder.parse(LevelData.parse_rows(text))


func test_parse_rows_skips_comments_crlf_and_trailing_blank_rows() -> void:
	var rows := LevelData.parse_rows("; header\r\n..#\r\n.##\r\n\r\n   \n")
	assert_eq(rows.size(), 2)
	assert_eq(rows[0], "..#")
	assert_eq(rows[1], ".##")


func test_sample_dimensions_and_player_start() -> void:
	var layout := _parse(SAMPLE)
	assert_eq(layout.width, 10)
	assert_eq(layout.height, 5)
	assert_eq(layout.player_start, Vector2i(1, 1))
	assert_eq(layout.get_pixel_size(), Vector2i(180, 90))
	assert_eq(layout.get_player_start_position(), Vector2(27, 36), "feet at bottom-center")
	assert_eq(layout.warnings.size(), 0, "clean sample has no warnings: %s" % [layout.warnings])


func test_sample_tiles_and_decor() -> void:
	var layout := _parse(SAMPLE)
	assert_eq(layout.tiles.get(Vector2i(0, 4)), &"ground_top")
	assert_eq(layout.tiles.get(Vector2i(9, 4)), &"ground_top")
	assert_eq(layout.tiles.get(Vector2i(4, 2)), &"platform")
	assert_eq(layout.tiles.get(Vector2i(5, 2)), &"platform")
	assert_eq(layout.tiles.size(), 12, "10 ground + 2 platform")
	assert_eq(layout.decor.get(Vector2i(2, 0)), &"cloud")
	assert_eq(layout.decor.size(), 1)


func test_ground_below_ground_is_not_a_top_tile() -> void:
	var layout := _parse("@.\n##\n##\n.X")
	assert_eq(layout.tiles.get(Vector2i(0, 1)), &"ground_top")
	assert_eq(layout.tiles.get(Vector2i(0, 2)), &"ground")
	assert_eq(layout.tiles.get(Vector2i(1, 3)), &"block_solid")


func test_sample_entities_with_scenes_and_params() -> void:
	var layout := _parse(SAMPLE)
	var chars: Array[String] = []
	for entity: Dictionary in layout.entities:
		chars.append(JsonUtil.get_string(entity, "char", ""))
	var expected: Array[String] = ["?", "P", "F", "o", "b", "s", "^", "S"]
	assert_eq(chars, expected, "row-major order")

	var loot := layout.get_entities_by_char("P")
	assert_eq(loot.size(), 1)
	var entry := loot[0]
	assert_eq(entry.get("scene"), ScenePaths.LOOT_BLOCK)
	assert_eq(entry.get("cell"), Vector2i(5, 1))
	var params := JsonUtil.get_dict(entry, "params")
	assert_eq(params.get("contents"), "power_seed")
	assert_eq(params.get("cell"), Vector2i(5, 1), "spawn params carry the cell")

	var bumbler := layout.get_entities_by_char("b")[0]
	assert_eq(bumbler.get("scene"), ScenePaths.BUMBLER)


func test_sample_prompt_triggers() -> void:
	var layout := _parse(SAMPLE)
	assert_eq(layout.prompts.size(), 1)
	assert_eq(layout.prompts[0].get("char"), "1")
	assert_eq(layout.prompts[0].get("cell"), Vector2i(9, 3))


func test_entity_params_are_fresh_copies() -> void:
	var first := LevelLegend.get_entity_params("?")
	first["contents"] = "tampered"
	assert_eq(LevelLegend.get_entity_params("?").get("contents"), "coin")


func test_ragged_rows_are_padded_logically_not_rejected() -> void:
	# The contract allows rows of different lengths; width is the longest row and
	# missing cells read as empty.
	var rows := LevelData.parse_rows("@\n.....#\n##")
	var layout := LevelBuilder.parse(rows)
	assert_eq(layout.width, 6)
	assert_eq(layout.height, 3)
	assert_eq(LevelBuilder.char_at(rows, Vector2i(4, 0)), "", "past the end of a short row")
	assert_eq(LevelBuilder.char_at(rows, Vector2i(5, 1)), "#")
	assert_eq(layout.tiles.get(Vector2i(5, 1)), &"ground_top")


func test_unknown_chars_and_duplicate_starts_are_reported() -> void:
	var layout := _parse("@.Q\n@##")
	assert_eq(layout.player_start, Vector2i(0, 0), "first start wins")
	assert_eq(layout.warnings.size(), 2, "unknown 'Q' + duplicate '@': %s" % [layout.warnings])


func test_missing_player_start_is_reported() -> void:
	var layout := _parse("....\n####")
	assert_false(layout.has_player_start())
	assert_eq(layout.warnings.size(), 1)


func test_anchor_and_cell_conversions_are_inverse() -> void:
	var cell := Vector2i(7, 3)
	var anchor := LevelLegend.cell_to_anchor(cell)
	assert_eq(anchor, Vector2(7 * 18 + 9, 4 * 18))
	# The anchor sits on the cell's bottom edge, so step up a pixel to land inside it.
	assert_eq(LevelLegend.position_to_cell(anchor + Vector2.UP), cell)


func test_level_data_prompts() -> void:
	var data := LevelData.new()
	data.prompts = ["Press {jump} to jump", "Hold {run_action} to run"]
	assert_eq(data.get_prompt("2"), "Hold {run_action} to run")
	assert_eq(data.get_prompt("3"), "")
	assert_eq(data.get_prompt("x"), "")


func test_shipped_levels_parse_cleanly() -> void:
	for level_id: StringName in LevelCatalog.LEVEL_IDS:
		var path := LevelCatalog.data_path(level_id)
		if not ResourceLoader.exists(path):
			pending("%s not created yet" % path)
			continue
		var data := load(path) as LevelData
		assert_not_null(data, path)
		if data == null:
			continue
		assert_eq(data.id, level_id, "%s id matches file name" % path)
		var layout := LevelBuilder.parse(data.get_rows())
		assert_true(layout.has_player_start(), "%s has '@'" % level_id)
		assert_eq(layout.warnings.size(), 0, "%s: %s" % [level_id, layout.warnings])
		assert_eq(layout.get_entities_by_char("F").size(), 1, "%s has one goal flag" % level_id)
		for prompt: Dictionary in layout.prompts:
			var digit := JsonUtil.get_string(prompt, "char", "")
			assert_ne(data.get_prompt(digit), "", "%s prompt %s has text" % [level_id, digit])
