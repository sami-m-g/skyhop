class_name Sparkle
extends CPUParticles2D
## One-shot sparkle burst (coins, checkpoints, power-ups). Frees itself when finished.
## CPUParticles2D works on every renderer, including web/Compatibility.

const DEFAULT_COLOR: Color = Color(1.0, 0.92, 0.45, 1.0)


## Adds a burst at world_position under host (usually the level's entity container).
static func burst(
	host: Node, world_position: Vector2, tint: Color = DEFAULT_COLOR, count: int = 10
) -> Sparkle:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var sparkle := Sparkle.new()
	sparkle.amount = maxi(1, count)
	sparkle.color = tint
	host.add_child(sparkle)
	sparkle.global_position = world_position
	sparkle.restart()
	return sparkle


func _init() -> void:
	one_shot = true
	emitting = false
	explosiveness = 0.95
	lifetime = 0.45
	z_index = 40
	direction = Vector2.UP
	spread = 180.0
	gravity = Vector2(0.0, 160.0)
	initial_velocity_min = 30.0
	initial_velocity_max = 70.0
	# Textured fx_sparkle strip (twinkling star frames) at integer scale only.
	texture = FxTextures.strip(&"fx_sparkle")
	material = FxTextures.particle_material(&"fx_sparkle")
	anim_speed_min = 1.0
	anim_speed_max = 2.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	color_ramp = fade


func _ready() -> void:
	finished.connect(queue_free)
