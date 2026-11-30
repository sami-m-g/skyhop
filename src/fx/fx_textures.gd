class_name FxTextures
extends RefCounted
## Particle-ready textures and materials for the fx_* sprite ids (assets/art/manifest/fx.json).
## Each fx id is a horizontal strip, so CPUParticles2D can animate it through a
## CanvasItemMaterial (particles_animation, h_frames = frame count). Without real art the
## placeholder's first frame is baked into a standalone ImageTexture (particles cannot use
## an AtlasTexture region).

static var _strips: Dictionary[StringName, Texture2D] = {}
static var _counts: Dictionary[StringName, int] = {}
static var _materials: Dictionary[String, CanvasItemMaterial] = {}


## The whole strip texture for a fx id (one cell per frame, left to right).
static func strip(id: StringName) -> Texture2D:
	if not _strips.has(id):
		_resolve(id)
	return _strips[id]


## Number of frames in strip(id) (1 for placeholders).
static func frame_count(id: StringName) -> int:
	if not _counts.has(id):
		_resolve(id)
	return _counts[id]


## Material that animates strip(id) on particles. additive = glow (BLEND_MODE_ADD).
static func particle_material(id: StringName, additive: bool = false) -> CanvasItemMaterial:
	var key := "%s|%s" % [id, additive]
	if _materials.has(key):
		return _materials[key]
	var mat := CanvasItemMaterial.new()
	var count := frame_count(id)
	mat.particles_animation = count > 1
	mat.particles_anim_h_frames = count
	mat.particles_anim_v_frames = 1
	mat.particles_anim_loop = ArtRegistry.get_animation_loop(id)
	if additive:
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_materials[key] = mat
	return mat


## Shared additive material for glow sprites.
static func additive_material() -> CanvasItemMaterial:
	var key := "additive"
	if not _materials.has(key):
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_materials[key] = mat
	return _materials[key]


## Forget cached textures (tests, or after ArtRegistry.clear()).
static func clear() -> void:
	_strips.clear()
	_counts.clear()
	_materials.clear()


static func _resolve(id: StringName) -> void:
	var frames := ArtRegistry.get_frames(id)
	var first := frames[0]
	var atlas := first as AtlasTexture
	if atlas != null and atlas.atlas != null:
		var sheet := atlas.atlas
		var cell := atlas.region.size
		var is_strip := (
			ArtRegistry.has_manifest_sprite(id)
			and is_equal_approx(cell.x * frames.size(), float(sheet.get_width()))
			and is_equal_approx(cell.y, float(sheet.get_height()))
		)
		if is_strip:
			_strips[id] = sheet
			_counts[id] = frames.size()
			return
		var image := first.get_image()
		if image != null:
			_strips[id] = ImageTexture.create_from_image(image)
			_counts[id] = 1
			return
	_strips[id] = first
	_counts[id] = 1
