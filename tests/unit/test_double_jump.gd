extends GutTest
## Double jump, driven through the real Player scene and the input system on a physics floor.

const PLAYER_SCENE: String = "res://src/actors/player/player.tscn"
const FLOOR_Y: float = 200.0

var _world: Node2D
var _player: Player


func before_each() -> void:
	_world = Node2D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(4000.0, 20.0)
	shape.shape = rect
	floor_body.add_child(shape)
	floor_body.position = Vector2(0.0, FLOOR_Y + 10.0)
	_world.add_child(floor_body)
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	_player.position = Vector2(0.0, FLOOR_Y - 1.0)
	_world.add_child(_player)
	await wait_physics_frames(10)


func after_each() -> void:
	Input.action_release(InputActions.JUMP)


func _tap_jump() -> void:
	Input.action_press(InputActions.JUMP)
	await wait_physics_frames(1)
	Input.action_release(InputActions.JUMP)


func _jump_and_rise() -> void:
	Input.action_press(InputActions.JUMP)
	await wait_physics_frames(8)


func test_starts_grounded_with_air_jumps_ready() -> void:
	assert_true(_player.is_on_floor(), "test floor works")
	assert_eq(_player.air_jumps_left, _player.stats.air_jumps)


func test_second_press_in_the_air_double_jumps() -> void:
	await _jump_and_rise()
	Input.action_release(InputActions.JUMP)
	await wait_physics_frames(2)
	assert_false(_player.is_on_floor(), "airborne")
	watch_signals(Events)
	await _tap_jump()
	assert_eq(_player.air_jumps_left, 0, "air jump spent")
	assert_signal_emitted(Events, "player_air_jumped")
	assert_lt(_player.velocity.y, 0.0, "moving up again")


func test_no_third_jump() -> void:
	await _jump_and_rise()
	Input.action_release(InputActions.JUMP)
	await wait_physics_frames(2)
	await _tap_jump()
	await wait_physics_frames(2)
	watch_signals(Events)
	await _tap_jump()
	assert_signal_not_emitted(Events, "player_air_jumped")


func test_landing_restores_the_air_jump() -> void:
	await _jump_and_rise()
	Input.action_release(InputActions.JUMP)
	await wait_physics_frames(2)
	await _tap_jump()
	assert_eq(_player.air_jumps_left, 0)
	await wait_physics_frames(120)
	assert_true(_player.is_on_floor(), "landed")
	assert_eq(_player.air_jumps_left, _player.stats.air_jumps, "restored on landing")


func test_stomp_bounce_restores_the_air_jump() -> void:
	await _jump_and_rise()
	Input.action_release(InputActions.JUMP)
	await wait_physics_frames(2)
	await _tap_jump()
	_player.bounce()
	assert_eq(_player.air_jumps_left, _player.stats.air_jumps)


func test_press_just_before_landing_is_kept_for_a_ground_jump() -> void:
	await _jump_and_rise()
	Input.action_release(InputActions.JUMP)
	await wait_physics_frames(2)
	var grounded_y := FLOOR_Y - 1.0
	_player.velocity.y = 120.0  # falling
	# Just above the floor (inside air_jump_ground_grace): keep the press for a ground jump.
	_player.global_position.y = grounded_y - 2.0
	assert_false(_player.can_air_jump(), "about to land: no air jump")
	# High above the floor: the air jump is available.
	_player.global_position.y = grounded_y - 60.0
	assert_true(_player.can_air_jump(), "high in the air: air jump available")


func test_zero_air_jumps_disables_double_jump() -> void:
	_player.stats = _player.stats.duplicate() as MovementStats
	_player.stats.air_jumps = 0
	await wait_physics_frames(2)
	await _jump_and_rise()
	Input.action_release(InputActions.JUMP)
	await wait_physics_frames(2)
	watch_signals(Events)
	await _tap_jump()
	assert_signal_not_emitted(Events, "player_air_jumped")
