class_name EnemyBase
extends CharacterBody2D
## Shared code for walking enemies (Bumbler, Shellback). See docs/CONTRACTS.md section 6.
##
## Origin is at the feet (bottom-center). Children are built in code in _ready:
## AnimatedSprite2D (+ HighContrastOutline), body Hitbox (HAZARDS, stompable),
## StompDetector on the top edge, Hurtbox (ENEMY_HURTBOX / PROJECTILES), a ledge RayCast2D
## and a VisibleOnScreenEnabler2D so enemies sleep until they come on screen.
##
## Subclasses override get_kind(), _build_animations(), stomp() and optionally _tick().

## Simple behaviour enum (a full StateMachine would be overkill for 2-5 states).
enum Mode { WALK, SQUASHED, DEAD, SHELL, SHELL_MOVING }

const GRAVITY: float = 900.0
const MAX_FALL_SPEED: float = 330.0
const BODY_SIZE: Vector2 = Vector2(14.0, 14.0)
const HITBOX_SIZE: Vector2 = Vector2(12.0, 12.0)
const HURTBOX_SIZE: Vector2 = Vector2(16.0, 14.0)
const STOMP_STRIP_SIZE: Vector2 = Vector2(18.0, 6.0)
const LEDGE_PROBE_X: float = 8.0
const LEDGE_PROBE_DEPTH: float = 10.0
const TURN_COOLDOWN: float = 0.12
const DEATH_HOP_SPEED: float = 220.0
const DEATH_KNOCK_SPEED: float = 60.0
const DEATH_FREE_DELAY: float = 2.0
const OUTLINE_COLOR: Color = Color(1.0, 0.3, 0.3, 1.0)
const STOMP_HIT_STOP: float = 0.06
const STOMP_SHAKE: float = 0.15
const PROJECTILE_SHAKE: float = 0.1

@export_range(0.0, 200.0, 1.0, "suffix:px/s") var walk_speed: float = 30.0
## Turn around at ledges instead of walking off them.
@export var turn_at_ledges: bool = false

## -1.0 = left, 1.0 = right.
var direction: float = -1.0
var mode: Mode = Mode.WALK

var sprite: AnimatedSprite2D
var body_hitbox: Hitbox
var hurtbox: Hurtbox
var stomp_detector: StompDetector
var ledge_ray: RayCast2D
var screen_enabler: VisibleOnScreenEnabler2D

var _params: Dictionary = {}
var _turn_cooldown: float = 0.0


## Level spawn protocol: called BEFORE _ready. Keys: "direction" (-1/1), "turn_at_ledges".
func configure(params: Dictionary) -> void:
	_params = params.duplicate(true)


func _ready() -> void:
	add_to_group(Groups.ENEMIES)
	collision_layer = Layers.ENEMIES
	collision_mask = Layers.WORLD | Layers.ENEMIES
	floor_snap_length = 4.0
	_apply_params()
	_build()
	_update_facing()


## Enemy kind for GameState.defeat_enemy (&"bumbler" / &"shellback").
func get_kind() -> StringName:
	return &"enemy"


## Squash on stomp. Subclasses implement their own reaction.
func stomp(_by: Node2D = null) -> void:
	pass


## Flip upside down, hop, fall through the floor and free.
func kill_by_projectile(knock_direction: float = 0.0) -> void:
	_die_from_hit(knock_direction, GameState.POINTS_PROJECTILE_KILL)


func is_defeated() -> bool:
	return mode == Mode.SQUASHED or mode == Mode.DEAD


func _physics_process(delta: float) -> void:
	_turn_cooldown = maxf(0.0, _turn_cooldown - delta)
	_tick(delta)


## Per-frame behaviour. Subclasses handle extra modes and call super for the rest.
func _tick(delta: float) -> void:
	match mode:
		Mode.WALK:
			_walk(delta)
		Mode.DEAD:
			_fall_dead(delta)
		_:
			pass


# --- Building -------------------------------------------------------------------


