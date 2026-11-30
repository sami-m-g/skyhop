class_name ArtManifest
extends RefCounted
## Pure parsing of art manifests (docs/ASSET_CONTRACT.md) and the autotile mask rules.
## No textures are loaded here; ArtRegistry does that. Unit-tested in test_art_registry.gd.

const MASK_N: int = 1
const MASK_E: int = 2
const MASK_S: int = 4
const MASK_W: int = 8
const MASK_NE: int = 16
const MASK_SE: int = 32
const MASK_SW: int = 64
const MASK_NW: int = 128

const COLLISION_SOLID: String = "solid"
const COLLISION_ONE_WAY: String = "one_way"
const COLLISION_NONE: String = "none"


## Normalizes a sprite manifest without loading textures.
## Returns id -> {texture_path: String, frame_size: Vector2i, columns: int,
## frames: Array[int], fps: float, loop: bool, offset: Vector2, meta: Dictionary}.
## Invalid entries are skipped. frame_size (0, 0) = whole texture.
static func parse_sprite_manifest(data: Dictionary) -> Dictionary[StringName, Dictionary]:
	var out: Dictionary[StringName, Dictionary] = {}
	var base_texture := JsonUtil.get_string(data, "texture", "")
	var base_size := to_vec2i(data.get("frame_size", null), Vector2i.ZERO)
	var base_columns := JsonUtil.get_int(data, "columns", 0)
	var animations := JsonUtil.get_dict(data, "animations")
	for key: Variant in animations:
		var entry := JsonUtil.get_dict(animations, str(key))
		var texture_path := JsonUtil.get_string(entry, "texture", base_texture)
		if texture_path.is_empty():
			continue
		var frames: Array[int] = []
		for value: Variant in JsonUtil.get_array(entry, "frames"):
			if is_number(value):
				var index: float = value
				frames.append(int(index))
		if frames.is_empty():
			frames.append(0)
		var meta := entry.duplicate(true)
		for consumed: String in ["texture", "frame_size", "frames", "fps", "loop", "offset"]:
			meta.erase(consumed)
		meta.erase("columns")
		out[StringName(str(key))] = {
			"texture_path": texture_path,
			"frame_size": to_vec2i(entry.get("frame_size", null), base_size),
			"columns": JsonUtil.get_int(entry, "columns", base_columns),
			"frames": frames,
			"fps": maxf(0.0, JsonUtil.get_float(entry, "fps", 8.0)),
			"loop": JsonUtil.get_bool(entry, "loop", true),
			"offset": to_vec2(entry.get("offset", null), Vector2.ZERO),
			"meta": meta,
		}
	return out


## Normalizes a tileset manifest without loading the texture.
## Returns {theme, texture_path, frame_size: Vector2i, clear_color: String,
## tiles: {String id: {atlas: Vector2i, collision: String, terrain: String}},
## terrains: {String name: {mode, connects: Array[String], edges_connect: bool,
##            tiles: {int mask: Array[Vector2i]}}}}.
static func parse_tiles_manifest(data: Dictionary) -> Dictionary:
	var tiles: Dictionary = {}
	var raw_tiles := JsonUtil.get_dict(data, "tiles")
	for key: Variant in raw_tiles:
		var entry := JsonUtil.get_dict(raw_tiles, str(key))
		var collision := JsonUtil.get_string(entry, "collision", COLLISION_NONE)
		if collision not in [COLLISION_SOLID, COLLISION_ONE_WAY, COLLISION_NONE]:
			collision = COLLISION_NONE
		tiles[str(key)] = {
			"atlas": to_vec2i(entry.get("atlas", null), Vector2i.ZERO),
			"collision": collision,
			"terrain": JsonUtil.get_string(entry, "terrain", ""),
		}
	var terrains: Dictionary = {}
	var raw_terrains := JsonUtil.get_dict(data, "terrains")
	for key: Variant in raw_terrains:
		var entry := JsonUtil.get_dict(raw_terrains, str(key))
		var masks: Dictionary = {}
		var raw_masks := JsonUtil.get_dict(entry, "tiles")
		for mask_key: Variant in raw_masks:
			var text := str(mask_key)
			if not text.is_valid_int():
				continue
			var coords := coords_list(raw_masks[mask_key])
			if not coords.is_empty():
				masks[text.to_int()] = coords
		var connects: Array[String] = []
		for value: Variant in JsonUtil.get_array(entry, "connects"):
			connects.append(str(value))
		var mode := JsonUtil.get_string(entry, "mode", "match_sides")
		if mode != "match_corners_and_sides":
			mode = "match_sides"
		terrains[str(key)] = {
			"mode": mode,
			"connects": connects,
			"edges_connect": JsonUtil.get_bool(entry, "edges_connect", true),
			"tiles": masks,
		}
	return {
		"theme": StringName(JsonUtil.get_string(data, "theme", "")),
		"texture_path": JsonUtil.get_string(data, "texture", ""),
		"frame_size":
		to_vec2i(
			data.get("frame_size", null), Vector2i(LevelLegend.TILE_SIZE, LevelLegend.TILE_SIZE)
		),
		"clear_color": JsonUtil.get_string(data, "clear_color", ""),
		"tiles": tiles,
		"terrains": terrains,
	}


## Atlas choices for a terrain mask: exact match, then sides only, then the closest mask.
static func pick_terrain_tiles(terrain: Dictionary, mask: int) -> Array[Vector2i]:
	var tiles := JsonUtil.get_dict(terrain, "tiles")
	var corner_mode := JsonUtil.get_string(terrain, "mode", "match_sides") != "match_sides"
	var want := mask if corner_mode else mask & 15
	var candidates: Array[int] = [want, want & 15]
	for m: int in candidates:
		if tiles.has(m):
			return coords_list(tiles[m])
	var best := -1
	var best_score := -100
	for key: Variant in tiles:
		var m: int = key
		var score := 4 - popcount((m ^ want) & 15) * 2 - popcount((m ^ want) >> 4)
		if score > best_score:
			best_score = score
			best = m
	if best < 0:
		return []
	return coords_list(tiles[best])


## Deterministic per-cell variant pick (same level -> same look every run).
static func variant_index(cell: Vector2i, count: int) -> int:
	if count <= 1:
		return 0
	var h := (cell.x * 73856093) ^ (cell.y * 19349663)
	return absi(h) % count


static func coords_list(value: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if value is Vector2i:
		out.append(value)
		return out
	if not value is Array:
		return out
	var items: Array = value
	if items.size() == 2 and (items[0] is float or items[0] is int):
		out.append(to_vec2i(items, Vector2i.ZERO))
		return out
	for item: Variant in items:
		if item is Vector2i:
			out.append(item)
		elif item is Array and (item as Array).size() >= 2:
			out.append(to_vec2i(item, Vector2i.ZERO))
	return out


static func to_vec2i(value: Variant, fallback: Vector2i) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array:
		var items: Array = value
		if items.size() >= 2 and is_number(items[0]) and is_number(items[1]):
			var x: float = items[0]
			var y: float = items[1]
			return Vector2i(int(x), int(y))
	return fallback


static func to_vec2(value: Variant, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if value is Array:
		var items: Array = value
		if items.size() >= 2 and is_number(items[0]) and is_number(items[1]):
			var x: float = items[0]
			var y: float = items[1]
			return Vector2(x, y)
	return fallback


static func is_number(value: Variant) -> bool:
	return value is float or value is int


static func popcount(value: int) -> int:
	var count := 0
	var v := value
	while v != 0:
		count += v & 1
		v >>= 1
	return count
