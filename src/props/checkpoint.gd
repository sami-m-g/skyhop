class_name Checkpoint
extends Area2D
## Checkpoint: when Pip passes, its flag pops up (tween + sparkle) and
## GameState.set_checkpoint(global_position) stores the respawn point (feet position).
## Starts already active when GameState holds a checkpoint at this position (after respawn).

const SIZE: float = 18.0
const MATCH_DISTANCE: float = 1.0

var active: bool = false

var _sprite: AnimatedSprite2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	ShapeUtil.add_rect_bottom(self, Vector2(16.0, SIZE * 2.0))

	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.sprite_frames = ArtRegistry.build_sprite_frames(
		{&"lowered": &"checkpoint", &"raise": &"checkpoint_raise", &"wave": &"checkpoint_active"}
	)
	_sprite.offset = Vector2(0.0, -SIZE * 0.5)
	add_child(_sprite)
	_sprite.play(&"lowered")

	body_entered.connect(_on_body_entered)
	if (
		GameState.has_checkpoint
		and GameState.checkpoint_position.distance_to(global_position) <= MATCH_DISTANCE
	):
		_set_active(false)


func _on_body_entered(body: Node2D) -> void:
	if active or not ActorApi.is_player(body) or ActorApi.player_is_dead(body):
		return
	GameState.set_checkpoint(global_position)
	_set_active(true)


func _set_active(animate: bool) -> void:
	active = true
	if not animate:
		_sprite.play(&"wave")
		return
	# Flag raise: the drawn raise frames, then the looping wave.
	_sprite.play(&"raise")
	_sprite.animation_finished.connect(_sprite.play.bind(&"wave"), CONNECT_ONE_SHOT)
	Sparkle.burst(
		get_parent(), global_position + Vector2(0.0, -SIZE), Color(0.55, 0.95, 1.0, 1.0), 12
	)
