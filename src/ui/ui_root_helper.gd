class_name UiRootHelper
extends Node
## Added by UiKit.setup_root under a UI root Control. Applies the UiTheme (swapping to the
## high-contrast variant live) and plays `ui_move` when focus moves between controls that
## belong to this root (nested UI roots handle their own controls).

const QUIET_MS: int = 150

var _root: Control
var _quiet_until_ms: int = 0


func _ready() -> void:
	_root = get_parent() as Control
	if _root == null:
		push_warning("UiRootHelper must be a child of a Control")
		return
	_apply_theme()
	_quiet_until_ms = Time.get_ticks_msec() + QUIET_MS
	Events.settings_changed.connect(_on_settings_changed)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


## Suppresses the next focus sound (use before programmatic grab_focus()).
func quiet() -> void:
	_quiet_until_ms = Time.get_ticks_msec() + QUIET_MS


func _apply_theme() -> void:
	_root.theme = UiTheme.get_theme(Settings.high_contrast)


func _on_settings_changed(key: StringName) -> void:
	if key == &"high_contrast" or key == Settings.KEY_ALL:
		_apply_theme()


func _on_focus_changed(control: Control) -> void:
	if Time.get_ticks_msec() < _quiet_until_ms or not _owns(control):
		return
	if control.is_visible_in_tree():
		AudioService.play_sfx(UiKit.SFX_MOVE, 0.0, -4.0)


func _owns(control: Control) -> bool:
	var node: Node = control
	while node != null:
		if node.has_meta(UiKit.ROOT_META):
			return node == _root
		node = node.get_parent()
	return false
