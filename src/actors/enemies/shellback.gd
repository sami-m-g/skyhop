class_name Shellback
extends EnemyBase
## Shellback: walks like a Bumbler (no ledge turning by default). Stomped -> resting shell.
## A resting shell is kicked by touching it (away from the player) or by stomping it (in the
## player's facing direction). A moving shell slides fast, bounces off walls, kills other
## enemies through their Hurtboxes and hurts the player once its kick grace has expired.
## A resting shell wakes up again after a while.

const ENEMY_KIND: StringName = &"shellback"
const SHELL_SPEED: float = 200.0
const SHELL_FRICTION: float = 600.0
## The moving shell's hitbox stays off this long after a kick (protects the kicker).
const KICK_GRACE: float = 0.2
## After becoming a resting shell, touches are ignored this long (stomp bounce overlap).
const REST_GRACE: float = 0.25
const WAKE_TIME: float = 7.0
const WAKE_WARNING: float = 1.5
const KICK_HIT_STOP: float = 0.03
const KICK_SHAKE: float = 0.1
const WALL_SHAKE: float = 0.05

var _touch_area: Area2D
var _kick_grace: float = 0.0
var _rest_grace: float = 0.0
var _rest_time: float = 0.0
var _trail: CPUParticles2D


func get_kind() -> StringName:
	return ENEMY_KIND


func stomp(by: Node2D = null) -> void:
	match mode:
		Mode.WALK:
			_enter_shell()
			_reward_stomp(by, GameState.POINTS_STOMP)
			ScorePopup.spawn_points(self, global_position, GameState.POINTS_STOMP)
		Mode.SHELL:
			kick(_kick_direction_from_stomp(by))
			ActorApi.player_bounce(by)
		Mode.SHELL_MOVING:
			_enter_shell()
			_reward_stomp(by, 0)
		_:
			pass


## Sends a resting shell sliding. direction: -1.0 / 1.0.
func kick(kick_direction: float) -> void:
	if mode != Mode.SHELL:
		return
	mode = Mode.SHELL_MOVING
	direction = -1.0 if kick_direction < 0.0 else 1.0
	velocity.x = direction * SHELL_SPEED
	remove_from_group(Groups.KICKABLE)
	add_to_group(Groups.PROJECTILES)
	body_hitbox.set_deferred(&"collision_layer", Layers.HAZARDS | Layers.PROJECTILES)
	body_hitbox.active = false
	_kick_grace = KICK_GRACE
	# A moving shell passes through enemy bodies; its hitbox does the killing.
	set_deferred(&"collision_mask", Layers.WORLD)
	sprite.position = Vector2.ZERO
	sprite.speed_scale = 1.0
	sprite.play(&"spin")
	_set_trail(true)
	_update_facing()
	_squash(Vector2(0.8, 1.2), 0.12)
	AudioService.play_sfx(&"kick")
	Events.hit_stop_requested.emit(KICK_HIT_STOP)
	Events.screenshake_requested.emit(KICK_SHAKE)


func _build_animations() -> Dictionary:
	return {
		&"walk": &"shellback_walk",
		&"shell": &"shellback_shell",
		&"spin": &"shellback_spin",
		&"peek": &"shellback_peek",
		&"wobble": &"shellback_wobble",
		&"defeated": &"shellback_defeated",
	}


func _build() -> void:
	super._build()
	_touch_area = Area2D.new()
	_touch_area.name = "TouchArea"
	_touch_area.collision_layer = 0
	_touch_area.collision_mask = Layers.PLAYER
	_touch_area.monitorable = false
	ShapeUtil.add_rect_bottom(_touch_area, BODY_SIZE + Vector2(4.0, 0.0))
	add_child(_touch_area)
	_touch_area.body_entered.connect(_on_touch)


func _tick(delta: float) -> void:
	match mode:
		Mode.SHELL:
			_tick_resting(delta)
		Mode.SHELL_MOVING:
			_tick_moving(delta)
		_:
			super._tick(delta)


