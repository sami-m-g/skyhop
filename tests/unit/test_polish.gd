extends GutTest
## Presentation polish guards: pixel-snapped camera output (no mixels), flip-only debris
## tumbling, and the pause duck on the Music bus.

const AudioServiceScript := preload("res://src/autoload/audio_service.gd")


func test_camera_output_is_snapped_to_whole_pixels() -> void:
	var target := Node2D.new()
	target.position = Vector2(100.37, 150.6)
	add_child_autofree(target)
	var camera := GameCamera.new()
	add_child_autofree(camera)
	camera.set_target(target)
	for i: int in 30:
		target.position.x += 1.37
		camera.call(&"_update_follow", 1.0 / 60.0)
		assert_eq(camera.global_position, camera.global_position.round(), "frame %d" % i)
	# The unrounded follow state keeps converging (no stall from rounding).
	assert_almost_eq(camera.global_position.x, target.position.x + camera.look_ahead_distance, 12.0)


func test_brick_debris_tumbles_by_flipping_never_rotating() -> void:
	var piece := BrickDebris.new()
	piece.texture = PlaceholderTexture2D.new()
	piece.spin = 1.0
	add_child_autofree(piece)
	var flips: Dictionary[String, bool] = {}
	for i: int in 30:
		piece._physics_process(1.0 / 60.0)
		assert_eq(piece.rotation, 0.0)
		flips["%s%s" % [piece.flip_h, piece.flip_v]] = true
	assert_gt(flips.size(), 2, "cycles through several flip states")


func test_pause_ducks_music_bus_and_restores() -> void:
	var service: Node = AudioServiceScript.new()
	add_child_autofree(service)
	service.call(&"ensure_buses")
	var index := AudioServer.get_bus_index(AudioServiceScript.BUS_MUSIC)
	var before := AudioServer.get_bus_volume_db(index)
	service.call(&"_set_music_duck", AudioServiceScript.PAUSE_DUCK_DB)
	var expected := linear_to_db(maxf(Settings.music_volume, 0.0001))
	assert_almost_eq(
		AudioServer.get_bus_volume_db(index), expected + AudioServiceScript.PAUSE_DUCK_DB, 0.01
	)
	service.call(&"_set_music_duck", 0.0)
	assert_almost_eq(AudioServer.get_bus_volume_db(index), expected, 0.01)
	AudioServer.set_bus_volume_db(index, before)
