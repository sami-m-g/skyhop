class_name FxBurst
extends CPUParticles2D
## One-shot pixel-art particle bursts built from the fx_* strips (CPUParticles2D, so they
## run on the Compatibility renderer and the web export). Each burst frees itself.
##
## Typical calls (host = the level's entity container, position in world space):
##   FxBurst.land(host, feet)          dust puff + flat landing ring
##   FxBurst.stomp(host, pos)          impact star + sparkles + dust
##   FxBurst.coin(host, pos)           gold sparkle burst + glow puff
##   FxBurst.power_up(host, pos)       leaf burst + sparkles + glow puff
##   FxBurst.brick(host, center)       terracotta chunks + dust
##   FxBurst.trail(shell_node)         continuous spark trail; toggle `emitting`
## Settings.reduce_flash dims the bright effects (impact, sparkles, glows) and thins them.

enum Kind { DUST, LAND_RING, IMPACT, SPARKLE, COIN_SPARKLE, LEAF_BURST, BRICK_DEBRIS, GLOW_PUFF }

const Z_FRONT: int = 40
const GOLD: Color = Color(1.0, 0.93, 0.62, 1.0)
const LEAF_TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(0.85, 1.0, 0.75), Color(1.0, 0.95, 0.6)
]


## Adds one burst of `kind` at world_position under host. Returns null if host is unusable.
static func spawn(
	host: Node,
	world_position: Vector2,
	kind: Kind,
	tint: Color = Color.WHITE,
	toward: Vector2 = Vector2.UP,
	amount_scale: float = 1.0
) -> FxBurst:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var burst := FxBurst.new()
	burst.configure(kind, tint, toward)
	burst.amount = maxi(1, roundi(burst.amount * amount_scale))
	host.add_child(burst)
	burst.global_position = world_position
	burst.restart()
	return burst


static func land(host: Node, feet: Vector2, strength: float = 1.0) -> void:
	spawn(host, feet + Vector2(0.0, -1.0), Kind.LAND_RING)
	spawn(host, feet + Vector2(0.0, -3.0), Kind.DUST, Color.WHITE, Vector2.UP, strength)


static func stomp(host: Node, world_position: Vector2) -> void:
	spawn(host, world_position, Kind.IMPACT)
	spawn(host, world_position, Kind.SPARKLE, Color(1.0, 1.0, 0.9))
	spawn(host, world_position + Vector2(0.0, 6.0), Kind.DUST)


static func coin(host: Node, world_position: Vector2) -> void:
	spawn(host, world_position, Kind.COIN_SPARKLE, GOLD)
	spawn(host, world_position, Kind.GLOW_PUFF, Color(1.0, 0.8, 0.3, 0.8))


static func power_up(host: Node, world_position: Vector2) -> void:
	spawn(host, world_position, Kind.LEAF_BURST)
	spawn(host, world_position, Kind.SPARKLE, Color(0.95, 1.0, 0.7))
	spawn(host, world_position, Kind.GLOW_PUFF, Color(0.85, 1.0, 0.55, 0.8))


static func brick(host: Node, center: Vector2) -> void:
	spawn(host, center, Kind.BRICK_DEBRIS)
	spawn(host, center, Kind.DUST, Color(1.0, 0.85, 0.75))


## A continuous spark trail parented to `node` (e.g. a spinning shell). The trail stays
## in world space; set `emitting` to start/stop it. Returns the emitter.
static func trail(node: Node2D, offset: Vector2 = Vector2(0.0, -3.0)) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	emitter.name = "SparkTrail"
	emitter.position = offset
	emitter.local_coords = false
	emitter.amount = 10
	emitter.lifetime = 0.3
	emitter.texture = FxTextures.strip(&"fx_spark")
	emitter.material = FxTextures.particle_material(&"fx_spark")
	emitter.anim_speed_min = 1.0
	emitter.anim_speed_max = 1.0
	emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	emitter.emission_rect_extents = Vector2(5.0, 2.0)
	emitter.direction = Vector2.UP
	emitter.spread = 60.0
	emitter.gravity = Vector2(0.0, 300.0)
	emitter.initial_velocity_min = 20.0
	emitter.initial_velocity_max = 55.0
	emitter.z_index = 1
	if Settings.reduce_flash:
		emitter.amount = 5
		emitter.modulate = Color(1.0, 1.0, 1.0, 0.7)
	node.add_child(emitter)
	return emitter


func _ready() -> void:
	finished.connect(queue_free)


