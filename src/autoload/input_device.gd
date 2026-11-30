extends Node
## Tracks the last-used input device (autoload "InputDevice") so prompts can show
## keyboard or gamepad glyphs. Emits Events.input_device_changed(device) on switches.

## Max keyboard keys listed in gameplay prompts ("[Space / Up]"); gamepads show one button.
const MAX_KEYBOARD_LABELS: int = 2

## InputActions.Device value of the last device used.
var current: int = InputActions.Device.KEYBOARD


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	var device := InputEventCodec.device_of(event)
	if device == -1 or device == current:
		return
	if event is InputEventJoypadButton and not event.is_pressed():
		return
	current = device
	Events.input_device_changed.emit(current)


func is_gamepad() -> bool:
	return current == InputActions.Device.GAMEPAD


## Label for the action's primary binding on the current device (falls back to the
## other device), e.g. "Space", "A", "D-Pad Left". With max_labels > 1 on keyboard, lists
## the first bindings joined by " / " (e.g. "Space / Up").
func get_action_label(action: StringName, max_labels: int = 1) -> String:
	var device := current
	if Settings.get_binding(action, device) == null:
		device = InputActions.Device.KEYBOARD if is_gamepad() else InputActions.Device.GAMEPAD
	var count := max_labels if device == InputActions.Device.KEYBOARD else 1
	var labels: Array[String] = []
	for slot: int in range(maxi(count, 1)):
		var event := Settings.get_binding(action, device, slot)
		if event == null:
			break
		labels.append(InputEventCodec.event_to_text(event))
	return " / ".join(labels)


## Replaces {action} tokens with bracketed labels for the current device:
## "Press {jump} to jump" -> "Press [Space / Up] to jump" or "Press [A] to jump".
## Gameplay actions list up to MAX_KEYBOARD_LABELS keys; ui_accept / ui_cancel list one.
## Re-format on Events.input_device_changed / bindings_changed to stay up to date.
func format_prompt(template: String) -> String:
	var text := template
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
