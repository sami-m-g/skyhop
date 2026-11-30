extends GutTest
## ArtRegistry: manifest parsing (ArtManifest), sprite lookup, placeholder fallback,
## autotiling masks, TileSet collision/terrains, backdrop layers, and a guard that every
## shipped manifest under res://assets/art/manifest/ parses and points at real textures.

# GUT asserts take untyped (Variant) arguments, and Godot 4.7 reports passing any
# Variant value (dictionary lookups, JSON data) as unsafe_call_argument.
@warning_ignore_start("unsafe_call_argument")

const ArtRegistryScript := preload("res://src/autoload/art_registry.gd")

const SPRITE_MANIFEST: Dictionary = {
	"texture": "res://does/not/matter.png",
	"frame_size": [24, 16],
	"animations":
	{
		"demo_walk": {"frames": [0, 1, 2, 3], "fps": 12, "loop": true, "offset": [0, -2]},
		"demo_pop": {"frames": [3], "fps": 0, "loop": false, "sparkle": true},
		"demo_whole": {"frames": [0], "frame_size": [0, 0], "motion_scale": [0.25, 0.5]},
	},
}

const TILES_MANIFEST: Dictionary = {
	"kind": "tileset",
	"theme": "testland",
	"texture": "res://does/not/matter.png",
	"frame_size": [18, 18],
	"clear_color": "#102030",
	"tiles":
	{
		"ground_top": {"atlas": [0, 0], "collision": "solid", "terrain": "ground"},
		"ground": {"atlas": [1, 0], "collision": "solid", "terrain": "ground"},
		"platform": {"atlas": [2, 0], "collision": "one_way"},
		"bush": {"atlas": [3, 0], "collision": "bogus"},
	},
	"terrains":
	{
		"ground":
		{
			"mode": "match_sides",
			"tiles":
			{
				"6": [4, 0],  # E+S: top-left corner
				"14": [[5, 0], [5, 1]],  # E+S+W: top edge, two variants
				"12": [6, 0],  # S+W: top-right corner
				"15": [1, 1],  # surrounded: fill
				"not_a_mask": [9, 9],
			},
		},
	},
}

var registry: ArtRegistryScript


func before_each() -> void:
	registry = ArtRegistryScript.new()
	registry.clear(false)  # isolate from the shipped manifests
	add_child_autofree(registry)


func _texture(w: int, h: int) -> Texture2D:
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)


# --- Parsing ------------------------------------------------------------------------


func test_parse_sprite_manifest_normalizes_fields() -> void:
	var parsed := ArtManifest.parse_sprite_manifest(SPRITE_MANIFEST)
	assert_eq(parsed.size(), 3)
	var walk: Dictionary = parsed[&"demo_walk"]
	assert_eq(walk["frame_size"], Vector2i(24, 16))
	assert_eq(walk["frames"], [0, 1, 2, 3])
	assert_eq(walk["fps"], 12.0)
	assert_eq(walk["loop"], true)
	assert_eq(walk["offset"], Vector2(0, -2))
	assert_eq(walk["texture_path"], "res://does/not/matter.png")
	var pop: Dictionary = parsed[&"demo_pop"]
	assert_eq(pop["loop"], false)
	assert_eq(pop["meta"], {"sparkle": true}, "unknown keys are kept as meta")
	var whole: Dictionary = parsed[&"demo_whole"]
	assert_eq(whole["frame_size"], Vector2i.ZERO, "per-animation frame_size override")


func test_parse_sprite_manifest_skips_entries_without_texture() -> void:
	var parsed := ArtManifest.parse_sprite_manifest(
		{"animations": {"a": {"frames": [0]}, "b": {"texture": "res://x.png"}}}
	)
	assert_eq(parsed.keys(), [&"b"])
	assert_eq(parsed[&"b"]["frames"], [0], "missing frames default to [0]")


func test_parse_tiles_manifest() -> void:
	var parsed := ArtManifest.parse_tiles_manifest(TILES_MANIFEST)
	assert_eq(parsed["theme"], &"testland")
	assert_eq(parsed["clear_color"], "#102030")
	var tiles: Dictionary = parsed["tiles"]
	assert_eq(tiles["ground"]["atlas"], Vector2i(1, 0))
	assert_eq(tiles["platform"]["collision"], "one_way")
	assert_eq(tiles["bush"]["collision"], "none", "unknown collision kinds become none")
	var ground: Dictionary = parsed["terrains"]["ground"]
	assert_eq(ground["mode"], "match_sides")
	assert_eq(ground["edges_connect"], true)
	var masks: Dictionary = ground["tiles"]
	assert_eq(masks.size(), 4, "non-numeric mask keys are dropped")
	assert_eq(masks[6], [Vector2i(4, 0)] as Array[Vector2i])
	assert_eq(masks[14], [Vector2i(5, 0), Vector2i(5, 1)] as Array[Vector2i])


