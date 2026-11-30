class_name ParallaxBackdrop
extends Node2D
## Layered level background. With art, every layer from
## ArtRegistry.get_background_layers(theme) becomes a Parallax2D strip (sky, far, clouds,
## mid, near; see docs/ASSET_CONTRACT.md). Layer offsets are screen positions for a camera
## resting on the level floor, so the horizon lines up the same way in every level. Without
## art it falls back to a generated sky gradient, hill strips and drifting clouds.

const SKY_LAYER: int = -10
## Hill tops sit around these screen y values (viewport is 216 px tall).
const FAR_HILL_Y: float = 120.0
const NEAR_HILL_Y: float = 150.0
## Polygons extend this far down so tall levels never show a gap.
const HILL_BOTTOM: float = 600.0
const CLOUD_DRIFT: float = -6.0
## Art layers: the bottom row of each layer is stretched this many pixels further down.
const LAYER_FILL_DEPTH: float = 480.0
## Firefly sprites (dusk "fireflies" layer meta): screen band they hover in.
const FIREFLY_TOP: float = 110.0
const FIREFLY_BOTTOM: float = 176.0
const FIREFLY_SEED: int = 4242

var theme: StringName = &"grass"
var level_size: Vector2 = Vector2(384, 216)
## Menus: a constant leftward drift in px/s at motion 1 (each layer drifts at its own
## motion_scale), so a camera-less backdrop still parallaxes. 0 = follow the camera only.
var drift_speed: float = 0.0

var _fireflies: Array[Sprite2D] = []
var _firefly_home: Array[Vector2] = []
var _firefly_phase: Array[float] = []
var _time: float = 0.0


func setup(level_theme: StringName, size: Vector2) -> void:
	theme = level_theme
	level_size = size


func _ready() -> void:
	z_index = -50
	var layers := ArtRegistry.get_background_layers(theme)
	if layers.is_empty():
		_build_generated()
		set_process(false)
		return
	for layer: Dictionary in layers:
		_add_art_layer(layer)
	set_process(not _fireflies.is_empty())


func _process(delta: float) -> void:
	_time += delta
	var pulse_depth := 0.25 if Settings.reduce_flash else 0.7
	for i: int in _fireflies.size():
		var phase := _firefly_phase[i]
		var home := _firefly_home[i]
		var bob := Vector2(sin(_time * 0.7 + phase) * 6.0, sin(_time * 1.3 + phase * 2.0) * 4.0)
		var fly := _fireflies[i]
		fly.position = (home + bob).round()
		var glow := 0.5 + 0.5 * sin(_time * 2.1 + phase * 3.0)
		fly.modulate.a = 1.0 - pulse_depth * (1.0 - glow)


## Camera y (top edge) when it rests on the level floor; layers are aligned for this.
func floor_camera_top() -> float:
	return maxf(0.0, level_size.y - _viewport_size().y)


static func hill_profile(
	x: float, width: float, base_y: float, amplitude: float, harmonics: int
) -> float:
	## Smooth periodic hill outline: repeats exactly every `width` pixels.
	var y := 0.0
	for i: int in harmonics:
		var k := float(i + 1)
		y += sin(TAU * x * k / width + k * 1.7) / k
	return base_y - y * amplitude


# --- Art layers -------------------------------------------------------------------


func _add_art_layer(layer: Dictionary) -> void:
	var texture: Texture2D = layer.get("texture", null)
	if texture == null:
		return
	var motion: Vector2 = layer.get("motion_scale", Vector2.ONE)
	var offset: Vector2 = layer.get("offset", Vector2.ZERO)
	var strip := Parallax2D.new()
	strip.name = str(layer.get("id", "Layer"))
	strip.scroll_scale = motion
	# Parallax2D draws a child at screen y = scroll_offset.y + y - camera_top * scale.y.
	strip.scroll_offset = Vector2(offset.x, offset.y + floor_camera_top() * motion.y)
	var autoscroll: Vector2 = layer.get("autoscroll", Vector2.ZERO)
	strip.autoscroll = autoscroll + Vector2(-drift_speed * motion.x, 0.0)
	var width := float(texture.get_width())
	if JsonUtil.get_bool(layer, "repeat", true) and width > 0.0:
		strip.repeat_size = Vector2(width, 0.0)
		strip.repeat_times = ceili(_viewport_size().x / width) + 2
	add_child(strip)
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	strip.add_child(sprite)
	if motion.y != 0.0:
		_add_bottom_fill(strip, texture)
	var meta := ArtRegistry.get_sprite_meta(StringName(str(layer.get("id", ""))))
	var count := JsonUtil.get_int(meta, "fireflies", 0)
	if count > 0:
		_add_fireflies(strip, count, width, -offset.y)


