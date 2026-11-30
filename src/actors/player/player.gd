class_name Player
extends CharacterBody2D
## Pip, the hero. Origin at the feet (bottom-center). Children are built in code.
## Movement feel: acceleration/friction, skid turn, run, variable jump (jump cut), coyote
## time, jump buffer, apex hang, and ceiling corner correction. A StateMachine
## (Idle, Run, Jump, Fall, Hurt, Dead, Goal) drives behaviour; this script owns the shared
## movement helpers the states call, plus the public API in docs/CONTRACTS.md.

const SEED_SHOT_SCENE: PackedScene = preload("res://src/actors/player/seed_shot.tscn")
const OUTLINE_SHADER: Shader = preload("res://src/fx/outline.gdshader")

const SMALL_SIZE: Vector2 = Vector2(10.0, 15.0)
const POWERED_SIZE: Vector2 = Vector2(12.0, 21.0)
## The hurtbox is a little smaller than the body so grazes feel fair.
const HURTBOX_INSET: Vector2 = Vector2(2.0, 3.0)
const SPRITE_SIZE: float = 24.0
const INVINCIBILITY_TIME: float = 1.5
const FLICKER_INTERVAL: float = 0.06
const REDUCED_FLASH_ALPHA: float = 0.5
const MAX_SHOTS: int = 2
const SKID_MIN_SPEED: float = 40.0
## Hurt reports from a stompable hitbox this many physics frames after a bounce are ignored
## (the StompDetector and Hurtbox signals for the same contact arrive in either order).
const STOMP_GRACE_FRAMES: int = 3
const HIGH_CONTRAST_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)
## Landings faster than this (px/s) play the squash animation when Pip comes to rest.
const LAND_ANIM_MIN_SPEED: float = 120.0
## One-shot animations that play over the state's animation, which resumes afterwards.
const OVERLAY_ANIMS: Array[StringName] = [&"land", &"throw"]
## These always cut an overlay short.
const URGENT_ANIMS: Array[StringName] = [&"jump", &"fall", &"hurt", &"die", &"skid"]

const STATE_IDLE: StringName = &"Idle"
const STATE_RUN: StringName = &"Run"
const STATE_JUMP: StringName = &"Jump"
const STATE_FALL: StringName = &"Fall"
const STATE_HURT: StringName = &"Hurt"
const STATE_DEAD: StringName = &"Dead"
const STATE_GOAL: StringName = &"Goal"

@export var stats: MovementStats = preload("res://src/actors/player/default_movement.tres")

## -1.0 (left) or 1.0 (right).
var facing: float = 1.0
## Seconds left in which a buffered jump press is still honoured.
var jump_buffer_left: float = 0.0
## Seconds left in which a jump is allowed after leaving the ground.
var coyote_left: float = 0.0
## True while the current jump may still be cut (variable height).
var jump_active: bool = false
## Air jumps left before landing (stats.air_jumps; restored on landing and stomps).
var air_jumps_left: int = 0
## False while dead or celebrating: input is ignored.
var input_enabled: bool = true

var fsm: StateMachine
var sprite: AnimatedSprite2D
var squash: SquashStretch
var hit_flash: HitFlash
var hurtbox: Hurtbox
var health: HealthComponent

var _body_shape: CollisionShape2D
var _hurt_shape: CollisionShape2D
var _form_powered: bool = false
var _grow_pending: bool = false
var _dead: bool = false
var _toggle_hold: bool = false
var _bounce_frame: int = -100
var _flicker_time: float = 0.0
var _shots: Array[Node2D] = []
var _outline_material: ShaderMaterial
## Base animation to resume when the current overlay (land, throw) finishes.
var _anim_pending: StringName = &""


func _ready() -> void:
	add_to_group(Groups.PLAYER)
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD
	floor_snap_length = 3.0
	if stats == null:
		stats = MovementStats.new()
	_build_body()
	_build_sprite()
	_build_components()
	_build_state_machine()
	_apply_form(GameState.is_powered(), true)
	Events.player_powered_changed.connect(_on_powered_changed)
	Events.level_completed.connect(_on_level_completed)
	Events.settings_changed.connect(_on_settings_changed)
	fsm.start(STATE_IDLE)


