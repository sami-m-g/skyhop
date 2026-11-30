class_name SunCoin
extends Area2D
## Sun Coin: bobs and spins in place. Touching it collects it (GameState.collect_coin, which
## emits Events.coin_collected; AudioService plays the sound), with a pop tween and sparkle.

const SIZE: float = 18.0
const BOB_HEIGHT: float = 2.0
const BOB_TIME: float = 0.6
const POP_TIME: float = 0.18

var _sprite: AnimatedSprite2D
var _halo: GlowHalo
var _bob_tween: Tween
var _collected: bool = false


func _ready() -> void:
	add_to_group(Groups.PICKUPS)
	collision_layer = Layers.PICKUPS
	collision_mask = Layers.PLAYER
	ShapeUtil.add_circle(self, 6.0, Vector2(0.0, -SIZE * 0.5))

	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.sprite_frames = ArtRegistry.build_sprite_frames({&"spin": &"coin"}, 6.0)
	_sprite.offset = Vector2(0.0, -SIZE * 0.5)
	add_child(_sprite)
	_sprite.play(&"spin")
	# Start each coin on a different frame so rows of coins never turn edge-on together.
	var frame_count := _sprite.sprite_frames.get_frame_count(&"spin")
	if frame_count > 1:
		var cell := Vector2i((global_position / SIZE).floor())
		_sprite.frame = posmod(cell.x * 3 + cell.y * 5, frame_count)
	_halo = GlowHalo.attach(self, GlowHalo.COIN, false, Vector2(0.0, -SIZE * 0.5))

	body_entered.connect(_on_body_entered)
	# Offset the bob phase by x so rows of coins ripple instead of moving in lockstep.
	var phase := fposmod(global_position.x / (SIZE * 4.0), 1.0) * BOB_TIME * 2.0
	get_tree().create_timer(phase, false).timeout.connect(_start_bob)


func _start_bob() -> void:
	if _collected or not is_inside_tree():
		return
	_bob_tween = create_tween().set_loops()
	(
		_bob_tween
		. tween_property(_sprite, ^"position:y", -BOB_HEIGHT, BOB_TIME)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN_OUT)
	)
	(
		_bob_tween
		. tween_property(_sprite, ^"position:y", 0.0, BOB_TIME)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN_OUT)
	)


func _on_body_entered(body: Node2D) -> void:
	if _collected or not ActorApi.is_player(body) or ActorApi.player_is_dead(body):
		return
	_collected = true
	set_deferred(&"monitoring", false)
	var center := global_position + Vector2(0.0, -SIZE * 0.5)
	GameState.collect_coin(center)
	FxBurst.coin(get_parent(), center)
	if _halo != null:
		_halo.hide()
	if _bob_tween != null:
		_bob_tween.kill()
	var pop := create_tween().set_parallel(true)
	(
		pop
		. tween_property(_sprite, ^"position:y", -10.0, POP_TIME)
		. as_relative()
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)
	pop.tween_property(_sprite, ^"scale", Vector2(1.6, 1.6), POP_TIME)
	pop.tween_property(_sprite, ^"modulate:a", 0.0, POP_TIME)
	pop.chain().tween_callback(queue_free)
