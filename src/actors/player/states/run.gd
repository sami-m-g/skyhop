class_name PlayerRunState
extends PlayerState
## Walking / running on the ground, including the skid turn.

var _skidding: bool = false


func enter(_msg: Dictionary) -> void:
	_skidding = false
	player.play_anim(&"run")


func physics_update(delta: float) -> void:
	var skidding := player.apply_horizontal(delta, player.get_input_x())
	if skidding and not _skidding:
		player.on_skid_started()
	_skidding = skidding
	player.apply_gravity(delta)
	if ground_transitions():
		return
	if grounded_state() == Player.STATE_IDLE:
		request_transition(Player.STATE_IDLE)
		return
	player.play_anim(&"skid" if skidding else &"run")
	var top := player.stats.max_run_speed
	player.sprite.speed_scale = clampf(absf(player.velocity.x) / top * 1.6, 0.5, 1.6)


func exit() -> void:
	player.sprite.speed_scale = 1.0
