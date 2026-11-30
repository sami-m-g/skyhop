extends GutTest
## Settings: defaults, validation, serialization (including remaps), conflicts and reset.
## Uses the Settings autoload (it owns the InputMap remaps) with autosave off, and restores
## the original settings and bindings afterwards.

# GUT asserts take untyped (Variant) arguments, and Godot 4.7 reports passing any
# Variant value (dictionary lookups, JSON data) as unsafe_call_argument.
@warning_ignore_start("unsafe_call_argument")

const KEYBOARD: int = InputActions.Device.KEYBOARD
const GAMEPAD: int = InputActions.Device.GAMEPAD

var _snapshot: Dictionary = {}
var _autosave_before: bool = true


func before_all() -> void:
	_autosave_before = Settings.autosave
	Settings.autosave = false
	_snapshot = Settings.to_dict()


func after_all() -> void:
	Settings.from_dict(_snapshot)
	Settings.autosave = _autosave_before


func before_each() -> void:
	Settings.reset_to_defaults()


func _key(physical: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = physical
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


func _physical_of(event: InputEvent) -> Key:
	var key := event as InputEventKey
	return key.physical_keycode if key != null else KEY_NONE


## JSON turns ints into floats; a real save/load goes through this.
func _through_json(data: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(data))
	return parsed if parsed is Dictionary else {}


func test_defaults_match_declared_table() -> void:
	for key: StringName in Settings.DEFAULTS:
		assert_eq(Settings.get(key), Settings.DEFAULTS[key], "default for %s" % key)
	assert_eq(Settings.shake_multiplier(), 1.0)


func test_every_remappable_action_has_keyboard_and_gamepad_defaults() -> void:
	for action: StringName in InputActions.REMAPPABLE:
		assert_not_null(Settings.get_binding(action, KEYBOARD), "%s keyboard" % action)
		assert_not_null(Settings.get_binding(action, GAMEPAD), "%s gamepad" % action)


func test_values_are_clamped() -> void:
	Settings.master_volume = 2.0
	Settings.sfx_volume = -1.0
	Settings.game_speed = 0.1
	assert_eq(Settings.master_volume, 1.0)
	assert_eq(Settings.sfx_volume, 0.0)
	assert_eq(Settings.game_speed, 0.5)


func test_reduce_shake_zeroes_the_shake_multiplier() -> void:
	Settings.reduce_shake = true
	assert_eq(Settings.shake_multiplier(), 0.0)


func test_setter_emits_settings_changed_with_the_key() -> void:
	watch_signals(Events)
	Settings.high_contrast = true
	assert_signal_emitted_with_parameters(Events, "settings_changed", [&"high_contrast"])


func test_values_round_trip_through_json() -> void:
	Settings.music_volume = 0.25
	Settings.reduce_flash = true
	Settings.game_speed = 0.8
	Settings.ui_scale = 1.5
	Settings.jump_toggle_mode = true
	var saved := _through_json(Settings.to_dict())
	assert_eq(
		saved.get("version"), float(Settings.SCHEMA_VERSION), "JSON numbers come back as floats"
	)
	Settings.reset_to_defaults()
	Settings.from_dict(saved)
	assert_almost_eq(Settings.music_volume, 0.25, 0.0001)
	assert_true(Settings.reduce_flash)
	assert_almost_eq(Settings.game_speed, 0.8, 0.0001)
	assert_almost_eq(Settings.ui_scale, 1.5, 0.0001)
	assert_true(Settings.jump_toggle_mode)


func test_remap_round_trips_through_json() -> void:
	Settings.rebind(InputActions.JUMP, _key(KEY_K))
	Settings.rebind(InputActions.JUMP, _pad(JOY_BUTTON_Y))
	assert_eq(_physical_of(Settings.get_binding(InputActions.JUMP, KEYBOARD)), KEY_K)
	var saved := _through_json(Settings.to_dict())
	Settings.reset_to_defaults()
	assert_eq(_physical_of(Settings.get_binding(InputActions.JUMP, KEYBOARD)), KEY_SPACE)
	Settings.from_dict(saved)
	assert_eq(_physical_of(Settings.get_binding(InputActions.JUMP, KEYBOARD)), KEY_K)
	var pad := Settings.get_binding(InputActions.JUMP, GAMEPAD) as InputEventJoypadButton
	assert_not_null(pad)
	if pad != null:
		assert_eq(pad.button_index, JOY_BUTTON_Y)


func test_rebind_replaces_only_the_requested_slot_and_device() -> void:
	var gamepad_before := Settings.get_binding(InputActions.JUMP, GAMEPAD)
	var second_key := Settings.get_binding(InputActions.JUMP, KEYBOARD, 1)
	Settings.rebind(InputActions.JUMP, _key(KEY_K), 0)
	assert_eq(_physical_of(Settings.get_binding(InputActions.JUMP, KEYBOARD, 0)), KEY_K)
	var second_after := Settings.get_binding(InputActions.JUMP, KEYBOARD, 1)
	var gamepad_after := Settings.get_binding(InputActions.JUMP, GAMEPAD)
	assert_true(InputEventCodec.events_equal(second_after, second_key), "slot 1 untouched")
	assert_true(InputEventCodec.events_equal(gamepad_after, gamepad_before), "pad untouched")


func test_find_conflict_detects_other_actions_only() -> void:
	var a_key := _key(KEY_A)  # default move_left
	assert_eq(Settings.find_conflict(InputActions.JUMP, a_key), InputActions.MOVE_LEFT)
	assert_eq(Settings.find_conflict(InputActions.MOVE_LEFT, a_key), &"", "own binding is fine")
	assert_eq(Settings.find_conflict(InputActions.JUMP, _key(KEY_F12)), &"")


func test_rebind_with_swap_gives_the_old_binding_to_the_other_action() -> void:
	var displaced := Settings.rebind_with_swap(InputActions.JUMP, _key(KEY_A))
	assert_eq(displaced, InputActions.MOVE_LEFT)
	assert_eq(_physical_of(Settings.get_binding(InputActions.JUMP, KEYBOARD)), KEY_A)
	var left_keys: Array[Key] = []
	for event: InputEvent in Settings.get_events(InputActions.MOVE_LEFT):
		left_keys.append(_physical_of(event))
	assert_has(left_keys, KEY_SPACE, "move_left received jump's old key")
	assert_does_not_have(left_keys, KEY_A)
	assert_eq(Settings.find_conflict(InputActions.JUMP, _key(KEY_A)), &"")


func test_reset_restores_values_and_bindings() -> void:
	Settings.sfx_volume = 0.1
	Settings.infinite_lives = true
	Settings.rebind(InputActions.PAUSE, _key(KEY_K))
	Settings.reset_to_defaults()
	assert_almost_eq(Settings.sfx_volume, 0.9, 0.0001)
	assert_false(Settings.infinite_lives)
	assert_eq(_physical_of(Settings.get_binding(InputActions.PAUSE, KEYBOARD)), KEY_ESCAPE)


func test_reset_bindings_keeps_values() -> void:
	Settings.sfx_volume = 0.3
	Settings.rebind(InputActions.JUMP, _key(KEY_K))
	Settings.reset_bindings()
	assert_eq(_physical_of(Settings.get_binding(InputActions.JUMP, KEYBOARD)), KEY_SPACE)
	assert_almost_eq(Settings.sfx_volume, 0.3, 0.0001)


func test_invalid_or_missing_values_fall_back_to_defaults() -> void:
	(
		Settings
		. from_dict(
			{
				"audio": {"master_volume": "loud", "music_volume": 1},
				"accessibility": {"high_contrast": "yes", "unknown_option": true},
			}
		)
	)
	assert_eq(Settings.master_volume, 1.0)
	assert_eq(Settings.music_volume, 1.0, "ints are accepted as floats")
	assert_false(Settings.high_contrast)
	assert_eq(Settings.ui_scale, 1.0)


func test_untouched_bindings_are_not_saved() -> void:
	var bindings: Dictionary = Settings.to_dict().get("bindings", {})
	assert_true(bindings.is_empty(), "only remapped actions are persisted")


func test_v1_file_with_old_default_jump_picks_up_new_default_keys() -> void:
	# v1 saved every action; this is the pre-Up/W default jump set (Space, Z, pad A).
	var v1 := {
		"version": 1,
		"bindings":
		{
			"jump":
			[
				{"type": "key", "physical_keycode": KEY_SPACE, "keycode": 0},
				{"type": "key", "physical_keycode": KEY_Z, "keycode": 0},
				{"type": "joy_button", "button_index": JOY_BUTTON_A},
			],
		},
	}
	Settings.from_dict(_through_json(v1))
	var texts: Array[String] = []
	for event: InputEvent in Settings.get_events(InputActions.JUMP):
		texts.append(event.as_text())
	assert_has(texts, "Up", "new default Up arrow applies after migration")
	assert_has(texts, "W - Physical", "new default W applies after migration")


func test_v1_file_keeps_genuine_remaps() -> void:
	var v1 := {
		"version": 1,
		"bindings": {"jump": [{"type": "key", "physical_keycode": KEY_J, "keycode": 0}]},
	}
	Settings.from_dict(_through_json(v1))
	var events := Settings.get_events(InputActions.JUMP)
	assert_eq(events.size(), 1)
	assert_eq((events[0] as InputEventKey).physical_keycode, KEY_J)
