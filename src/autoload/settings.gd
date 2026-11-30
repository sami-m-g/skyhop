extends Node
## Player preferences (autoload "Settings"): audio, display, accessibility and input remaps.
## Persisted to user://settings.json and applied live. Every property setter applies the
## value, emits Events.settings_changed(<property name>) and schedules a save.
##
## File format (version 3):
##   {"version": 3,
##    "audio": {"master_volume": 1.0, "music_volume": 0.7, "sfx_volume": 0.9},
##    "display": {"fullscreen": false, "vsync": true},
##    "accessibility": {"reduce_shake": false, ..., "infinite_lives": false},
##    "touch": {"touch_controls": 0, "touch_size": 1.0, "touch_opacity": 0.7,
##              "touch_left_handed": false},
##    "bindings": {"jump": [{"type": "key", ...}, {"type": "joy_button", ...}], ...}}
## "bindings" holds ONLY actions the player remapped; untouched actions follow the project
## defaults, so new default keys reach existing players (v1 stored every action).

const SCHEMA_VERSION: int = 3
const DEFAULT_PATH: String = "user://settings.json"

## Allowed values for game_speed (100%, 80%, 60%), applied via Engine.time_scale.
const GAME_SPEEDS: Array[float] = [1.0, 0.8, 0.6]
## Allowed values for ui_scale.
const UI_SCALES: Array[float] = [1.0, 1.25, 1.5]

## touch_controls modes: AUTO shows the on-screen controls while a touchscreen is the
## current device; ON always shows them; OFF never does.
const TOUCH_AUTO: int = 0
const TOUCH_ON: int = 1
const TOUCH_OFF: int = 2
## Allowed values for touch_size (S / M / L), a multiplier on the button size.
const TOUCH_SIZES: Array[float] = [0.8, 1.0, 1.25]
## Allowed values for touch_opacity, offered by the settings menu.
const TOUCH_OPACITIES: Array[float] = [0.4, 0.55, 0.7, 0.85, 1.0]

const AUDIO_KEYS: Array[StringName] = [&"master_volume", &"music_volume", &"sfx_volume"]
const DISPLAY_KEYS: Array[StringName] = [&"fullscreen", &"vsync"]
const ACCESSIBILITY_KEYS: Array[StringName] = [
	&"reduce_shake",
	&"reduce_flash",
	&"game_speed",
	&"ui_scale",
	&"high_contrast",
	&"jump_toggle_mode",
	&"infinite_lives",
]
const TOUCH_KEYS: Array[StringName] = [
	&"touch_controls",
	&"touch_size",
	&"touch_opacity",
	&"touch_left_handed",
]

## Default value for every setting key above.
const DEFAULTS: Dictionary = {
	&"master_volume": 1.0,
	&"music_volume": 0.7,
	&"sfx_volume": 0.9,
	&"fullscreen": false,
	&"vsync": true,
	&"reduce_shake": false,
	&"reduce_flash": false,
	&"game_speed": 1.0,
	&"ui_scale": 1.0,
	&"high_contrast": false,
	&"jump_toggle_mode": false,
	&"infinite_lives": false,
	&"touch_controls": TOUCH_AUTO,
	&"touch_size": 1.0,
	&"touch_opacity": 0.7,
	&"touch_left_handed": false,
}

const KEY_ALL: StringName = &"all"

# --- Audio (linear 0..1) ---
var master_volume: float = 1.0:
	set(value):
		master_volume = clampf(value, 0.0, 1.0)
		_changed(&"master_volume")
var music_volume: float = 0.7:
	set(value):
		music_volume = clampf(value, 0.0, 1.0)
		_changed(&"music_volume")
var sfx_volume: float = 0.9:
	set(value):
		sfx_volume = clampf(value, 0.0, 1.0)
		_changed(&"sfx_volume")

# --- Display ---
var fullscreen: bool = false:
	set(value):
		fullscreen = value
		_changed(&"fullscreen")
var vsync: bool = true:
	set(value):
		vsync = value
		_changed(&"vsync")

# --- Accessibility ---
## Disables screenshake (see shake_multiplier()).
var reduce_shake: bool = false:
	set(value):
		reduce_shake = value
		_changed(&"reduce_shake")
