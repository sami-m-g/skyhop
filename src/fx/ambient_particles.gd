class_name AmbientParticles
extends Node2D
## Theme ambience drawn over the playfield: drifting pollen in the meadow, blinking
## fireflies at dusk. The emitter box follows the active Camera2D, while the particles
## themselves live in world space, so they parallax naturally as Pip runs.
##
## Usage (the level adds it once, after the camera exists):
##   add_child(AmbientParticles.create(data.theme))      # "grass"/"meadow" or "sky"/"dusk"
## Settings.reduce_flash stops the firefly blink (steady glow); high_contrast thins the
## ambience so it never competes with gameplay.

## Behind tiles, props and actors (so ambience never floats inside the ground), in front
## of the parallax backdrop.
const Z: int = -2
## Extra emission margin around the view, so particles drift in from off screen.
const MARGIN: Vector2 = Vector2(48.0, 32.0)
const VIEW_SIZE: Vector2 = Vector2(384.0, 216.0)

var theme: StringName = &"meadow"

var _emitters: Array[CPUParticles2D] = []


## A ready-to-add ambience node for a level theme ("grass"/"sky" aliases are accepted).
static func create(level_theme: StringName) -> AmbientParticles:
	var node := AmbientParticles.new()
	node.name = "AmbientParticles"
	node.theme = level_theme
	return node


func _ready() -> void:
	z_index = Z
	_build()
	Events.settings_changed.connect(_on_settings_changed)
	_follow_camera()


func _process(_delta: float) -> void:
	_follow_camera()


func get_emitters() -> Array[CPUParticles2D]:
	return _emitters


func _build() -> void:
	for emitter: CPUParticles2D in _emitters:
		emitter.queue_free()
	_emitters.clear()
	if ArtRegistry.resolve_theme(theme) == &"dusk":
		_emitters.append(_make_fireflies())
		_emitters.append(_make_motes(Color(0.85, 0.7, 1.0, 0.5), 10))
	else:
		_emitters.append(_make_pollen())
		_emitters.append(_make_motes(Color(1.0, 1.0, 0.85, 0.55), 14))
	for emitter: CPUParticles2D in _emitters:
		add_child(emitter)
	_apply_settings()


func _base(id: StringName, count: int, life: float, additive: bool) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	emitter.texture = FxTextures.strip(id)
	emitter.material = FxTextures.particle_material(id, additive)
	emitter.amount = count
	emitter.lifetime = life
	emitter.preprocess = life
	emitter.local_coords = false
	emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	emitter.emission_rect_extents = VIEW_SIZE * 0.5 + MARGIN
	emitter.gravity = Vector2.ZERO
	emitter.randomness = 1.0
	emitter.set_meta(&"base_amount", count)
	return emitter


func _make_pollen() -> CPUParticles2D:
	var pollen := _base(&"fx_pollen", 22, 9.0, false)
	pollen.direction = Vector2(1.0, -0.25)
	pollen.spread = 35.0
	pollen.initial_velocity_min = 4.0
	pollen.initial_velocity_max = 11.0
	pollen.gravity = Vector2(0.0, 1.5)
	pollen.orbit_velocity_min = -0.02
	pollen.orbit_velocity_max = 0.02
	pollen.anim_speed_min = 4.0
	pollen.anim_speed_max = 9.0
	pollen.color_ramp = _in_out_ramp(Color(1.0, 0.97, 0.8, 0.9))
	return pollen


func _make_fireflies() -> CPUParticles2D:
	var flies := _base(&"fx_firefly", 24, 7.0, true)
	flies.direction = Vector2(0.3, -1.0)
	flies.spread = 180.0
	flies.initial_velocity_min = 3.0
	flies.initial_velocity_max = 9.0
	flies.tangential_accel_min = -4.0
	flies.tangential_accel_max = 4.0
	flies.anim_speed_min = 4.0
	flies.anim_speed_max = 10.0
	flies.anim_offset_max = 1.0
	flies.color_ramp = _in_out_ramp(Color(0.85, 1.0, 0.55, 1.0))
	flies.hue_variation_min = -0.03
	flies.hue_variation_max = 0.05
	return flies


## Tiny single-pixel motes (dust in sun beams) for depth.
func _make_motes(tint: Color, count: int) -> CPUParticles2D:
	var motes := _base(&"fx_pollen", count, 6.0, false)
	motes.direction = Vector2(-1.0, 0.2)
	motes.spread = 60.0
	motes.initial_velocity_min = 2.0
	motes.initial_velocity_max = 6.0
	motes.anim_speed_max = 0.0
	motes.anim_offset_min = 0.99
	motes.anim_offset_max = 0.99
	motes.color_ramp = _in_out_ramp(tint)
	return motes


func _follow_camera() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var camera := viewport.get_camera_2d()
	if camera != null:
		global_position = camera.get_screen_center_position()
	else:
		global_position = VIEW_SIZE * 0.5


func _apply_settings() -> void:
	var thin := Settings.high_contrast
	for emitter: CPUParticles2D in _emitters:
		var base: int = emitter.get_meta(&"base_amount", emitter.amount)
		emitter.amount = maxi(2, floori(base / 3.0)) if thin else base
		if Settings.reduce_flash and emitter.texture == FxTextures.strip(&"fx_firefly"):
			emitter.anim_speed_min = 0.0
			emitter.anim_speed_max = 0.0


func _on_settings_changed(key: StringName) -> void:
	if key in [&"high_contrast", &"reduce_flash", Settings.KEY_ALL]:
		_build()


static func _in_out_ramp(tint: Color) -> Gradient:
	var ramp := Gradient.new()
	ramp.set_color(0, Color(tint, 0.0))
	ramp.set_color(1, Color(tint, 0.0))
	ramp.add_point(0.2, tint)
	ramp.add_point(0.8, tint)
	return ramp