# --- Public API (docs/CONTRACTS.md) -------------------------------------------------------


func is_powered() -> bool:
	return GameState.is_powered()


func power_up() -> void:
	if _dead:
		return
	var was_powered := GameState.is_powered()
	GameState.set_powered(true)
	AudioService.play_sfx(&"power_up", 0.0)
	hit_flash.flash(0.45, 3)
	if not was_powered:
		squash.pulse(Vector2(0.85, 1.25), 0.3)


func take_damage(_source: Node2D = null) -> void:
	if _dead or is_invincible() or not input_enabled:
		return
	if GameState.is_powered():
		GameState.set_powered(false)
		health.start_invincibility(INVINCIBILITY_TIME)
		# AudioService plays the single "hurt" sound (hit + shrinking tail) for this event.
		Events.player_damaged.emit()
		HitStop.impact(HitStop.PLAYER_HIT, 0.4)
		hit_flash.flash(0.15)
		fsm.transition_to(STATE_HURT, {"source": _source})
	else:
		die()


## Instant death (pit, time-up). Ignores invincibility.
func kill() -> void:
	die()


func bounce(strength: float = -1.0) -> void:
	if _dead:
		return
	# Logical hold: the physical button, or the toggle latch in jump_toggle_mode.
	var held := is_jump_held()
	var speed := strength
	if speed < 0.0:
		speed = stats.stomp_bounce_held if held else stats.stomp_bounce
	velocity.y = -speed
	jump_active = held
	_toggle_hold = held
	air_jumps_left = stats.air_jumps
	coyote_left = 0.0
	jump_buffer_left = 0.0
	_bounce_frame = Engine.get_physics_frames()
	squash.jump()
	if fsm.current_state_name != STATE_GOAL:
		fsm.transition_to(STATE_JUMP, {"bounce": true})


func is_dead() -> bool:
	return _dead


func is_invincible() -> bool:
	return health != null and health.is_invincible()


# --- Death -------------------------------------------------------------------------


func die() -> void:
	if _dead:
		return
	_dead = true
	input_enabled = false
	jump_active = false
	hurtbox.active = false
	health.invincible_time_left = 0.0
	_reset_flicker()
	Events.player_died.emit()
	Events.screenshake_requested.emit(0.5)
	fsm.transition_to(STATE_DEAD)


## Turns off all physics interaction (used by the Dead state).
func disable_collisions() -> void:
	collision_layer = 0
	collision_mask = 0
	hurtbox.set_deferred(&"monitoring", false)


# --- Movement helpers used by the states ------------------------------------------------


## Horizontal input in -1..1 (0 when input is disabled).
func get_input_x() -> float:
	if not input_enabled:
		return 0.0
	return Input.get_axis(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT)


func is_running_input() -> bool:
	return input_enabled and Input.is_action_pressed(InputActions.RUN_ACTION)


## Logical "jump held": the physical button, or the toggle latch in jump_toggle_mode.
func is_jump_held() -> bool:
	if not input_enabled:
		return false
	if Settings.jump_toggle_mode:
		return _toggle_hold
	return Input.is_action_pressed(InputActions.JUMP)


func wants_jump() -> bool:
	return input_enabled and jump_buffer_left > 0.0


func can_jump() -> bool:
	return is_on_floor() or coyote_left > 0.0


## Starts a jump if one is buffered and allowed. Returns true if it jumped.
func try_jump() -> bool:
	if not (wants_jump() and can_jump()):
		return false
	start_jump()
	return true


## Air jumps are spent only when no ground jump is possible, and not when Pip is falling
## onto the ground (then the press stays buffered for a ground jump on landing).
func can_air_jump() -> bool:
	return air_jumps_left > 0 and not can_jump() and not _is_about_to_land()


## Starts an air (double) jump if one is buffered and allowed. Returns true if it jumped.
func try_air_jump() -> bool:
	if not (wants_jump() and can_air_jump()):
		return false
	start_air_jump()
	return true


