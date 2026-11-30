extends Node
## Sprite, tile and backdrop lookup (autoload "ArtRegistry"). Every texture request goes
## through here. Art is data-driven: JSON manifests in res://assets/art/manifest/ map
## sprite ids to frames of generated sheets (see docs/ASSET_CONTRACT.md). Any id without a
## manifest (or whose texture is missing) falls back to a generated placeholder, so the
## game runs with no art at all.
##
## Sprite manifest  assets/art/manifest/<sheet>.json
##   {"texture": "res://assets/art/<...>.png", "frame_size": [w, h],
##    "animations": {"<sprite_id>": {"frames": [i, ...], "fps": n, "loop": bool,
##                   "offset": [x, y], ...extra keys kept as meta}}}
##   Frame i sits at column i % columns, row i / columns (columns = texture width / w).
##   An animation may override "texture" and "frame_size" (frame_size [0, 0] or missing
##   = the whole texture; used by backdrop layers). Files starting with "_" are skipped.
## Tileset manifest  assets/art/manifest/tiles_<theme>.json, "kind": "tileset"
##   {"texture", "frame_size": [18, 18], "clear_color": "#rrggbb",
##    "tiles": {"<tile_id>": {"atlas": [x, y], "collision": "solid"|"one_way"|"none",
##              "terrain": "<terrain name>"}},
##    "terrains": {"<name>": {"mode": "match_sides"|"match_corners_and_sides",
##                 "connects": ["<other terrain>"], "edges_connect": bool,
##                 "tiles": {"<mask>": [[x, y], ...]}}}}
##   Masks: N=1 E=2 S=4 W=8 NE=16 SE=32 SW=64 NW=128 (bit set = connected neighbour).

const TILE_SIZE: int = LevelLegend.TILE_SIZE
const CHAR_SIZE: int = 24
## Pip's cell: small Pip fits in the bottom 24x24, powered Pip uses the full 24x32.
const PIP_FRAME_SIZE: Vector2i = ArtPlaceholders.PIP_FRAME_SIZE

## Kept for is_sheet_loaded(): tiles = default theme tileset, chars = Pip's sheet.
const SHEET_TILES: int = 0
const SHEET_CHARS: int = 1

const MANIFEST_DIR: String = "res://assets/art/manifest/"
## Source id of the atlas inside every TileSet returned by build_tileset().
const TILESET_SOURCE_ID: int = 0
## Terrain set index inside generated TileSets.
const TERRAIN_SET: int = 0

const DEFAULT_THEME: StringName = &"meadow"
const THEMES: Array[StringName] = [&"meadow", &"dusk"]
## Legacy LevelData.theme values.
const THEME_ALIASES: Dictionary = {&"grass": &"meadow", &"sky": &"dusk"}

const MASK_N: int = ArtManifest.MASK_N
const MASK_E: int = ArtManifest.MASK_E
const MASK_S: int = ArtManifest.MASK_S
const MASK_W: int = ArtManifest.MASK_W
const MASK_NE: int = ArtManifest.MASK_NE
const MASK_SE: int = ArtManifest.MASK_SE
const MASK_SW: int = ArtManifest.MASK_SW
const MASK_NW: int = ArtManifest.MASK_NW
const COLLISION_SOLID: String = ArtManifest.COLLISION_SOLID
const COLLISION_ONE_WAY: String = ArtManifest.COLLISION_ONE_WAY
const COLLISION_NONE: String = ArtManifest.COLLISION_NONE
## Tile ids every theme must provide (LevelLegend chars).
const TILE_IDS: Array[StringName] = ArtPlaceholders.TILE_IDS
const ONE_WAY_THICKNESS: float = 6.0

const THEME_BACKGROUNDS: Dictionary = {
	&"meadow": Color(0.55, 0.8, 0.95),
	&"dusk": Color(0.98, 0.8, 0.62),
}

