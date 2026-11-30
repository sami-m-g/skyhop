class_name PlayerGoalState
extends PlayerState
## Level complete: no input. Pip walks right for a moment, then hops in celebration.

const WALK_TIME: float = 1.2
const HOP_SPEED: float = 160.0

var _time: float = 0.0


func enter(_msg: Dictionary) -> void:
	_time = 0.0
	player.input_enabled = false
	player.jump_active = false
	player.facing = 1.0
	player.play_anim(&"run")


func physics_update(delta: float) -> void:
	_time += delta
	var walking := _time < WALK_TIME
	var target_speed := player.stats.max_walk_speed * 0.6 if walking else 0.0
	player.velocity.x = move_toward(
		player.velocity.x, target_speed, player.stats.acceleration * delta
	)
	player.apply_gravity(delta)
	if not player.is_on_floor():
		player.play_anim(&"jump" if player.velocity.y < 0.0 else &"fall")
		return
	if walking:
		player.play_anim(&"run")
	elif player.velocity.y >= 0.0 and fmod(_time - WALK_TIME, 0.8) < delta:
		player.velocity.y = -HOP_SPEED
		player.squash.jump()
	else:
		player.play_anim(&"idle")