func start_air_jump() -> void:
	air_jumps_left -= 1
	velocity.y = stats.air_jump_velocity
	jump_buffer_left = 0.0
	coyote_left = 0.0
	jump_active = true
	_toggle_hold = true
	Events.player_air_jumped.emit(global_position)
	AudioService.play_sfx(&"double_jump")
	squash.jump()
	FxBurst.spawn(get_parent(), global_position, FxBurst.Kind.LAND_RING, Color(1, 1, 1, 0.8))
	FxBurst.spawn(
		get_parent(), global_position, FxBurst.Kind.LEAF_BURST, Color.WHITE, Vector2.DOWN, 0.5
	)
	# Restart the rise pose so the second jump reads as a fresh push.
	if fsm.current_state_name == STATE_JUMP:
		play_anim(&"jump")
		if sprite != null and sprite.sprite_frames != null:
			if sprite.sprite_frames.get_frame_count(sprite.animation) > 1:
				sprite.frame = 1


func _is_about_to_land() -> bool:
	if velocity.y <= 0.0 or stats.air_jump_ground_grace <= 0.0:
		return false
	return test_move(global_transform, Vector2(0.0, stats.air_jump_ground_grace))


func start_jump() -> void:
	velocity.y = stats.jump_velocity
	jump_buffer_left = 0.0
	coyote_left = 0.0
	jump_active = true
	_toggle_hold = true
	AudioService.play_sfx(&"jump_big" if GameState.is_powered() else &"jump")
	squash.jump()
	DustPuff.spawn(get_parent(), global_position, DustPuff.Kind.JUMP)


## Variable jump height. Normal mode: releasing jump while rising cuts the jump.
## Toggle mode: pressing jump again while rising cuts it.
func update_jump_cut() -> void:
	if not jump_active:
		return
	if velocity.y >= 0.0:
		jump_active = false
		return
	var cut := false
	if Settings.jump_toggle_mode:
		if input_enabled and Input.is_action_just_pressed(InputActions.JUMP):
			cut = true
			jump_buffer_left = 0.0  # this press was a cut, not a buffered jump
	elif not Input.is_action_pressed(InputActions.JUMP):
		cut = true
	if cut:
		velocity.y = cut_jump_velocity(velocity.y, stats.jump_cut_mult)
		jump_active = false
		_toggle_hold = false


## Applies gravity (with apex hang while jump is held) and the fall speed cap.
func apply_gravity(delta: float) -> void:
	velocity.y = stats.apply_gravity(velocity.y, is_jump_held(), delta)


## Accelerates toward the input direction. Returns true while skidding (ground turn).
func apply_horizontal(delta: float, input_x: float) -> bool:
	var on_floor := is_on_floor()
	var max_speed := stats.max_speed(is_running_input())
	var skidding := on_floor and is_skid(velocity.x, input_x, SKID_MIN_SPEED)
	var rate: float
	if is_zero_approx(input_x):
		rate = stats.friction if on_floor else stats.air_acceleration * 0.5
	elif skidding:
		rate = stats.skid_friction
	else:
		rate = stats.acceleration if on_floor else stats.air_acceleration
	velocity.x = move_toward(velocity.x, input_x * max_speed, rate * delta)
	if not is_zero_approx(input_x):
		facing = signf(input_x)
	return skidding


## Pure helpers (unit tests) ------------------------------------------------------------


static func is_skid(velocity_x: float, input_x: float, min_speed: float) -> bool:
	return (
		not is_zero_approx(input_x)
		and absf(velocity_x) > min_speed
		and signf(input_x) != signf(velocity_x)
	)


static func cut_jump_velocity(velocity_y: float, cut_mult: float) -> float:
	return velocity_y * cut_mult if velocity_y < 0.0 else velocity_y


## Collision size for a form.
static func body_size(powered: bool) -> Vector2:
	return POWERED_SIZE if powered else SMALL_SIZE


# --- Animation ---------------------------------------------------------------------


## Plays a base animation (idle, run, jump, fall, skid, hurt, die) in the current form.
## While a one-shot overlay (land, throw) runs, other requests wait until it ends.
func play_anim(anim: StringName) -> void:
	if _overlay_playing() and not URGENT_ANIMS.has(anim):
		_anim_pending = anim
		return
	_anim_pending = &""
	_play_full(anim)