func _tick_resting(delta: float) -> void:
	_apply_gravity(delta)
	velocity.x = move_toward(velocity.x, 0.0, SHELL_FRICTION * delta)
	move_and_slide()
	if _rest_grace > 0.0:
		_rest_grace -= delta
		if _rest_grace <= 0.0:
			# Someone may have stayed in contact through the grace period.
			for body: Node2D in _touch_area.get_overlapping_bodies():
				_on_touch(body)
			if mode != Mode.SHELL:
				return
	_rest_time += delta
	var until_wake := WAKE_TIME - _rest_time
	if until_wake <= 0.0:
		_wake()
	elif until_wake <= WAKE_WARNING and sprite.animation != &"wobble":
		# Wobble (drawn frames) as a warning before waking up.
		sprite.play(&"wobble")


func _tick_moving(delta: float) -> void:
	_apply_gravity(delta)
	velocity.x = direction * SHELL_SPEED
	move_and_slide()
	if is_on_wall() and _bounce_off_wall():
		velocity.x = direction * SHELL_SPEED
		AudioService.play_sfx(&"shell_bounce", 0.1, -2.0)
		Events.screenshake_requested.emit(WALL_SHAKE)
	if _kick_grace > 0.0:
		_kick_grace -= delta
		if _kick_grace <= 0.0:
			body_hitbox.active = true


func _enter_shell() -> void:
	mode = Mode.SHELL
	velocity.x = 0.0
	_rest_grace = REST_GRACE
	_rest_time = 0.0
	_kick_grace = 0.0
	add_to_group(Groups.KICKABLE)
	remove_from_group(Groups.PROJECTILES)
	_set_trail(false)
	body_hitbox.active = false
	body_hitbox.set_deferred(&"collision_layer", Layers.HAZARDS)
	set_deferred(&"collision_mask", Layers.WORLD | Layers.ENEMIES)
	sprite.speed_scale = 1.0
	sprite.position = Vector2.ZERO
	sprite.play(&"shell")
	_squash(Vector2(1.3, 0.7), 0.15)


func _wake() -> void:
	mode = Mode.WALK
	remove_from_group(Groups.KICKABLE)
	body_hitbox.active = true
	sprite.position = Vector2.ZERO
	sprite.play(&"peek")
	if not sprite.animation_finished.is_connected(_on_peek_finished):
		sprite.animation_finished.connect(_on_peek_finished, CONNECT_ONE_SHOT)
	var player := ActorApi.find_player(get_tree())
	if player != null:
		direction = -1.0 if player.global_position.x < global_position.x else 1.0
	_update_facing()
	_squash(Vector2(0.85, 1.2), 0.15)


func _on_touch(body: Node2D) -> void:
	if mode != Mode.SHELL or _rest_grace > 0.0:
		return
	if not ActorApi.is_player(body) or ActorApi.player_is_dead(body):
		return
	var character := body as CharacterBody2D
	if (
		character != null
		and StompDetector.is_stomp(
			character.velocity,
			character.global_position.y,
			stomp_detector.global_position.y,
			stomp_detector.tolerance
		)
	):
		return  # the StompDetector handles landing on top
	kick(-1.0 if body.global_position.x > global_position.x else 1.0)


## The player's facing direction if it exposes one, else away from the player.
func _kick_direction_from_stomp(by: Node2D) -> float:
	if by == null:
		return direction
	var facing: Variant = by.get(&"facing")
	if facing is float:
		var value: float = facing
		if not is_zero_approx(value):
			return signf(value)
	return 1.0 if global_position.x >= by.global_position.x else -1.0


func _on_peek_finished() -> void:
	if mode == Mode.WALK:
		sprite.play(&"walk")


## Spark trail behind a sliding shell (FxBurst.trail), created on first kick.
func _set_trail(on: bool) -> void:
	if _trail == null:
		if not on:
			return
		_trail = FxBurst.trail(self)
	_trail.emitting = on


func _die_from_hit(knock_direction: float, points: int) -> void:
	_set_trail(false)
	super._die_from_hit(knock_direction, points)
