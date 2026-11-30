extends Node
## Tracks the last-used input device (autoload "InputDevice") so prompts can show keyboard,
## gamepad or touch labels, and the on-screen touch controls know when to appear.
## Emits Events.input_device_changed(device) on switches.

## Max keyboard keys listed in gameplay prompts ("[Space / Up]"); gamepads show one button.
const MAX_KEYBOARD_LABELS: int = 2

## InputActions.Device value of the last device used.
var current: int = InputActions.Device.KEYBOARD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Phones and tablets start in touch mode so the on-screen controls show before the
	# first tap inside a level.
	if is_mobile_platform():
		current = InputActions.Device.TOUCH


func _input(event: InputEvent) -> void:
	handle_event(event)


## Switches to the event's device if it is a deliberate input. Returns true on a switch.
func handle_event(event: InputEvent) -> bool:
	var device := device_for_event(event)
	if device == -1 or device == current:
		return false
	set_device(device)
	return true


## Sets the current device and emits Events.input_device_changed when it changes.
func set_device(device: int) -> void:
	if device == current:
		return
	current = device
	Events.input_device_changed.emit(current)


func is_gamepad() -> bool:
	return current == InputActions.Device.GAMEPAD


func is_touch() -> bool:
	return current == InputActions.Device.TOUCH


## The device an event should switch to, or -1 when it should not switch (mouse buttons
## emulated from a touch, button or finger releases, motion, small stick drift).
static func device_for_event(event: InputEvent) -> int:
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return -1
	if event is InputEventJoypadButton and not event.is_pressed():
		return -1
	if event is InputEventScreenTouch and not event.is_pressed():
		return -1
	return InputEventCodec.device_of(event)


## True on phones and tablets (native mobile, or a touch browser on Android / iOS / iPadOS).
## Same rule as RotateOverlay (see Handheld), so an iPad starts in touch mode too.
static func is_mobile_platform() -> bool:
	return Handheld.detect()


## True when the device has a touchscreen (mobile, or a touch-capable desktop screen).
static func has_touchscreen() -> bool:
	if is_mobile_platform():
		return true
	if DisplayServer.get_name() == "headless":
		return false
	return DisplayServer.is_touchscreen_available()


## Label for the action's primary binding on the current device (falls back to the
## other device), e.g. "Space", "A", "D-Pad Left", or the touch button ("JUMP", "<").
## With max_labels > 1 on keyboard, lists the first bindings joined by " / " ("Space / Up").
func get_action_label(action: StringName, max_labels: int = 1) -> String:
	var device := current
	if device == InputActions.Device.TOUCH:
		var touch := InputActions.get_touch_label(action)
		if not touch.is_empty():
			return touch
		device = InputActions.Device.KEYBOARD
	if Settings.get_binding(action, device) == null:
		device = (
			InputActions.Device.KEYBOARD
			if device == InputActions.Device.GAMEPAD
			else InputActions.Device.GAMEPAD
		)
	var count := max_labels if device == InputActions.Device.KEYBOARD else 1
	var labels: Array[String] = []
	for slot: int in range(maxi(count, 1)):
		var event := Settings.get_binding(action, device, slot)
		if event == null:
			break
		labels.append(InputEventCodec.event_to_text(event))
	return " / ".join(labels)


## Replaces {action} tokens with bracketed labels for the current device:
## "Press {jump} to jump" -> "Press [Space / Up] to jump", "Press [A] to jump", or on touch
## "Tap [JUMP] to jump" ("Press {" reads "Tap {" for touch buttons).
## Gameplay actions list up to MAX_KEYBOARD_LABELS keys; ui_accept / ui_cancel list one.
## Re-format on Events.input_device_changed / bindings_changed to stay up to date.
func format_prompt(template: String) -> String:
	var text := template
	if is_touch():
		text = text.replace("Press {", "Tap {").replace("press {", "tap {")
	var actions: Array[StringName] = []
	actions.append_array(InputActions.REMAPPABLE)
	actions.append(InputActions.UI_ACCEPT)
	actions.append(InputActions.UI_CANCEL)
	for action: StringName in actions:
		var token := "{%s}" % action
		if text.contains(token):
			var max_labels := MAX_KEYBOARD_LABELS if action in InputActions.REMAPPABLE else 1
			text = text.replace(token, "[%s]" % get_action_label(action, max_labels))
	return text