## Plays a one-shot overlay (land, throw) if the current form has it, then resumes the
## base animation that was playing (or the last one requested meanwhile).
func play_overlay(anim: StringName) -> void:
	var full := _full_anim_name(anim)
	if sprite == null or not sprite.sprite_frames.has_animation(full):
		return
	var current := _base_anim_name(sprite.animation)
	if not OVERLAY_ANIMS.has(current):
		_anim_pending = current
	sprite.play(full)


func _play_full(anim: StringName) -> void:
	var full := _full_anim_name(anim)
	if not sprite.sprite_frames.has_animation(full):
		full = _full_anim_name(&"idle")
	if sprite.animation != full or not sprite.is_playing():
		sprite.play(full)


func _full_anim_name(anim: StringName) -> StringName:
	return StringName(("big_" if _form_powered else "") + String(anim))


static func _base_anim_name(full: StringName) -> StringName:
	return StringName(String(full).trim_prefix("big_"))


func _overlay_playing() -> bool:
	return (
		sprite != null
		and sprite.is_playing()
		and OVERLAY_ANIMS.has(_base_anim_name(sprite.animation))
	)


func _on_sprite_animation_finished() -> void:
	if not OVERLAY_ANIMS.has(_base_anim_name(sprite.animation)):
		return
	var resume := _anim_pending if _anim_pending != &"" else &"idle"
	_anim_pending = &""
	_play_full(resume)


# --- Frame loop ---------------------------------------------------------------------


func _physics_process(delta: float) -> void:
	_update_timers(delta)
	if input_enabled and not _dead:
		_update_throw()
	fsm.physics_tick(delta)
	var was_on_floor := is_on_floor()
	var fall_speed := velocity.y
	var rising := velocity.y < 0.0
	if rising and not _dead:
		_correct_corner(delta)
	move_and_slide()
	if rising and is_on_ceiling() and not _dead:
		_on_ceiling_hit()
	if not was_on_floor and is_on_floor() and not _dead:
		_on_landed(fall_speed)
	if _grow_pending:
		_apply_form(true)
	_update_visuals(delta)


func _process(_delta: float) -> void:
	sprite.flip_h = facing < 0.0


func _update_timers(delta: float) -> void:
	if input_enabled and Input.is_action_just_pressed(InputActions.JUMP):
		jump_buffer_left = stats.jump_buffer
	else:
		jump_buffer_left = maxf(0.0, jump_buffer_left - delta)
	if is_on_floor() and velocity.y >= 0.0:
		coyote_left = stats.coyote_time
		air_jumps_left = stats.air_jumps
	else:
		coyote_left = maxf(0.0, coyote_left - delta)


## Ceiling corner correction: if rising into a ceiling edge, nudge sideways up to
## stats.corner_correction px so the jump slips past instead of bonking.
func _correct_corner(delta: float) -> void:
	var max_nudge := int(stats.corner_correction)
	if max_nudge <= 0:
		return
	var motion := Vector2(0.0, velocity.y * delta)
	if not test_move(global_transform, motion):
		return
	var prefer := signf(velocity.x) if not is_zero_approx(velocity.x) else facing
	for step: int in range(1, max_nudge + 1):
		for dir: float in [prefer, -prefer]:
			var nudge := Vector2(dir * step, 0.0)
			if test_move(global_transform, nudge):
				continue
			if not test_move(global_transform.translated(nudge), motion):
				global_position += nudge
				return


func _on_ceiling_hit() -> void:
	jump_active = false
	_toggle_hold = false
	var best: Node = null
	var best_dx := INF
	for i: int in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().y <= 0.7:
			continue
		var collider := collision.get_collider() as Node
		if collider == null or not collider.is_in_group(Groups.BUMPABLE):
			continue
		var collider_2d := collider as Node2D
		var cx := collider_2d.global_position.x if collider_2d != null else global_position.x
		var dx := absf(cx - global_position.x)
		if dx < best_dx:
			best_dx = dx
			best = collider
	if best != null:
		ActorApi.bump(best, self)
	velocity.y = maxf(velocity.y, 0.0)


func _on_landed(fall_speed: float) -> void:
	jump_active = false
	_toggle_hold = false
	var intensity := clampf(fall_speed / stats.max_fall_speed, 0.0, 1.0)
	squash.land(0.35 + intensity * 0.65)
	if fall_speed > 140.0:
		DustPuff.spawn(get_parent(), global_position, DustPuff.Kind.LAND)
		AudioService.play_sfx(&"land", 0.08, -6.0)
	if fall_speed > LAND_ANIM_MIN_SPEED and is_zero_approx(get_input_x()):
		play_overlay(&"land")