## Animation name -> ArtRegistry sprite id. Must contain &"walk".
func _build_animations() -> Dictionary:
	return {&"walk": &"bumbler_walk"}


func _apply_params() -> void:
	var dir := JsonUtil.get_float(_params, "direction", direction)
	direction = -1.0 if dir < 0.0 else 1.0
	turn_at_ledges = JsonUtil.get_bool(_params, "turn_at_ledges", turn_at_ledges)


func _build() -> void:
	ShapeUtil.add_rect_bottom(self, BODY_SIZE)

	sprite = AnimatedSprite2D.new()
	sprite.name = "Sprite"
	sprite.sprite_frames = ArtRegistry.build_sprite_frames(_build_animations(), 6.0)
	sprite.offset = Vector2(0.0, -ArtRegistry.CHAR_SIZE * 0.5)
	add_child(sprite)
	sprite.play(&"walk")
	var outline := HighContrastOutline.new()
	outline.outline_color = OUTLINE_COLOR
	sprite.add_child(outline)

	body_hitbox = Hitbox.new()
	body_hitbox.name = "BodyHitbox"
	body_hitbox.stompable = true
	body_hitbox.damage = 1
	body_hitbox.setup(Layers.HAZARDS, HITBOX_SIZE, Vector2(0.0, -HITBOX_SIZE.y * 0.5 - 1.0))
	add_child(body_hitbox)

	stomp_detector = StompDetector.new()
	stomp_detector.name = "StompDetector"
	stomp_detector.position = Vector2(0.0, -HITBOX_SIZE.y - 1.0)
	ShapeUtil.add_rect(stomp_detector, STOMP_STRIP_SIZE)
	add_child(stomp_detector)
	stomp_detector.stomped.connect(_on_stomped)

	hurtbox = Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.setup(
		Layers.ENEMY_HURTBOX, Layers.PROJECTILES, HURTBOX_SIZE, Vector2(0.0, -HURTBOX_SIZE.y * 0.5)
	)
	add_child(hurtbox)
	hurtbox.hurt.connect(_on_hurt)

	ledge_ray = RayCast2D.new()
	ledge_ray.name = "LedgeRay"
	ledge_ray.collision_mask = Layers.WORLD
	ledge_ray.target_position = Vector2(0.0, LEDGE_PROBE_DEPTH)
	add_child(ledge_ray)

	screen_enabler = VisibleOnScreenEnabler2D.new()
	screen_enabler.name = "ScreenEnabler"
	# Wake a little before the enemy is fully visible.
	screen_enabler.rect = Rect2(-24.0, -36.0, 48.0, 40.0)
	add_child(screen_enabler)
	screen_enabler.screen_exited.connect(_on_screen_exited)


# --- Movement -------------------------------------------------------------------


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)


func _walk(delta: float) -> void:
	_apply_gravity(delta)
	velocity.x = direction * walk_speed
	move_and_slide()
	if is_on_wall():
		_bounce_off_wall()
	elif turn_at_ledges and is_on_floor() and _turn_cooldown <= 0.0:
		if not ledge_ray.is_colliding():
			_turn(-direction)


## Reverses direction based on the wall normal (robust against double flips).
func _bounce_off_wall() -> bool:
	var normal_x := get_wall_normal().x
	if is_zero_approx(normal_x):
		return false
	var new_direction := signf(normal_x)
	if is_equal_approx(new_direction, direction):
		return false
	_turn(new_direction)
	return true


func _turn(new_direction: float) -> void:
	direction = new_direction
	_turn_cooldown = TURN_COOLDOWN
	_update_facing()


func _update_facing() -> void:
	if sprite != null:
		# Enemy art faces left by default.
		sprite.flip_h = direction > 0.0
	if ledge_ray != null:
		ledge_ray.position = Vector2(direction * LEDGE_PROBE_X, -2.0)
		ledge_ray.force_raycast_update()


func _fall_dead(delta: float) -> void:
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED * 1.5)
	position += velocity * delta


# --- Defeat helpers ---------------------------------------------------------------


