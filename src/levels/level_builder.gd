class_name LevelBuilder
extends RefCounted
## Turns ASCII level rows into nodes.
##
## Step 1, parse(rows): a pure, engine-free pass that returns a LevelLayout with
## tiles, decor, entities, tutorial prompts and the player start. Unit-test this.
## Step 2, build(into, data): creates the backdrop, the decor and terrain TileMapLayers,
## the entities (spawn protocol in docs/CONTRACTS.md section 6), tutorial signs,
## invisible side walls, and a kill zone under the map.

## How far below the map the kill zone starts (pixels).
const KILL_MARGIN: float = 36.0
## Invisible walls extend this far above the top row so springs cannot launch Pip out.
const WALL_OVERHANG: float = 400.0
const WALL_THICKNESS: float = 18.0

const NO_CELL: Vector2i = Vector2i(-1, -1)

## Percent of open ground-top cells that get a scattered decoration.
const SCATTER_DENSITY: int = 42
## Scattered decorations per theme: [tile id, weight]. Ids missing from the theme's tiles
## manifest are skipped. Multi-cell ids expand through SCATTER_STAMPS.
const SCATTER_TABLES: Dictionary = {
	&"meadow":
	[
		[&"deco_tuft_a", 6],
		[&"deco_tuft_b", 6],
		[&"deco_tuft_c", 4],
		[&"deco_flower_a", 4],
		[&"deco_flower_b", 3],
		[&"deco_flower_c", 3],
		[&"deco_mushroom_a", 2],
		[&"deco_mushroom_b", 1],
		[&"deco_rock_a", 2],
		[&"deco_rock_b", 2],
		[&"fence", 2],
	],
	&"dusk":
	[
		[&"deco_tuft_a", 6],
		[&"deco_tuft_b", 6],
		[&"deco_tuft_c", 4],
		[&"deco_flower_c", 3],
		[&"deco_flower_b", 1],
		[&"deco_mushroom_a", 3],
		[&"deco_mushroom_b", 3],
		[&"deco_rock_a", 2],
		[&"deco_rock_b", 2],
		[&"lantern", 2],
		[&"fence", 1],
	],
}
## Multi-cell decorations: offset from the anchor cell -> tile id.
const SCATTER_STAMPS: Dictionary = {
	&"fence":
	{
		Vector2i(0, 0): &"deco_fence_l",
		Vector2i(1, 0): &"deco_fence_m",
		Vector2i(2, 0): &"deco_fence_r"
	},
	&"lantern": {Vector2i(0, 0): &"deco_lantern", Vector2i(0, -1): &"deco_lantern_top"},
}

var layout: LevelLayout
var data: LevelData
var backdrop: ParallaxBackdrop
var decor_layer: TileMapLayer
var terrain: TileMapLayer
var signs_root: Node2D
var entities_root: Node2D
## Empty container drawn above entities; the Level adds the player here.
var actors_root: Node2D
var bounds_root: Node2D
var kill_zone: KillZone

var _scene_cache: Dictionary[String, PackedScene] = {}
var _missing_scenes: Dictionary[String, bool] = {}

# --- Pure parsing ---------------------------------------------------------------


## Parses rows (top to bottom) into a LevelLayout. Pure: no nodes, no autoloads.
static func parse(rows: PackedStringArray) -> LevelLayout:
	var result := LevelLayout.new()
	result.height = rows.size()
	for row: String in rows:
		result.width = maxi(result.width, row.length())
	for y: int in rows.size():
		var row := rows[y]
		for x: int in row.length():
			_parse_cell(result, rows, Vector2i(x, y), row[x])
	if not result.has_player_start():
		result.warnings.append("No player start '@' found")
	return result


