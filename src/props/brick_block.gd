class_name BrickBlock
extends BumpBlock
## Brick block: bumps when Pip is small, breaks into 4 debris pieces when Pip is powered.
## Either way it knocks out enemies standing on top.

const BREAK_SHAKE: float = 0.2

var _broken: bool = false


func bump(_by_player: Node2D) -> void:
	if _broken:
		return
	if GameState.is_powered():
		_break()
	elif not is_bumping():
		do_basic_bump()


func _initial_sprite_id() -> StringName:
	return &"brick"


func _break() -> void:
	_broken = true
	knock_enemies_on_top()
	Events.block_bumped.emit(get_center())
	collision.set_deferred(&"disabled", true)
	BrickDebris.burst(get_parent(), get_center())
	FxBurst.brick(get_parent(), get_center())
	AudioService.play_sfx(&"brick_break")
	GameState.add_score(GameState.POINTS_BRICK, get_center())
	Events.screenshake_requested.emit(BREAK_SHAKE)
	queue_free()