func test_pick_terrain_tiles_falls_back_to_closest_mask() -> void:
	var terrain: Dictionary = ArtManifest.parse_tiles_manifest(TILES_MANIFEST)["terrains"]["ground"]
	assert_eq(ArtManifest.pick_terrain_tiles(terrain, 6), [Vector2i(4, 0)] as Array[Vector2i])
	# Corner bits are ignored in match_sides mode.
	assert_eq(
		ArtManifest.pick_terrain_tiles(terrain, 15 | 16 | 32), [Vector2i(1, 1)] as Array[Vector2i]
	)
	# 7 (N+E+S) is not listed: nearest is 15 or 6 (one bit away); never empty.
	assert_eq(ArtManifest.pick_terrain_tiles(terrain, 7).size(), 1)


func test_variant_index_is_deterministic_and_in_range() -> void:
	for x: int in 20:
		var i := ArtManifest.variant_index(Vector2i(x, 3), 3)
		assert_between(i, 0, 2)
		assert_eq(i, ArtManifest.variant_index(Vector2i(x, 3), 3))
	assert_eq(ArtManifest.variant_index(Vector2i(5, 5), 1), 0)


# --- Sprites ------------------------------------------------------------------------


func test_registered_manifest_drives_frames_and_timing() -> void:
	var count: int = registry.register_manifest(SPRITE_MANIFEST, _texture(48, 32))
	assert_eq(count, 3)
	assert_true(registry.has_manifest_sprite(&"demo_walk"))
	assert_eq(registry.get_frames(&"demo_walk").size(), 4)
	# 48 px wide / 24 = 2 columns: frame 3 -> column 1, row 1.
	assert_eq(registry.get_region(&"demo_walk", 3), Rect2i(24, 16, 24, 16))
	assert_eq(registry.get_sprite_size(&"demo_walk"), Vector2i(24, 16))
	assert_eq(registry.get_animation_fps(&"demo_walk"), 12.0)
	assert_eq(registry.get_animation_loop(&"demo_pop"), false)
	assert_eq(registry.get_animation_offset(&"demo_walk"), Vector2(0, -2))
	assert_eq(registry.get_sprite_meta(&"demo_pop"), {"sparkle": true})
	assert_eq(registry.get_sprite_size(&"demo_whole"), Vector2i(48, 32), "whole texture")
	var tex: Texture2D = registry.get_texture(&"demo_walk")
	assert_true(tex is AtlasTexture)


func test_build_sprite_frames_uses_manifest_timing() -> void:
	registry.register_manifest(SPRITE_MANIFEST, _texture(48, 32))
	var frames: SpriteFrames = registry.build_sprite_frames(
		{&"walk": &"demo_walk", &"pop": &"demo_pop", &"idle": &"pip_idle"}, 5.0
	)
	assert_eq(frames.get_animation_speed(&"walk"), 12.0)
	assert_eq(frames.get_animation_loop(&"pop"), false)
	assert_eq(frames.get_animation_speed(&"idle"), 5.0, "placeholders use the caller's fps")
	assert_false(frames.has_animation(&"default"))
	var forced: SpriteFrames = registry.build_sprite_frames(
		{&"walk": &"demo_walk"}, 16.0, true, false
	)
	assert_eq(forced.get_animation_speed(&"walk"), 16.0)


func test_every_documented_id_has_a_placeholder() -> void:
	for key: Variant in ArtPlaceholders.FALLBACK_SPRITES:
		var id := StringName(str(key))
		assert_true(registry.has_sprite(id), "has %s" % id)
		assert_false(registry.has_manifest_sprite(id))
		var tex: Texture2D = registry.get_texture(id)
		assert_not_null(tex, "texture for %s" % id)
		var spec: Array = ArtPlaceholders.FALLBACK_SPRITES[key]
		assert_eq(registry.get_sprite_size(id), spec[0], "size of %s" % id)


