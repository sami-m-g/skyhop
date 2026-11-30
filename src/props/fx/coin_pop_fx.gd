class_name CoinPopFx
extends Node2D
## A Sun Coin that pops out of a loot block, spins up, falls back, sparkles and frees itself.
## Purely visual: the block calls GameState.collect_coin itself.

const RISE: float = 30.0
const UP_TIME: float = 0.22
const DOWN_TIME: float = 0.18


static func spawn(host: Node, world_position: Vector2) -> CoinPopFx:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var fx := CoinPopFx.new()
	host.add_child(fx)
	fx.global_position = world_position
	return fx


func _ready() -> void:
	z_index = 30
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = ArtRegistry.build_sprite_frames({&"spin": &"coin"}, 16.0)
	sprite.offset = Vector2(0.0, -ArtRegistry.TILE_SIZE * 0.5)
	add_child(sprite)
	sprite.play(&"spin")
	var tween := create_tween()
	(
		tween
		. tween_property(self, ^"position:y", -RISE, UP_TIME)
		. as_relative()
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)
	(
		tween
		. tween_property(self, ^"position:y", RISE * 0.5, DOWN_TIME)
		. as_relative()
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_IN)
	)
	tween.tween_callback(_finish)


func _finish() -> void:
	Sparkle.burst(get_parent(), global_position + Vector2(0.0, -9.0))
	queue_free()
