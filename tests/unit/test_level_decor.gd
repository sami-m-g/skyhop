extends GutTest
## LevelBuilder.scatter_decor: deterministic ground decorations that never crowd gameplay.

# GUT asserts take untyped (Variant) arguments; dictionary lookups are Variants.
@warning_ignore_start("unsafe_call_argument")

const FLAT: String = """
..............................
@.............................
##############################
"""

const TABLE: Array = [[&"deco_tuft_a", 1], [&"deco_rock_a", 1]]


func _parse(text: String) -> LevelLayout:
	return LevelBuilder.parse(LevelData.parse_rows(text))


func test_scatter_is_deterministic() -> void:
	var layout := _parse(FLAT)
	var first := LevelBuilder.scatter_decor(layout, TABLE)
	var second := LevelBuilder.scatter_decor(_parse(FLAT), TABLE)
	assert_gt(first.size(), 0, "a long open floor gets some decorations")
	assert_eq(first, second)


func test_scatter_only_on_open_ground_tops() -> void:
	var layout := _parse(FLAT)
	for cell: Vector2i in LevelBuilder.scatter_decor(layout, TABLE):
		assert_eq(layout.tiles.get(cell + Vector2i.DOWN), &"ground_top", "sits on grass")
		assert_false(layout.tiles.has(cell), "never replaces terrain")
		assert_true(absi(cell.x - layout.player_start.x) > 1, "keeps clear of the start")


func test_scatter_keeps_clear_of_entities() -> void:
	var layout := _parse("..o.o.o.o.o.o.o.o.o.o.\n@.b.b.b.b.b.b.b.b.b.b.\n######################")
	var scattered := LevelBuilder.scatter_decor(layout, TABLE)
	assert_eq(scattered.size(), 0, "every top cell is next to an entity")


func test_multi_cell_stamps_fit_or_skip() -> void:
	var table: Array = [[&"fence", 1]]
	var layout := _parse(FLAT)
	var scattered := LevelBuilder.scatter_decor(layout, table)
	for cell: Vector2i in scattered:
		if scattered[cell] == &"deco_fence_l":
			assert_eq(scattered.get(cell + Vector2i.RIGHT), &"deco_fence_m")
			assert_eq(scattered.get(cell + Vector2i(2, 0)), &"deco_fence_r")


func test_empty_table_scatters_nothing() -> void:
	assert_eq(LevelBuilder.scatter_decor(_parse(FLAT), []).size(), 0)
