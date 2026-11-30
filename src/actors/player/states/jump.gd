class_name PlayerJumpState
extends PlayerState
## Rising. The jump itself is started by Player.start_jump() or Player.bounce() before the
## transition; this state handles jump cut, apex hang (via gravity) and air control.


func enter(_msg: Dictionary) -> void:
	player.play_anim(&"jump")
	# Pip is already airborne here: skip the take-off squash and start on the stretched rise.
	if player.sprite != null and player.sprite.sprite_frames != null:
		var count := player.sprite.sprite_frames.get_frame_count(player.sprite.animation)
		if count > 1:
			player.sprite.frame = 1


func physics_update(delta: float) -> void:
	player.update_jump_cut()
	player.try_air_jump()
	air_move(delta)
	if player.velocity.y >= 0.0:
		request_transition(Player.STATE_FALL)
