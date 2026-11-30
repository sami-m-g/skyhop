class_name OptionCycler
extends Button
## Gamepad-friendly option picker shown as "< 100% >". Left/right (ui_left/ui_right)
## step through options while focused; accept cycles forward. A click or tap on the left
## third (the "<" arrow) steps back, anywhere else steps forward.

signal option_changed(index: int)

var options: Array[String] = []
var selected: int = 0:
	set(value):
		selected = value
		_update_text()


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(80, 0)
	pressed.connect(func() -> void: step(1))


func setup(option_labels: Array[String], index: int) -> OptionCycler:
	options = option_labels
	selected = clampi(index, 0, maxi(0, options.size() - 1))
	return self


## Sets the selection without emitting option_changed.
func set_selected_no_signal(index: int) -> void:
	selected = clampi(index, 0, maxi(0, options.size() - 1))


func step(direction: int) -> void:
	if options.is_empty() or disabled:
		return
	selected = posmod(selected + direction, options.size())
	AudioService.play_sfx(UiKit.SFX_MOVE, 0.0, -4.0)
	option_changed.emit(selected)


## Pure rule: a press at local x on a button width wide steps back on the left third.
static func click_direction(x: float, width: float) -> int:
	return -1 if width > 0.0 and x < width / 3.0 else 1


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		if click_direction(click.position.x, size.x) < 0 and not disabled:
			grab_focus()
			step(-1)
			accept_event()
			return
	if event.is_action_pressed(InputActions.UI_LEFT, true):
		step(-1)
		accept_event()
	elif event.is_action_pressed(InputActions.UI_RIGHT, true):
		step(1)
		accept_event()


func _update_text() -> void:
	if options.is_empty():
		text = "-"
		return
	text = "<  %s  >" % options[clampi(selected, 0, options.size() - 1)]
