extends GutTest
## Touch input: multitouch bookkeeping (TouchTracker), button layout (TouchLayout), the
## touch device in InputDevice, touch prompt text, the on-screen controls node and the
## persisted Touch settings.

@warning_ignore_start("unsafe_call_argument")

const InputDeviceScript: GDScript = preload("res://src/autoload/input_device.gd")
const VIEW: Vector2 = Vector2(384, 216)
const L: StringName = TouchLayout.LEFT
const R: StringName = TouchLayout.RIGHT
const J: StringName = TouchLayout.JUMP
const RUN: StringName = TouchLayout.RUN

var _settings_snapshot: Dictionary = {}
var _autosave_before: bool = true
var _device_before: int = InputActions.Device.KEYBOARD


func before_all() -> void:
	_autosave_before = Settings.autosave
	Settings.autosave = false
	_settings_snapshot = Settings.to_dict()
	_device_before = InputDevice.current


func after_all() -> void:
	Settings.from_dict(_settings_snapshot)
	Settings.autosave = _autosave_before
	InputDevice.current = _device_before


func after_each() -> void:
	for action: StringName in TouchControls.ACTIONS.values():
		Input.action_release(action)


func _tracker() -> TouchTracker:
	var tracker := TouchTracker.new()
	tracker.set_button(L, InputActions.MOVE_LEFT, Rect2(0, 160, 40, 56))
	tracker.set_button(R, InputActions.MOVE_RIGHT, Rect2(44, 160, 40, 56))
	tracker.set_button(RUN, InputActions.RUN_ACTION, Rect2(300, 160, 40, 56))
	tracker.set_button(J, InputActions.JUMP, Rect2(340, 150, 44, 66))
	return tracker


func _input_device() -> Node:
	var device: Node = InputDeviceScript.new()
	autofree(device)
	return device


# --- TouchTracker -----------------------------------------------------------------------


func test_press_and_release_report_action_edges() -> void:
	var tracker := _tracker()
	var down := tracker.press(0, Vector2(60, 180))
	assert_eq(down.pressed, [InputActions.MOVE_RIGHT] as Array[StringName])
	assert_true(down.released.is_empty())
	assert_true(tracker.is_action_held(InputActions.MOVE_RIGHT))
	var up := tracker.release(0)
	assert_eq(up.released, [InputActions.MOVE_RIGHT] as Array[StringName])
	assert_false(tracker.is_action_held(InputActions.MOVE_RIGHT))


func test_three_fingers_hold_right_run_and_jump_together() -> void:
	var tracker := _tracker()
	tracker.press(0, Vector2(60, 180))
	tracker.press(1, Vector2(320, 180))
	tracker.press(2, Vector2(360, 170))
	assert_eq(tracker.finger_count(), 3)
	for action: StringName in [InputActions.MOVE_RIGHT, InputActions.RUN_ACTION, InputActions.JUMP]:
		assert_true(tracker.is_action_held(action), "%s held" % action)
	var jump_up := tracker.release(2)
	assert_eq(jump_up.released, [InputActions.JUMP] as Array[StringName])
	assert_true(tracker.is_action_held(InputActions.MOVE_RIGHT), "other fingers unaffected")
	assert_true(tracker.is_action_held(InputActions.RUN_ACTION))


func test_touch_outside_every_button_is_ignored() -> void:
	var tracker := _tracker()
	var delta := tracker.press(0, Vector2(190, 60))
	assert_true(delta.is_empty())
	assert_eq(tracker.finger_count(), 0)
	assert_true(tracker.release(0).is_empty(), "unknown finger release is harmless")


func test_sliding_between_buttons_switches_the_action() -> void:
	var tracker := _tracker()
	tracker.press(0, Vector2(20, 180))
	var slide := tracker.move(0, Vector2(60, 180))
	assert_eq(slide.pressed, [InputActions.MOVE_RIGHT] as Array[StringName])
	assert_eq(slide.released, [InputActions.MOVE_LEFT] as Array[StringName])


func test_drifting_off_a_button_keeps_it_held() -> void:
	var tracker := _tracker()
	tracker.press(0, Vector2(360, 170))
	assert_true(tracker.move(0, Vector2(200, 100)).is_empty())
	assert_true(tracker.is_action_held(InputActions.JUMP), "variable jump keeps going")


func test_action_stays_held_until_the_last_finger_lifts() -> void:
	var tracker := _tracker()
	tracker.press(0, Vector2(360, 170))
	var second := tracker.press(1, Vector2(370, 200))
	assert_true(second.is_empty(), "already held: no second press edge")
	assert_true(tracker.release(0).is_empty())
	assert_eq(tracker.release(1).released, [InputActions.JUMP] as Array[StringName])


