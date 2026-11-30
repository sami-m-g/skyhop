class_name InputGlyph
extends Label
## A Label that shows input prompts for the current device and re-renders itself on
## Events.input_device_changed / bindings_changed. Template tokens are action names in
## braces: "{jump} Jump  {ui_cancel} Back" -> "[Space] Jump  [Esc] Back" or "[A] Jump ...".
##
## Static helpers can be used without a node: InputGlyph.text_for(&"jump") -> "A".

## Gamepad labels (generic Xbox-style), indexed by JoyButton.
const PAD_LABELS: Dictionary[int, String] = {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_BACK: "Select",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_UP: "D-Pad Up",
	JOY_BUTTON_DPAD_DOWN: "D-Pad Down",
	JOY_BUTTON_DPAD_LEFT: "D-Pad Left",
	JOY_BUTTON_DPAD_RIGHT: "D-Pad Right",
}

## Prompt template, e.g. "{ui_accept} Select   {ui_cancel} Back".
@export var template: String = "":
	set(value):
		template = value
		refresh()

## Key and button hints mean nothing on a touchscreen (menus are tapped), so by default the
## label hides itself while InputDevice is TOUCH.
@export var hide_on_touch: bool = true:
	set(value):
		hide_on_touch = value
		refresh()


func _ready() -> void:
	Events.input_device_changed.connect(_on_input_changed)
	Events.bindings_changed.connect(_on_input_changed)
	refresh()


## Re-renders the template for the current device.
func refresh() -> void:
	if not is_inside_tree():
		return
	text = format(template)
	visible = not (hide_on_touch and InputDevice.is_touch())


## Display text for an action's primary binding on device (-1 = current device).
## Falls back to the other device when the action has no binding on this one.
## On TOUCH, actions with an on-screen button use its label ("JUMP", "<").
static func text_for(action: StringName, device: int = -1) -> String:
	var wanted := InputDevice.current if device < 0 else device
	if wanted == InputActions.Device.TOUCH:
		var touch := InputActions.get_touch_label(action)
		if not touch.is_empty():
			return touch
		wanted = InputActions.Device.KEYBOARD
	var event := Settings.get_binding(action, wanted)
	if event == null:
		var other := (
			InputActions.Device.GAMEPAD
			if wanted == InputActions.Device.KEYBOARD
			else InputActions.Device.KEYBOARD
		)
		event = Settings.get_binding(action, other)
	if event == null:
		event = _first_event(action, wanted)
	return event_text(event)


## Display text for a single event ("Space", "A", "LB", "Left Stick Left", "Unbound").
static func event_text(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		var index := int(button.button_index)
		if PAD_LABELS.has(index):
			return PAD_LABELS[index]
	return InputEventCodec.event_to_text(event)


## Replaces every {action} token with "[label]" for the current device.
static func format(text_template: String, device: int = -1) -> String:
	var result := text_template
	var search_from := 0
	while true:
		var open := result.find("{", search_from)
		if open == -1:
			break
		var close := result.find("}", open)
		if close == -1:
			break
		var action := StringName(result.substr(open + 1, close - open - 1))
		if InputMap.has_action(action):
			var label := "[%s]" % text_for(action, device)
			result = result.substr(0, open) + label + result.substr(close + 1)
			search_from = open + label.length()
		else:
			search_from = close + 1
	return result


## First event of an action matching device (covers ui_* actions, which Settings does not
## remap but which still need prompts).
static func _first_event(action: StringName, device: int) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	var fallback: InputEvent = null
	for event: InputEvent in InputMap.action_get_events(action):
		var event_device := InputEventCodec.device_of(event)
		if event_device == device:
			return event
		if fallback == null and event_device != -1:
			fallback = event
	return fallback


func _on_input_changed(_value: Variant) -> void:
	refresh()
