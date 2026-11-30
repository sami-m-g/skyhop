class_name ConfirmDialog
extends Control
## Small modal question with two buttons (focus trapped). ui_cancel picks "cancel".

signal confirmed
signal cancelled

var _message: String = ""
var _confirm_text: String = "OK"
var _cancel_text: String = "Cancel"
var _confirm_button: Button
var _cancel_button: Button
var _done: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


## Configure before adding to the tree.
func setup(message: String, confirm_text: String, cancel_text: String) -> ConfirmDialog:
	_message = message
	_confirm_text = confirm_text
	_cancel_text = cancel_text
	return self


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UiKit.make_dim(self)
	var box := UiKit.make_centered_panel(self, &"ModalPanel", 200.0)
	var label := UiKit.make_label(_message, &"", HORIZONTAL_ALIGNMENT_CENTER)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(190, 0)
	box.add_child(label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_confirm_button = UiKit.make_button(_confirm_text, _on_confirm)
	_confirm_button.custom_minimum_size = Vector2(70, 0)
	row.add_child(_confirm_button)
	_cancel_button = UiKit.make_button(_cancel_text, _on_cancel, UiKit.SFX_BACK)
	_cancel_button.custom_minimum_size = Vector2(70, 0)
	row.add_child(_cancel_button)
	var trapped: Array[Control] = [_confirm_button, _cancel_button]
	UiKit.trap_focus(trapped)
	_confirm_button.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.UI_CANCEL):
		get_viewport().set_input_as_handled()
		AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
		_on_cancel()


func _on_confirm() -> void:
	if _done:
		return
	_done = true
	confirmed.emit()


func _on_cancel() -> void:
	if _done:
		return
	_done = true
	cancelled.emit()
