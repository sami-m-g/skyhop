class_name DustPuff
extends CPUParticles2D
## One-shot dust burst (jump, land, skid) using the fx_dust strip (puffs that grow and
## break up). LAND also drops a flat landing ring (FxBurst.Kind.LAND_RING). Built in
## code; frees itself when done.
## Usage: DustPuff.spawn(get_parent(), global_position, DustPuff.Kind.LAND)

enum Kind { JUMP, LAND, SKID }

const COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)


## Adds a puff to parent at world_position. facing (-1/1) throws SKID dust backwards.
static func spawn(
	parent: Node, world_position: Vector2, kind: Kind = Kind.LAND, facing: float = 0.0
) -> DustPuff:
	if parent == null or not parent.is_inside_tree():
		return null
	var puff := DustPuff.new()
	puff.configure(kind, facing)
	parent.add_child(puff)
	puff.global_position = world_position + Vector2(0.0, -2.0)
	puff.emitting = true
	if kind == Kind.LAND:
		FxBurst.spawn(parent, world_position + Vector2(0.0, -1.0), FxBurst.Kind.LAND_RING)
	return puff


func _ready() -> void:
	finished.connect(queue_free)


func configure(kind: Kind, facing: float = 0.0) -> void:
	one_shot = true
	explosiveness = 0.9
	local_coords = false
	z_index = 1
	lifetime = 0.4
	gravity = Vector2(0.0, -14.0)
	texture = FxTextures.strip(&"fx_dust")
	material = FxTextures.particle_material(&"fx_dust")
	anim_speed_min = 1.0
	anim_speed_max = 1.0
	color = COLOR
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	ramp.add_point(0.7, Color.WHITE)
	color_ramp = ramp
	emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	emission_rect_extents = Vector2(4.0, 1.0)
	damping_min = 60.0
	damping_max = 100.0
	match kind:
		Kind.JUMP:
			amount = 4
			direction = Vector2(0.0, -1.0)
			spread = 70.0
			initial_velocity_min = 15.0
			initial_velocity_max = 35.0
		Kind.LAND:
			amount = 6
			direction = Vector2(0.0, -1.0)
			spread = 95.0
			initial_velocity_min = 25.0
			initial_velocity_max = 50.0
		Kind.SKID:
			amount = 3
			lifetime = 0.3
			direction = Vector2(-signf(facing), -1.0)
			spread = 35.0
			initial_velocity_min = 20.0
			initial_velocity_max = 40.0
