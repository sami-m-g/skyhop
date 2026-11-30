extends GutTest
## AudioService: every shipped SFX file loads, every id has a placeholder fallback, bus
## routing, same-frame de-duplication, and the automatic UI sound (UiSounds) yielding to
## a screen's own ui_* sound.

const AudioServiceScript := preload("res://src/autoload/audio_service.gd")

const NEW_SFX_IDS: Array[StringName] = [
	&"hurt", &"die", &"countdown", &"countdown_go", &"shell_bounce"
]


func _make_service() -> Node:
	var service: Node = AudioServiceScript.new()
	add_child_autofree(service)
	return service


func test_every_sfx_file_exists_and_loads() -> void:
	for id: StringName in AudioServiceScript.SFX_PATHS:
		var path: String = AudioServiceScript.SFX_PATHS[id]
		assert_true(ResourceLoader.exists(path), "missing sfx file for %s: %s" % [id, path])
		var stream := load(path) as AudioStream
		assert_not_null(stream, "sfx %s does not load as an AudioStream" % id)
		if stream != null:
			var length := stream.get_length()
			assert_between(length, 0.01, 2.0, "sfx %s length %.2f s" % [id, length])


func test_every_sfx_id_has_a_placeholder_tone() -> void:
	for id: StringName in AudioServiceScript.SFX_PATHS:
		assert_true(AudioServiceScript.PLACEHOLDER_TONES.has(id), "no placeholder for %s" % id)


func test_new_contract_ids_are_registered() -> void:
	for id: StringName in NEW_SFX_IDS:
		assert_true(AudioServiceScript.SFX_PATHS.has(id), "SFX_PATHS lacks %s" % id)


func test_buses_route_to_master() -> void:
	var service := _make_service()
	service.call(&"ensure_buses")
	for bus_name: StringName in [AudioServiceScript.BUS_MUSIC, AudioServiceScript.BUS_SFX]:
		var index := AudioServer.get_bus_index(bus_name)
		assert_ne(index, -1, "bus %s exists" % bus_name)
		assert_eq(AudioServer.get_bus_send(index), AudioServiceScript.BUS_MASTER)
	for child: Node in service.get_children():
		if child is AudioStreamPlayer:
			var player := child as AudioStreamPlayer
			var expected := AudioServiceScript.BUS_SFX
			if not String(player.name).begins_with("Sfx"):
				expected = AudioServiceScript.BUS_MUSIC
			assert_eq(player.bus, expected, "%s bus" % player.name)


func test_ui_auto_sound_yields_to_explicit_ui_sound() -> void:
	var service := _make_service()
	var first: bool = service.call(&"play_ui_auto", &"ui_move")
	assert_true(first, "plays when nothing else did")
	service.call(&"play_sfx", &"ui_accept", 0.0, 0.0)
	var second: bool = service.call(&"play_ui_auto", &"ui_accept")
	assert_false(second, "dropped after an explicit one")


func test_same_sfx_does_not_stack_within_a_frame() -> void:
	var service := _make_service()
	service.call(&"play_sfx", &"coin", 0.0, 0.0)
	service.call(&"play_sfx", &"coin", 0.0, 0.0)
	var playing := 0
	for child: Node in service.get_children():
		var player := child as AudioStreamPlayer
		if player != null and player.bus == AudioServiceScript.BUS_SFX and player.playing:
			playing += 1
	assert_eq(playing, 1)


func test_ui_sounds_attaches_to_buttons_added_to_the_tree() -> void:
	var sounds := UiSounds.new()
	add_child_autofree(sounds)
	var button := Button.new()
	add_child_autofree(button)
	assert_true(button.has_meta(UiSounds.CONNECTED_META))
	var muted := Button.new()
	muted.set_meta(UiSounds.MUTE_META, true)
	add_child_autofree(muted)
	assert_false(muted.has_meta(UiSounds.CONNECTED_META))
