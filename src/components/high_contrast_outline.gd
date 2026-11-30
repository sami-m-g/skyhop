class_name HighContrastOutline
extends Node
## Accessibility helper. Add as a child of a CanvasItem (Sprite2D, AnimatedSprite2D).
## While Settings.high_contrast is on, the parent gets an outline shader; it is restored
## when the setting is turned off. Updates live via Events.settings_changed.

@export var outline_color: Color = Color(1.0, 0.92, 0.2, 1.0)

var _target: CanvasItem
var _original_material: Material
var _applied: bool = false


func _ready() -> void:
	_target = get_parent() as CanvasItem
	if _target == null:
		push_warning("HighContrastOutline must be a child of a CanvasItem")
		return
	Events.settings_changed.connect(_on_settings_changed)
	_apply()


func _on_settings_changed(key: StringName) -> void:
	if key == &"high_contrast" or key == Settings.KEY_ALL:
		_apply()


func _apply() -> void:
	if Settings.high_contrast and not _applied:
		_original_material = _target.material
		var cell := ArtRegistry.cell_size_of(_target)
		_target.material = ArtRegistry.make_outline_material(outline_color, cell)
		_applied = true
	elif not Settings.high_contrast and _applied:
		_target.material = _original_material
		_applied = false