## Stretches the layer's bottom row downwards so tall levels never uncover the sky.
func _add_bottom_fill(strip: Parallax2D, texture: Texture2D) -> void:
	var image := texture.get_image()
	if image == null or image.is_empty():
		return
	var bottom := image.get_height() - 1
	if image.get_pixel(0, bottom).a < 0.5:
		return
	var fill := Sprite2D.new()
	fill.name = "BottomFill"
	fill.texture = texture
	fill.centered = false
	fill.region_enabled = true
	fill.region_rect = Rect2(0, bottom, texture.get_width(), 1)
	fill.position = Vector2(0.0, texture.get_height())
	fill.scale = Vector2(1.0, LAYER_FILL_DEPTH)
	strip.add_child(fill)


## Softly glowing fireflies drifting in front of a layer (repeats with the strip).
func _add_fireflies(strip: Parallax2D, count: int, width: float, top_in_layer: float) -> void:
	var texture := _firefly_texture()
	var rng := RandomNumberGenerator.new()
	rng.seed = FIREFLY_SEED
	for i: int in count:
		var fly := Sprite2D.new()
		fly.texture = texture
		var home := Vector2(
			rng.randf_range(0.0, width), top_in_layer + rng.randf_range(FIREFLY_TOP, FIREFLY_BOTTOM)
		)
		fly.position = home.round()
		strip.add_child(fly)
		_fireflies.append(fly)
		_firefly_home.append(home)
		_firefly_phase.append(rng.randf_range(0.0, TAU))


static func _firefly_texture() -> Texture2D:
	var image := Image.create(5, 5, false, Image.FORMAT_RGBA8)
	var core := Color.html("#d8ff8a")
	var halo := Color(core, 0.35)
	for p: Vector2i in [Vector2i(2, 1), Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 3)]:
		image.set_pixelv(p, halo)
	image.set_pixel(2, 2, Color.html("#fffbd1"))
	return ImageTexture.create_from_image(image)


func _viewport_size() -> Vector2:
	if is_inside_tree():
		return get_viewport_rect().size
	return Vector2(384, 216)


# --- Generated fallback (no art) --------------------------------------------------


func _build_generated() -> void:
	var base := ArtRegistry.get_theme_background(theme)
	_build_sky(base)
	_add_hill_strip(
		"FarHills",
		Vector2(0.15, 0.05),
		512.0,
		FAR_HILL_Y,
		22.0,
		base.lerp(Color(0.35, 0.55, 0.7), 0.45),
		3
	)
	_build_clouds()
	_add_hill_strip(
		"NearHills", Vector2(0.4, 0.12), 640.0, NEAR_HILL_Y, 16.0, _near_hill_color(), 2
	)


func _build_sky(base: Color) -> void:
	var layer := CanvasLayer.new()
	layer.name = "Sky"
	layer.layer = SKY_LAYER
	add_child(layer)
	var gradient := Gradient.new()
	gradient.set_color(0, base.lerp(Color(0.25, 0.45, 0.85), 0.35))
	gradient.set_color(1, base.lerp(Color.WHITE, 0.35))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 4
	texture.height = 64
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	var rect := TextureRect.new()
	rect.name = "Gradient"
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)


func _add_hill_strip(
	strip_name: String,
	scroll: Vector2,
	width: float,
	base_y: float,
	amplitude: float,
	color: Color,
	harmonics: int
) -> void:
	var strip := _make_parallax(strip_name, scroll, width)
	var points := PackedVector2Array()
	var step := 8.0
	var x := 0.0
	while x <= width:
		points.append(Vector2(x, hill_profile(x, width, base_y, amplitude, harmonics)))
		x += step
	points.append(Vector2(width, HILL_BOTTOM))
	points.append(Vector2(0.0, HILL_BOTTOM))
	var polygon := Polygon2D.new()
	polygon.polygon = points
	polygon.color = color
	polygon.antialiased = false
	strip.add_child(polygon)


func _build_clouds() -> void:
	var strip := _make_parallax("Clouds", Vector2(0.25, 0.03), 600.0)
	strip.autoscroll = Vector2(CLOUD_DRIFT, 0.0)
	var texture := ArtRegistry.get_texture(&"cloud")
	# (x, y, scale) per cloud; hand-placed so the strip looks irregular.
	var placements: Array[Vector3] = [
		Vector3(40, 30, 2.0),
		Vector3(170, 60, 1.0),
		Vector3(260, 22, 1.5),
		Vector3(390, 48, 2.0),
		Vector3(500, 80, 1.0),
		Vector3(560, 34, 1.0),
	]
	for p: Vector3 in placements:
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.position = Vector2(p.x, p.y)
		sprite.scale = Vector2(p.z, p.z)
		sprite.modulate = Color(1, 1, 1, 0.85)
		strip.add_child(sprite)


func _make_parallax(strip_name: String, scroll: Vector2, width: float) -> Parallax2D:
	var strip := Parallax2D.new()
	strip.name = strip_name
	strip.scroll_scale = scroll
	strip.repeat_size = Vector2(width, 0.0)
	strip.repeat_times = 3
	add_child(strip)
	return strip


func _near_hill_color() -> Color:
	if theme == &"sky":
		return Color(0.78, 0.62, 0.62)
	return Color(0.42, 0.7, 0.42)