## The char at cell, or "" when outside the rows (rows may differ in length).
static func char_at(rows: PackedStringArray, cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0:
		return ""
	var row := rows[cell.y]
	if cell.x >= row.length():
		return ""
	return row[cell.x]


## Tile id for a terrain char at cell. '#' becomes &"ground_top" when the cell above is
## not '#', else &"ground". Returns &"" for non-terrain chars.
static func resolve_tile(rows: PackedStringArray, cell: Vector2i) -> StringName:
	var c := char_at(rows, cell)
	if not LevelLegend.is_tile(c):
		return &""
	if c == "#":
		var above := char_at(rows, cell + Vector2i.UP)
		return &"ground" if above == "#" else &"ground_top"
	return StringName(str(LevelLegend.TILE_CHARS[c]))


static func _parse_cell(
	result: LevelLayout, rows: PackedStringArray, cell: Vector2i, c: String
) -> void:
	if c == LevelLegend.EMPTY or c == " ":
		return
	if LevelLegend.is_tile(c):
		result.tiles[cell] = resolve_tile(rows, cell)
	elif LevelLegend.is_decor(c):
		result.decor[cell] = StringName(str(LevelLegend.DECOR_CHARS[c]))
	elif LevelLegend.is_entity(c):
		var params := LevelLegend.get_entity_params(c)
		params["cell"] = cell
		result.entities.append(
			{"char": c, "cell": cell, "scene": LevelLegend.get_entity_scene(c), "params": params}
		)
	elif LevelLegend.is_prompt(c):
		result.prompts.append({"char": c, "cell": cell})
	elif c == LevelLegend.PLAYER_START:
		if result.has_player_start():
			result.warnings.append("Duplicate player start at %s" % cell)
		else:
			result.player_start = cell
	else:
		result.warnings.append("Unknown char '%s' at %s" % [c, cell])


## Deterministic decorations on open ground tops: tufts, flowers, rocks, fences...
## table: [[id, weight], ...] (ids may be SCATTER_STAMPS keys). A decoration only goes on
## a ground_top cell whose cell above (and every stamp cell) is empty in the layout.
## Pure: the same layout always gets the same decorations. Returns cell -> tile id.
static func scatter_decor(parsed: LevelLayout, table: Array) -> Dictionary[Vector2i, StringName]:
	var out: Dictionary[Vector2i, StringName] = {}
	var total := 0
	for entry: Array in table:
		var weight: int = entry[1]
		total += weight
	if total <= 0:
		return out
	var blocked := _occupied_cells(parsed)
	var cells: Array[Vector2i] = []
	for cell: Vector2i in parsed.tiles:
		if parsed.tiles[cell] == &"ground_top":
			cells.append(cell)
	cells.sort()
	for ground: Vector2i in cells:
		var anchor := ground + Vector2i.UP
		var roll := _cell_hash(anchor)
		if roll % 100 >= SCATTER_DENSITY:
			continue
		var pick := StringName(str(_weighted_pick(table, total, roll >> 7)))
		var stamp: Dictionary = SCATTER_STAMPS.get(pick, {Vector2i.ZERO: pick})
		var fits := true
		for offset: Vector2i in stamp:
			var cell: Vector2i = anchor + offset
			var support := Vector2i(cell.x, ground.y)
			if blocked.has(cell) or out.has(cell) or parsed.tiles.get(support) != &"ground_top":
				fits = false
				break
		if not fits:
			continue
		for offset: Vector2i in stamp:
			out[anchor + offset] = StringName(str(stamp[offset]))
	return out


## Cells that already hold something (terrain, decor, entities, prompts, the start) plus
## the cells right next to entities, so decorations never crowd gameplay objects.
static func _occupied_cells(parsed: LevelLayout) -> Dictionary[Vector2i, bool]:
	var blocked: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in parsed.tiles:
		blocked[cell] = true
	for cell: Vector2i in parsed.decor:
		blocked[cell] = true
	var busy: Array[Vector2i] = [parsed.player_start]
	for entity: Dictionary in parsed.entities:
		busy.append(entity.get("cell", NO_CELL))
	for prompt: Dictionary in parsed.prompts:
		busy.append(prompt.get("cell", NO_CELL))
	for cell: Vector2i in busy:
		blocked[cell] = true
		blocked[cell + Vector2i.LEFT] = true
		blocked[cell + Vector2i.RIGHT] = true
	return blocked


static func _weighted_pick(table: Array, total: int, roll: int) -> StringName:
	var r := roll % total
	for entry: Array in table:
		var weight: int = entry[1]
		r -= weight
		if r < 0:
			return StringName(str(entry[0]))
	var first: Array = table[0]
	return StringName(str(first[0]))


static func _cell_hash(cell: Vector2i) -> int:
	var h := (cell.x * 92837111) ^ (cell.y * 689287499) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


## The theme's scatter table without ids its tileset does not provide.
static func _available_scatter(theme: StringName) -> Array:
	var table: Array = SCATTER_TABLES.get(theme, [])
	var out: Array = []
	for entry: Array in table:
		var id := StringName(str(entry[0]))
		var stamp: Dictionary = SCATTER_STAMPS.get(id, {Vector2i.ZERO: id})
		var ok := true
		for offset: Vector2i in stamp:
			# Decoration tiles never sit at atlas (0, 0); (0, 0) means "unknown id".
			if ArtRegistry.get_tile_coords(StringName(str(stamp[offset])), theme) == Vector2i.ZERO:
				ok = false
		if ok:
			out.append(entry)
	return out


# --- Node building ----------------------------------------------------------------


## Loads the rows from level_data, parses them and builds everything under `into`.
func build(into: Node2D, level_data: LevelData) -> LevelLayout:
	return build_layout(into, parse(level_data.get_rows()), level_data)


## Builds an already parsed layout (lets tests skip file access).
func build_layout(into: Node2D, parsed: LevelLayout, level_data: LevelData) -> LevelLayout:
	layout = parsed
	data = level_data
	for warning: String in layout.warnings:
		push_warning("LevelBuilder(%s): %s" % [data.id, warning])
	var pixel_size := Vector2(layout.get_pixel_size())
	backdrop = ParallaxBackdrop.new()
	backdrop.name = "Backdrop"
	backdrop.setup(data.theme, pixel_size)
	into.add_child(backdrop)
	var decor := layout.decor.duplicate()
	var theme := ArtRegistry.resolve_theme(data.theme)
	var scattered := scatter_decor(layout, _available_scatter(theme))
	for cell: Vector2i in scattered:
		decor[cell] = scattered[cell]
	decor_layer = _make_tile_layer("Decor", decor, false)
	into.add_child(decor_layer)
	terrain = _make_tile_layer("Terrain", layout.tiles, true)
	into.add_child(terrain)
	signs_root = _add_container(into, "Signs")
	entities_root = _add_container(into, "Entities")
	actors_root = _add_container(into, "Actors")
	bounds_root = _add_container(into, "Bounds")
	_build_signs()
	_spawn_entities()
	_build_bounds(pixel_size)
	return layout


## Instantiates a scene by path (cached), or returns null (and warns once) if missing.
func instantiate(path: String) -> Node:
	if path.is_empty() or _missing_scenes.has(path):
		return null
	if not _scene_cache.has(path):
		if not ResourceLoader.exists(path):
			_missing_scenes[path] = true
			push_warning("LevelBuilder: scene not found %s (skipped)" % path)
			return null
		var packed := load(path) as PackedScene
		if packed == null:
			_missing_scenes[path] = true
			return null
		_scene_cache[path] = packed
	return _scene_cache[path].instantiate()


## World rect for camera limits. Extra headroom above row 0 lets high jumps stay framed.
func get_world_rect(headroom_tiles: int = 4) -> Rect2i:
	var size := layout.get_pixel_size()
	var headroom := headroom_tiles * LevelLegend.TILE_SIZE
	return Rect2i(0, -headroom, size.x, size.y + headroom)


func _make_tile_layer(
	layer_name: String, cells: Dictionary[Vector2i, StringName], collide: bool
) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	var theme := data.theme if data != null else ArtRegistry.DEFAULT_THEME
	layer.tile_set = ArtRegistry.build_tileset(theme)
	layer.collision_enabled = collide
	# Autotiled from the theme's tiles manifest; cells past the map edge count as solid.
	var bounds := Rect2i(Vector2i.ZERO, Vector2i(layout.width, layout.height))
	ArtRegistry.paint_tiles(layer, cells, theme, bounds)
	return layer


func _add_container(into: Node2D, container_name: String) -> Node2D:
	var node := Node2D.new()
	node.name = container_name
	into.add_child(node)
	return node


func _spawn_entities() -> void:
	for entity: Dictionary in layout.entities:
		var node := instantiate(JsonUtil.get_string(entity, "scene", ""))
		if node == null:
			continue
		var cell: Vector2i = entity.get("cell", Vector2i.ZERO)
		var node_2d := node as Node2D
		if node_2d != null:
			node_2d.position = LevelLegend.cell_to_anchor(cell)
		ActorApi.configure(node, JsonUtil.get_dict(entity, "params"))
		entities_root.add_child(node)


func _build_signs() -> void:
	for prompt: Dictionary in layout.prompts:
		var digit := JsonUtil.get_string(prompt, "char", "")
		var template := data.get_prompt(digit)
		if template.is_empty():
			push_warning("LevelBuilder(%s): no prompt for '%s'" % [data.id, digit])
			continue
		var cell: Vector2i = prompt.get("cell", Vector2i.ZERO)
		var tutorial_sign := TutorialSign.new()
		tutorial_sign.name = "Sign%s" % digit
		tutorial_sign.position = LevelLegend.cell_to_anchor(cell)
		tutorial_sign.template = template
		tutorial_sign.zone_height = float(layout.get_pixel_size().y) + WALL_OVERHANG
		signs_root.add_child(tutorial_sign)


func _build_bounds(pixel_size: Vector2) -> void:
	var walls := StaticBody2D.new()
	walls.name = "Walls"
	walls.collision_layer = Layers.WORLD
	walls.collision_mask = 0
	var wall_size := Vector2(WALL_THICKNESS, pixel_size.y + WALL_OVERHANG)
	var wall_y := pixel_size.y - wall_size.y * 0.5
	ShapeUtil.add_rect(walls, wall_size, Vector2(-WALL_THICKNESS * 0.5, wall_y))
	ShapeUtil.add_rect(walls, wall_size, Vector2(pixel_size.x + WALL_THICKNESS * 0.5, wall_y))
	bounds_root.add_child(walls)
	kill_zone = KillZone.new()
	kill_zone.name = "KillZone"
	kill_zone.setup(pixel_size.x, pixel_size.y + KILL_MARGIN)
	bounds_root.add_child(kill_zone)