## Called by Run on the first frame of a skid.
func on_skid_started() -> void:
	AudioService.play_sfx(&"skid", 0.05, -4.0)
	DustPuff.spawn(get_parent(), global_position, DustPuff.Kind.SKID, facing)


# --- Seed throw ---------------------------------------------------------------------


func _update_throw() -> void:
	if not GameState.is_powered() or not Input.is_action_just_pressed(InputActions.RUN_ACTION):
		return
	var state := fsm.current_state_name
	if state == STATE_HURT or state == STATE_GOAL or state == STATE_DEAD:
		return
	var alive: Array[Node2D] = []
	for i: int in _shots.size():
		if is_instance_valid(_shots[i]) and not _shots[i].is_queued_for_deletion():
			alive.append(_shots[i])
	_shots = alive
	if _shots.size() >= MAX_SHOTS:
		return
	var parent := get_parent()
	if parent == null:
		return
	var shot := SEED_SHOT_SCENE.instantiate() as Node2D
	if shot == null:
		return
	ActorApi.configure(shot, {"direction": facing, "thrower": self})
	parent.add_child(shot)
	shot.global_position = global_position + Vector2(facing * 8.0, -POWERED_SIZE.y * 0.6)
	_shots.append(shot)
	AudioService.play_sfx(&"throw")
	squash.pulse(Vector2(1.1, 0.92), 0.1)
	play_overlay(&"throw")


# --- Forms --------------------------------------------------------------------------


func _apply_form(powered: bool, force: bool = false) -> void:
	if powered == _form_powered and not force:
		_grow_pending = false
		return
	var size := body_size(powered)
	if powered and not force and not _has_head_room(size.y - SMALL_SIZE.y):
		_grow_pending = true  # wait until there is room above (e.g. in a 1-tile gap)
		return
	_grow_pending = false
	_form_powered = powered
	var body_rect := _body_shape.shape as RectangleShape2D
	body_rect.size = size
	_body_shape.position = Vector2(0.0, -size.y * 0.5)
	var hurt_size := size - HURTBOX_INSET
	var hurt_rect := _hurt_shape.shape as RectangleShape2D
	hurt_rect.size = hurt_size
	_hurt_shape.position = Vector2(0.0, -size.y * 0.5)
	if sprite != null and sprite.animation != &"":
		var base := _base_anim_name(sprite.animation)
		if OVERLAY_ANIMS.has(base):
			base = _anim_pending if _anim_pending != &"" else &"idle"
		_anim_pending = &""
		_play_full(base)


func _has_head_room(extra: float) -> bool:
	if extra <= 0.0:
		return true
	return not test_move(global_transform, Vector2(0.0, -extra))


func _on_powered_changed(powered: bool) -> void:
	if _dead:
		return
	_apply_form(powered)
	if not powered:
		squash.pulse(Vector2(1.2, 0.8), 0.25)


# --- Visuals ------------------------------------------------------------------------


func _update_visuals(delta: float) -> void:
	if not is_invincible() or _dead:
		_reset_flicker()
		return
	_flicker_time += delta
	sprite.modulate.a = flicker_alpha(_flicker_time, Settings.reduce_flash)


## Sprite alpha during i-frames: blinking, or a steady 50 % with reduce_flash. Pure (tests).
static func flicker_alpha(time: float, reduce_flash: bool) -> float:
	if reduce_flash:
		return REDUCED_FLASH_ALPHA
	return 0.25 if int(time / FLICKER_INTERVAL) % 2 == 0 else 1.0


func _reset_flicker() -> void:
	_flicker_time = 0.0
	if sprite != null:
		sprite.modulate.a = 1.0


# --- Building -----------------------------------------------------------------------


func _build_body() -> void:
	_body_shape = ShapeUtil.add_rect_bottom(self, SMALL_SIZE)
	_body_shape.name = "BodyShape"


