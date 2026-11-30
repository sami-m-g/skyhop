class_name HitFlash
extends Node
## Flashes its parent CanvasItem white (hit, power-up). Respects Settings.reduce_flash: when
## on, it uses a soft tint instead of a full white flash.
## If the parent already has a ShaderMaterial with a `flash_amount` uniform (flash.gdshader or
## outline.gdshader) it is reused; otherwise a flash.gdshader material is assigned.

const FLASH_SHADER: Shader = preload("res://src/fx/flash.gdshader")
const PARAM: StringName = &"flash_amount"
## Peak flash strength when Settings.reduce_flash is on.
const REDUCED_PEAK: float = 0.25

var _target: CanvasItem
var _tween: Tween


func _ready() -> void:
	_target = get_parent() as CanvasItem


## Flashes for duration seconds, repeating `times` pulses.
func flash(duration: float = 0.12, times: int = 1) -> void:
	var material := _ensure_material()
	if material == null:
		return
	var peak := peak_amount(Settings.reduce_flash)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	var pulses := maxi(1, times)
	var step := duration / float(pulses)
	for i: int in pulses:
		_tween.tween_callback(material.set_shader_parameter.bind(PARAM, peak))
		_tween.tween_method(_set_amount.bind(material), peak, 0.0, step)


## Peak flash amount for the accessibility setting (pure; used by tests).
static func peak_amount(reduce_flash: bool) -> float:
	return REDUCED_PEAK if reduce_flash else 1.0


func _set_amount(value: float, material: ShaderMaterial) -> void:
	material.set_shader_parameter(PARAM, value)


func _ensure_material() -> ShaderMaterial:
	if _target == null:
		return null
	var existing := _target.material as ShaderMaterial
	if existing != null and existing.shader != null and _has_param(existing.shader):
		return existing
	var material := ShaderMaterial.new()
	material.shader = FLASH_SHADER
	_target.material = material
	return material


static func _has_param(shader: Shader) -> bool:
	for uniform: Dictionary in shader.get_shader_uniform_list():
		if StringName(str(uniform.get("name", ""))) == PARAM:
			return true
	return false
