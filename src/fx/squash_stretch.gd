class_name SquashStretch
extends Node
## Tweens a Node2D's scale for squash/stretch "juice" and springs back to its rest scale.
## Add as a child of the actor and set `target` (defaults to the parent). For actors whose
## origin is at the feet, give the sprite an offset so it scales around the feet.

const JUMP_STRETCH: Vector2 = Vector2(0.78, 1.22)
const LAND_SQUASH: Vector2 = Vector2(1.3, 0.72)

@export var target: Node2D
## Seconds to return to rest scale.
@export_range(0.02, 1.0, 0.01) var return_time: float = 0.16

var rest_scale: Vector2 = Vector2.ONE
var _tween: Tween


func _ready() -> void:
	if target == null:
		target = get_parent() as Node2D
	if target != null:
		rest_scale = target.scale


## Instantly applies factor (relative to rest scale) and eases back.
func pulse(factor: Vector2, duration: float = -1.0) -> void:
	if target == null:
		return
	var time := return_time if duration <= 0.0 else duration
	if _tween != null and _tween.is_valid():
		_tween.kill()
	target.scale = rest_scale * factor
	_tween = create_tween()
	_tween.tween_property(target, ^"scale", rest_scale, time).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)


## Tall-and-thin stretch on take-off.
func jump() -> void:
	pulse(JUMP_STRETCH)


## Wide-and-flat squash on landing. intensity 0..1 (e.g. impact speed / max fall speed).
func land(intensity: float = 1.0) -> void:
	pulse(blend(LAND_SQUASH, clampf(intensity, 0.0, 1.0)), return_time * 1.2)


## Changes the rest scale (e.g. a bigger form) and snaps to it.
func set_rest_scale(value: Vector2) -> void:
	rest_scale = value
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if target != null:
		target.scale = rest_scale


## Interpolates between no deformation (Vector2.ONE) and factor. Pure; used by tests.
static func blend(factor: Vector2, amount: float) -> Vector2:
	return Vector2.ONE.lerp(factor, amount)
