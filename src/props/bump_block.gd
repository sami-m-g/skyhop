class_name BumpBlock
extends StaticBody2D
## Shared code for blocks the player bumps from below (loot block, brick block).
## Origin is the bottom-center of the cell; the 18x18 body sits above it.
## Joins Groups.BUMPABLE and implements bump(by_player) (called via ActorApi.bump).

const SIZE: float = 18.0
const BUMP_HEIGHT: float = 5.0
const BUMP_UP_TIME: float = 0.07
const BUMP_DOWN_TIME: float = 0.1
## Enemies whose feet are within this many px of the block top get knocked out.
const ENEMY_KNOCK_TOLERANCE: float = 4.0

var sprite: AnimatedSprite2D
var collision: CollisionShape2D

var _params: Dictionary = {}
var _bump_tween: Tween


## Level spawn protocol: called BEFORE _ready. Subclasses read _params in _ready.
func configure(params: Dictionary) -> void:
	_params = params.duplicate(true)


func _ready() -> void:
	add_to_group(Groups.BUMPABLE)
	collision_layer = Layers.WORLD
	collision_mask = 0
	collision = ShapeUtil.add_rect_bottom(self, Vector2(SIZE, SIZE))
	sprite = AnimatedSprite2D.new()
	sprite.name = "Sprite"
	sprite.sprite_frames = ArtRegistry.build_sprite_frames(_animations())
	sprite.offset = Vector2(0.0, -SIZE * 0.5)
	add_child(sprite)
	sprite.play(&"idle")


## Called by the player (ActorApi.bump) when it hits the block from below.
func bump(_by_player: Node2D) -> void:
	pass


func _initial_sprite_id() -> StringName:
	return &"brick"


## Animation name -> sprite id for the block's AnimatedSprite2D. Must contain &"idle".
func _animations() -> Dictionary:
	return {&"idle": _initial_sprite_id()}


## Global position of the block's center.
func get_center() -> Vector2:
	return global_position + Vector2(0.0, -SIZE * 0.5)


## Global position of the middle of the block's top edge.
func get_top() -> Vector2:
	return global_position + Vector2(0.0, -SIZE)


func is_bumping() -> bool:
	return _bump_tween != null and _bump_tween.is_running()


## Pops the sprite up and back. on_finished runs when the sprite is back in place.
func play_bump_tween(on_finished: Callable = Callable()) -> void:
	if _bump_tween != null:
		_bump_tween.kill()
	sprite.position = Vector2.ZERO
	_bump_tween = create_tween()
	(
		_bump_tween
		. tween_property(sprite, ^"position:y", -BUMP_HEIGHT, BUMP_UP_TIME)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)
	(
		_bump_tween
		. tween_property(sprite, ^"position:y", 0.0, BUMP_DOWN_TIME)
		. set_trans(Tween.TRANS_BOUNCE)
		. set_ease(Tween.EASE_OUT)
	)
	if on_finished.is_valid():
		_bump_tween.tween_callback(on_finished)


## Knocks out every enemy standing on top of this block (classic bump-from-below kill).
func knock_enemies_on_top() -> void:
	var top := get_top()
	var half_reach := SIZE * 0.5 + 6.0
	for node: Node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var enemy := node as Node2D
		if enemy == null or ActorApi.enemy_is_defeated(enemy):
			continue
		var offset := enemy.global_position - top
		if absf(offset.x) <= half_reach and absf(offset.y) <= ENEMY_KNOCK_TOLERANCE:
			var knock := 1.0 if offset.x >= 0.0 else -1.0
			ActorApi.enemy_kill_by_projectile(enemy, knock)


## Bump effects shared by every block: tween, sfx, event, enemies on top.
func do_basic_bump(on_finished: Callable = Callable()) -> void:
	play_bump_tween(on_finished)
	AudioService.play_sfx(&"bump")
	Events.block_bumped.emit(get_center())
	knock_enemies_on_top()
