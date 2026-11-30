class_name Bumbler
extends EnemyBase
## Bumbler: a slow walker that patrols, turns at walls and (by default) at ledges.
## Stomp: squash, score, free after 0.5 s. Projectile / shell / block bump: flip and fall.

const ENEMY_KIND: StringName = &"bumbler"
const SQUASH_FREE_DELAY: float = 0.5


func _init() -> void:
	turn_at_ledges = true


func get_kind() -> StringName:
	return ENEMY_KIND


func stomp(by: Node2D = null) -> void:
	if is_defeated():
		return
	mode = Mode.SQUASHED
	velocity = Vector2.ZERO
	_disable_interaction()
	_disable_body()
	sprite.play(&"squashed")
	_squash(Vector2(1.35, 0.55), 0.18)
	_reward_stomp(by, GameState.POINTS_STOMP)
	ScorePopup.spawn_points(self, global_position, GameState.POINTS_STOMP)
	get_tree().create_timer(SQUASH_FREE_DELAY, false).timeout.connect(queue_free)


func _build_animations() -> Dictionary:
	return {
		&"walk": &"bumbler_walk",
		&"squashed": &"bumbler_squashed",
		&"defeated": &"bumbler_defeated",
	}
