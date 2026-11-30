class_name LevelLayout
extends RefCounted
## The parsed, engine-free form of an ASCII level (see LevelLegend and LevelBuilder.parse).
## Pure data: no nodes are created here, so it is easy to unit test.

## Terrain cells -> ArtRegistry tile id (&"ground_top", &"ground", &"platform", ...).
var tiles: Dictionary[Vector2i, StringName] = {}
## Decoration cells -> ArtRegistry tile id (&"cloud", &"bush", &"hill").
var decor: Dictionary[Vector2i, StringName] = {}
## One entry per entity char, in row-major order:
## {"char": String, "cell": Vector2i, "scene": String, "params": Dictionary}.
## params already contains "cell".
var entities: Array[Dictionary] = []
## One entry per tutorial digit: {"char": String, "cell": Vector2i}.
var prompts: Array[Dictionary] = []
## Cell of '@' (Vector2i(-1, -1) if missing).
var player_start: Vector2i = Vector2i(-1, -1)
## Size in cells (width = longest row).
var width: int = 0
var height: int = 0
## Problems found while parsing (unknown chars, missing/duplicate '@').
var warnings: Array[String] = []


func has_player_start() -> bool:
	return player_start.x >= 0 and player_start.y >= 0


## Size in pixels.
func get_pixel_size() -> Vector2i:
	return Vector2i(width, height) * LevelLegend.TILE_SIZE


## Feet position of the player start ('@' anchor), or the top-left cell's anchor.
func get_player_start_position() -> Vector2:
	var cell := player_start if has_player_start() else Vector2i(1, maxi(0, height - 3))
	return LevelLegend.cell_to_anchor(cell)


## Entities whose char is c.
func get_entities_by_char(c: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entity: Dictionary in entities:
		if JsonUtil.get_string(entity, "char", "") == c:
			result.append(entity)
	return result


## Plain Dictionary view {tiles, decor, entities, prompts, player_start, width, height}.
func to_dict() -> Dictionary:
	return {
		"tiles": tiles,
		"decor": decor,
		"entities": entities,
		"prompts": prompts,
		"player_start": player_start,
		"width": width,
		"height": height,
	}