## Replace flashes/flicker with gentle fades; no full-screen white flashes.
var reduce_flash: bool = false:
	set(value):
		reduce_flash = value
		_changed(&"reduce_flash")
## One of GAME_SPEEDS. The TimeScale autoload applies it to Engine.time_scale.
var game_speed: float = 1.0:
	set(value):
		game_speed = clampf(value, 0.5, 1.0)
		_changed(&"game_speed")
## One of UI_SCALES. UI scenes scale their root Control by this.
var ui_scale: float = 1.0:
	set(value):
		ui_scale = clampf(value, 0.75, 2.0)
		_changed(&"ui_scale")
## Outlines on enemies/hazards (HighContrastOutline) and a colorblind-safe HUD palette.
var high_contrast: bool = false:
	set(value):
		high_contrast = value
		_changed(&"high_contrast")
## When true, a tap of jump gives a full-height jump (no jump cut on release);
## pressing jump again while rising cuts the jump instead.
var jump_toggle_mode: bool = false:
	set(value):
		jump_toggle_mode = value
		_changed(&"jump_toggle_mode")
## Assist: lives are never lost.
var infinite_lives: bool = false:
	set(value):
		infinite_lives = value
		_changed(&"infinite_lives")

# --- Touch (on-screen controls, src/ui/touch) ---
## TOUCH_AUTO, TOUCH_ON or TOUCH_OFF.
var touch_controls: int = TOUCH_AUTO:
	set(value):
		touch_controls = clampi(value, TOUCH_AUTO, TOUCH_OFF)
		_changed(&"touch_controls")
## One of TOUCH_SIZES: multiplier on the on-screen button size.
var touch_size: float = 1.0:
	set(value):
		touch_size = clampf(value, 0.6, 1.5)
		_changed(&"touch_size")
## Opacity of the on-screen buttons (pressed buttons are always fully opaque).
var touch_opacity: float = 0.7:
	set(value):
		touch_opacity = clampf(value, 0.2, 1.0)
		_changed(&"touch_opacity")
## Mirrors the layout: jump and run on the left, movement on the right.
var touch_left_handed: bool = false:
	set(value):
		touch_left_handed = value
		_changed(&"touch_left_handed")

## When false, changes are not written to disk (tests).
var autosave: bool = true

var _path: String = DEFAULT_PATH
var _suspend_notifications: bool = false
var _save_queued: bool = false
## action -> Array of InputEvent, captured from project.godot before remaps are applied.
var _default_bindings: Dictionary[StringName, Array] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_capture_default_bindings()
	load_settings()


## Loads settings (missing file = defaults) and applies everything.
func load_settings(path: String = "") -> void:
	if not path.is_empty():
		_path = path
	from_dict(JsonUtil.read_json_file(_path))


## Writes settings now. An empty path reuses the last path.
func save_settings(path: String = "") -> bool:
	if not path.is_empty():
		_path = path
	_save_queued = false
	return JsonUtil.write_json_file(_path, to_dict())


## Restores every setting and every binding to its default, applies and saves.
func reset_to_defaults() -> void:
	_suspend_notifications = true
	for key: StringName in DEFAULTS:
		set(key, DEFAULTS[key])
	_suspend_notifications = false
	_restore_default_bindings()
	apply_all()
	Events.settings_changed.emit(KEY_ALL)
	Events.bindings_changed.emit(KEY_ALL)
	_request_save()


## Restores only the input bindings.
func reset_bindings() -> void:
	_restore_default_bindings()
	Events.bindings_changed.emit(KEY_ALL)
	_request_save()


## Pushes every value to the engine (audio buses, window mode, time scale listeners).
func apply_all() -> void:
	for key: StringName in DEFAULTS:
		_apply(key)


## Multiplier for screenshake trauma (0.0 when reduce_shake is on).
func shake_multiplier() -> float:
	return 0.0 if reduce_shake else 1.0


func to_dict() -> Dictionary:
	var audio := {}
	for key: StringName in AUDIO_KEYS:
		audio[String(key)] = get(key)
	var display := {}
	for key: StringName in DISPLAY_KEYS:
		display[String(key)] = get(key)
	var accessibility := {}
	for key: StringName in ACCESSIBILITY_KEYS:
		accessibility[String(key)] = get(key)
	var touch := {}
	for key: StringName in TOUCH_KEYS:
		touch[String(key)] = get(key)
	var bindings := {}
	for action: StringName in InputActions.REMAPPABLE:
		var events := _encode_events(get_events(action))
		if events != _encode_events(_default_events(action)):
			bindings[String(action)] = events
	return {
		"version": SCHEMA_VERSION,
		"audio": audio,
		"display": display,
		"accessibility": accessibility,
		"touch": touch,
		"bindings": bindings,
	}


