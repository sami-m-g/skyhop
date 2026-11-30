class_name MovementStats
extends Resource
## Data-driven movement tuning for Pip. Units: pixels and seconds (1 tile = 18 px).
## Jump physics derive from the desired height and times (projectile motion):
##   jump_velocity = -2h / t_apex,  rise_gravity = 2h / t_apex^2,  fall_gravity = 2h / t_fall^2

@export_group("Horizontal")
@export_range(10.0, 400.0, 1.0, "suffix:px/s") var max_walk_speed: float = 90.0
@export_range(10.0, 500.0, 1.0, "suffix:px/s") var max_run_speed: float = 150.0
## Ground acceleration toward the input direction.
@export_range(10.0, 4000.0, 10.0, "suffix:px/s²") var acceleration: float = 650.0
@export_range(10.0, 4000.0, 10.0, "suffix:px/s²") var air_acceleration: float = 480.0
## Ground deceleration with no input.
@export_range(10.0, 4000.0, 10.0, "suffix:px/s²") var friction: float = 750.0
## Deceleration when pressing against the current direction on the ground (skid turn).
@export_range(10.0, 6000.0, 10.0, "suffix:px/s²") var skid_friction: float = 1300.0

@export_group("Jump")
@export_range(4.0, 200.0, 0.5, "suffix:px") var jump_height: float = 58.0
@export_range(0.05, 2.0, 0.01, "suffix:s") var time_to_apex: float = 0.38
@export_range(0.05, 2.0, 0.01, "suffix:s") var time_to_descent: float = 0.30
## Grace period to jump after walking off a ledge.
@export_range(0.0, 0.5, 0.01, "suffix:s") var coyote_time: float = 0.10
## A jump pressed this long before landing still triggers.
@export_range(0.0, 0.5, 0.01, "suffix:s") var jump_buffer: float = 0.12
## |velocity.y| below which apex gravity applies while jump is held.
@export_range(0.0, 200.0, 1.0, "suffix:px/s") var apex_hang_threshold: float = 24.0
@export_range(0.1, 1.0, 0.05) var apex_gravity_mult: float = 0.5
## Upward velocity is multiplied by this when jump is released early (variable height).
@export_range(0.0, 1.0, 0.05) var jump_cut_mult: float = 0.45
@export_range(50.0, 1000.0, 5.0, "suffix:px/s") var max_fall_speed: float = 330.0
## Upward speed after stomping an enemy (Player.bounce() with no argument).
@export_range(0.0, 600.0, 5.0, "suffix:px/s") var stomp_bounce: float = 220.0
## Stomp bounce when jump is held during the stomp.
@export_range(0.0, 800.0, 5.0, "suffix:px/s") var stomp_bounce_held: float = 300.0
@export_group("Double jump")
## Extra jumps allowed in the air (0 disables double jump). Restored on landing and stomps.
@export_range(0, 3, 1) var air_jumps: int = 1
## Height of an air jump under rise_gravity. Lower than jump_height so the ground jump
## still matters.
@export_range(4.0, 200.0, 0.5, "suffix:px") var air_jump_height: float = 40.0
## While falling this close above the ground, a jump press is buffered for a ground jump
## instead of spending the air jump.
@export_range(0.0, 24.0, 1.0, "suffix:px") var air_jump_ground_grace: float = 6.0

@export_group("Collision")
## Max horizontal nudge to slip past a ceiling corner instead of bonking.
@export_range(0.0, 12.0, 1.0, "suffix:px") var corner_correction: float = 4.0

## Initial upward velocity of a full jump (negative = up).
var jump_velocity: float:
	get:
		return compute_jump_velocity(jump_height, time_to_apex)
## Initial upward velocity of an air jump (same rise gravity, lower height).
var air_jump_velocity: float:
	get:
		return compute_velocity_for_height(air_jump_height, rise_gravity)

## Gravity while rising.
var rise_gravity: float:
	get:
		return compute_gravity(jump_height, time_to_apex)
## Gravity while falling (stronger, for a snappy arc).
var fall_gravity: float:
	get:
		return compute_gravity(jump_height, time_to_descent)


static func compute_jump_velocity(height: float, apex_time: float) -> float:
	if apex_time <= 0.0:
		return 0.0
	return -2.0 * height / apex_time


## Launch velocity (negative = up) that peaks at height under a constant gravity.
static func compute_velocity_for_height(height: float, gravity: float) -> float:
	if height <= 0.0 or gravity <= 0.0:
		return 0.0
	return -sqrt(2.0 * gravity * height)


static func compute_gravity(height: float, duration: float) -> float:
	if duration <= 0.0:
		return 0.0
	return 2.0 * height / (duration * duration)


## Gravity to apply this frame for the given vertical velocity.
func gravity_for(velocity_y: float, jump_held: bool) -> float:
	if jump_held and absf(velocity_y) < apex_hang_threshold:
		return rise_gravity * apex_gravity_mult
	if velocity_y < 0.0:
		return rise_gravity
	return fall_gravity


## Max horizontal speed for the current run input.
func max_speed(running: bool) -> float:
	return max_run_speed if running else max_walk_speed


## Applies gravity and clamps to max_fall_speed. Pure helper for states and tests.
func apply_gravity(velocity_y: float, jump_held: bool, delta: float) -> float:
	return minf(velocity_y + gravity_for(velocity_y, jump_held) * delta, max_fall_speed)
