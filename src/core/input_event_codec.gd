class_name InputEventCodec
extends RefCounted
## Pure helpers to serialize InputEvents to JSON-friendly dictionaries and back,
## compare bindings, classify devices, and produce display text for prompts.
##
## Dictionary formats:
##   {"type": "key", "physical_keycode": int, "keycode": int}
##   {"type": "mouse_button", "button_index": int}
##   {"type": "joy_button", "button_index": int}
##   {"type": "joy_motion", "axis": int, "axis_value": float (-1.0 or 1.0)}

const TYPE_KEY: String = "key"
const TYPE_MOUSE_BUTTON: String = "mouse_button"
const TYPE_JOY_BUTTON: String = "joy_button"
const TYPE_JOY_MOTION: String = "joy_motion"

## Minimum stick deflection that counts as a deliberate gamepad input.
const JOY_MOTION_THRESHOLD: float = 0.5

## Labels indexed by JoyButton value (Xbox-style naming).
const JOY_BUTTON_NAMES: Array[String] = [
	"A",
	"B",
	"X",
	"Y",
	"Back",
	"Guide",
	"Start",
	"L3",
	"R3",
	"LB",
	"RB",
	"D-Pad Up",
	"D-Pad Down",
	"D-Pad Left",
	"D-Pad Right",
	"Misc",
	"Paddle 1",
	"Paddle 2",
	"Paddle 3",
	"Paddle 4",
	"Touchpad",
]


## Serializes a supported event. Returns {} for unsupported event types.
static func event_to_dict(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key := event as InputEventKey
		return {
			"type": TYPE_KEY,
			"physical_keycode": int(key.physical_keycode),
			"keycode": int(key.keycode),
		}
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		return {"type": TYPE_MOUSE_BUTTON, "button_index": int(mouse.button_index)}
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		return {"type": TYPE_JOY_BUTTON, "button_index": int(button.button_index)}
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return {
			"type": TYPE_JOY_MOTION,
			"axis": int(motion.axis),
			"axis_value": 1.0 if motion.axis_value >= 0.0 else -1.0,
		}
	return {}


## Deserializes a dictionary made by event_to_dict. Returns null if invalid.
## Events are created with device = -1 so they match every connected device.
static func dict_to_event(data: Dictionary) -> InputEvent:
	var type := JsonUtil.get_string(data, "type", "")
	match type:
		TYPE_KEY:
			var key := InputEventKey.new()
			key.physical_keycode = JsonUtil.get_int(data, "physical_keycode", 0) as Key
			key.keycode = JsonUtil.get_int(data, "keycode", 0) as Key
			if key.physical_keycode == KEY_NONE and key.keycode == KEY_NONE:
				return null
			key.device = -1
			return key
		TYPE_MOUSE_BUTTON:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = JsonUtil.get_int(data, "button_index", 1) as MouseButton
			mouse.device = -1
			return mouse
		TYPE_JOY_BUTTON:
			var button := InputEventJoypadButton.new()
			button.button_index = JsonUtil.get_int(data, "button_index", 0) as JoyButton
			button.device = -1
			return button
		TYPE_JOY_MOTION:
			var motion := InputEventJoypadMotion.new()
			motion.axis = JsonUtil.get_int(data, "axis", 0) as JoyAxis
			motion.axis_value = 1.0 if JsonUtil.get_float(data, "axis_value", 1.0) >= 0.0 else -1.0
			motion.device = -1
			return motion
	return null


## Returns a clean copy suitable for InputMap (no device id, no pressed state).
static func normalize(event: InputEvent) -> InputEvent:
	return dict_to_event(event_to_dict(event))


## True if both events represent the same physical binding.
static func events_equal(a: InputEvent, b: InputEvent) -> bool:
	if a == null or b == null:
		return false
	var da := event_to_dict(a)
	var db := event_to_dict(b)
	if da.is_empty() or db.is_empty():
		return false
	if JsonUtil.get_string(da, "type", "") == TYPE_KEY:
		if JsonUtil.get_string(db, "type", "") != TYPE_KEY:
			return false
		var pa := JsonUtil.get_int(da, "physical_keycode", 0)
		var pb := JsonUtil.get_int(db, "physical_keycode", 0)
		if pa != 0 and pb != 0:
			return pa == pb
		return JsonUtil.get_int(da, "keycode", 0) == JsonUtil.get_int(db, "keycode", 0)
	return da == db


## Which device an event belongs to (InputActions.Device), or -1 if irrelevant
## (mouse motion, small stick drift, unsupported types). Screen touches and drags are TOUCH.
static func device_of(event: InputEvent) -> int:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return InputActions.Device.TOUCH
	if event is InputEventKey or event is InputEventMouseButton:
		return InputActions.Device.KEYBOARD
	if event is InputEventJoypadButton:
		return InputActions.Device.GAMEPAD
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) >= JOY_MOTION_THRESHOLD:
			return InputActions.Device.GAMEPAD
	return -1


## Short display text, e.g. "Space", "A", "D-Pad Left", "Left Stick Right".
static func event_to_text(event: InputEvent) -> String:
	if event == null:
		return "Unbound"
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.physical_keycode != KEY_NONE:
			return key.as_text_physical_keycode()
		return key.as_text_keycode()
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		return "Mouse %d" % int(mouse.button_index)
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		var index := int(button.button_index)
		if index >= 0 and index < JOY_BUTTON_NAMES.size():
			return JOY_BUTTON_NAMES[index]
		return "Button %d" % index
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return _axis_text(int(motion.axis), motion.axis_value)
	return event.as_text()


static func _axis_text(axis: int, value: float) -> String:
	var positive := value >= 0.0
	match axis:
		JOY_AXIS_LEFT_X:
			return "Left Stick Right" if positive else "Left Stick Left"
		JOY_AXIS_LEFT_Y:
			return "Left Stick Down" if positive else "Left Stick Up"
		JOY_AXIS_RIGHT_X:
			return "Right Stick Right" if positive else "Right Stick Left"
		JOY_AXIS_RIGHT_Y:
			return "Right Stick Down" if positive else "Right Stick Up"
		JOY_AXIS_TRIGGER_LEFT:
			return "LT"
		JOY_AXIS_TRIGGER_RIGHT:
			return "RT"
	return "Axis %d" % axis