func _on_stomped(by: Node2D) -> void:
	if not ActorApi.is_player(by) or ActorApi.player_is_dead(by):
		return
	stomp(by)


func _on_hurt(hitbox: Hitbox) -> void:
	if is_defeated():
		return
	var points := GameState.POINTS_PROJECTILE_KILL
	# A moving shell (another enemy) scores shell-kick points.
	if hitbox.actor is EnemyBase:
		points = GameState.POINTS_SHELL_KICK
	_die_from_hit(hitbox.direction_to_x(global_position), points)


func _die_from_hit(knock_direction: float, points: int) -> void:
	if mode == Mode.DEAD:
		return
	var was_squashed := mode == Mode.SQUASHED
	mode = Mode.DEAD
	_disable_interaction()
	_disable_body()
	_detach_screen_enabler()
	z_index = 20
	if not is_zero_approx(knock_direction):
		direction = signf(knock_direction)
	velocity = Vector2(direction * DEATH_KNOCK_SPEED, -DEATH_HOP_SPEED)
	if sprite != null:
		if sprite.sprite_frames.has_animation(&"defeated"):
			# Drawn frames: surprised, then upside down (no flipping or rotation needed).
			sprite.speed_scale = 1.0
			sprite.position = Vector2.ZERO
			sprite.play(&"defeated")
		else:
			sprite.flip_v = true
			sprite.pause()
	var host := get_parent()
	if host != null:
		FxBurst.stomp(host, global_position + Vector2(0.0, -10.0))
	if not was_squashed:
		GameState.defeat_enemy(get_kind(), global_position, points)
	AudioService.play_sfx(&"enemy_hit")
	Events.screenshake_requested.emit(PROJECTILE_SHAKE)
	get_tree().create_timer(DEATH_FREE_DELAY, false).timeout.connect(queue_free)


## Standard stomp juice and scoring.
func _reward_stomp(by: Node2D, points: int) -> void:
	if points > 0:
		GameState.defeat_enemy(get_kind(), global_position, points)
	ActorApi.player_bounce(by)
	AudioService.play_sfx(&"stomp")
	var host := get_parent()
	if host != null:
		FxBurst.stomp(host, global_position + Vector2(0.0, -8.0))
	Events.hit_stop_requested.emit(STOMP_HIT_STOP)
	Events.screenshake_requested.emit(STOMP_SHAKE)


## Turns off every way this enemy can interact (safe inside physics callbacks).
func _disable_interaction() -> void:
	if body_hitbox != null:
		body_hitbox.active = false
	if stomp_detector != null:
		stomp_detector.active = false
		stomp_detector.set_deferred(&"monitoring", false)
	if hurtbox != null:
		hurtbox.active = false
		hurtbox.set_deferred(&"monitoring", false)
	remove_from_group(Groups.KICKABLE)
	remove_from_group(Groups.PROJECTILES)


func _disable_body() -> void:
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", 0)


## The enabler would freeze an enemy that drops out of the bottom of the screen just
## above the KillZone (leaking it), and a kicked shell mid-slide. Falling enemies keep
## simulating until the KillZone frees them; moving shells despawn off screen.
func _on_screen_exited() -> void:
	if mode == Mode.SHELL_MOVING:
		queue_free()
		return
	var below_screen := get_global_transform_with_canvas().origin.y > get_viewport_rect().size.y
	if below_screen and not is_on_floor() and velocity.y > 0.0:
		# Deferred: the enabler disables this node right after emitting screen_exited.
		_detach_screen_enabler.call_deferred()


## Defeated enemies keep animating/falling even off screen until they free themselves.
func _detach_screen_enabler() -> void:
	if screen_enabler != null:
		screen_enabler.queue_free()
		screen_enabler = null
	process_mode = Node.PROCESS_MODE_INHERIT


## Short squash-and-stretch on the sprite (scales around the feet).
func _squash(amount: Vector2, duration: float) -> void:
	if sprite == null:
		return
	sprite.scale = amount
	var tween := create_tween()
	(
		tween
		. tween_property(sprite, ^"scale", Vector2.ONE, duration)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