## Applies a settings document (unknown keys ignored, missing keys = defaults).
func from_dict(raw: Dictionary) -> void:
	var source := _migrate(raw)
	_suspend_notifications = true
	var sections: Array[Dictionary] = [
		JsonUtil.get_dict(source, "audio"),
		JsonUtil.get_dict(source, "display"),
		JsonUtil.get_dict(source, "accessibility"),
		JsonUtil.get_dict(source, "touch"),
	]
	for key: StringName in DEFAULTS:
		var fallback: Variant = DEFAULTS[key]
		var value: Variant = fallback
		for section: Dictionary in sections:
			if section.has(String(key)):
				value = section[String(key)]
		if fallback is bool and not (value is bool):
			value = fallback
		elif fallback is int and value is float:
			var as_float: float = value  # JSON numbers come back as floats
			value = roundi(as_float)
		elif fallback is int and not (value is int):
			value = fallback
		elif fallback is float and value is int:
			var as_int: int = value
			value = float(as_int)
		elif fallback is float and not (value is float):
			value = fallback
		set(key, value)
	_suspend_notifications = false
	_restore_default_bindings()
	var bindings := JsonUtil.get_dict(source, "bindings")
	for action: StringName in InputActions.REMAPPABLE:
		var encoded := JsonUtil.get_array(bindings, String(action))
		var events: Array[InputEvent] = []
		for entry: Variant in encoded:
			if entry is Dictionary:
				var entry_dict: Dictionary = entry
				var event := InputEventCodec.dict_to_event(entry_dict)
				if event != null:
					events.append(event)
		if not events.is_empty():
			_set_events(action, events)
	apply_all()
	Events.settings_changed.emit(KEY_ALL)
	Events.bindings_changed.emit(KEY_ALL)


# --- Input remapping -------------------------------------------------------------


## All events currently bound to an action.
func get_events(action: StringName) -> Array[InputEvent]:
	if not InputMap.has_action(action):
		return []
	return InputMap.action_get_events(action)


## The slot-th binding of an action for a device (InputActions.Device), or null.
## Slot 0 is the primary binding shown in the controls menu.
func get_binding(action: StringName, device: int, slot: int = 0) -> InputEvent:
	var matching := _events_for_device(action, device)
	if slot >= 0 and slot < matching.size():
		return matching[slot]
	return null


## Another remappable action already using event, or &"" if none.
func find_conflict(action: StringName, event: InputEvent) -> StringName:
	for other: StringName in InputActions.REMAPPABLE:
		if other == action:
			continue
		for existing: InputEvent in get_events(other):
			if InputEventCodec.events_equal(existing, event):
				return other
	return &""


## Replaces the slot-th binding of the event's device with event (appends if the slot
## is empty). Does not check conflicts; call find_conflict first.
func rebind(action: StringName, event: InputEvent, slot: int = 0) -> void:
	var clean := InputEventCodec.normalize(event)
	if clean == null or not InputMap.has_action(action):
		return
	var device := InputEventCodec.device_of(clean)
	var events := get_events(action)
	var seen := 0
	var replaced := false
	for i: int in events.size():
		if InputEventCodec.device_of(events[i]) == device:
			if seen == slot:
				events[i] = clean
				replaced = true
				break
			seen += 1
	if not replaced:
		events.append(clean)
	_set_events(action, events)
	Events.bindings_changed.emit(action)
	_request_save()


## Rebinds action to event; if another action used event, that action receives the
## binding action had before (a swap). Returns the displaced action or &"".
func rebind_with_swap(action: StringName, event: InputEvent, slot: int = 0) -> StringName:
	var conflict := find_conflict(action, event)
	var device := InputEventCodec.device_of(event)
	var previous := get_binding(action, device, slot)
	rebind(action, event, slot)
	if conflict == &"":
		return &""
	var conflict_events := get_events(conflict)
	var kept: Array[InputEvent] = []
	for existing: InputEvent in conflict_events:
		if InputEventCodec.events_equal(existing, event):
			if previous != null:
				kept.append(previous)
		else:
			kept.append(existing)
	_set_events(conflict, kept)
	Events.bindings_changed.emit(conflict)
	_request_save()
	return conflict


