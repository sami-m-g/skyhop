class_name PlayerIdleState
extends PlayerState
## Standing still on the ground.


func enter(_msg: Dictionary) -> void:
	player.play_anim(&"idle")


func physics_update(delta: float) -> void:
	player.apply_horizontal(delta, player.get_input_x())
	player.apply_gravity(delta)
	if ground_transitions():
		return
	if grounded_state() == Player.STATE_RUN:
		request_transition(Player.STATE_RUN)