func _build_sprite() -> void:
	sprite = AnimatedSprite2D.new()
	sprite.name = "Sprite"
	sprite.sprite_frames = (
		ArtRegistry
		. build_sprite_frames(
			{
				&"idle": &"pip_idle",
				&"run": &"pip_run",
				&"jump": &"pip_jump",
				&"fall": &"pip_fall",
				&"skid": &"pip_skid",
				&"land": &"pip_land",
				&"hurt": &"pip_hurt",
				&"die": &"pip_die",
				&"big_idle": &"pip_big_idle",
				&"big_run": &"pip_big_run",
				&"big_jump": &"pip_big_jump",
				&"big_fall": &"pip_big_fall",
				&"big_skid": &"pip_big_skid",
				&"big_land": &"pip_big_land",
				&"big_hurt": &"pip_big_hurt",
				&"big_die": &"pip_big_die",
				&"big_throw": &"pip_big_throw",
			},
			10.0
		)
	)
	# Feet at the origin (scales from feet). Pip frames are 24x32 cells, feet on the bottom row.
	sprite.offset = Vector2(0.0, -ArtRegistry.get_sprite_size(&"pip_idle").y * 0.5)
	_outline_material = ShaderMaterial.new()
	_outline_material.shader = OUTLINE_SHADER
	_outline_material.set_shader_parameter(&"outline_color", HIGH_CONTRAST_COLOR)
	_outline_material.set_shader_parameter(&"outline_enabled", Settings.high_contrast)
	_outline_material.set_shader_parameter(&"cell_texels", ArtRegistry.cell_size_of(sprite))
	sprite.material = _outline_material
	sprite.animation_finished.connect(_on_sprite_animation_finished)
	add_child(sprite)
	sprite.play(&"idle")


func _build_components() -> void:
	squash = SquashStretch.new()
	squash.name = "SquashStretch"
	squash.target = sprite
	add_child(squash)

	hit_flash = HitFlash.new()
	hit_flash.name = "HitFlash"
	sprite.add_child(hit_flash)

	health = HealthComponent.new()
	health.name = "Health"
	health.max_health = 1
	health.invincibility_time = INVINCIBILITY_TIME
	health.invincibility_ended.connect(_on_invincibility_ended)
	add_child(health)

	hurtbox = Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.setup(
		Layers.PLAYER_HURTBOX,
		Layers.HAZARDS,
		SMALL_SIZE - HURTBOX_INSET,
		Vector2(0.0, -SMALL_SIZE.y * 0.5)
	)
	_hurt_shape = hurtbox.get_child(0) as CollisionShape2D
	hurtbox.hurt.connect(_on_hurt)
	add_child(hurtbox)


func _build_state_machine() -> void:
	fsm = StateMachine.new()
	fsm.name = "StateMachine"
	fsm.auto_process = false
	fsm.actor = self
	add_child(fsm)
	var states: Array[State] = [
		PlayerIdleState.new(),
		PlayerRunState.new(),
		PlayerJumpState.new(),
		PlayerFallState.new(),
		PlayerHurtState.new(),
		PlayerDeadState.new(),
		PlayerGoalState.new(),
	]
	var names: Array[StringName] = [
		STATE_IDLE, STATE_RUN, STATE_JUMP, STATE_FALL, STATE_HURT, STATE_DEAD, STATE_GOAL
	]
	for i: int in states.size():
		states[i].name = names[i]
		fsm.add_state(states[i])


# --- Signals ------------------------------------------------------------------------


func _on_hurt(hitbox: Hitbox) -> void:
	if _dead:
		return
	if hitbox.is_stomped_by(self):
		return
	if hitbox.stompable and Engine.get_physics_frames() - _bounce_frame <= STOMP_GRACE_FRAMES:
		return
	take_damage(hitbox)


func _on_invincibility_ended() -> void:
	_reset_flicker()
	if not _dead:
		hurtbox.recheck()


func _on_level_completed(_result: LevelResult) -> void:
	if _dead:
		return
	input_enabled = false
	hurtbox.active = false
	fsm.transition_to(STATE_GOAL)


func _on_settings_changed(key: StringName) -> void:
	if key == &"high_contrast" or key == Settings.KEY_ALL:
		_outline_material.set_shader_parameter(&"outline_enabled", Settings.high_contrast)
