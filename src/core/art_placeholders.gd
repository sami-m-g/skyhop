class_name ArtPlaceholders
extends RefCounted
## Generated stand-ins for every documented sprite and tile id, so the game runs (and
## tests pass) with no art at all. ArtRegistry uses these when a manifest is missing.

const PIP_FRAME_SIZE: Vector2i = Vector2i(24, 32)
const TILE_SIZE: int = LevelLegend.TILE_SIZE
const COLLISION_SOLID: String = ArtManifest.COLLISION_SOLID
const COLLISION_ONE_WAY: String = ArtManifest.COLLISION_ONE_WAY
const COLLISION_NONE: String = ArtManifest.COLLISION_NONE

## Placeholder definitions: every documented sprite id has one, so nothing is ever
## missing. id -> [frame size, frame count, color, placeholder shape].
const FALLBACK_SPRITES: Dictionary = {
	# --- Pip (24x32 cells, feet on the bottom row) ---
	&"pip_idle": [PIP_FRAME_SIZE, 2, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_run": [PIP_FRAME_SIZE, 2, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_jump": [PIP_FRAME_SIZE, 1, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_fall": [PIP_FRAME_SIZE, 1, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_skid": [PIP_FRAME_SIZE, 1, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_land": [PIP_FRAME_SIZE, 1, Color(0.2, 0.75, 0.85), "squashed"],
	&"pip_hurt": [PIP_FRAME_SIZE, 1, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_die": [PIP_FRAME_SIZE, 1, Color(0.2, 0.75, 0.85), "actor"],
	&"pip_big_idle": [PIP_FRAME_SIZE, 2, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_run": [PIP_FRAME_SIZE, 2, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_jump": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_fall": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_skid": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_land": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "squashed"],
	&"pip_big_hurt": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_die": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "big_actor"],
	&"pip_big_throw": [PIP_FRAME_SIZE, 1, Color(0.98, 0.6, 0.2), "big_actor"],
	# --- Enemies (24x24) ---
	&"bumbler_walk": [Vector2i(24, 24), 2, Color(0.6, 0.38, 0.22), "actor"],
	&"bumbler_squashed": [Vector2i(24, 24), 1, Color(0.6, 0.38, 0.22), "squashed"],
	&"bumbler_defeated": [Vector2i(24, 24), 1, Color(0.6, 0.38, 0.22), "actor"],
	&"shellback_walk": [Vector2i(24, 24), 2, Color(0.35, 0.7, 0.3), "actor"],
	&"shellback_shell": [Vector2i(24, 24), 1, Color(0.35, 0.7, 0.3), "shell"],
	&"shellback_spin": [Vector2i(24, 24), 2, Color(0.35, 0.7, 0.3), "shell"],
	&"shellback_peek": [Vector2i(24, 24), 2, Color(0.35, 0.7, 0.3), "shell"],
	&"shellback_defeated": [Vector2i(24, 24), 1, Color(0.35, 0.7, 0.3), "shell"],
	# --- Pickups & props (18x18) ---
	&"coin": [Vector2i(18, 18), 2, Color(1.0, 0.82, 0.2), "coin"],
	&"power_seed": [Vector2i(18, 18), 1, Color(0.95, 0.35, 0.45), "seed"],
	&"seed_shot": [Vector2i(18, 18), 1, Color(0.55, 0.9, 0.3), "coin"],
	&"heart": [Vector2i(18, 18), 1, Color(0.9, 0.2, 0.3), "coin"],
	&"loot_block": [Vector2i(18, 18), 1, Color(0.98, 0.75, 0.2), "block"],
	&"loot_block_used": [Vector2i(18, 18), 1, Color(0.55, 0.42, 0.3), "block"],
	&"brick": [Vector2i(18, 18), 1, Color(0.75, 0.35, 0.25), "brick"],
	&"brick_debris": [Vector2i(9, 9), 1, Color(0.75, 0.35, 0.25), "block"],
	&"spring": [Vector2i(18, 18), 2, Color(0.85, 0.85, 0.9), "spring"],
	&"spring_idle": [Vector2i(18, 18), 1, Color(0.85, 0.85, 0.9), "spring"],
	&"spring_compress": [Vector2i(18, 18), 2, Color(0.85, 0.85, 0.9), "spring"],
	&"flag": [Vector2i(18, 18), 2, Color(0.3, 0.85, 0.4), "flag"],
	&"flag_pole": [Vector2i(18, 18), 1, Color(0.85, 0.85, 0.85), "pole"],
	&"checkpoint": [Vector2i(18, 18), 1, Color(0.6, 0.6, 0.65), "flag"],
	&"checkpoint_active": [Vector2i(18, 18), 2, Color(0.3, 0.6, 1.0), "flag"],
	&"spike": [Vector2i(18, 18), 1, Color(0.8, 0.8, 0.85), "spikes"],
	&"tutorial_sign": [Vector2i(18, 18), 1, Color(0.82, 0.62, 0.38), "block"],
	# --- FX ---
	&"fx_dust": [Vector2i(8, 8), 1, Color(0.95, 0.9, 0.8), "coin"],
	&"fx_sparkle": [Vector2i(8, 8), 1, Color(1.0, 0.95, 0.6), "coin"],
	&"fx_leaf": [Vector2i(8, 8), 1, Color(0.4, 0.75, 0.3), "coin"],
	&"fx_pollen": [Vector2i(4, 4), 1, Color(1.0, 0.95, 0.55), "block"],
	&"fx_impact": [Vector2i(16, 16), 1, Color(1.0, 1.0, 0.9), "coin"],
	&"fx_glow": [Vector2i(32, 32), 1, Color(1.0, 0.95, 0.7, 0.35), "coin"],
	# --- UI ---
	&"ui_panel": [Vector2i(24, 24), 1, Color(0.82, 0.62, 0.38), "block"],
	&"ui_button": [Vector2i(24, 16), 1, Color(0.7, 0.5, 0.3), "block"],
	&"ui_button_focus": [Vector2i(24, 16), 1, Color(0.95, 0.75, 0.3), "block"],
	&"ui_button_pressed": [Vector2i(24, 16), 1, Color(0.55, 0.38, 0.22), "block"],
	&"ui_focus_frame": [Vector2i(16, 16), 1, Color(1.0, 0.92, 0.2), "frame"],
	&"icon_heart": [Vector2i(12, 12), 1, Color(0.9, 0.2, 0.3), "coin"],
	&"icon_coin": [Vector2i(12, 12), 1, Color(1.0, 0.82, 0.2), "coin"],
	&"icon_seed": [Vector2i(12, 12), 1, Color(0.95, 0.35, 0.45), "seed"],
	&"icon_timer": [Vector2i(12, 12), 1, Color(0.85, 0.9, 1.0), "coin"],
	&"icon_pip": [Vector2i(12, 12), 1, Color(0.2, 0.75, 0.85), "coin"],
}

## Placeholder tiles (used when a theme has no tiles manifest). id -> [shape, color, collision]
const FALLBACK_TILES: Dictionary = {
	&"ground_top": ["ground_top", Color(0.55, 0.36, 0.22), COLLISION_SOLID],
	&"ground": ["ground", Color(0.55, 0.36, 0.22), COLLISION_SOLID],
	&"block_solid": ["block", Color(0.5, 0.5, 0.55), COLLISION_SOLID],
	&"platform": ["platform", Color(0.7, 0.5, 0.3), COLLISION_ONE_WAY],
	&"cloud": ["cloud", Color(1.0, 1.0, 1.0), COLLISION_NONE],
	&"bush": ["bush", Color(0.3, 0.65, 0.3), COLLISION_NONE],
	&"hill": ["hill", Color(0.45, 0.75, 0.4), COLLISION_NONE],
}
## Tile ids every theme must provide (LevelLegend chars).
const TILE_IDS: Array[StringName] = [
	&"ground_top", &"ground", &"block_solid", &"platform", &"cloud", &"bush", &"hill"
]

const DEFAULT_THEME: StringName = &"meadow"


## One small generated strip per sprite id (frames side by side, grid-aligned).
static func build_sprite(id: StringName) -> Dictionary:
	var spec: Array = FALLBACK_SPRITES[id]
	var size: Vector2i = spec[0]
	var count: int = spec[1]
	var color: Color = spec[2]
	var shape: String = spec[3]
	var image := Image.create(size.x * count, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var frames: Array[int] = []
	for i: int in count:
		paint(image, Rect2i(i * size.x, 0, size.x, size.y), shape, color, i)
		frames.append(i)
	return {
		"texture": ImageTexture.create_from_image(image),
		"frame_size": size,
		"columns": count,
		"frames": frames,
		"fps": 8.0,
		"loop": true,
		"offset": Vector2.ZERO,
		"meta": {},
		"placeholder": true,
		"source": "placeholder",
	}


## A placeholder tileset def (no terrains): one 18x18 tile per FALLBACK_TILES id.
static func build_tiles() -> Dictionary:
	var ids := TILE_IDS
	var image := Image.create(TILE_SIZE * ids.size(), TILE_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var tiles: Dictionary = {}
	for i: int in ids.size():
		var spec: Array = FALLBACK_TILES[ids[i]]
		var shape: String = spec[0]
		var color: Color = spec[1]
		var collision: String = spec[2]
		paint(image, Rect2i(i * TILE_SIZE, 0, TILE_SIZE, TILE_SIZE), shape, color, 0)
		tiles[String(ids[i])] = {"atlas": Vector2i(i, 0), "collision": collision, "terrain": ""}
	return {
		"theme": DEFAULT_THEME,
		"texture": ImageTexture.create_from_image(image),
		"texture_path": "",
		"frame_size": Vector2i(TILE_SIZE, TILE_SIZE),
		"clear_color": "",
		"tiles": tiles,
		"terrains": {},
		"placeholder": true,
	}


static func paint(image: Image, r: Rect2i, shape: String, color: Color, frame: int) -> void:
	var dark := color.darkened(0.45)
	var light := color.lightened(0.35)
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	var s := mini(w, h)
	var bottom := y + h
	match shape:
		"actor", "big_actor":
			var bob := frame % 2
			var tall := h - 9 if shape == "big_actor" else mini(h, 24) - 9
			var body := Rect2i(x + 5, bottom - tall - 2 + bob, w - 10, tall - bob)
			_box(image, body, color, dark)
			var eye_y := body.position.y + 4
			image.fill_rect(Rect2i(body.end.x - 7, eye_y, 2, 3), Color.WHITE)
			image.fill_rect(Rect2i(body.end.x - 4, eye_y, 2, 3), Color.WHITE)
			image.set_pixel(body.end.x - 6, eye_y + 1, Color.BLACK)
			image.set_pixel(body.end.x - 3, eye_y + 1, Color.BLACK)
			var foot := 1 if frame % 2 == 0 else 0
			image.fill_rect(Rect2i(x + 6 + foot, bottom - 2, 4, 2), dark)
			image.fill_rect(Rect2i(x + w - 10 - foot, bottom - 2, 4, 2), dark)
		"squashed":
			_box(image, Rect2i(x + 4, bottom - 6, w - 8, 6), color, dark)
		"shell":
			_disc(image, Vector2(x + w * 0.5, bottom - s * 0.38), s * 0.36, color, dark)
			image.fill_rect(Rect2i(x + 6, bottom - 6, w - 12, 2), light)
		"coin":
			var radius := s * (0.38 if frame % 2 == 0 else 0.26)
			_disc(image, Vector2(x + w * 0.5, y + h * 0.5), radius, color, dark)
			if s >= 12:
				image.fill_rect(Rect2i(x + (w >> 1) - 1, y + 6, 2, h - 12), light)
		"seed":
			_disc(image, Vector2(x + w * 0.5, y + h * 0.6), s * 0.32, color, dark)
			image.fill_rect(Rect2i(x + (w >> 1), y + 2, maxi(1, s >> 2), 3), Color(0.3, 0.8, 0.3))
		"block":
			_box(image, r, color, dark)
			if s >= 8:
				image.fill_rect(Rect2i(x + 2, y + 2, 2, 2), light)
				image.fill_rect(Rect2i(x + w - 4, y + 2, 2, 2), light)
				image.fill_rect(Rect2i(x + (w >> 1) - 2, y + (h >> 1) - 2, 4, 4), dark)
		"frame":
			_box(image, r, color, dark)
			image.fill_rect(r.grow(-2), Color(0, 0, 0, 0))
		"brick":
			_box(image, r, color, dark)
			image.fill_rect(Rect2i(x, y + (h >> 1), w, 1), dark)
			image.fill_rect(Rect2i(x + (w >> 1), y, 1, h >> 1), dark)
			image.fill_rect(Rect2i(x + (w >> 2), y + (h >> 1), 1, h >> 1), dark)
		"ground_top":
			_box(image, r, color, dark)
			image.fill_rect(Rect2i(x, y, w, 5), Color(0.35, 0.75, 0.3))
			image.fill_rect(Rect2i(x, y + 5, w, 1), Color(0.2, 0.5, 0.2))
		"ground":
			image.fill_rect(r, color)
			image.fill_rect(Rect2i(x + 4, y + 5, 2, 2), dark)
			image.fill_rect(Rect2i(x + 11, y + 12, 2, 2), dark)
		"platform":
			_box(image, Rect2i(x, y, w, 6), color, dark)
		"spikes":
			for i: int in 3:
				var base_x := x + i * 6
				for row: int in 6:
					var row_y := bottom - 2 - row * 2
					image.fill_rect(Rect2i(base_x + (row >> 1), row_y, 6 - row, 2), color)
		"spring":
			var squeeze := 4 if frame == 1 else 0
			image.fill_rect(Rect2i(x + 3, y + 6 + squeeze, w - 6, 3), color)
			for i: int in 3:
				image.fill_rect(Rect2i(x + 5, y + 10 + (squeeze >> 1) + i * 2, w - 10, 1), dark)
			image.fill_rect(Rect2i(x + 2, bottom - 3, w - 4, 3), dark)
		"flag":
			image.fill_rect(Rect2i(x + 3, y, 2, h), Color(0.85, 0.85, 0.85))
			var wave := frame % 2
			image.fill_rect(Rect2i(x + 5, y + 2 + wave, w - 8, 7), color)
		"pole":
			image.fill_rect(Rect2i(x + (w >> 1) - 1, y, 2, h), color)
		"cloud":
			_disc(image, Vector2(x + 6, y + 11), 5.0, color, color)
			_disc(image, Vector2(x + 11, y + 8), 6.0, color, color)
			_disc(image, Vector2(x + 13, y + 12), 4.5, color, color)
		"bush":
			_disc(image, Vector2(x + 6, y + 13), 5.0, color, dark)
			_disc(image, Vector2(x + 12, y + 12), 6.0, color, dark)
		"hill":
			_disc(image, Vector2(x + w * 0.5, bottom), s * 0.5, color, dark)
		_:
			_box(image, r, color, dark)


static func _box(image: Image, r: Rect2i, fill: Color, border: Color) -> void:
	image.fill_rect(r, border)
	if r.size.x > 2 and r.size.y > 2:
		image.fill_rect(r.grow(-1), fill)


static func _disc(image: Image, center: Vector2, radius: float, fill: Color, border: Color) -> void:
	var min_x := maxi(0, floori(center.x - radius))
	var max_x := mini(image.get_width() - 1, ceili(center.x + radius))
	var min_y := maxi(0, floori(center.y - radius))
	var max_y := mini(image.get_height() - 1, ceili(center.y + radius))
	for py: int in range(min_y, max_y + 1):
		for px: int in range(min_x, max_x + 1):
			var distance := Vector2(px + 0.5, py + 0.5).distance_to(center)
			if distance <= radius - 1.0:
				image.set_pixel(px, py, fill)
			elif distance <= radius:
				image.set_pixel(px, py, border)
