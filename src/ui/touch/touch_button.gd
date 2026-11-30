class_name TouchButton
extends Control
## One drawn on-screen button: a round parchment plate (touch_plate_<size>[_pressed]) with
## an ink icon (touch_icon_<kind>_<size>). Purely visual; TouchControls owns the input.
## The control's rect is the plate's face; the wooden lip hangs LIP px below it.

## Plate lip and press depth when the manifest has no meta (placeholders).
const DEFAULT_LIP: int = 3
const DEFAULT_PRESS_DEPTH: int = 2

var kind: StringName = &""
var diameter: int = 30
var pressed: bool = false:
	set(value):
		if pressed == value:
			return
		pressed = value
		_apply_alpha()
		queue_redraw()
## Opacity while released; a pressed button is fully opaque so the thumb sees it.
var idle_alpha: float = 0.7:
	set(value):
		idle_alpha = value
		_apply_alpha()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Sets the icon kind (left, right, jump, run, pause) and the plate diameter.
func configure(icon_kind: StringName, plate_size: int) -> void:
	kind = icon_kind
	diameter = plate_size
	queue_redraw()


func plate_id() -> StringName:
	return StringName("touch_plate_%d%s" % [diameter, "_pressed" if pressed else ""])


func icon_id() -> StringName:
	return StringName("touch_icon_%s_%d" % [kind, diameter])


func _draw() -> void:
	var plate := plate_id()
	if not ArtRegistry.has_manifest_sprite(plate):
		_draw_fallback()
		return
	var meta := ArtRegistry.get_sprite_meta(plate)
	var lip := JsonUtil.get_int(meta, "lip", DEFAULT_LIP)
	var depth := JsonUtil.get_int(meta, "press_depth", DEFAULT_PRESS_DEPTH)
	var plate_tex := ArtRegistry.get_texture(plate)
	# Sprites are centred in their sheet cells; put the face's top-left on the rect origin.
	var cell := plate_tex.get_size()
	var origin := Vector2(
		floorf((cell.x - diameter) * 0.5), floorf((cell.y - diameter - lip) * 0.5)
	)
	draw_texture(plate_tex, -origin)
	var icon := icon_id()
	if ArtRegistry.has_manifest_sprite(icon):
		var sink := Vector2(0.0, depth if pressed else 0)
		draw_texture(ArtRegistry.get_texture(icon), -origin + sink)


## Plain shapes when the generated art is missing (never an error).
func _draw_fallback() -> void:
	var radius := diameter * 0.5
	var center := Vector2(radius, radius)
	draw_circle(center, radius, UiPalette.OUTLINE if pressed else Color(0.93, 0.77, 0.54))
	draw_arc(center, radius, 0.0, TAU, 24, UiPalette.OUTLINE, 1.0)


func _apply_alpha() -> void:
	modulate.a = 1.0 if pressed else idle_alpha
