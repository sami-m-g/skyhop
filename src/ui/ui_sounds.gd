class_name UiSounds
extends Node
## Theme-agnostic safety net for UI sounds, created by AudioService. It watches the scene
## tree (node_added) and auto-connects every BaseButton's `pressed` to `ui_accept`, and
## gives focus sounds (`ui_move`) to controls outside a UiKit root (UiRootHelper already
## covers controls inside one, with its own quiet window for programmatic focus).
##
## Screens that play an explicit UI sound (UiKit.make_button, Back handlers, ...) win:
## the automatic sound is deferred and dropped when any ui_* sound played just before it
## (AudioService.play_ui_auto), so a button never sounds twice.
## Opt a node out with `node.set_meta(UiSounds.MUTE_META, true)`.

const MUTE_META: StringName = &"skyhop_ui_silent"
const CONNECTED_META: StringName = &"skyhop_ui_sounds"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)


## Connects one control (public so tests and late-built UIs can call it directly).
func attach(control: Control) -> void:
	if control.has_meta(CONNECTED_META) or control.has_meta(MUTE_META):
		return
	control.set_meta(CONNECTED_META, true)
	if control is BaseButton:
		var button := control as BaseButton
		button.pressed.connect(_on_pressed.bind(button))
	if control.focus_mode != Control.FOCUS_NONE:
		control.focus_entered.connect(_on_focus_entered.bind(control))


## True if a UiKit root (which has its own focus sounds) contains this control.
static func is_in_ui_root(node: Node) -> bool:
	var current: Node = node
	while current != null:
		if current.has_meta(UiKit.ROOT_META):
			return true
		current = current.get_parent()
	return false


func _on_node_added(node: Node) -> void:
	if node is Control:
		attach(node as Control)


func _on_pressed(button: BaseButton) -> void:
	if not button.has_meta(MUTE_META):
		AudioService.play_ui_auto.call_deferred(UiKit.SFX_ACCEPT)


func _on_focus_entered(control: Control) -> void:
	if control.has_meta(MUTE_META) or is_in_ui_root(control):
		return
	if control.is_visible_in_tree():
		AudioService.play_ui_auto.call_deferred(UiKit.SFX_MOVE)
