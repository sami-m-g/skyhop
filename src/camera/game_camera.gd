class_name GameCamera
extends Camera2D
## Side-scroller camera: horizontal look-ahead in the target's facing direction, a vertical
## dead zone (small hops do not move the camera), smooth follow, level limits, and
## trauma-based screenshake (shake = trauma^2, decaying; scaled by Settings.shake_multiplier).
## The Level creates it with GameCamera.new(), calls set_limits() and set_target().

## Pixels the view leads ahead of the target in its facing direction.
@export var look_ahead_distance: float = 40.0
## How fast the look-ahead offset swings to a new direction (1/s).
@export var look_ahead_speed: float = 2.5
## Horizontal speed below which the look-ahead keeps its current side.
@export var look_ahead_min_speed: float = 20.0
## Follow sharpness (1/s) for x and y.
@export var follow_speed_x: float = 9.0
@export var follow_speed_y: float = 5.0
## The view centre sits this far above the target's feet.
@export var vertical_bias: float = 24.0
## While airborne, the camera only follows once the target leaves this band around the
## last grounded height (up / down, in px).
@export var dead_zone_up: float = 56.0
@export var dead_zone_down: float = 20.0
## Maximum shake offset in pixels at trauma 1.
@export var max_shake_offset: Vector2 = Vector2(8.0, 6.0)
## Trauma lost per second.
@export var trauma_decay: float = 1.6
@export var shake_frequency: float = 30.0

var target: Node2D
var trauma: float = 0.0

var _look_ahead: float = 0.0
var _focus_y: float = 0.0
var _noise: FastNoiseLite = FastNoiseLite.new()
var _noise_time: float = 0.0
var _has_limits: bool = false
var _limit_rect: Rect2i = Rect2i()
## Unrounded follow position; global_position is this snapped to whole pixels, so the
## world and the parallax layers never draw at sub-pixel offsets (no mixels).
var _smooth: Vector2 = Vector2.ZERO


func _init() -> void:
	name = "GameCamera"
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	position_smoothing_enabled = false  # custom smoothing below (look-ahead + dead zone)
	_noise.seed = randi()
	_noise.frequency = 1.0


func _ready() -> void:
	add_to_group(Groups.CAMERA)
	Events.screenshake_requested.connect(_on_screenshake_requested)
	Events.player_spawned.connect(_on_player_spawned)
	Events.settings_changed.connect(_on_settings_changed)
	make_current()
	if target != null:
		snap_to_target()


func set_target(new_target: Node2D) -> void:
	target = new_target
	if is_inside_tree() and target != null:
		snap_to_target()


## World rect in pixels; sets limit_left/top/right/bottom.
func set_limits(world_rect: Rect2i) -> void:
	_limit_rect = world_rect
	_has_limits = world_rect.size.x > 0 and world_rect.size.y > 0
	limit_left = world_rect.position.x
	limit_top = world_rect.position.y
	limit_right = world_rect.end.x
	limit_bottom = world_rect.end.y


## Alias of set_limits (name used in the original task description).
func set_limits_from_rect(rect: Rect2i) -> void:
	set_limits(rect)


## Jumps straight to the target with no smoothing (after spawn/respawn).
func snap_to_target() -> void:
	if not is_instance_valid(target):
		return
	_look_ahead = _target_facing() * look_ahead_distance
	_focus_y = target.global_position.y
	_smooth = _clamp_to_limits(_desired_position())
	global_position = _smooth.round()
	reset_smoothing()


## Adds screenshake trauma (0..1, clamped).
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## Shake strength for a trauma value: quadratic so small hits stay subtle. Pure (tests).
static func shake_amount(trauma_value: float) -> float:
	var t := clampf(trauma_value, 0.0, 1.0)
	return t * t


## Look-ahead after one step toward facing * distance. Pure (tests).
static func step_look_ahead(
	current: float, facing: float, distance: float, speed: float, delta: float
) -> float:
	return move_toward(current, facing * distance, distance * speed * delta)


func _physics_process(delta: float) -> void:
	_update_follow(delta)
	_update_shake(delta)


func _update_follow(delta: float) -> void:
	if not is_instance_valid(target) or ActorApi.player_is_dead(target):
		return
	var velocity := ActorApi.get_velocity(target)
	if absf(velocity.x) >= look_ahead_min_speed:
		var dir := signf(velocity.x)
		_look_ahead = step_look_ahead(
			_look_ahead, dir, look_ahead_distance, look_ahead_speed, delta
		)
	var feet_y := target.global_position.y
	var body := target as CharacterBody2D
	var grounded := body != null and body.is_on_floor()
	if grounded or feet_y < _focus_y - dead_zone_up or feet_y > _focus_y + dead_zone_down:
		_focus_y = lerpf(_focus_y, feet_y, 1.0 - exp(-follow_speed_y * 2.0 * delta))
	var desired := _clamp_to_limits(_desired_position())
	_smooth = Vector2(
		lerpf(_smooth.x, desired.x, 1.0 - exp(-follow_speed_x * delta)),
		lerpf(_smooth.y, desired.y, 1.0 - exp(-follow_speed_y * delta))
	)
	global_position = _smooth.round()


func _update_shake(delta: float) -> void:
	if trauma <= 0.0:
		offset = Vector2.ZERO
		return
	trauma = maxf(0.0, trauma - trauma_decay * delta)
	_noise_time += delta * shake_frequency
	var amount := shake_amount(trauma)
	offset = (
		Vector2(
			max_shake_offset.x * amount * _noise.get_noise_2d(_noise_time, 0.0),
			max_shake_offset.y * amount * _noise.get_noise_2d(0.0, _noise_time)
		)
		. round()
	)


func _desired_position() -> Vector2:
	return Vector2(target.global_position.x + _look_ahead, _focus_y - vertical_bias)


func _clamp_to_limits(point: Vector2) -> Vector2:
	if not _has_limits:
		return point
	var half := get_viewport_rect().size * 0.5 / zoom
	var result := point
	var rect := Rect2(_limit_rect)
	if rect.size.x > half.x * 2.0:
		result.x = clampf(result.x, rect.position.x + half.x, rect.end.x - half.x)
	else:
		result.x = rect.get_center().x
	if rect.size.y > half.y * 2.0:
		result.y = clampf(result.y, rect.position.y + half.y, rect.end.y - half.y)
	else:
		result.y = rect.end.y - half.y
	return result


func _target_facing() -> float:
	var value: Variant = target.get(&"facing")
	if value is float:
		var facing: float = value
		return signf(facing) if facing != 0.0 else 1.0
	return 1.0


func _on_screenshake_requested(amount: float) -> void:
	add_trauma(amount * Settings.shake_multiplier())


func _on_player_spawned(player: Node2D) -> void:
	if target == null or not is_instance_valid(target):
		set_target(player)


func _on_settings_changed(key: StringName) -> void:
	if Settings.shake_multiplier() <= 0.0 and (key == &"reduce_shake" or key == &"all"):
		trauma = 0.0
		offset = Vector2.ZERO
