class_name PlayerFallState
extends PlayerState
## Airborne and descending (or walked off a ledge). Coyote time and the jump buffer let a
## slightly late or early press still jump; otherwise a press spends the air (double) jump.


func enter(_msg: Dictionary) -> void:
	player.play_anim(&"fall")


func physics_update(delta: float) -> void:
	if player.try_jump() or player.try_air_jump():
		request_transition(Player.STATE_JUMP)
		return
	air_move(delta)
	if player.is_on_floor() and player.velocity.y >= 0.0:
		request_transition(grounded_state())
