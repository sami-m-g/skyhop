class_name PostFx
extends CanvasLayer
## Full-screen "lighting and grade" pass: a per-theme colour tint, a soft tinted vignette,
## a gentle top-left key light and an optional very light scanline (CRT) filter.
## It multiplies everything drawn on lower canvas layers (world, backdrop), and sits under
## the HUD (layer 10) and menus. Cheap: one quad, no screen-texture read.
##
##   var post := PostFx.install(level, data.theme)   # once per level / menu
##   post.set_theme(&"dusk")
##   post.flash(Color(1, 1, 0.8), 0.3)               # additive screen flash (power-up)
##
## Accessibility: high_contrast turns the grade and vignette off; reduce_flash turns
## flash() into a faint, slow fade. Scanlines are OFF by default; they follow
## Settings.crt_filter when that setting exists, else PostFx.scanlines_default.

const LAYER: int = 5
const SHADER: Shader = preload("res://src/fx/post_fx.gdshader")
const SCANLINE_STRENGTH: float = 0.12
## theme -> [tint, vignette colour, vignette strength, key-light strength]
const GRADES: Dictionary = {
	&"meadow": [Color(1.0, 0.985, 0.95), Color(0.5, 0.36, 0.55), 0.32, 0.05],
	&"dusk": [Color(0.97, 0.93, 1.0), Color(0.3, 0.22, 0.48), 0.45, 0.07],
	&"menu": [Color(1.0, 0.99, 0.97), Color(0.45, 0.35, 0.55), 0.28, 0.03],
}

## Used when Settings has no `crt_filter` property.
static var scanlines_default: bool = false

var theme: StringName = &"meadow"

var _grade: ColorRect
var _flash: ColorRect
var _material: ShaderMaterial
var _scanlines: bool = false
var _flash_tween: Tween


## Creates the pass under host. theme: "meadow"/"dusk" (or the "grass"/"sky" aliases),
## or "menu" for front-end screens.
static func install(host: Node, level_theme: StringName = &"meadow") -> PostFx:
	var post := PostFx.new()
	post.name = "PostFx"
	post.theme = level_theme
	host.add_child(post)
	return post


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_grade = _make_rect("Grade")
	_grade.material = _material
	_flash = _make_rect("Flash")
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flash.material = add
	_flash.visible = false
	_scanlines = _setting_scanlines()
	Events.settings_changed.connect(_on_settings_changed)
	_apply()


func set_theme(value: StringName) -> void:
	theme = value
	if is_inside_tree():
		_apply()


func set_scanlines(on: bool) -> void:
	_scanlines = on
	if is_inside_tree():
		_apply()


func is_grading() -> bool:
	return _grade != null and _grade.visible


func get_shader_material() -> ShaderMaterial:
	return _material


## Brief additive flash of the whole screen. With reduce_flash it is faint and slow.
func flash(color: Color = Color(1.0, 0.95, 0.8), duration: float = 0.25) -> void:
	if _flash == null:
		return
	var peak := 0.35
	if Settings.reduce_flash:
		peak = 0.08
		duration *= 2.0
	if _flash_tween != null:
		_flash_tween.kill()
	_flash.visible = true
	_flash.color = Color(color, peak)
	_flash_tween = create_tween().set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash, ^"color:a", 0.0, duration)
	_flash_tween.tween_callback(_flash.hide)


static func grade_for(theme_name: StringName) -> Array:
	var key := theme_name
	if not GRADES.has(key):
		key = ArtRegistry.resolve_theme(theme_name)
	return GRADES.get(key, GRADES[&"meadow"])


func _make_rect(rect_name: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = rect_name
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


func _apply() -> void:
	var grade := grade_for(theme)
	_material.set_shader_parameter(&"tint", grade[0])
	_material.set_shader_parameter(&"vignette_color", grade[1])
	_material.set_shader_parameter(&"vignette_strength", grade[2])
	_material.set_shader_parameter(&"light_strength", grade[3])
	_material.set_shader_parameter(&"scanlines", SCANLINE_STRENGTH if _scanlines else 0.0)
	# High contrast: keep only the (optional) scanlines, never darken the play area.
	if Settings.high_contrast:
		_material.set_shader_parameter(&"tint", Color.WHITE)
		_material.set_shader_parameter(&"vignette_strength", 0.0)
		_material.set_shader_parameter(&"light_strength", 0.0)
	_grade.visible = _scanlines or not Settings.high_contrast


func _setting_scanlines() -> bool:
	var value: Variant = Settings.get(&"crt_filter")
	if value is bool:
		return value
	return scanlines_default


func _on_settings_changed(key: StringName) -> void:
	if key in [&"high_contrast", &"crt_filter", Settings.KEY_ALL]:
		_scanlines = _setting_scanlines()
		_apply()
