class_name Spring
extends Area2D
## Spring: when Pip lands on it (falling, feet above its top), it compresses and launches
## Pip with ActorApi.player_bounce (420 px/s, 480 if jump is held), sfx "spring".

const SIZE: float = 18.0
const TOP_HEIGHT: float = 10.0
const LAND_TOLERANCE: float = 8.0
const BOUNCE_SPEED: float = 420.0
const BOUNCE_SPEED_HELD: float = 480.0
const COOLDOWN: float = 0.2
const COMPRESS_TIME: float = 0.08
const RELEASE_TIME: float = 0.35

var _sprite: Sprite2D
var _frames: Array[Texture2D] = []
var _cooldown: float = 0.0
var _tween: Tween


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false
	ShapeUtil.add_rect_bottom(self, Vector2(14.0, TOP_HEIGHT + 2.0))

	_frames = ArtRegistry.get_frames(&"spring")
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture = _frames[0]
	_sprite.offset = Vector2(0.0, -SIZE * 0.5)
	add_child(_sprite)

	body_entered.connect(_try_launch)


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
		return
	# Also catch a body that entered while rising and is now falling onto the spring.
	for body: Node2D in get_overlapping_bodies():
		_try_launch(body)


func _try_launch(body: Node2D) -> void:
	if _cooldown > 0.0 or not ActorApi.is_player(body) or ActorApi.player_is_dead(body):
		return
	var character := body as CharacterBody2D
	if character == null:
		return
	var top_y := global_position.y - TOP_HEIGHT
	if not StompDetector.is_stomp(
		character.velocity, character.global_position.y, top_y, LAND_TOLERANCE
	):
		return
	_cooldown = COOLDOWN
	var held := _is_jump_held(body)
	ActorApi.player_bounce(body, BOUNCE_SPEED_HELD if held else BOUNCE_SPEED)
	AudioService.play_sfx(&"spring")
	_animate()


## Honors Settings.jump_toggle_mode through the player's own is_jump_held().
func _is_jump_held(body: Node2D) -> bool:
	if body.has_method(&"is_jump_held"):
		return ActorApi.invoke(body, &"is_jump_held") == true
	return Input.is_action_pressed(InputActions.JUMP)


## Plays spring_compress (rest -> compressed -> extended), then settles back to rest.
## Uses the drawn frames instead of scaling the sprite (no mixels).
func _animate() -> void:
	var compress := ArtRegistry.get_frames(&"spring_compress")
	if compress.size() < 3:
		compress = [_frames[mini(1, _frames.size() - 1)], _frames[0], _frames[0]]
	if _tween != null:
		_tween.kill()
	_sprite.texture = compress[1]
	_tween = create_tween()
	_tween.tween_interval(COMPRESS_TIME)
	_tween.tween_callback(func() -> void: _sprite.texture = compress[2])
	_tween.tween_interval(RELEASE_TIME * 0.5)
	_tween.tween_callback(func() -> void: _sprite.texture = compress[0])