func test_pip_cells_share_one_size() -> void:
	assert_eq(registry.get_sprite_size(&"pip_idle"), Vector2i(24, 32))
	assert_eq(registry.get_sprite_size(&"pip_big_run"), Vector2i(24, 32))
	assert_eq(registry.get_sprite_size(&"bumbler_walk"), Vector2i(24, 24))
	assert_eq(registry.get_sprite_size(&"coin"), Vector2i(18, 18))
	assert_eq(registry.get_frames(&"spring").size(), 2, "spring: rest + compressed")


func test_unknown_id_returns_missing_texture() -> void:
	assert_false(registry.has_sprite(&"definitely_not_a_sprite"))
	var tex: Texture2D = registry.get_texture(&"definitely_not_a_sprite")
	assert_not_null(tex)
	assert_eq(tex.get_width(), 16)


func test_missing_texture_keeps_placeholder() -> void:
	var count: int = registry.register_manifest(
		{"texture": "res://nope/missing.png", "animations": {"coin": {"frames": [0, 1]}}}
	)
	assert_eq(count, 0)
	assert_false(registry.has_manifest_sprite(&"coin"))
	assert_true(registry.has_sprite(&"coin"))


# --- Tiles --------------------------------------------------------------------------


func test_theme_aliases() -> void:
	assert_eq(registry.resolve_theme(&"grass"), &"meadow")
	assert_eq(registry.resolve_theme(&"sky"), &"dusk")
	assert_eq(registry.resolve_theme(&"dusk"), &"dusk")
	assert_eq(registry.resolve_theme(&""), &"meadow")


func test_placeholder_tileset_has_legacy_collision() -> void:
	var tileset: TileSet = registry.build_tileset()
	var source := tileset.get_source(ArtRegistryScript.TILESET_SOURCE_ID) as TileSetAtlasSource
	assert_not_null(source)
	var ground: Vector2i = registry.get_tile_coords(&"ground")
	var platform: Vector2i = registry.get_tile_coords(&"platform")
	var cloud: Vector2i = registry.get_tile_coords(&"cloud")
	assert_eq(source.get_tile_data(ground, 0).get_collision_polygons_count(0), 1)
	assert_true(source.get_tile_data(platform, 0).is_collision_polygon_one_way(0, 0))
	assert_eq(source.get_tile_data(cloud, 0).get_collision_polygons_count(0), 0)
	assert_eq(registry.build_tileset(&"grass"), tileset, "unknown theme falls back, cached")


func test_autotile_masks_and_edges() -> void:
	assert_eq(registry.register_manifest(TILES_MANIFEST, _texture(180, 36)), 1)
	# A 3x2 ground block:  row 0 = tops, row 1 = fill.
	var cells: Dictionary[Vector2i, StringName] = {}
	for x: int in 3:
		cells[Vector2i(x, 0)] = &"ground_top"
		cells[Vector2i(x, 1)] = &"ground"
	var t := &"testland"
	assert_eq(registry.neighbour_mask(Vector2i(0, 0), cells, "ground", _def(t)), 6)
	assert_eq(registry.resolve_tile_coords(&"ground_top", Vector2i(0, 0), cells, t), Vector2i(4, 0))
	assert_eq(registry.resolve_tile_coords(&"ground_top", Vector2i(2, 0), cells, t), Vector2i(6, 0))
	var top: Vector2i = registry.resolve_tile_coords(&"ground_top", Vector2i(1, 0), cells, t)
	assert_true(top in [Vector2i(5, 0), Vector2i(5, 1)], "top edge variant")
	# With bounds, cells past the left/right/bottom edge connect; the sky above does not.
	var bounds := Rect2i(0, 0, 3, 2)
	assert_eq(registry.neighbour_mask(Vector2i(0, 1), cells, "ground", _def(t), bounds), 15)
	assert_eq(registry.neighbour_mask(Vector2i(0, 0), cells, "ground", _def(t), bounds), 14)
	# Tiles without a terrain use their base atlas coords.
	assert_eq(registry.resolve_tile_coords(&"platform", Vector2i(9, 9), cells, t), Vector2i(2, 0))


