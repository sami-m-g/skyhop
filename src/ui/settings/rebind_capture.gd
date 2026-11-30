class_name RebindCapture
extends Control
## Modal "Press a key..." overlay used by the Controls tab. Captures the next key (keyboard
## column) or gamepad button / stick direction (gamepad column). Esc cancels, and so does a
## timeout so gamepad-only players are never stuck. Consumes all input while open.

signal captured(event: InputEvent)
signal cancelled

const TIMEOUT: float = 5.0
## Ignore input briefly so the press that opened the modal is not captured.
const ARM_DELAY_MS: int = 200

var action: StringName = &""
var device: int = InputActions.Device.KEYBOARD

var _armed_at_ms: int = 0
var _time_left: float = TIMEOUT
var _title: Label
var _countdown: Label
var _finished: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


## Configure before adding to the tree.
func setup(target_action: StringName, target_device: int) -> RebindCapture:
	action = target_action
	device = target_device
	return self


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UiKit.make_dim(self)
	var box := UiKit.make_centered_panel(self, &"ModalPanel", 200.0)
	var what := "a key" if device == InputActions.Device.KEYBOARD else "a button"
	_title = UiKit.make_label(
		"Press %s for\n%s" % [what, InputActions.get_display_name(action)],
		&"HeaderLabel",
		HORIZONTAL_ALIGNMENT_CENTER
	)
	box.add_child(_title)
	_countdown = UiKit.make_label("", &"SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_countdown)
	_armed_at_ms = Time.get_ticks_msec() + ARM_DELAY_MS
	get_viewport().gui_release_focus()
	_update_countdown()


func _process(delta: float) -> void:
	if _finished:
		return
	# Real time: unaffected by pause and Engine.time_scale.
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_time_left -= real_delta
	_update_countdown()
	if _time_left <= 0.0:
		_cancel()


func _input(event: InputEvent) -> void:
	if _finished:
		return
	if event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() < _armed_at_ms or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventScreenTouch:
		_cancel()  # A tap can never be a binding: let touch players back out.
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
			_cancel()
			return
	var event_device := InputEventCodec.device_of(event)
	if event_device != device or event is InputEventMouseButton:
		return
	_finished = true
	captured.emit(InputEventCodec.normalize(event))


func _update_countdown() -> void:
	var how := "Tap" if InputDevice.is_touch() else "Esc"
	_countdown.text = "%s to cancel (%d)" % [how, ceili(maxf(_time_left, 0.0))]


func _cancel() -> void:
	if _finished:
		return
	_finished = true
	AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
	cancelled.emit()
