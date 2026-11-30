class_name LevelLegend
extends RefCounted
## Legend for ASCII level layouts (one char = one 18x18 cell; row 0 is the top).
##
## Anchor rule: every entity scene has its origin at the BOTTOM-CENTER of its cell
## (feet for actors, bottom edge for blocks). Use cell_to_anchor() to place it.

const TILE_SIZE: int = 18

const EMPTY: String = "."
const PLAYER_START: String = "@"

## Terrain chars, painted into the TileMapLayer. Value = ArtRegistry tile id.
## '#' paints &"ground_top" automatically when the cell above is not '#', else &"ground".
const TILE_CHARS: Dictionary = {
	"#": &"ground",
	"=": &"platform",
	"X": &"block_solid",
}

## Decoration chars, painted into a background TileMapLayer without collision.
const DECOR_CHARS: Dictionary = {
	"~": &"cloud",
	"*": &"bush",
	"h": &"hill",
}

## Entity chars. "scene" is instantiated; "params" is passed to configure(params) if the
## scene's root has that method. The level also adds "cell": Vector2i to params.
const ENTITY_CHARS: Dictionary = {
	"?": {"scene": ScenePaths.LOOT_BLOCK, "params": {"contents": "coin"}},
	"P": {"scene": ScenePaths.LOOT_BLOCK, "params": {"contents": "power_seed"}},
	"B": {"scene": ScenePaths.BRICK_BLOCK, "params": {}},
	"o": {"scene": ScenePaths.COIN, "params": {}},
	"b": {"scene": ScenePaths.BUMBLER, "params": {}},
	"s": {"scene": ScenePaths.SHELLBACK, "params": {}},
	"^": {"scene": ScenePaths.SPIKE, "params": {}},
	"S": {"scene": ScenePaths.SPRING, "params": {}},
	"C": {"scene": ScenePaths.CHECKPOINT, "params": {}},
	"F": {"scene": ScenePaths.GOAL_FLAG, "params": {}},
}

## Digits '1'..'9' are tutorial prompt triggers: the level creates an Area2D in that column
## that emits Events.prompt_shown(level_data.get_prompt(char)) when the player enters it.
const PROMPT_CHARS: String = "123456789"


static func cell_to_anchor(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE_SIZE + TILE_SIZE * 0.5, (cell.y + 1) * TILE_SIZE)


static func position_to_cell(world_position: Vector2) -> Vector2i:
	return Vector2i(floori(world_position.x / TILE_SIZE), floori(world_position.y / TILE_SIZE))


static func is_tile(c: String) -> bool:
	return TILE_CHARS.has(c)


static func is_decor(c: String) -> bool:
	return DECOR_CHARS.has(c)


static func is_entity(c: String) -> bool:
	return ENTITY_CHARS.has(c)


static func is_prompt(c: String) -> bool:
	return c.length() == 1 and PROMPT_CHARS.contains(c)


## Scene path for an entity char, or "" if c is not an entity.
static func get_entity_scene(c: String) -> String:
	var entry := JsonUtil.get_dict(ENTITY_CHARS, c)
	return JsonUtil.get_string(entry, "scene", "")


## A fresh copy of the configure() params for an entity char.
static func get_entity_params(c: String) -> Dictionary:
	var entry := JsonUtil.get_dict(ENTITY_CHARS, c)
	return JsonUtil.get_dict(entry, "params").duplicate(true)
