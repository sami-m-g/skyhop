class_name PlayerHurtState
extends PlayerState
## Brief knock-back after losing the Power Seed. Input is ignored until it ends.

const DURATION: float = 0.3
const KNOCKBACK: Vector2 = Vector2(90.0, -140.0)

var _time_left: float = 0.0


func enter(msg: Dictionary) -> void:
	_time_left = DURATION
	player.play_anim(&"hurt")
	var away := -player.facing
	var source_value: Variant = msg.get("source", null)
	if is_instance_valid(source_value) and source_value is Node2D:
		var source: Node2D = source_value
		away = 1.0 if player.global_position.x >= source.global_position.x else -1.0
	player.velocity = Vector2(away * KNOCKBACK.x, KNOCKBACK.y)
	player.jump_active = false


func physics_update(delta: float) -> void:
	_time_left -= delta
	player.velocity.x = move_toward(player.velocity.x, 0.0, player.stats.friction * delta)
	player.apply_gravity(delta)
	if _time_left > 0.0:
		return
	if player.is_on_floor():
		request_transition(grounded_state())
	else:
		request_transition(Player.STATE_FALL)