## Display text for the primary binding of action on device, e.g. "Space" or "A".
func get_binding_text(action: StringName, device: int) -> String:
	return InputEventCodec.event_to_text(get_binding(action, device))


func _events_for_device(action: StringName, device: int) -> Array[InputEvent]:
	var matching: Array[InputEvent] = []
	for event: InputEvent in get_events(action):
		if InputEventCodec.device_of(event) == device:
			matching.append(event)
	return matching


func _set_events(action: StringName, events: Array[InputEvent]) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


func _capture_default_bindings() -> void:
	_default_bindings.clear()
	for action: StringName in InputActions.REMAPPABLE:
		var copies: Array = []
		for event: InputEvent in get_events(action):
			copies.append(event.duplicate())
		_default_bindings[action] = copies


func _restore_default_bindings() -> void:
	for action: StringName in _default_bindings:
		var events: Array[InputEvent] = []
		for event: InputEvent in _default_bindings[action]:
			events.append(event.duplicate() as InputEvent)
		_set_events(action, events)


# --- Internals -------------------------------------------------------------------


func _migrate(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	var version := JsonUtil.get_int(out, "version", 1)
	if version < 2:
		out["bindings"] = _drop_stale_default_bindings(JsonUtil.get_dict(out, "bindings"))
	if version < 3:
		# v3 adds the "touch" section. Older files never had one: start from defaults.
		out["touch"] = {}
	out["version"] = SCHEMA_VERSION
	return out


## v1 -> v2: v1 saved every action. An entry whose events are all still in today's defaults
## was never remapped (it is an older default set), so drop it and let current defaults apply.
func _drop_stale_default_bindings(bindings: Dictionary) -> Dictionary:
	var kept := {}
	for key: Variant in bindings:
		var action := StringName(str(key))
		var saved := JsonUtil.get_array(bindings, str(key))
		var defaults := _encode_events(_default_events(action))
		var is_stale := true
		for entry: Variant in saved:
			# Decode + re-encode: JSON turns ints into floats, which Dictionary == treats as
			# different from the int-typed defaults.
			var event: InputEvent = null
			if entry is Dictionary:
				event = InputEventCodec.dict_to_event(entry as Dictionary)
			if event == null or not defaults.has(InputEventCodec.event_to_dict(event)):
				is_stale = false
				break
		if not is_stale:
			kept[str(key)] = saved
	return kept


func _default_events(action: StringName) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	for event: Variant in _default_bindings.get(action, []):
		if event is InputEvent:
			events.append(event as InputEvent)
	return events


func _encode_events(events: Array[InputEvent]) -> Array:
	var out: Array = []
	for event: InputEvent in events:
		var encoded := InputEventCodec.event_to_dict(event)
		if not encoded.is_empty():
			out.append(encoded)
	return out


func _changed(key: StringName) -> void:
	if _suspend_notifications:
		return
	_apply(key)
	Events.settings_changed.emit(key)
	_request_save()


func _apply(key: StringName) -> void:
	match key:
		&"master_volume":
			AudioService.set_bus_volume_linear(AudioService.BUS_MASTER, master_volume)
		&"music_volume":
			AudioService.set_bus_volume_linear(AudioService.BUS_MUSIC, music_volume)
		&"sfx_volume":
			AudioService.set_bus_volume_linear(AudioService.BUS_SFX, sfx_volume)
		&"fullscreen":
			_apply_fullscreen()
		&"vsync":
			_apply_vsync()
		_:
			pass  # Other settings are read by their consumers on settings_changed.


func _apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.window_get_mode()
	var is_full := (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	if fullscreen and not is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not fullscreen and is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _apply_vsync() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != mode:
		DisplayServer.window_set_vsync_mode(mode)


func _request_save() -> void:
	if not autosave or _save_queued:
		return
	_save_queued = true
	_flush_save.call_deferred()


func _flush_save() -> void:
	if _save_queued:
		save_settings()