## Sets every particle parameter for kind (called by spawn before entering the tree).
func configure(kind: Kind, tint: Color = Color.WHITE, toward: Vector2 = Vector2.UP) -> void:
	one_shot = true
	emitting = false
	local_coords = false
	explosiveness = 1.0
	z_index = Z_FRONT
	gravity = Vector2.ZERO
	color = tint
	direction = toward
	var dim := Settings.reduce_flash
	match kind:
		Kind.DUST:
			_use(&"fx_dust")
			amount = 6
			lifetime = 0.45
			z_index = 1
			gravity = Vector2(0.0, -14.0)
			spread = 95.0
			initial_velocity_min = 22.0
			initial_velocity_max = 48.0
			damping_min = 70.0
			damping_max = 110.0
			emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			emission_rect_extents = Vector2(5.0, 1.0)
		Kind.LAND_RING:
			_use(&"fx_ring")
			amount = 1
			lifetime = 0.25
			z_index = 1
			initial_velocity_max = 0.0
		Kind.IMPACT:
			_use(&"fx_impact")
			amount = 1
			lifetime = 0.2
			initial_velocity_max = 0.0
		Kind.SPARKLE:
			_sparkle_like(10, 0.45, 40.0, 80.0)
		Kind.COIN_SPARKLE:
			_sparkle_like(8, 0.5, 25.0, 60.0)
			gravity = Vector2(0.0, 40.0)
			emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			emission_sphere_radius = 4.0
		Kind.LEAF_BURST:
			_use(&"fx_leaf")
			amount = 14
			lifetime = 1.0
			spread = 180.0
			gravity = Vector2(0.0, 70.0)
			initial_velocity_min = 45.0
			initial_velocity_max = 95.0
			damping_min = 40.0
			damping_max = 70.0
			anim_speed_min = 1.5
			anim_speed_max = 4.0
			anim_offset_max = 1.0
			color_initial_ramp = _palette_ramp(LEAF_TINTS)
		Kind.BRICK_DEBRIS:
			_use(&"fx_chunk")
			amount = 7
			lifetime = 0.9
			spread = 55.0
			gravity = Vector2(0.0, 760.0)
			initial_velocity_min = 120.0
			initial_velocity_max = 220.0
			anim_speed_max = 0.0
			anim_offset_max = 1.0
			emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			emission_rect_extents = Vector2(6.0, 6.0)
		Kind.GLOW_PUFF:
			_use(&"fx_glow_small", true)
			amount = 1
			lifetime = 0.35
			initial_velocity_max = 0.0
			scale_amount_min = 1.0
			scale_amount_max = 1.0
			scale_amount_curve = _grow_curve(1.0, 2.0)
	color_ramp = _fade_ramp(kind == Kind.DUST or kind == Kind.BRICK_DEBRIS)
	if dim and kind in [Kind.IMPACT, Kind.SPARKLE, Kind.COIN_SPARKLE, Kind.GLOW_PUFF]:
		amount = ceili(amount * 0.5)
		modulate = Color(1.0, 1.0, 1.0, 0.55)


func _use(id: StringName, additive: bool = false) -> void:
	texture = FxTextures.strip(id)
	material = FxTextures.particle_material(id, additive)
	# anim_speed 1 = the strip plays exactly once over a particle's lifetime
	anim_speed_min = 1.0
	anim_speed_max = 1.0


func _sparkle_like(count: int, life: float, v_min: float, v_max: float) -> void:
	_use(&"fx_sparkle")
	amount = count
	lifetime = life
	spread = 180.0
	gravity = Vector2(0.0, 120.0)
	initial_velocity_min = v_min
	initial_velocity_max = v_max
	damping_min = 30.0
	damping_max = 60.0
	anim_speed_min = 1.0
	anim_speed_max = 2.0


## Full color for most of the life, then a quick fade (lingering = fade starts later).
static func _fade_ramp(lingering: bool) -> Gradient:
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	ramp.add_point(0.75 if lingering else 0.6, Color.WHITE)
	return ramp


static func _palette_ramp(colors: Array[Color]) -> Gradient:
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.set_color(0, colors[0])
	ramp.set_color(1, colors[colors.size() - 1])
	for i: int in range(1, colors.size() - 1):
		ramp.add_point(float(i) / colors.size(), colors[i])
	return ramp


static func _grow_curve(from: float, to: float) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(from, to)
	curve.add_point(Vector2(0.0, from))
	curve.add_point(Vector2(1.0, to))
	return curve