func test_tileset_from_manifest_has_terrains_and_collision() -> void:
	registry.register_manifest(TILES_MANIFEST, _texture(180, 36))
	var tileset: TileSet = registry.build_tileset(&"testland")
	assert_eq(tileset.get_terrain_sets_count(), 1)
	assert_eq(tileset.get_terrain_set_mode(0), TileSet.TERRAIN_MODE_MATCH_SIDES)
	assert_eq(tileset.get_terrain_name(0, 0), "ground")
	var source := tileset.get_source(0) as TileSetAtlasSource
	var corner := source.get_tile_data(Vector2i(4, 0), 0)
	assert_eq(corner.terrain, 0)
	assert_eq(corner.get_terrain_peering_bit(TileSet.CELL_NEIGHBOR_RIGHT_SIDE), 0)
	assert_eq(corner.get_terrain_peering_bit(TileSet.CELL_NEIGHBOR_TOP_SIDE), -1)
	assert_eq(corner.get_collision_polygons_count(0), 1, "terrain tiles inherit solid")
	assert_true(source.get_tile_data(Vector2i(2, 0), 0).is_collision_polygon_one_way(0, 0))
	assert_eq(registry.get_theme_background(&"testland"), Color.html("#102030"))


func test_paint_tiles_fills_layer() -> void:
	registry.register_manifest(TILES_MANIFEST, _texture(180, 36))
	var layer := TileMapLayer.new()
	add_child_autofree(layer)
	layer.tile_set = registry.build_tileset(&"testland")
	var cells: Dictionary[Vector2i, StringName] = {
		Vector2i(0, 0): &"ground_top", Vector2i(1, 0): &"ground_top", Vector2i(4, 0): &"platform"
	}
	registry.paint_tiles(layer, cells, &"testland")
	assert_eq(layer.get_used_cells().size(), 3)
	assert_eq(layer.get_cell_atlas_coords(Vector2i(4, 0)), Vector2i(2, 0))


# --- Backdrops ----------------------------------------------------------------------


func test_background_layers_sorted_with_motion_scale() -> void:
	var manifest := {
		"texture": "res://unused.png",
		"animations":
		{
			"bg_meadow_near": {"frames": [0], "motion_scale": [0.6, 0.2], "z": 2},
			"bg_meadow_sky": {"frames": [0], "motion_scale": [0, 0], "z": 0, "repeat": false},
			"bg_dusk_far": {"frames": [0], "z": 1},
		},
	}
	registry.register_manifest(manifest, _texture(64, 32))
	var layers: Array[Dictionary] = registry.get_background_layers(&"grass")
	assert_eq(layers.size(), 2)
	assert_eq(layers[0]["id"], &"bg_meadow_sky")
	assert_eq(layers[0]["repeat"], false)
	assert_eq(layers[1]["motion_scale"], Vector2(0.6, 0.2))
	assert_eq(registry.get_motion_scale(&"bg_dusk_far"), Vector2.ONE, "default motion_scale")
	assert_eq(registry.get_background_layers(&"nowhere").size(), 0)


# --- Shipped manifests --------------------------------------------------------------


func test_shipped_manifests_parse_and_reference_real_textures() -> void:
	var dir: String = ArtRegistryScript.MANIFEST_DIR
	if not DirAccess.dir_exists_absolute(dir):
		pass_test("no manifests yet")
		return
	var checked := 0
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() != "json" or file.begins_with("_"):
			continue
		checked += 1
		var data := JsonUtil.read_json_file(dir + file)
		assert_false(data.is_empty(), "%s is valid JSON" % file)
		var paths: Array[String] = []
		if JsonUtil.get_string(data, "kind", "") == "tileset":
			var tiles := ArtManifest.parse_tiles_manifest(data)
			assert_ne(tiles["theme"], &"", "%s names its theme" % file)
			paths.append(str(tiles["texture_path"]))
		else:
			var parsed := ArtManifest.parse_sprite_manifest(data)
			assert_gt(parsed.size(), 0, "%s has animations" % file)
			for id: StringName in parsed:
				var path := str(parsed[id]["texture_path"])
				if not paths.has(path):
					paths.append(path)
		for path: String in paths:
			assert_true(ResourceLoader.exists(path), "%s: texture %s exists" % [file, path])
	if checked == 0:
		pass_test("no shipped manifests yet")


func _def(theme: StringName) -> Dictionary:
	return registry.call(&"_theme_def", theme)


func test_every_export_preset_includes_the_manifests() -> void:
	# Manifests are plain JSON read with FileAccess: exports only pack them via include_filter.
	var config := ConfigFile.new()
	assert_eq(config.load("res://export_presets.cfg"), OK)
	for section: String in config.get_sections():
		if not (section.begins_with("preset.") and section.count(".") == 1):
			continue
		var filters := str(config.get_value(section, "include_filter", "")).split(",", false)
		var found := false
		for raw: String in filters:
			if "assets/art/manifest/demo.json".match(raw.strip_edges()):
				found = true
		assert_true(found, "%s exports assets/art/manifest/*.json" % section)
