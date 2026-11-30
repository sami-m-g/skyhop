class_name SettingsMenu
extends Control
## Settings overlay with tabs Audio, Controls, Accessibility, Video and Touch. Every widget reads
## from and writes to the Settings autoload and applies live. Fully keyboard/gamepad
## navigable: explicit focus neighbors, LB/RB (or Q/E) switch tabs, ui_cancel closes.
## Opened by the title screen and pause menu via UiKit.open_settings_overlay(); emits
## `closed` and frees itself. If it is the current scene, closing returns to the title.

signal closed

const TAB_AUDIO: int = 0
const TAB_CONTROLS: int = 1
const TAB_ACCESSIBILITY: int = 2
const TAB_VIDEO: int = 3
const TAB_TOUCH: int = 4
const TOUCH_MODE_LABELS: Array[String] = ["Auto", "On", "Off"]
const TOUCH_SIZE_LABELS: Array[String] = ["Small", "Medium", "Large"]
const PREVIEW_INTERVAL_MS: int = 140
const PANEL_SIZE: Vector2 = Vector2(320, 196)

const AUDIO_ROWS: Array[Array] = [
	[&"master_volume", "Master", &"coin"],
	[&"music_volume", "Music", &"ui_accept"],
	[&"sfx_volume", "Sound FX", &"jump"],
]
const TOGGLE_ROWS: Array[Array] = [
	[&"reduce_shake", "Reduce screen shake"],
	[&"reduce_flash", "Reduce flashing"],
	[&"high_contrast", "High contrast"],
	[&"jump_toggle_mode", "Tap jump = full jump"],
	[&"infinite_lives", "Infinite lives"],
]

var _tabs: TabContainer
var _back_button: Button
var _status: Label
## Per tab: Array[Control] of the main focus column, top to bottom.
var _tab_focus: Array[Array] = [[], [], [], [], []]
var _sliders: Dictionary[StringName, HSlider] = {}
var _slider_values: Dictionary[StringName, Label] = {}
var _toggles: Dictionary[StringName, CheckButton] = {}
var _speed_cycler: OptionCycler
var _scale_cycler: OptionCycler
var _vsync_toggle: CheckButton
var _touch_mode_cycler: OptionCycler
var _touch_size_cycler: OptionCycler
var _touch_opacity_cycler: OptionCycler
var _key_buttons: Dictionary[StringName, Button] = {}
var _pad_buttons: Dictionary[StringName, Button] = {}
var _reset_bindings_button: Button
var _modal: Control
var _focus_before_modal: Control
var _last_preview_ms: int = 0
var _closing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UiKit.setup_root(self)
	_build()
	_refresh_all()
	Events.settings_changed.connect(_on_settings_changed)
	Events.bindings_changed.connect(_on_bindings_changed)
	_tabs.tab_changed.connect(_on_tab_changed)
	_wire_tab(_tabs.current_tab)
	_tabs.get_tab_bar().grab_focus.call_deferred()


## Closes the menu (same as Back).
func close() -> void:
	if _closing:
		return
	_closing = true
	if get_tree().current_scene == self:
		SceneRouter.change_scene(ScenePaths.TITLE)
		return
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if _modal != null:
		return
	if event.is_action_pressed(InputActions.UI_CANCEL):
		get_viewport().set_input_as_handled()
		AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
		close()
		return
	var direction := _tab_switch_direction(event)
	if direction != 0:
		get_viewport().set_input_as_handled()
		_tabs.current_tab = posmod(_tabs.current_tab + direction, _tabs.get_tab_count())
		_tabs.get_tab_bar().grab_focus()