func test_release_all_lifts_every_finger() -> void:
	var tracker := _tracker()
	tracker.press(0, Vector2(60, 180))
	tracker.press(1, Vector2(360, 170))
	var delta := tracker.release_all()
	assert_eq(delta.released.size(), 2)
	assert_eq(tracker.finger_count(), 0)
	assert_true(tracker.held_actions().is_empty())


func test_overlapping_hit_areas_go_to_the_nearest_centre() -> void:
	var tracker := TouchTracker.new()
	tracker.set_button(&"a", InputActions.MOVE_LEFT, Rect2(0, 0, 50, 50))
	tracker.set_button(&"b", InputActions.MOVE_RIGHT, Rect2(30, 0, 50, 50))
	assert_eq(tracker.button_at(Vector2(35, 25)), &"a")
	assert_eq(tracker.button_at(Vector2(45, 25)), &"b")


# --- TouchLayout --------------------------------------------------------------------------


func test_layout_keeps_buttons_on_screen_with_generous_hit_areas() -> void:
	var full := Rect2(Vector2.ZERO, VIEW)
	for size_idx: int in TouchLayout.BUTTON_SIZES.size():
		var rects := TouchLayout.visual_rects(VIEW, full, size_idx, false)
		for id: StringName in rects:
			var visual := rects[id]
			assert_true(full.encloses(visual), "%s on screen (size %d)" % [id, size_idx])
			var hit := TouchLayout.hit_rect(id, visual, VIEW)
			assert_true(hit.encloses(visual), "%s hit area covers the drawing" % id)
			assert_gt(hit.size.x, visual.size.x, "%s hit area is larger" % id)
			assert_gte(minf(hit.size.x, hit.size.y), 30.0, "%s hit area >= 30 units" % id)


func test_layout_puts_movement_left_and_actions_right() -> void:
	var rects := TouchLayout.visual_rects(VIEW, Rect2(Vector2.ZERO, VIEW), 1, false)
	assert_lt(rects[L].position.x, rects[R].position.x)
	assert_lt(rects[R].end.x, VIEW.x * 0.5)
	assert_gt(rects[RUN].position.x, VIEW.x * 0.5)
	assert_lt(rects[J].position.y, rects[RUN].position.y, "jump sits a little higher")
	assert_lt(rects[TouchLayout.PAUSE].position.y, 40.0, "pause in the top corner")


func test_left_handed_mirrors_the_button_clusters() -> void:
	var rects := TouchLayout.visual_rects(VIEW, Rect2(Vector2.ZERO, VIEW), 1, true)
	assert_lt(rects[J].end.x, VIEW.x * 0.5)
	assert_gt(rects[L].position.x, VIEW.x * 0.5)
	assert_lt(rects[L].position.x, rects[R].position.x, "Left stays left of Right")


func test_layout_respects_the_safe_rect() -> void:
	var safe := Rect2(20, 0, VIEW.x - 40, VIEW.y - 10)
	var rects := TouchLayout.visual_rects(VIEW, safe, 2, false)
	for id: StringName in rects:
		assert_true(safe.encloses(rects[id]), "%s inside the safe area" % id)


func test_safe_rect_ignores_insets_covered_by_letterbox_bars() -> void:
	# A 2532x1170 phone: 384x216 scaled x5 = 1920x1080 leaves 306 px bars at the sides.
	var notch := TouchLayout.safe_rect(VIEW, Vector2(2532, 1170), Vector4(141, 0, 141, 63), true)
	assert_eq(notch.position.x, 0.0, "the side bars are wider than the notch")
	assert_eq(notch.size.x, VIEW.x)
	assert_eq(notch.end.y, VIEW.y - 4.0, "home bar: (63 - 45) / 5 rounds up to 4")
	var tight := TouchLayout.safe_rect(VIEW, Vector2(1920, 1080), Vector4(50, 0, 0, 0), true)
	assert_eq(tight.position.x, 10.0)


func test_safe_rect_with_fractional_scale_keeps_clear_of_the_home_indicator() -> void:
	# iPhone 15 landscape, fractional: 2556x1179 -> scale 1179/216 = 5.458, no bar at the
	# bottom, so the whole 63 px home-indicator inset counts: ceil(63 / 5.458) = 12.
	var insets := Vector4(177, 0, 177, 63)
	var frac := TouchLayout.safe_rect(VIEW, Vector2(2556, 1179), insets, false)
	assert_eq(frac.end.y, VIEW.y - 12.0)
	# Flooring the scale to 5 would invent a 49.5 px bar and leave only 3 units.
	var floored := TouchLayout.safe_rect(VIEW, Vector2(2556, 1179), insets, true)
	assert_eq(floored.end.y, VIEW.y - 3.0)


func test_controls_follow_the_live_stretch_mode() -> void:
	var controls := TouchControls.new()
	add_child_autofree(controls)
	var root := get_tree().root
	var before := root.content_scale_stretch
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	assert_false(controls.call(&"_integer_scale"), "fractional at runtime")
	root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	assert_true(controls.call(&"_integer_scale"))
	root.content_scale_stretch = before


