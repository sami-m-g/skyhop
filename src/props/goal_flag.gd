class_name GoalFlag
extends Node2D
## Goal flag: a pole POLE_TILES tall above the origin. The first time Pip touches it:
## the timer stops, sfx "flag" plays, Pip is frozen (no control) and slides down the pole
## while the flag slides down too, then GameState.complete_level() runs once. That adds the
## time bonus (shown as a popup here) and emits Events.level_completed, which puts the
## Player into its Goal state and makes the Level show the results.

const TILE: float = 18.0
const POLE_TILES: int = 8
const SLIDE_SPEED: float = 150.0
const MIN_SLIDE_TIME: float = 0.2
const MAX_SLIDE_TIME: float = 1.1
const POLE_SIDE_OFFSET: float = 7.0
const PAUSE_AT_BOTTOM: float = 0.15

var triggered: bool = false

var _flag: AnimatedSprite2D
var _area: Area2D


func _ready() -> void:
	var pole_top := -TILE * POLE_TILES
	for i: int in POLE_TILES:
		var pole := Sprite2D.new()
		# The top segment carries the sun finial.
		var top := i == POLE_TILES - 1 and ArtRegistry.has_sprite(&"flag_pole_top")
		pole.texture = ArtRegistry.get_texture(&"flag_pole_top" if top else &"flag_pole")
		pole.position = Vector2(0.0, -TILE * 0.5 - TILE * i)
		add_child(pole)

	_flag = AnimatedSprite2D.new()
	_flag.name = "Flag"
	_flag.sprite_frames = ArtRegistry.build_sprite_frames({&"wave": &"flag"}, 8.0)
	_flag.position = Vector2(-TILE * 0.5, pole_top + TILE * 1.5)
	add_child(_flag)
	_flag.play(&"wave")

	_area = Area2D.new()
	_area.name = "Trigger"
	_area.collision_layer = 0
	_area.collision_mask = Layers.PLAYER
	_area.monitorable = false
	ShapeUtil.add_rect_bottom(_area, Vector2(6.0, TILE * POLE_TILES))
	add_child(_area)
	_area.body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if triggered or not ActorApi.is_player(body) or ActorApi.player_is_dead(body):
		return
	triggered = true
	# Defer: we are inside a physics callback and are about to change the player's mode.
	_start_finish.call_deferred(body)


func _start_finish(player: Node2D) -> void:
	GameState.stop_timer()
	AudioService.play_sfx(&"flag")
	if not is_instance_valid(player):
		_complete()
		return
	var drop := maxf(0.0, global_position.y - player.global_position.y)
	var duration := clampf(drop / SLIDE_SPEED, MIN_SLIDE_TIME, MAX_SLIDE_TIME)

	# Freeze Pip: no input, no physics, removed from collisions until the slide ends.
	var previous_mode := player.process_mode
	var body := player as CharacterBody2D
	if body != null:
		body.velocity = Vector2.ZERO
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var side := -1.0 if player.global_position.x < global_position.x else 1.0
	var slide_end := Vector2(global_position.x + side * POLE_SIDE_OFFSET, global_position.y)

	var tween := create_tween().set_parallel(true)
	(
		tween
		. tween_property(player, ^"global_position", slide_end, duration)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_IN)
	)
	(
		tween
		. tween_property(_flag, ^"position:y", -TILE * 0.5 - TILE, duration)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_IN)
	)
	tween.chain().tween_interval(PAUSE_AT_BOTTOM)
	tween.chain().tween_callback(_release_player.bind(player, previous_mode))


func _release_player(player: Node2D, previous_mode: ProcessMode) -> void:
	if is_instance_valid(player):
		player.process_mode = previous_mode
	_complete()


func _complete() -> void:
	var result := GameState.complete_level()
	if result != null and result.time_bonus > 0:
		ScorePopup.spawn(
			self,
			global_position + Vector2(0.0, -TILE * POLE_TILES - 4.0),
			"+%d TIME" % result.time_bonus
		)