const OUTLINE_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec4 outline_color : source_color = vec4(1.0, 0.92, 0.2, 1.0);
// Atlas cell size in texels (e.g. 24x24); 0 = no clamping (plain textures).
uniform vec2 cell_texels = vec2(0.0);
varying vec4 modulate_color;
void vertex() {
	modulate_color = COLOR;
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		// Sprites are AtlasTexture frames on a packed sheet: keep the neighbour samples
		// inside the current grid cell so adjacent frames never bleed into the outline.
		vec2 lo = vec2(0.0);
		vec2 hi = vec2(1.0);
		if (cell_texels.x > 0.0 && cell_texels.y > 0.0) {
			vec2 cell = cell_texels * px;
			vec2 origin = floor(UV / cell) * cell;
			lo = origin + px * 0.5;
			hi = origin + cell - px * 0.5;
		}
		float n = texture(TEXTURE, clamp(UV + vec2(px.x, 0.0), lo, hi)).a
			+ texture(TEXTURE, clamp(UV - vec2(px.x, 0.0), lo, hi)).a
			+ texture(TEXTURE, clamp(UV + vec2(0.0, px.y), lo, hi)).a
			+ texture(TEXTURE, clamp(UV - vec2(0.0, px.y), lo, hi)).a;
		if (n > 0.0) {
			c = outline_color;
		}
	}
	COLOR = c * modulate_color;
}
"""

## Normalized sprite defs: id -> {texture: Texture2D, frame_size: Vector2i, columns: int,
## frames: Array[int], fps: float, loop: bool, offset: Vector2, meta: Dictionary,
## source: String, placeholder: bool}.
var _sprites: Dictionary[StringName, Dictionary] = {}
## Normalized tileset defs: theme -> (see parse_tiles_manifest).
var _tile_themes: Dictionary[StringName, Dictionary] = {}
var _manifests_scanned: bool = false
var _frame_cache: Dictionary[StringName, Array] = {}
var _texture_cache: Dictionary[String, Texture2D] = {}
var _missing_texture: Texture2D
var _tilesets: Dictionary[StringName, TileSet] = {}
var _outline_shader: Shader
var _outline_materials: Dictionary[String, ShaderMaterial] = {}

# --- Sprites ------------------------------------------------------------------------


## First frame of a sprite. Unknown ids return a magenta placeholder (and warn once).
func get_texture(id: StringName) -> Texture2D:
	var frames := get_frames(id)
	return frames[0]


## All animation frames of a sprite (AtlasTextures over the real or placeholder sheet).
func get_frames(id: StringName) -> Array[Texture2D]:
	if _frame_cache.has(id):
		var cached: Array[Texture2D] = []
		cached.assign(_frame_cache[id])
		return cached
	var frames: Array[Texture2D] = []
	var def := _sprite_def(id)
	if def.is_empty():
		push_warning("ArtRegistry: unknown sprite id '%s'" % id)
		frames.append(_get_missing_texture())
		_frame_cache[id] = frames
		return frames
	var sheet: Texture2D = def["texture"]
	for i: int in _frame_list(def).size():
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(_frame_region(def, i))
		atlas.filter_clip = true
		frames.append(atlas)
	if frames.is_empty():
		frames.append(_get_missing_texture())
	_frame_cache[id] = frames
	return frames


func has_sprite(id: StringName) -> bool:
	_ensure_manifests()
	return _sprites.has(id) or ArtPlaceholders.FALLBACK_SPRITES.has(id) or _is_tile_id(id)


## True when the id is drawn from a manifest (false = placeholder or unknown).
func has_manifest_sprite(id: StringName) -> bool:
	_ensure_manifests()
	return _sprites.has(id) and not JsonUtil.get_bool(_sprites[id], "placeholder", true)


## Every sprite id that currently resolves (manifest + placeholder), sorted.
func get_sprite_ids() -> Array[StringName]:
	_ensure_manifests()
	var ids: Array[StringName] = []
	for id: StringName in _sprites:
		ids.append(id)
	for key: Variant in ArtPlaceholders.FALLBACK_SPRITES:
		var id := StringName(str(key))
		if not ids.has(id):
			ids.append(id)
	ids.sort()
	return ids


## Pixel region of a frame inside its sheet.
func get_region(id: StringName, frame: int = 0) -> Rect2i:
	var def := _sprite_def(id)
	var count := _frame_list(def).size()
	if count == 0:
		return Rect2i()
	return _frame_region(def, clampi(frame, 0, count - 1))


## Size of one frame, e.g. (18, 18) props, (24, 24) enemies, (24, 32) Pip.
func get_sprite_size(id: StringName) -> Vector2i:
	var def := _sprite_def(id)
	if def.is_empty():
		return Vector2i(TILE_SIZE, TILE_SIZE)
	return _frame_size_of(def)


## Frames per second from the manifest (placeholders: 8).
func get_animation_fps(id: StringName) -> float:
	return JsonUtil.get_float(_sprite_def(id), "fps", 8.0)


## Whether the animation loops (manifest "loop", default true).
func get_animation_loop(id: StringName) -> bool:
	return JsonUtil.get_bool(_sprite_def(id), "loop", true)


## Extra draw offset in pixels from the manifest ("offset", default (0, 0)), applied on
## top of the usual feet anchoring (sprite.offset.y = -frame height / 2).
func get_animation_offset(id: StringName) -> Vector2:
	var value: Variant = _sprite_def(id).get("offset", Vector2.ZERO)
	return value if value is Vector2 else Vector2.ZERO


## Extra manifest keys of a sprite (e.g. "motion_scale", "patch_margin"); {} if none.
func get_sprite_meta(id: StringName) -> Dictionary:
	return JsonUtil.get_dict(_sprite_def(id), "meta")


## True if real art is loaded for the sheet kind (false = generated placeholders).
func is_sheet_loaded(sheet_kind: int) -> bool:
	if sheet_kind == SHEET_CHARS:
		return has_manifest_sprite(&"pip_idle")
	return not JsonUtil.get_bool(_theme_def(DEFAULT_THEME), "placeholder", true)


## Builds SpriteFrames for an AnimatedSprite2D.
## animations maps animation name -> sprite id, e.g. {&"idle": &"pip_idle"}.
## fps/loop are used for placeholders; ids from a manifest use the manifest's timing
## unless use_manifest_timing is false. The default animation is removed unless listed.
func build_sprite_frames(
	animations: Dictionary, fps: float = 8.0, loop: bool = true, use_manifest_timing: bool = true
) -> SpriteFrames:
	var sprite_frames := SpriteFrames.new()
	if not animations.has(&"default") and sprite_frames.has_animation(&"default"):
		sprite_frames.remove_animation(&"default")
	for key: Variant in animations:
		var anim := StringName(str(key))
		var sprite_id := StringName(str(animations[key]))
		if not sprite_frames.has_animation(anim):
			sprite_frames.add_animation(anim)
		var anim_fps := fps
		var anim_loop := loop
		if use_manifest_timing and has_manifest_sprite(sprite_id):
			anim_fps = get_animation_fps(sprite_id)
			anim_loop = get_animation_loop(sprite_id)
		sprite_frames.set_animation_speed(anim, anim_fps)
		sprite_frames.set_animation_loop(anim, anim_loop)
		for texture: Texture2D in get_frames(sprite_id):
			sprite_frames.add_frame(anim, texture)
	return sprite_frames


# --- Backdrops ----------------------------------------------------------------------


## Parallax layers for a theme, back to front: ids bg_<theme>_<layer> from manifests.
## Each entry: {id: StringName, texture: Texture2D, motion_scale: Vector2,
## offset: Vector2, autoscroll: Vector2, repeat: bool, z: int}. Empty = no art (the
## level keeps its generated backdrop).
func get_background_layers(theme: StringName) -> Array[Dictionary]:
	_ensure_manifests()
	var prefix := "bg_%s_" % resolve_theme(theme)
	var layers: Array[Dictionary] = []
	for id: StringName in _sprites:
		if not String(id).begins_with(prefix) or not has_manifest_sprite(id):
			continue
		var meta := get_sprite_meta(id)
		(
			layers
			. append(
				{
					"id": id,
					"texture": get_texture(id),
					"motion_scale": get_motion_scale(id),
					"offset": get_animation_offset(id),
					"autoscroll": ArtManifest.to_vec2(meta.get("autoscroll", null), Vector2.ZERO),
					"repeat": JsonUtil.get_bool(meta, "repeat", true),
					"z": JsonUtil.get_int(meta, "z", layers.size()),
				}
			)
		)
	layers.sort_custom(_compare_z)
	return layers


## Parallax motion_scale hint of a backdrop layer (manifest "motion_scale"; default 1).
func get_motion_scale(id: StringName) -> Vector2:
	return ArtManifest.to_vec2(get_sprite_meta(id).get("motion_scale", null), Vector2.ONE)


# --- Tiles --------------------------------------------------------------------------


## Canonical theme for a LevelData.theme (&"grass" -> &"meadow", &"sky" -> &"dusk";
## unknown -> DEFAULT_THEME).
func resolve_theme(theme: StringName) -> StringName:
	var resolved := StringName(str(THEME_ALIASES.get(theme, theme)))
	if resolved == &"":
		return DEFAULT_THEME
	return resolved


## Base atlas coordinates of a tile id inside the theme's TileSet source.
func get_tile_coords(tile_id: StringName, theme: StringName = DEFAULT_THEME) -> Vector2i:
	var tile := _tile_entry(_theme_def(theme), tile_id)
	var value: Variant = tile.get("atlas", Vector2i.ZERO)
	return value if value is Vector2i else Vector2i.ZERO


## Collision kind of a tile id: "solid", "one_way" or "none".
func get_tile_collision(tile_id: StringName, theme: StringName = DEFAULT_THEME) -> String:
	return JsonUtil.get_string(_tile_entry(_theme_def(theme), tile_id), "collision", "none")


## Terrain name of a tile id ("" = not autotiled).
func get_tile_terrain(tile_id: StringName, theme: StringName = DEFAULT_THEME) -> String:
	return JsonUtil.get_string(_tile_entry(_theme_def(theme), tile_id), "terrain", "")


## Atlas coords for tile_id at cell, autotiled against its neighbours in cells
## (cell -> tile id). bounds: cells outside it count as connected for terrains with
## "edges_connect" (so the level floor has no bottom edge). Rect2i() = no bounds.
func resolve_tile_coords(
	tile_id: StringName,
	cell: Vector2i,
	cells: Dictionary[Vector2i, StringName],
	theme: StringName = DEFAULT_THEME,
	bounds: Rect2i = Rect2i()
) -> Vector2i:
	var def := _theme_def(theme)
	var terrain_name := get_tile_terrain(tile_id, theme)
	var terrains := JsonUtil.get_dict(def, "terrains")
	if terrain_name.is_empty() or not terrains.has(terrain_name):
		return get_tile_coords(tile_id, theme)
	var terrain := JsonUtil.get_dict(terrains, terrain_name)
	var mask := neighbour_mask(cell, cells, terrain_name, def, bounds)
	var choices := ArtManifest.pick_terrain_tiles(terrain, mask)
	if choices.is_empty():
		return get_tile_coords(tile_id, theme)
	return choices[ArtManifest.variant_index(cell, choices.size())]


## Paints cells (cell -> tile id) into layer with autotiling. Use for terrain and decor.
func paint_tiles(
	layer: TileMapLayer,
	cells: Dictionary[Vector2i, StringName],
	theme: StringName = DEFAULT_THEME,
	bounds: Rect2i = Rect2i()
) -> void:
	for cell: Vector2i in cells:
		var coords := resolve_tile_coords(cells[cell], cell, cells, theme, bounds)
		layer.set_cell(cell, TILESET_SOURCE_ID, coords)


## Neighbour bitmask of cell for a terrain (see MASK_*). match_sides terrains use the 4
## side bits only; corner bits are set only when both adjacent sides connect (blob rule).
func neighbour_mask(
	cell: Vector2i,
	cells: Dictionary[Vector2i, StringName],
	terrain_name: String,
	def: Dictionary,
	bounds: Rect2i = Rect2i()
) -> int:
	var terrain := JsonUtil.get_dict(JsonUtil.get_dict(def, "terrains"), terrain_name)
	var mask := 0
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for i: int in dirs.size():
		if _connects(cell + dirs[i], cells, terrain_name, terrain, def, bounds):
			mask |= 1 << i
	if JsonUtil.get_string(terrain, "mode", "match_sides") == "match_sides":
		return mask
	var corners: Array[Vector2i] = [
		Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)
	]
	var sides: Array[int] = [MASK_N | MASK_E, MASK_S | MASK_E, MASK_S | MASK_W, MASK_N | MASK_W]
	for i: int in corners.size():
		if (mask & sides[i]) == sides[i]:
			if _connects(cell + corners[i], cells, terrain_name, terrain, def, bounds):
				mask |= MASK_NE << i
	return mask


## TileSet for a theme (cached). One atlas source (TILESET_SOURCE_ID); physics layer 0
## collides as Layers.WORLD: "solid" tiles are full squares, "one_way" tiles a one-way
## strip on top, "none" (decoration) no collision. Terrain set 0 carries the manifest's
## terrains and peering bits, so the editor can autotile too. Paint with paint_tiles().
func build_tileset(theme: StringName = DEFAULT_THEME) -> TileSet:
	var def := _theme_def(theme)
	var key := resolve_theme(theme)
	if not _tile_themes.has(key):
		key = DEFAULT_THEME
	if _tilesets.has(key):
		return _tilesets[key]
	var tileset := TileSet.new()
	var frame: Vector2i = def.get("frame_size", Vector2i(TILE_SIZE, TILE_SIZE))
	tileset.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)
	tileset.add_physics_layer()
	tileset.set_physics_layer_collision_layer(0, Layers.WORLD)
	tileset.set_physics_layer_collision_mask(0, 0)
	var terrain_names := _setup_terrains(tileset, def)
	var source := TileSetAtlasSource.new()
	source.texture = def["texture"]
	source.texture_region_size = frame
	tileset.add_source(source, TILESET_SOURCE_ID)
	for entry: Dictionary in _atlas_entries(def):
		var coords: Vector2i = entry["coords"]
		if source.has_tile(coords) or not _atlas_fits(source, coords):
			continue
		source.create_tile(coords)
		var data := source.get_tile_data(coords, 0)
		_add_tile_collision(data, JsonUtil.get_string(entry, "collision", COLLISION_NONE))
		var terrain := JsonUtil.get_string(entry, "terrain", "")
		var terrain_index := terrain_names.find(terrain)
		if terrain_index >= 0:
			data.terrain_set = TERRAIN_SET
			data.terrain = terrain_index
			_set_peering(tileset, data, JsonUtil.get_int(entry, "mask", -1), terrain_index)
	_tilesets[key] = tileset
	return tileset


## Clear color for a LevelData.theme (manifest "clear_color", else a built-in color).
func get_theme_background(theme: StringName) -> Color:
	var key := resolve_theme(theme)
	var color: Color = THEME_BACKGROUNDS.get(key, THEME_BACKGROUNDS[DEFAULT_THEME])
	var def := _theme_def(key)
	var hex := JsonUtil.get_string(def, "clear_color", "")
	if not hex.is_empty() and Color.html_is_valid(hex):
		color = Color.html(hex)
	if Settings.high_contrast:
		return color.darkened(0.55)
	return color


# --- Outline (high contrast) --------------------------------------------------------


## Outline ShaderMaterial for high-contrast mode (cached per color).
## cell_size: the atlas grid cell in texels of the sprite's sheet (see cell_size_of());
## Vector2.ZERO for plain textures. Materials are shared per color + cell size.
func make_outline_material(color: Color, cell_size: Vector2 = Vector2.ZERO) -> ShaderMaterial:
	var key := "%s@%dx%d" % [color.to_html(), int(cell_size.x), int(cell_size.y)]
	if _outline_materials.has(key):
		return _outline_materials[key]
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = OUTLINE_SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = _outline_shader
	material.set_shader_parameter(&"outline_color", color)
	material.set_shader_parameter(&"cell_texels", cell_size)
	_outline_materials[key] = material
	return material


## Grid cell size (texels) of the atlas frame a CanvasItem draws, or Vector2.ZERO when it
## does not draw an AtlasTexture. Used to keep outline samples inside the frame.
func cell_size_of(item: CanvasItem) -> Vector2:
	var texture: Texture2D = null
	if item is Sprite2D:
		texture = (item as Sprite2D).texture
	elif item is AnimatedSprite2D:
		var animated := item as AnimatedSprite2D
		var frames := animated.sprite_frames
		if frames != null:
			var anim := animated.animation
			if not frames.has_animation(anim) and not frames.get_animation_names().is_empty():
				anim = StringName(frames.get_animation_names()[0])
			if frames.has_animation(anim) and frames.get_frame_count(anim) > 0:
				texture = frames.get_frame_texture(anim, 0)
	var atlas := texture as AtlasTexture
	if atlas == null:
		return Vector2.ZERO
	return atlas.region.size


## Registers a manifest dictionary (sprite or tileset). texture_override replaces every
## texture it references (tests, tools). Returns the number of ids/themes registered.
func register_manifest(data: Dictionary, texture_override: Texture2D = null) -> int:
	if JsonUtil.get_string(data, "kind", "") == "tileset":
		return _register_tiles(data, texture_override)
	var count := 0
	var parsed := ArtManifest.parse_sprite_manifest(data)
	for id: StringName in parsed:
		var def := parsed[id]
		var path := JsonUtil.get_string(def, "texture_path", "")
		var texture := texture_override if texture_override != null else _load_texture(path)
		if texture == null:
			continue
		def["texture"] = texture
		def["placeholder"] = false
		def["source"] = path
		_sprites[id] = def
		_frame_cache.erase(id)
		count += 1
	return count


## Reads every assets/art/manifest/*.json (skipping "_*"). Called lazily; call again
## with force = true after generating art while the game runs (tools, tests).
func load_manifests(force: bool = false) -> void:
	if _manifests_scanned and not force:
		return
	_manifests_scanned = true
	if force:
		clear()
		_manifests_scanned = true
	if not DirAccess.dir_exists_absolute(MANIFEST_DIR):
		return
	var files := Array(DirAccess.get_files_at(MANIFEST_DIR))
	files.sort()
	for file: String in files:
		if file.get_extension() != "json" or file.begins_with("_"):
			continue
		var data := JsonUtil.read_json_file(MANIFEST_DIR + file)
		if data.is_empty():
			push_warning("ArtRegistry: empty or invalid manifest %s" % file)
			continue
		register_manifest(data)


## Forgets every registered manifest and cache (placeholders rebuild on demand).
## rescan = false: do not read the manifest folder again (tests register their own).
func clear(rescan: bool = true) -> void:
	_sprites.clear()
	_tile_themes.clear()
	_frame_cache.clear()
	_tilesets.clear()
	_texture_cache.clear()
	_manifests_scanned = not rescan


# --- Internals ----------------------------------------------------------------------


func _ensure_manifests() -> void:
	if not _manifests_scanned:
		load_manifests()


## Normalized def for a sprite id: manifest, else placeholder, else tile, else {}.
func _sprite_def(id: StringName) -> Dictionary:
	_ensure_manifests()
	if _sprites.has(id):
		return _sprites[id]
	if ArtPlaceholders.FALLBACK_SPRITES.has(id):
		var def := ArtPlaceholders.build_sprite(id)
		_sprites[id] = def
		return def
	if _is_tile_id(id):
		var theme := _theme_def(DEFAULT_THEME)
		var coords := get_tile_coords(id)
		var frame: Vector2i = theme.get("frame_size", Vector2i(TILE_SIZE, TILE_SIZE))
		var texture: Texture2D = theme["texture"]
		var columns := maxi(1, int(texture.get_width() / float(frame.x)))
		var frames: Array[int] = [coords.y * columns + coords.x]
		return {
			"texture": texture,
			"frame_size": frame,
			"columns": columns,
			"frames": frames,
			"fps": 0.0,
			"loop": false,
			"offset": Vector2.ZERO,
			"meta": {},
			"placeholder": JsonUtil.get_bool(theme, "placeholder", true),
		}
	return {}


func _is_tile_id(id: StringName) -> bool:
	return _tile_entry(_theme_def(DEFAULT_THEME), id).size() > 0


func _frame_list(def: Dictionary) -> Array:
	return JsonUtil.get_array(def, "frames")


func _frame_size_of(def: Dictionary) -> Vector2i:
	var size: Vector2i = def.get("frame_size", Vector2i.ZERO)
	if size.x <= 0 or size.y <= 0:
		var texture: Texture2D = def.get("texture", null)
		if texture != null:
			return Vector2i(texture.get_width(), texture.get_height())
		return Vector2i(TILE_SIZE, TILE_SIZE)
	return size


func _frame_region(def: Dictionary, frame: int) -> Rect2i:
	var frames := _frame_list(def)
	var index: int = frames[frame]
	var size := _frame_size_of(def)
	var columns := JsonUtil.get_int(def, "columns", 0)
	if columns <= 0:
		var texture: Texture2D = def.get("texture", null)
		var width := texture.get_width() if texture != null else size.x
		columns = maxi(1, int(width / float(size.x)))
	return Rect2i(
		(index % columns) * size.x, floori(float(index) / columns) * size.y, size.x, size.y
	)


func _load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _texture_cache.has(path):
		return _texture_cache[path]
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	elif not path.begins_with("res://") and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			texture = ImageTexture.create_from_image(image)
	if texture == null:
		push_warning("ArtRegistry: texture not found %s (placeholder used)" % path)
		return null
	_texture_cache[path] = texture
	return texture


func _register_tiles(data: Dictionary, texture_override: Texture2D) -> int:
	var def := ArtManifest.parse_tiles_manifest(data)
	var theme := StringName(JsonUtil.get_string(def, "theme", ""))
	if theme == &"":
		return 0
	var path := JsonUtil.get_string(def, "texture_path", "")
	var texture := texture_override if texture_override != null else _load_texture(path)
	if texture == null:
		return 0
	def["texture"] = texture
	def["placeholder"] = false
	_tile_themes[theme] = def
	_tilesets.erase(theme)
	return 1


## Tileset def for a theme: its manifest, else the default theme's, else placeholders.
func _theme_def(theme: StringName) -> Dictionary:
	_ensure_manifests()
	var key := resolve_theme(theme)
	if _tile_themes.has(key):
		return _tile_themes[key]
	if _tile_themes.has(DEFAULT_THEME):
		return _tile_themes[DEFAULT_THEME]
	var placeholder := ArtPlaceholders.build_tiles()
	_tile_themes[DEFAULT_THEME] = placeholder
	return placeholder


func _tile_entry(def: Dictionary, tile_id: StringName) -> Dictionary:
	return JsonUtil.get_dict(JsonUtil.get_dict(def, "tiles"), String(tile_id))


func _connects(
	cell: Vector2i,
	cells: Dictionary[Vector2i, StringName],
	terrain_name: String,
	terrain: Dictionary,
	def: Dictionary,
	bounds: Rect2i
) -> bool:
	if cells.has(cell):
		var other := JsonUtil.get_string(_tile_entry(def, cells[cell]), "terrain", "")
		if other == terrain_name:
			return true
		var connects: Array = JsonUtil.get_array(terrain, "connects")
		return not other.is_empty() and connects.has(other)
	if bounds.has_area() and not bounds.has_point(cell):
		# Left, right and below the map continue the terrain; above it is open sky.
		if cell.y < bounds.position.y:
			return false
		return JsonUtil.get_bool(terrain, "edges_connect", true)
	return false


## Every atlas cell the theme uses: {coords, collision, terrain, mask}.
func _atlas_entries(def: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var tiles := JsonUtil.get_dict(def, "tiles")
	var terrain_collision: Dictionary = {}
	for key: Variant in tiles:
		var tile := JsonUtil.get_dict(tiles, str(key))
		var terrain := JsonUtil.get_string(tile, "terrain", "")
		var collision := JsonUtil.get_string(tile, "collision", COLLISION_NONE)
		if not terrain.is_empty() and not terrain_collision.has(terrain):
			terrain_collision[terrain] = collision
		entries.append(
			{"coords": tile["atlas"], "collision": collision, "terrain": terrain, "mask": -1}
		)
	var terrains := JsonUtil.get_dict(def, "terrains")
	var masked: Array[Dictionary] = []
	for key: Variant in terrains:
		var terrain_name := str(key)
		var masks := JsonUtil.get_dict(JsonUtil.get_dict(terrains, terrain_name), "tiles")
		for mask_key: Variant in masks:
			var mask: int = mask_key
			for coords: Vector2i in ArtManifest.coords_list(masks[mask_key]):
				(
					masked
					. append(
						{
							"coords": coords,
							"collision": str(terrain_collision.get(terrain_name, COLLISION_SOLID)),
							"terrain": terrain_name,
							"mask": mask,
						}
					)
				)
	# Terrain variants first so their peering bits win over the plain tile entries.
	masked.append_array(entries)
	return masked


func _atlas_fits(source: TileSetAtlasSource, coords: Vector2i) -> bool:
	if source.texture == null or coords.x < 0 or coords.y < 0:
		return false
	var size := source.texture_region_size
	return (
		(coords.x + 1) * size.x <= source.texture.get_width()
		and (coords.y + 1) * size.y <= source.texture.get_height()
	)


func _setup_terrains(tileset: TileSet, def: Dictionary) -> Array[String]:
	var names: Array[String] = []
	var terrains := JsonUtil.get_dict(def, "terrains")
	if terrains.is_empty():
		return names
	var corner_mode := false
	for key: Variant in terrains:
		names.append(str(key))
		if JsonUtil.get_string(JsonUtil.get_dict(terrains, str(key)), "mode", "") != "match_sides":
			corner_mode = true
	tileset.add_terrain_set()
	tileset.set_terrain_set_mode(
		TERRAIN_SET,
		(
			TileSet.TERRAIN_MODE_MATCH_CORNERS_AND_SIDES
			if corner_mode
			else TileSet.TERRAIN_MODE_MATCH_SIDES
		)
	)
	for i: int in names.size():
		tileset.add_terrain(TERRAIN_SET)
		tileset.set_terrain_name(TERRAIN_SET, i, names[i])
		tileset.set_terrain_color(TERRAIN_SET, i, Color.from_hsv(float(i) / names.size(), 0.6, 0.9))
	return names


func _set_peering(tileset: TileSet, data: TileData, mask: int, terrain_index: int) -> void:
	if mask < 0:
		return
	var corner_mode := (
		tileset.get_terrain_set_mode(TERRAIN_SET) == TileSet.TERRAIN_MODE_MATCH_CORNERS_AND_SIDES
	)
	var bits: Dictionary[int, TileSet.CellNeighbor] = {
		MASK_N: TileSet.CELL_NEIGHBOR_TOP_SIDE,
		MASK_E: TileSet.CELL_NEIGHBOR_RIGHT_SIDE,
		MASK_S: TileSet.CELL_NEIGHBOR_BOTTOM_SIDE,
		MASK_W: TileSet.CELL_NEIGHBOR_LEFT_SIDE,
	}
	if corner_mode:
		bits[MASK_NE] = TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER
		bits[MASK_SE] = TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER
		bits[MASK_SW] = TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER
		bits[MASK_NW] = TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER
	for bit: int in bits:
		if mask & bit:
			data.set_terrain_peering_bit(bits[bit], terrain_index)


func _add_tile_collision(data: TileData, collision: String) -> void:
	var half := TILE_SIZE * 0.5
	if collision == COLLISION_SOLID:
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, _rect_points(-half, -half, half, half))
	elif collision == COLLISION_ONE_WAY:
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(
			0, 0, _rect_points(-half, -half, half, -half + ONE_WAY_THICKNESS)
		)
		data.set_collision_polygon_one_way(0, 0, true)


static func _rect_points(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


static func _compare_z(a: Dictionary, b: Dictionary) -> bool:
	return JsonUtil.get_int(a, "z", 0) < JsonUtil.get_int(b, "z", 0)


func _get_missing_texture() -> Texture2D:
	if _missing_texture == null:
		var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(Color(1.0, 0.0, 1.0))
		image.fill_rect(Rect2i(0, 0, 8, 8), Color.BLACK)
		image.fill_rect(Rect2i(8, 8, 8, 8), Color.BLACK)
		_missing_texture = ImageTexture.create_from_image(image)
	return _missing_texture