func test_size_index_matches_setting_multipliers() -> void:
	assert_eq(TouchLayout.size_index(0.8), 0)
	assert_eq(TouchLayout.size_index(1.0), 1)
	assert_eq(TouchLayout.size_index(1.25), 2)


# --- Device switching -------------------------------------------------------------------


func _touch(pressed: bool, index: int = 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = pressed
	return event


func test_screen_touch_switches_to_touch_and_emits() -> void:
	var device := _input_device()
	device.set(&"current", InputActions.Device.KEYBOARD)
	watch_signals(Events)
	assert_true(device.call(&"handle_event", _touch(true)))
	assert_eq(device.get(&"current"), InputActions.Device.TOUCH)
	assert_true(device.call(&"is_touch"))
	assert_signal_emitted_with_parameters(
		Events, "input_device_changed", [InputActions.Device.TOUCH]
	)
	var drag := InputEventScreenDrag.new()
	assert_false(device.call(&"handle_event", drag), "already touch: no second emit")
	assert_signal_emit_count(Events, "input_device_changed", 1)


func test_key_and_gamepad_switch_back_from_touch() -> void:
	var device := _input_device()
	device.set(&"current", InputActions.Device.TOUCH)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	assert_true(device.call(&"handle_event", key))
	assert_eq(device.get(&"current"), InputActions.Device.KEYBOARD)
	device.set(&"current", InputActions.Device.TOUCH)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	assert_true(device.call(&"handle_event", pad))
	assert_eq(device.get(&"current"), InputActions.Device.GAMEPAD)


func test_mouse_emulated_from_touch_does_not_switch_to_keyboard() -> void:
	var device := _input_device()
	device.set(&"current", InputActions.Device.TOUCH)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.device = InputEvent.DEVICE_ID_EMULATION
	assert_false(device.call(&"handle_event", click))
	assert_eq(device.get(&"current"), InputActions.Device.TOUCH)
	assert_false(device.call(&"handle_event", _touch(false)), "finger lifts never switch")


func test_codec_classifies_touch_events() -> void:
	assert_eq(InputEventCodec.device_of(_touch(true)), InputActions.Device.TOUCH)
	assert_eq(InputEventCodec.device_of(InputEventScreenDrag.new()), InputActions.Device.TOUCH)
	assert_true(InputEventCodec.event_to_dict(_touch(true)).is_empty(), "never a binding")


# --- Prompts ----------------------------------------------------------------------------


func test_touch_prompts_use_button_labels_and_tap() -> void:
	var device := _input_device()
	device.set(&"current", InputActions.Device.TOUCH)
	assert_eq(
		device.call(&"format_prompt", "Press {jump} to jump. Hold it to jump higher!"),
		"Tap [JUMP] to jump. Hold it to jump higher!"
	)
	assert_eq(
		device.call(&"format_prompt", "Walk with {move_left} and {move_right}"),
		"Walk with [<] and [>]"
	)
	assert_eq(device.call(&"format_prompt", "Hold {run_action} to run"), "Hold [RUN] to run")


func test_touch_prompts_are_ascii_only() -> void:
	for action: StringName in InputActions.REMAPPABLE:
		var label := InputActions.get_touch_label(action)
		for i: int in label.length():
			assert_lt(label.unicode_at(i), 127, "%s label is ASCII" % action)


func test_keyboard_prompts_are_unchanged() -> void:
	var device := _input_device()
	device.set(&"current", InputActions.Device.KEYBOARD)
	var text: String = device.call(&"format_prompt", "Press {jump} to jump")
	assert_true(text.begins_with("Press [Space"), text)


func test_input_glyph_text_for_touch() -> void:
	assert_eq(InputGlyph.text_for(InputActions.JUMP, InputActions.Device.TOUCH), "JUMP")
	assert_eq(InputGlyph.text_for(InputActions.MOVE_LEFT, InputActions.Device.TOUCH), "<")


# --- TouchControls node -------------------------------------------------------------------


func _controls() -> TouchControls:
	Settings.touch_controls = Settings.TOUCH_ON
	var controls := TouchControls.new()
	add_child_autofree(controls)
	return controls


func _touch_at(controls: TouchControls, id: StringName, index: int, pressed: bool) -> void:
	var event := _touch(pressed, index)
	event.position = controls.tracker.get_hit(id).get_center()
	controls.call(&"_input", event)


func test_visibility_rule() -> void:
	var touch := InputActions.Device.TOUCH
	var keys := InputActions.Device.KEYBOARD
	assert_true(TouchControls.should_show(Settings.TOUCH_AUTO, touch))
	assert_false(TouchControls.should_show(Settings.TOUCH_AUTO, keys))
	assert_true(TouchControls.should_show(Settings.TOUCH_ON, keys))
	assert_false(TouchControls.should_show(Settings.TOUCH_OFF, touch))


func test_controls_press_and_release_real_actions() -> void:
	var controls := _controls()
	assert_true(controls.visible)
	_touch_at(controls, R, 0, true)
	_touch_at(controls, J, 1, true)
	assert_true(Input.is_action_pressed(InputActions.MOVE_RIGHT))
	assert_true(Input.is_action_pressed(InputActions.JUMP))
	_touch_at(controls, J, 1, false)
	assert_false(Input.is_action_pressed(InputActions.JUMP))
	assert_true(Input.is_action_pressed(InputActions.MOVE_RIGHT), "right still held")


func test_pause_and_hiding_release_held_actions() -> void:
	var controls := _controls()
	_touch_at(controls, R, 0, true)
	_touch_at(controls, RUN, 1, true)
	Events.game_paused.emit(true)
	assert_false(controls.visible, "hidden under the pause menu")
	assert_false(Input.is_action_pressed(InputActions.MOVE_RIGHT))
	assert_false(Input.is_action_pressed(InputActions.RUN_ACTION))
	Events.game_paused.emit(false)
	assert_true(controls.visible)
	_touch_at(controls, J, 2, true)
	Settings.touch_controls = Settings.TOUCH_OFF
	assert_false(controls.visible)
	assert_false(Input.is_action_pressed(InputActions.JUMP), "turning them off releases")


func test_focus_loss_releases_held_actions() -> void:
	var controls := _controls()
	_touch_at(controls, L, 0, true)
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(Input.is_action_pressed(InputActions.MOVE_LEFT))


# --- Settings persistence ---------------------------------------------------------------


func _through_json(data: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(data))
	return parsed if parsed is Dictionary else {}


func test_touch_settings_round_trip_through_json() -> void:
	Settings.reset_to_defaults()
	Settings.touch_controls = Settings.TOUCH_OFF
	Settings.touch_size = 1.25
	Settings.touch_opacity = 0.4
	Settings.touch_left_handed = true
	var saved := _through_json(Settings.to_dict())
	assert_true(saved.has("touch"), "own section in the file")
	Settings.reset_to_defaults()
	assert_eq(Settings.touch_controls, Settings.TOUCH_AUTO)
	Settings.from_dict(saved)
	assert_eq(Settings.touch_controls, Settings.TOUCH_OFF)
	assert_true(Settings.touch_controls is int, "JSON float comes back as int")
	assert_almost_eq(Settings.touch_size, 1.25, 0.0001)
	assert_almost_eq(Settings.touch_opacity, 0.4, 0.0001)
	assert_true(Settings.touch_left_handed)


func test_touch_settings_survive_a_real_file() -> void:
	DirAccess.make_dir_recursive_absolute("user://test_tmp")
	var path := "user://test_tmp/touch_settings.json"
	Settings.reset_to_defaults()
	Settings.touch_size = 0.8
	Settings.touch_left_handed = true
	assert_true(Settings.save_settings(path))
	Settings.reset_to_defaults()
	Settings.load_settings(path)
	assert_almost_eq(Settings.touch_size, 0.8, 0.0001)
	assert_true(Settings.touch_left_handed)
	DirAccess.remove_absolute(path)


func test_v2_file_migrates_with_touch_defaults() -> void:
	var v2 := {"version": 2, "accessibility": {"reduce_flash": true}}
	Settings.from_dict(_through_json(v2))
	assert_true(Settings.reduce_flash, "older sections still load")
	assert_eq(Settings.touch_controls, Settings.TOUCH_AUTO)
	assert_almost_eq(Settings.touch_size, 1.0, 0.0001)
	assert_false(Settings.touch_left_handed)
	assert_eq(Settings.to_dict().get("version"), Settings.SCHEMA_VERSION)


func test_invalid_touch_values_fall_back_or_clamp() -> void:
	Settings.from_dict({"version": 3, "touch": {"touch_controls": "always", "touch_size": 9.0}})
	assert_eq(Settings.touch_controls, Settings.TOUCH_AUTO)
	assert_almost_eq(Settings.touch_size, 1.5, 0.0001)
	Settings.touch_controls = 99
	assert_eq(Settings.touch_controls, Settings.TOUCH_OFF)


func test_option_cycler_tap_on_left_arrow_steps_back() -> void:
	assert_eq(OptionCycler.click_direction(5.0, 90.0), -1, "left third is the < arrow")
	assert_eq(OptionCycler.click_direction(45.0, 90.0), 1)
	assert_eq(OptionCycler.click_direction(85.0, 90.0), 1)
	assert_eq(OptionCycler.click_direction(5.0, 0.0), 1, "unsized button steps forward")