func _tab_switch_direction(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.is_pressed():
		var button := event as InputEventJoypadButton
		if button.button_index == JOY_BUTTON_LEFT_SHOULDER:
			return -1
		if button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			return 1
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key := event as InputEventKey
		if key.physical_keycode == KEY_Q:
			return -1
		if key.physical_keycode == KEY_E:
			return 1
	return 0


# --- Building ----------------------------------------------------------------------


func _build() -> void:
	UiKit.make_dim(self)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	center.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.add_child(UiKit.make_label("Settings", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.focus_mode = Control.FOCUS_NONE
	_tabs.get_tab_bar().focus_mode = Control.FOCUS_ALL
	column.add_child(_tabs)
	_tabs.add_child(_build_audio_tab())
	_tabs.add_child(_build_controls_tab())
	_tabs.add_child(_build_accessibility_tab())
	_tabs.add_child(_build_video_tab())
	_tabs.add_child(_build_touch_tab())

	var footer := HBoxContainer.new()
	column.add_child(footer)
	var hint := InputGlyph.new()
	hint.theme_type_variation = &"SmallLabel"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	hint.template = "Q/E or LB/RB: tabs   {ui_cancel} Back"
	_status = UiKit.make_label("", &"SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	footer.add_child(_status)
	_back_button = UiKit.make_button("Back", close, UiKit.SFX_BACK)
	_back_button.custom_minimum_size = Vector2(60, 0)
	footer.add_child(_back_button)


## Returns [scroll, grid]: the tab page and the 2-column grid inside it.
func _make_page(page_name: String) -> Array[Control]:
	var scroll := ScrollContainer.new()
	scroll.name = page_name
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var page: Array[Control] = [scroll, grid]
	return page


func _row_label(grid: GridContainer, text: String) -> void:
	var label := UiKit.make_label(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)


func _build_audio_tab() -> Control:
	var page := _make_page("Audio")
	var grid := page[1] as GridContainer
	grid.columns = 3
	for row: Array in AUDIO_ROWS:
		var key: StringName = row[0]
		var title: String = row[1]
		var preview: StringName = row[2]
		_row_label(grid, title)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(120, 12)
		slider.focus_mode = Control.FOCUS_ALL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_volume_changed.bind(key, preview))
		grid.add_child(slider)
		var value_label := UiKit.make_label("100%", &"SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		value_label.custom_minimum_size = Vector2(28, 0)
		grid.add_child(value_label)
		_sliders[key] = slider
		_slider_values[key] = value_label
		_tab_focus[TAB_AUDIO].append(slider)
	return page[0]


func _build_controls_tab() -> Control:
	var page := _make_page("Controls")
	var grid := page[1] as GridContainer
	grid.columns = 3
	_row_label(grid, "Action")
	grid.add_child(UiKit.make_label("Keyboard", &"SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	grid.add_child(UiKit.make_label("Gamepad", &"SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	for action: StringName in InputActions.REMAPPABLE:
		_row_label(grid, InputActions.get_display_name(action))
		var key_button := _make_binding_button(action, InputActions.Device.KEYBOARD)
		grid.add_child(key_button)
		_key_buttons[action] = key_button
		var pad_button := _make_binding_button(action, InputActions.Device.GAMEPAD)
		grid.add_child(pad_button)
		_pad_buttons[action] = pad_button
		_tab_focus[TAB_CONTROLS].append(key_button)
	_reset_bindings_button = UiKit.make_button("Reset Defaults", _on_reset_bindings)
	grid.add_child(_reset_bindings_button)
	_tab_focus[TAB_CONTROLS].append(_reset_bindings_button)
	return page[0]


func _make_binding_button(action: StringName, device: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(84, 0)
	button.focus_mode = Control.FOCUS_ALL
	button.clip_text = true
	var device_name := "keyboard" if device == InputActions.Device.KEYBOARD else "gamepad"
	button.tooltip_text = "Rebind %s (%s)" % [InputActions.get_display_name(action), device_name]
	button.pressed.connect(_start_capture.bind(action, device, button))
	return button


func _build_accessibility_tab() -> Control:
	var page := _make_page("Accessibility")
	var grid := page[1] as GridContainer
	for row: Array in TOGGLE_ROWS:
		var key: StringName = row[0]
		var title: String = row[1]
		_row_label(grid, title)
		var toggle := _make_toggle()
		toggle.toggled.connect(_on_toggle_changed.bind(key))
		grid.add_child(toggle)
		_toggles[key] = toggle
		_tab_focus[TAB_ACCESSIBILITY].append(toggle)
	_row_label(grid, "Game speed")
	_speed_cycler = OptionCycler.new().setup(_percent_labels(Settings.GAME_SPEEDS), 0)
	_speed_cycler.option_changed.connect(_on_speed_changed)
	grid.add_child(_speed_cycler)
	_tab_focus[TAB_ACCESSIBILITY].append(_speed_cycler)
	_row_label(grid, "UI scale")
	_scale_cycler = OptionCycler.new().setup(_percent_labels(Settings.UI_SCALES), 0)
	_scale_cycler.option_changed.connect(_on_scale_changed)
	grid.add_child(_scale_cycler)
	_tab_focus[TAB_ACCESSIBILITY].append(_scale_cycler)
	return page[0]


func _build_video_tab() -> Control:
	var page := _make_page("Video")
	var grid := page[1] as GridContainer
	if _is_desktop():
		_row_label(grid, "Fullscreen")
		var fullscreen := _make_toggle()
		fullscreen.toggled.connect(_on_toggle_changed.bind(&"fullscreen"))
		grid.add_child(fullscreen)
		_toggles[&"fullscreen"] = fullscreen
		_tab_focus[TAB_VIDEO].append(fullscreen)
	_row_label(grid, "VSync")
	_vsync_toggle = _make_toggle()
	_vsync_toggle.toggled.connect(_on_vsync_toggled)
	grid.add_child(_vsync_toggle)
	_tab_focus[TAB_VIDEO].append(_vsync_toggle)
	return page[0]


func _build_touch_tab() -> Control:
	var page := _make_page("Touch")
	var grid := page[1] as GridContainer
	_row_label(grid, "Show controls")
	_touch_mode_cycler = OptionCycler.new().setup(TOUCH_MODE_LABELS, 0)
	_touch_mode_cycler.option_changed.connect(
		func(index: int) -> void: Settings.touch_controls = index
	)
	grid.add_child(_touch_mode_cycler)
	_tab_focus[TAB_TOUCH].append(_touch_mode_cycler)
	_row_label(grid, "Button size")
	_touch_size_cycler = OptionCycler.new().setup(TOUCH_SIZE_LABELS, 1)
	_touch_size_cycler.option_changed.connect(
		func(index: int) -> void: Settings.touch_size = Settings.TOUCH_SIZES[index]
	)
	grid.add_child(_touch_size_cycler)
	_tab_focus[TAB_TOUCH].append(_touch_size_cycler)
	_row_label(grid, "Opacity")
	_touch_opacity_cycler = OptionCycler.new().setup(_percent_labels(Settings.TOUCH_OPACITIES), 2)
	_touch_opacity_cycler.option_changed.connect(
		func(index: int) -> void: Settings.touch_opacity = Settings.TOUCH_OPACITIES[index]
	)
	grid.add_child(_touch_opacity_cycler)
	_tab_focus[TAB_TOUCH].append(_touch_opacity_cycler)
	_row_label(grid, "Left-handed")
	var left_handed := _make_toggle()
	left_handed.toggled.connect(_on_toggle_changed.bind(&"touch_left_handed"))
	grid.add_child(left_handed)
	_toggles[&"touch_left_handed"] = left_handed
	_tab_focus[TAB_TOUCH].append(left_handed)
	return page[0]


func _make_toggle() -> CheckButton:
	var toggle := CheckButton.new()
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.custom_minimum_size = Vector2(64, 0)
	toggle.toggled.connect(
		func(on: bool) -> void:
			_set_toggle_text(toggle, on)
			AudioService.play_sfx(UiKit.SFX_ACCEPT, 0.0, -3.0)
	)
	return toggle


func _set_toggle_text(toggle: CheckButton, on: bool) -> void:
	# Never color-only: the state is spelled out.
	toggle.text = "On" if on else "Off"


func _percent_labels(values: Array[float]) -> Array[String]:
	var labels: Array[String] = []
	for value: float in values:
		labels.append("%d%%" % roundi(value * 100.0))
	return labels


static func _is_desktop() -> bool:
	return not OS.has_feature("web") and not OS.has_feature("mobile")


# --- Focus wiring ------------------------------------------------------------------


func _wire_tab(index: int) -> void:
	var tab_bar := _tabs.get_tab_bar()
	var items: Array[Control] = []
	items.assign(_tab_focus[index])
	if items.is_empty():
		tab_bar.focus_neighbor_bottom = tab_bar.get_path_to(_back_button)
		_back_button.focus_neighbor_top = _back_button.get_path_to(tab_bar)
		return
	UiKit.chain_vertical(items, false)
	var first := items[0]
	var last := items[items.size() - 1]
	first.focus_neighbor_top = first.get_path_to(tab_bar)
	first.focus_previous = first.focus_neighbor_top
	last.focus_neighbor_bottom = last.get_path_to(_back_button)
	last.focus_next = last.focus_neighbor_bottom
	tab_bar.focus_neighbor_bottom = tab_bar.get_path_to(first)
	tab_bar.focus_next = tab_bar.focus_neighbor_bottom
	_back_button.focus_neighbor_top = _back_button.get_path_to(last)
	_back_button.focus_previous = _back_button.focus_neighbor_top
	_back_button.focus_neighbor_bottom = _back_button.get_path_to(tab_bar)
	_back_button.focus_next = _back_button.focus_neighbor_bottom
	_back_button.focus_neighbor_left = _back_button.get_path_to(_back_button)
	_back_button.focus_neighbor_right = _back_button.get_path_to(_back_button)
	if index == TAB_CONTROLS:
		_wire_binding_columns()


func _wire_binding_columns() -> void:
	var pads: Array[Control] = []
	for action: StringName in InputActions.REMAPPABLE:
		var key_button := _key_buttons[action]
		var pad_button := _pad_buttons[action]
		pads.append(pad_button)
		key_button.focus_neighbor_right = key_button.get_path_to(pad_button)
		key_button.focus_neighbor_left = key_button.get_path_to(pad_button)
		pad_button.focus_neighbor_left = pad_button.get_path_to(key_button)
		pad_button.focus_neighbor_right = pad_button.get_path_to(key_button)
	UiKit.chain_vertical(pads, false)
	var tab_bar := _tabs.get_tab_bar()
	pads[0].focus_neighbor_top = pads[0].get_path_to(tab_bar)
	var last_pad := pads[pads.size() - 1]
	last_pad.focus_neighbor_bottom = last_pad.get_path_to(_reset_bindings_button)
	# Tab order (focus_next) walks each row: key -> pad -> next key.
	for i: int in InputActions.REMAPPABLE.size():
		var action := InputActions.REMAPPABLE[i]
		var key_button := _key_buttons[action]
		var pad_button := _pad_buttons[action]
		key_button.focus_next = key_button.get_path_to(pad_button)
		pad_button.focus_previous = pad_button.get_path_to(key_button)
		var next: Control = _reset_bindings_button
		if i + 1 < InputActions.REMAPPABLE.size():
			next = _key_buttons[InputActions.REMAPPABLE[i + 1]]
		pad_button.focus_next = pad_button.get_path_to(next)


# --- Refresh from Settings -----------------------------------------------------------


func _refresh_all() -> void:
	for key: StringName in _sliders:
		_refresh_slider(key)
	for key: StringName in _toggles:
		var toggle := _toggles[key]
		var on: bool = Settings.get(key)
		toggle.set_pressed_no_signal(on)
		_set_toggle_text(toggle, on)
	_speed_cycler.set_selected_no_signal(_nearest_index(Settings.GAME_SPEEDS, Settings.game_speed))
	_scale_cycler.set_selected_no_signal(_nearest_index(Settings.UI_SCALES, Settings.ui_scale))
	_vsync_toggle.set_pressed_no_signal(Settings.vsync)
	_set_toggle_text(_vsync_toggle, Settings.vsync)
	_refresh_touch()
	_refresh_bindings()


func _refresh_touch() -> void:
	_touch_mode_cycler.set_selected_no_signal(Settings.touch_controls)
	_touch_size_cycler.set_selected_no_signal(
		_nearest_index(Settings.TOUCH_SIZES, Settings.touch_size)
	)
	_touch_opacity_cycler.set_selected_no_signal(
		_nearest_index(Settings.TOUCH_OPACITIES, Settings.touch_opacity)
	)


func _refresh_slider(key: StringName) -> void:
	var value: float = Settings.get(key)
	_sliders[key].set_value_no_signal(value)
	_slider_values[key].text = "%d%%" % roundi(value * 100.0)


func _refresh_bindings() -> void:
	for action: StringName in InputActions.REMAPPABLE:
		var key_event := Settings.get_binding(action, InputActions.Device.KEYBOARD)
		var pad_event := Settings.get_binding(action, InputActions.Device.GAMEPAD)
		_key_buttons[action].text = InputGlyph.event_text(key_event)
		_pad_buttons[action].text = InputGlyph.event_text(pad_event)


static func _nearest_index(values: Array[float], value: float) -> int:
	var best := 0
	for i: int in values.size():
		if absf(values[i] - value) < absf(values[best] - value):
			best = i
	return best


func _on_settings_changed(key: StringName) -> void:
	if key == Settings.KEY_ALL:
		_refresh_all()
	elif _sliders.has(key):
		_refresh_slider(key)
	elif _toggles.has(key):
		var on: bool = Settings.get(key)
		_toggles[key].set_pressed_no_signal(on)
		_set_toggle_text(_toggles[key], on)
	elif String(key).begins_with("touch_"):
		_refresh_touch()


func _on_bindings_changed(_action: StringName) -> void:
	_refresh_bindings()


# --- Widget callbacks ------------------------------------------------------------------


func _on_tab_changed(index: int) -> void:
	AudioService.play_sfx(UiKit.SFX_MOVE, 0.0, -4.0)
	_wire_tab(index)


func _on_volume_changed(value: float, key: StringName, preview: StringName) -> void:
	Settings.set(key, value)
	_slider_values[key].text = "%d%%" % roundi(value * 100.0)
	var now := Time.get_ticks_msec()
	if now - _last_preview_ms >= PREVIEW_INTERVAL_MS:
		_last_preview_ms = now
		if key == &"music_volume":
			AudioService.preview_music_volume()  # plays on the Music bus, not SFX
		else:
			AudioService.play_sfx(preview, 0.0)


func _on_toggle_changed(on: bool, key: StringName) -> void:
	Settings.set(key, on)


func _on_speed_changed(index: int) -> void:
	Settings.game_speed = Settings.GAME_SPEEDS[index]


func _on_scale_changed(index: int) -> void:
	Settings.ui_scale = Settings.UI_SCALES[index]


func _on_vsync_toggled(on: bool) -> void:
	Settings.vsync = on


func _on_reset_bindings() -> void:
	Settings.reset_bindings()
	_show_status("Controls reset to defaults")


func _show_status(text: String) -> void:
	_status.text = text
	_status.modulate.a = 1.0
	var tween := _status.create_tween()
	tween.tween_interval(2.5)
	tween.tween_property(_status, ^"modulate:a", 0.0, 0.5)


# --- Rebinding ------------------------------------------------------------------------


func _start_capture(action: StringName, device: int, origin: Button) -> void:
	if _modal != null:
		return
	_focus_before_modal = origin
	var capture := RebindCapture.new().setup(action, device)
	capture.captured.connect(_on_captured.bind(action))
	capture.cancelled.connect(_close_modal)
	_open_modal(capture)


func _on_captured(event: InputEvent, action: StringName) -> void:
	_close_modal()
	if event == null:
		return
	var conflict := Settings.find_conflict(action, event)
	var label := InputGlyph.event_text(event)
	if conflict == &"":
		Settings.rebind(action, event)
		AudioService.play_sfx(UiKit.SFX_ACCEPT, 0.0)
		_show_status("%s: %s" % [InputActions.get_display_name(action), label])
		return
	var message := (
		"%s is already used by %s.\nSwap the two bindings?"
		% [label, InputActions.get_display_name(conflict)]
	)
	var dialog := ConfirmDialog.new().setup(message, "Swap", "Cancel")
	dialog.confirmed.connect(_on_swap_confirmed.bind(action, event, conflict))
	dialog.cancelled.connect(_close_modal)
	_open_modal(dialog)


func _on_swap_confirmed(action: StringName, event: InputEvent, conflict: StringName) -> void:
	_close_modal()
	Settings.rebind_with_swap(action, event)
	_show_status(
		(
			"Swapped %s and %s"
			% [InputActions.get_display_name(action), InputActions.get_display_name(conflict)]
		)
	)


func _open_modal(modal: Control) -> void:
	_modal = modal
	add_child(modal)


func _close_modal() -> void:
	if _modal != null:
		_modal.queue_free()
		_modal = null
	if _focus_before_modal != null and is_instance_valid(_focus_before_modal):
		_focus_before_modal.grab_focus.call_deferred()
