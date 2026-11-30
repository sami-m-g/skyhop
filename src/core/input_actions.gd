class_name InputActions
extends RefCounted
## Input action names as constants. Never use raw action strings elsewhere.
## Default bindings live in project.godot; remaps are persisted by the Settings autoload.

## Device kinds reported by the InputDevice autoload and Events.input_device_changed.
## TOUCH = a touchscreen driving the on-screen controls (src/ui/touch); never remappable.
enum Device { KEYBOARD = 0, GAMEPAD = 1, TOUCH = 2 }

const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const MOVE_DOWN: StringName = &"move_down"
const JUMP: StringName = &"jump"
## Hold to run; press to throw a seed shot while powered.
const RUN_ACTION: StringName = &"run_action"
const PAUSE: StringName = &"pause"
## F3: toggles the DebugOverlay autoload.
const DEBUG_TOGGLE: StringName = &"debug_toggle"

const UI_ACCEPT: StringName = &"ui_accept"
const UI_CANCEL: StringName = &"ui_cancel"
const UI_UP: StringName = &"ui_up"
const UI_DOWN: StringName = &"ui_down"
const UI_LEFT: StringName = &"ui_left"
const UI_RIGHT: StringName = &"ui_right"

## Actions shown (in this order) on the Controls tab of the settings menu.
const REMAPPABLE: Array[StringName] = [
	MOVE_LEFT,
	MOVE_RIGHT,
	MOVE_DOWN,
	JUMP,
	RUN_ACTION,
	PAUSE,
]

## Prompt labels for the on-screen touch buttons (ASCII only: the pixel font has no arrows).
const _TOUCH_LABELS: Dictionary = {
	&"move_left": "<",
	&"move_right": ">",
	&"move_down": "v",
	&"jump": "JUMP",
	&"run_action": "RUN",
	&"pause": "PAUSE",
	&"ui_accept": "Tap",
	&"ui_cancel": "Back",
}

const _DISPLAY_NAMES: Dictionary = {
	&"move_left": "Move Left",
	&"move_right": "Move Right",
	&"move_down": "Crouch / Down",
	&"jump": "Jump",
	&"run_action": "Run / Throw",
	&"pause": "Pause",
	&"debug_toggle": "Debug Overlay",
	&"ui_accept": "Confirm",
	&"ui_cancel": "Back",
}


## Human-readable label for an action, for menus and prompts.
static func get_display_name(action: StringName) -> String:
	var value: Variant = _DISPLAY_NAMES.get(action, "")
	if value is String:
		var text: String = value
		if not text.is_empty():
			return text
	return String(action).capitalize()


## Label of an action's on-screen touch button ("JUMP", "<"), or "" when it has none.
static func get_touch_label(action: StringName) -> String:
	var value: Variant = _TOUCH_LABELS.get(action, "")
	return value if value is String else ""
