class_name PowerSeed
extends Area2D
## Power Seed: rises out of a loot block, then slides along the ground (turning at walls)
## until Pip touches it. configure({"emerge": bool, "direction": -1/1}).
## Movement uses a child CharacterBody2D (world collision); the Area2D root follows it.

const SPEED: float = 50.0
const GRAVITY: float = 900.0
const MAX_FALL_SPEED: float = 330.0
const EMERGE_TIME: float = 0.5
const SIZE: float = 18.0
## Freed after falling this far below where it started (pits).
const FALL_LIMIT: float = 400.0

var direction: float = 1.0

var _params: Dictionary = {}
var _emerging: bool = false
var _collected: bool = false
var _start_y: float = 0.0
var _sprite: AnimatedSprite2D
var _mover: CharacterBody2D


## Level/block spawn protocol: called BEFORE _ready.
func configure(params: Dictionary) -> void:
	_params = params.duplicate(true)


func _ready() -> void:
	add_to_group(Groups.PICKUPS)
	collision_layer = Layers.PICKUPS
	collision_mask = Layers.PLAYER
	direction = -1.0 if JsonUtil.get_float(_params, "direction", direction) < 0.0 else 1.0
	ShapeUtil.add_rect_bottom(self, Vector2(14.0, 14.0))

	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.sprite_frames = ArtRegistry.build_sprite_frames({&"idle": &"power_seed"}, 6.0)
	_sprite.offset = Vector2(0.0, -SIZE * 0.5)
	add_child(_sprite)
	_sprite.play(&"idle")
	GlowHalo.attach(_sprite, GlowHalo.SEED, true, Vector2(0.0, -SIZE * 0.5))

	_mover = CharacterBody2D.new()
	_mover.name = "Mover"
	_mover.collision_layer = 0
	_mover.collision_mask = Layers.WORLD
	_mover.floor_snap_length = 4.0
	ShapeUtil.add_rect_bottom(_mover, Vector2(12.0, 14.0))
	add_child(_mover)

	body_entered.connect(_on_body_entered)
	_start_y = global_position.y
	if JsonUtil.get_bool(_params, "emerge", false):
		_emerge()


func _physics_process(delta: float) -> void:
	if _collected or _emerging:
		return
	var motion := _mover.velocity
	motion.x = direction * SPEED
	if not _mover.is_on_floor():
		motion.y = minf(motion.y + GRAVITY * delta, MAX_FALL_SPEED)
	_mover.velocity = motion
	_mover.move_and_slide()
	if _mover.is_on_wall():
		var normal_x := _mover.get_wall_normal().x
		if not is_zero_approx(normal_x):
			direction = signf(normal_x)
	var mover_position := _mover.global_position
	global_position = mover_position
	_mover.position = Vector2.ZERO
	if global_position.y > _start_y + FALL_LIMIT:
		queue_free()


## Rises SIZE px out of the block behind it, then starts sliding.
func _emerge() -> void:
	_emerging = true
	z_index = -1
	var tween := create_tween()
	(
		tween
		. tween_property(self, ^"position:y", -SIZE, EMERGE_TIME)
		. as_relative()
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_OUT)
	)
	tween.tween_callback(_finish_emerge)


func _finish_emerge() -> void:
	_emerging = false
	z_index = 0
	_start_y = global_position.y


func _on_body_entered(body: Node2D) -> void:
	if _collected or not ActorApi.is_player(body) or ActorApi.player_is_dead(body):
		return
	_collected = true
	set_deferred(&"monitoring", false)
	ActorApi.player_power_up(body)
	GameState.add_score(GameState.POINTS_POWER_SEED, global_position)
	FxBurst.power_up(get_parent(), global_position + Vector2(0.0, -SIZE * 0.5))
	queue_free()
