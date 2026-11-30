extends GutTest
## MovementStats: jump velocity and gravity are derived from height and timing.

const DEFAULT_STATS_PATH: String = "res://src/actors/player/default_movement.tres"
const EPSILON: float = 0.001

var stats: MovementStats


func before_each() -> void:
	stats = MovementStats.new()
	stats.jump_height = 54.0
	stats.time_to_apex = 0.3
	stats.time_to_descent = 0.25


func test_jump_velocity_is_negative_two_h_over_t() -> void:
	assert_almost_eq(stats.jump_velocity, -2.0 * 54.0 / 0.3, EPSILON)
	assert_lt(stats.jump_velocity, 0.0, "jumping goes up (negative y)")


func test_rise_and_fall_gravity_follow_projectile_motion() -> void:
	assert_almost_eq(stats.rise_gravity, 2.0 * 54.0 / (0.3 * 0.3), EPSILON)
	assert_almost_eq(stats.fall_gravity, 2.0 * 54.0 / (0.25 * 0.25), EPSILON)
	assert_gt(stats.fall_gravity, stats.rise_gravity, "falling is snappier than rising")


func test_full_jump_reaches_the_configured_height() -> void:
	# v^2 = 2 * g * h  =>  h = v^2 / (2g)
	var v := stats.jump_velocity
	var apex_height := v * v / (2.0 * stats.rise_gravity)
	assert_almost_eq(apex_height, stats.jump_height, EPSILON)
	# t = |v| / g
	assert_almost_eq(absf(v) / stats.rise_gravity, stats.time_to_apex, EPSILON)


func test_zero_or_negative_durations_are_safe() -> void:
	assert_eq(MovementStats.compute_jump_velocity(50.0, 0.0), 0.0)
	assert_eq(MovementStats.compute_gravity(50.0, 0.0), 0.0)
	assert_eq(MovementStats.compute_gravity(50.0, -1.0), 0.0)


func test_gravity_for_picks_rise_fall_and_apex_hang() -> void:
	stats.apex_hang_threshold = 20.0
	stats.apex_gravity_mult = 0.5
	assert_almost_eq(stats.gravity_for(-100.0, true), stats.rise_gravity, EPSILON)
	assert_almost_eq(stats.gravity_for(100.0, true), stats.fall_gravity, EPSILON)
	assert_almost_eq(stats.gravity_for(5.0, true), stats.rise_gravity * 0.5, EPSILON)
	# Without jump held there is no apex hang.
	assert_almost_eq(stats.gravity_for(5.0, false), stats.fall_gravity, EPSILON)
	assert_almost_eq(stats.gravity_for(-5.0, false), stats.rise_gravity, EPSILON)


func test_apply_gravity_clamps_to_max_fall_speed() -> void:
	stats.max_fall_speed = 300.0
	assert_eq(stats.apply_gravity(299.0, false, 1.0), 300.0)
	var one_frame := stats.apply_gravity(0.0, false, 1.0 / 60.0)
	assert_almost_eq(one_frame, stats.fall_gravity / 60.0, EPSILON)


func test_max_speed_depends_on_run_input() -> void:
	assert_eq(stats.max_speed(false), stats.max_walk_speed)
	assert_eq(stats.max_speed(true), stats.max_run_speed)


func test_default_resource_loads_with_sane_values() -> void:
	var defaults := load(DEFAULT_STATS_PATH) as MovementStats
	assert_not_null(defaults, "default_movement.tres must load as MovementStats")
	if defaults == null:
		return
	assert_gt(defaults.max_run_speed, defaults.max_walk_speed)
	assert_lt(defaults.jump_velocity, 0.0)
	assert_gt(defaults.fall_gravity, 0.0)
	# A full jump should clear at least two 18 px tiles.
	assert_gt(defaults.jump_height, 36.0)


func test_air_jump_reaches_its_configured_height() -> void:
	stats.air_jump_height = 36.0
	var v := stats.air_jump_velocity
	assert_lt(v, 0.0, "air jump goes up")
	assert_almost_eq(v * v / (2.0 * stats.rise_gravity), 36.0, 0.01)


func test_air_jump_is_weaker_than_the_ground_jump_by_default() -> void:
	var defaults := load(DEFAULT_STATS_PATH) as MovementStats
	assert_eq(defaults.air_jumps, 1, "double jump is on by default")
	assert_gt(defaults.air_jump_velocity, defaults.jump_velocity, "smaller upward speed")


func test_velocity_for_height_is_safe_for_degenerate_input() -> void:
	assert_eq(MovementStats.compute_velocity_for_height(0.0, 100.0), 0.0)
	assert_eq(MovementStats.compute_velocity_for_height(10.0, 0.0), 0.0)
