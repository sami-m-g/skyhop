class_name OptionCycler
extends Button
## Gamepad-friendly option picker shown as "< 100% >". Left/right (ui_left/ui_right)
## step through options while focused; accept / click cycles forward.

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


func _gui_input(event: InputEvent) -> void:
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
