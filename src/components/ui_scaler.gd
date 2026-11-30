class_name UiScaler
extends Node
## Accessibility helper. Add as a child of a full-rect root Control of a UI scene.
## Scales that Control by Settings.ui_scale and shrinks its size so it still fills the
## viewport (layouts reflow instead of overflowing). Updates live.

var _target: Control


func _ready() -> void:
	_target = get_parent() as Control
	if _target == null:
		push_warning("UiScaler must be a child of a Control")
		return
	Events.settings_changed.connect(_on_settings_changed)
	get_viewport().size_changed.connect(apply)
	apply.call_deferred()


## Re-applies the current Settings.ui_scale.
func apply() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var factor := maxf(0.1, Settings.ui_scale)
	_target.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_target.position = Vector2.ZERO
	_target.scale = Vector2(factor, factor)
	_target.size = _target.get_viewport_rect().size / factor


func _on_settings_changed(key: StringName) -> void:
	if key == &"ui_scale" or key == Settings.KEY_ALL:
		apply()
