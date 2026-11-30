class_name MenuBackdrop
extends CanvasLayer
## Living background for front-end screens (title, level select, game over): the theme's
## parallax layers drifting slowly, an optional strip of real ground tiles with scattered
## decorations, Pip (and friends) walking on it, and the theme ambience. Drawn on a canvas
## layer below the UI, so menus build their controls exactly as before.
##
##   MenuBackdrop.install(self, &"meadow", true)    # title: meadow with ground and Pip
##   MenuBackdrop.install(self, &"dusk")            # level select: dusk sky only

const LAYER: int = -5
const TILE: int = 18
## Ground scroll speed (px/s); the parallax layers drift at their motion_scale fraction.
const DRIFT_SPEED: float = 24.0
const GROUND_ROWS: int = 2
## Tiles per ground strip (wider than the viewport; repeats seamlessly).
const GROUND_COLUMNS: int = 24
## Decorations on the ground's top row: [column, tile id]. Ids a theme lacks are skipped.
const DECOR: Array = [
	[1, &"deco_tuft_a"],
	[4, &"deco_flower_a"],
	[7, &"deco_tuft_b"],
	[9, &"deco_mushroom_a"],
	[12, &"deco_flower_b"],
	[15, &"deco_tuft_c"],
	[17, &"deco_rock_a"],
	[20, &"deco_flower_c"],
	[22, &"deco_tuft_a"],
]

var theme: StringName = &"meadow"
var with_ground: bool = false
var backdrop: ParallaxBackdrop
var walker: AnimatedSprite2D


## Adds a backdrop under host. ground = a scrolling tile strip with Pip walking on it.
static func install(
	host: Node, backdrop_theme: StringName = &"meadow", ground: bool = false
) -> MenuBackdrop:
	var node := MenuBackdrop.new()
	node.name = "MenuBackdrop"
	node.theme = backdrop_theme
	node.with_ground = ground
	host.add_child(node)
	return node


func _ready() -> void:
	layer = LAYER
	var view := _view_size()
	backdrop = ParallaxBackdrop.new()
	backdrop.name = "Backdrop"
	backdrop.setup(theme, view)
	backdrop.drift_speed = DRIFT_SPEED
	add_child(backdrop)
	if with_ground:
		_add_ground(view)
	add_child(AmbientParticles.create(theme))


## Top y of the ground strip in screen pixels (0 if there is no ground).
func ground_top() -> float:
	return _view_size().y - TILE * GROUND_ROWS if with_ground else _view_size().y


func _add_ground(view: Vector2) -> void:
	var width := float(GROUND_COLUMNS * TILE)
	var strip := Parallax2D.new()
	strip.name = "Ground"
	strip.scroll_scale = Vector2.ONE
	strip.autoscroll = Vector2(-DRIFT_SPEED, 0.0)
	strip.repeat_size = Vector2(width, 0.0)
	strip.repeat_times = 2
	add_child(strip)
	var top_row := int(view.y / TILE) - GROUND_ROWS
	var tileset := ArtRegistry.build_tileset(theme)
	var terrain := TileMapLayer.new()
	terrain.name = "Terrain"
	terrain.tile_set = tileset
	terrain.collision_enabled = false
	var cells: Dictionary[Vector2i, StringName] = {}
	for x: int in GROUND_COLUMNS:
		for y: int in GROUND_ROWS:
			cells[Vector2i(x, top_row + y)] = &"ground"
	# Bounds = the strip itself, so the left/right/bottom edges join seamlessly when repeated.
	var bounds := Rect2i(0, top_row, GROUND_COLUMNS, GROUND_ROWS)
	ArtRegistry.paint_tiles(terrain, cells, theme, bounds)
	strip.add_child(terrain)
	var decor := TileMapLayer.new()
	decor.name = "Decor"
	decor.tile_set = tileset
	decor.collision_enabled = false
	var decor_cells: Dictionary[Vector2i, StringName] = {}
	for entry: Array in DECOR:
		var column: int = entry[0]
		var id := StringName(str(entry[1]))
		if ArtRegistry.get_tile_coords(id, theme) == Vector2i.ZERO:
			continue
		decor_cells[Vector2i(column, top_row - 1)] = id
	ArtRegistry.paint_tiles(decor, decor_cells, theme)
	strip.add_child(decor)
	_add_walker(Vector2(roundf(view.x * 0.2), float(top_row * TILE)))


## Pip running in place on the scrolling ground (feet on the grass).
func _add_walker(feet: Vector2) -> void:
	walker = AnimatedSprite2D.new()
	walker.name = "Pip"
	walker.sprite_frames = ArtRegistry.build_sprite_frames({&"run": &"pip_run"}, 12.0)
	walker.offset = Vector2(0.0, -ArtRegistry.get_sprite_size(&"pip_run").y * 0.5)
	walker.position = feet
	walker.speed_scale = 0.75
	add_child(walker)
	walker.play(&"run")


func _view_size() -> Vector2:
	if is_inside_tree():
		return get_viewport().get_visible_rect().size
	return Vector2(384, 216)
