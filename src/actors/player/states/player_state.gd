class_name PlayerState
extends State
## Base for Pip's states: typed access to the Player plus shared grounded/airborne logic.

var player: Player:
	get:
		return actor as Player


## Shared ground behaviour (Idle and Run). Returns true if it changed state.
func ground_transitions() -> bool:
	if player.try_jump():
		request_transition(Player.STATE_JUMP)
		return true
	if not player.is_on_floor():
		request_transition(Player.STATE_FALL)
		return true
	return false


## Shared air control (Jump and Fall).
func air_move(delta: float) -> void:
	player.apply_horizontal(delta, player.get_input_x())
	player.apply_gravity(delta)


## Picks Idle or Run after landing / recovering.
func grounded_state() -> StringName:
	var moving := not is_zero_approx(player.get_input_x()) or absf(player.velocity.x) > 1.0
	return Player.STATE_RUN if moving else Player.STATE_IDLE
