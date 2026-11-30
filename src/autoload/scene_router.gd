extends CanvasLayer
## Scene changes with transitions (autoload "SceneRouter"). Always use this instead of
## SceneTree.change_scene_to_file so transitions, unpausing and input blocking are handled.
## Calls are fire-and-forget; `await SceneRouter.change_scene(...)` waits for the reveal.

signal transition_started(path: String)
signal transition_finished(path: String)

enum Transition { FADE = 0, IRIS = 1, NONE = 2 }

const DEFAULT_DURATION: float = 0.35

const IRIS_SHADER_CODE: String = """
shader_type canvas_item;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 center = vec2(0.5, 0.5);
uniform float aspect = 1.7778;
void fragment() {
	vec2 d = UV - center;
	d.x *= aspect;
	float radius = (1.0 - progress) * 1.25;
	float edge = step(radius, length(d));
	COLOR = vec4(0.0, 0.0, 0.0, edge);
}
"""

## True while covering/revealing. New requests are ignored during a transition.
var is_transitioning: bool = false

var _rect: ColorRect
var _iris_material: ShaderMaterial


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.name = "Cover"
	_rect.color = Color.BLACK
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	add_child(_rect)
	var shader := Shader.new()
	shader.code = IRIS_SHADER_CODE
	_iris_material = ShaderMaterial.new()
	_iris_material.shader = shader


## Covers the screen, changes scene, unpauses the tree, then reveals the new scene.
## transition is a Transition value (int so callers can pass SceneRouter.Transition.X).
func change_scene(
	path: String, transition: int = Transition.FADE, duration: float = DEFAULT_DURATION
) -> void:
	if is_transitioning:
		return
	if not ResourceLoader.exists(path):
		push_error("SceneRouter: scene not found: %s" % path)
		return
	is_transitioning = true
	transition_started.emit(path)
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	await _cover(transition, duration)
	get_tree().paused = false
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("SceneRouter: failed to change to %s (%s)" % [path, error_string(err)])
	# Wait for the new scene to enter the tree and run its first frame.
	await get_tree().process_frame
	await get_tree().process_frame
	await _reveal(transition, duration)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	is_transitioning = false
	transition_finished.emit(path)


## Reloads the current scene (used for respawn after death).
func reload(transition: int = Transition.FADE, duration: float = DEFAULT_DURATION) -> void:
	var current := get_tree().current_scene
	if current == null or current.scene_file_path.is_empty():
		push_error("SceneRouter: no current scene to reload")
		return
	await change_scene(current.scene_file_path, transition, duration)


## Iris transition closing toward a screen position in viewport pixels (e.g. the player's
## Node2D.get_global_transform_with_canvas().origin).
func iris_to(path: String, focus_screen_position: Vector2, duration: float = 0.6) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		_iris_material.set_shader_parameter(&"center", focus_screen_position / viewport_size)
		_iris_material.set_shader_parameter(&"aspect", viewport_size.x / viewport_size.y)
	await change_scene(path, Transition.IRIS, duration)


func _cover(transition: int, duration: float) -> void:
	_rect.visible = true
	if transition == Transition.NONE or duration <= 0.0:
		_rect.material = null
		_rect.modulate.a = 1.0
		return
	var tween := create_tween().set_ignore_time_scale(true)
	if transition == Transition.IRIS:
		_rect.material = _iris_material
		_rect.modulate.a = 1.0
		_set_iris(0.0)
		tween.tween_method(_set_iris, 0.0, 1.0, duration).set_ease(Tween.EASE_IN)
	else:
		_rect.material = null
		_rect.modulate.a = 0.0
		tween.tween_property(_rect, "modulate:a", 1.0, duration)
	await tween.finished


func _reveal(transition: int, duration: float) -> void:
	if transition == Transition.NONE or duration <= 0.0:
		_rect.visible = false
		return
	var tween := create_tween().set_ignore_time_scale(true)
	if transition == Transition.IRIS:
		_iris_material.set_shader_parameter(&"center", Vector2(0.5, 0.5))
		tween.tween_method(_set_iris, 1.0, 0.0, duration).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(_rect, "modulate:a", 0.0, duration)
	await tween.finished
	_rect.visible = false
	_rect.material = null


func _set_iris(value: float) -> void:
	_iris_material.set_shader_parameter(&"progress", value)
