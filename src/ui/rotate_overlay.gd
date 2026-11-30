extends CanvasLayer
## Autoload "RotateOverlay": phones and tablets only. While the window is portrait it shows a
## full-screen pixel-art "Rotate your device" card and holds gameplay through the existing
## pause system (the level's PauseMenu opens, so the player resumes deliberately with the
## 3-2-1 countdown). It hides by itself in landscape. Never shown on desktop.
## Also switches handheld devices to fractional content scaling so the 384x216 view fills
## the phone screen instead of leaving integer-scale bars (pixels stay crisp at DPR 2-3).

const LAYER: int = 120
## Art units the card needs before it is scaled up (card content plus margins).
const CARD_SIZE: Vector2 = Vector2(176, 120)
const MAX_CARD_SCALE: int = 3
## Narrowest portrait width (CSS px) that still plays letterboxed instead of showing the card.
const MIN_PORTRAIT_WIDTH: float = 600.0
const TILT_DEGREES: float = -90.0
const TILT_TIME: float = 0.6
const HOLD_TIME: float = 0.7
const BG_COLOR: Color = Color("549ed9")
const GRASS: Color = Color("9ad14b")
const GRASS_DARK: Color = Color("4f9a3a")
const SOIL_COLOR: Color = Color("7a4a2f")
const GROUND_HEIGHT: float = 14.0

var _is_handheld: bool = false
var _base_aspect: Window.ContentScaleAspect = Window.CONTENT_SCALE_ASPECT_KEEP
var _paused_here: bool = false
var _last_window_size: Vector2i = Vector2i.ZERO
var _root: Control
var _card: Control
var _phone: Control
var _tilt: Tween


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_process(false)
	_is_handheld = is_handheld()
	if not _is_handheld:
		return
	var window := get_tree().root
	window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	_base_aspect = window.content_scale_aspect
	_build()
	# Polled: with the "keep" aspect, the root's size_changed only fires when the 2D view
	# changes, not when the window rotates.
	set_process(true)


## True on phones and tablets (shared rule in Handheld, also used by InputDevice).
static func is_handheld() -> bool:
	return Handheld.detect()


static func is_portrait(window_size: Vector2i) -> bool:
	return window_size.y > window_size.x


## True when the card should cover the game: a handheld held upright whose width (in CSS
## pixels: window pixels / pixel_ratio) is too narrow for a comfortable letterboxed 16:9
## game. Phones always get the card; portrait tablets (an iPad is 744+ CSS px wide) play
## letterboxed instead.
static func should_show(handheld: bool, window_size: Vector2i, pixel_ratio: float) -> bool:
	if not handheld or not is_portrait(window_size):
		return false
	return window_size.x / maxf(pixel_ratio, 1.0) < MIN_PORTRAIT_WIDTH


## Integer scale for the card in a viewport of view_size art units (1 to MAX_CARD_SCALE).
static func card_scale(view_size: Vector2) -> int:
	var fit := floori(minf(view_size.x / CARD_SIZE.x, view_size.y / CARD_SIZE.y))
	return clampi(fit, 1, MAX_CARD_SCALE)


## Window pixels per CSS pixel (devicePixelRatio on web, display density natively).
func _pixel_ratio() -> float:
	return DisplayServer.screen_get_scale()


func is_showing() -> bool:
	return visible


func _refresh() -> void:
	var wanted := should_show(_is_handheld, get_tree().root.size, _pixel_ratio())
	if wanted == visible:
		if wanted:
			_layout()
		return
	if wanted:
		_show()
	else:
		_hide()


func _show() -> void:
	# Expand while upright so the card fills the whole screen, not a 16:9 strip.
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	visible = true
	_layout.call_deferred()
	_hold_gameplay()
	_start_tilt()


func _hide() -> void:
	get_tree().root.content_scale_aspect = _base_aspect
	visible = false
	if _tilt != null:
		_tilt.kill()
		_tilt = null
	if _paused_here:
		_paused_here = false
		if get_tree().paused:
			get_tree().paused = false


func _process(_delta: float) -> void:
	var window_size := get_tree().root.size
	if window_size != _last_window_size:
		_last_window_size = window_size
		_refresh()
	if visible:
		# A scene change (e.g. title -> level) can start gameplay while the card is up.
		_hold_gameplay()


## Pauses a running level through its PauseMenu; falls back to pausing the tree directly
## when the menu can't open (after player_died / level_completed). Menus are left running.
func _hold_gameplay() -> void:
	var tree := get_tree()
	if tree.paused or SceneRouter.is_transitioning:
		return
	var level := tree.get_first_node_in_group(Groups.LEVEL)
	if level == null:
		return
	var menu := level.get(&"pause_menu") as Node
	if menu != null and menu.has_method(&"open"):
		menu.call(&"open")
	if not tree.paused:
		tree.paused = true
		_paused_here = true


func _input(_event: InputEvent) -> void:
	# Nothing underneath reacts while the card is up (GUI and _unhandled_input run later).
	if visible:
		get_viewport().set_input_as_handled()


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var helper := UiRootHelper.new()
	helper.name = "UiRootHelper"
	_root.add_child(helper)

	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	# Grass lip over soil along the bottom, like the title meadow.
	_add_strip(GROUND_HEIGHT, GROUND_HEIGHT, SOIL_COLOR)
	_add_strip(GROUND_HEIGHT, 4.0, GRASS_DARK)
	_add_strip(GROUND_HEIGHT, 2.0, GRASS)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)
	_card = column

	var phone_holder := Control.new()
	phone_holder.custom_minimum_size = Vector2(56, 52)
	phone_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(phone_holder)
	_phone = PhoneIcon.new()
	_phone.position = (phone_holder.custom_minimum_size - PhoneIcon.SIZE) / 2.0
	_phone.pivot_offset = PhoneIcon.SIZE / 2.0
	phone_holder.add_child(_phone)

	var title := UiKit.make_label("Rotate your\ndevice", &"HeaderLabel")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var hint := UiKit.make_label("Skyhop plays in landscape", &"OverlayLabel")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)


## A full-width ColorRect from top units above the bottom edge, height units tall.
func _add_strip(top: float, height: float, color: Color) -> void:
	var strip := ColorRect.new()
	strip.color = color
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -top
	strip.offset_bottom = -top + height
	_root.add_child(strip)


## Scales the card by a whole number so the 8 px font reads well on a tall phone screen.
func _layout() -> void:
	if _root == null:
		return
	var view := _root.get_viewport_rect().size
	var factor := float(card_scale(view))
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.position = Vector2.ZERO
	_root.scale = Vector2(factor, factor)
	_root.size = view / factor


func _start_tilt() -> void:
	if _tilt != null:
		_tilt.kill()
	_phone.rotation = 0.0
	_tilt = create_tween().set_loops()
	_tilt.tween_interval(HOLD_TIME)
	(
		_tilt
		. tween_property(_phone, ^"rotation", deg_to_rad(TILT_DEGREES), TILT_TIME)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	_tilt.tween_interval(HOLD_TIME)
	_tilt.tween_property(_phone, ^"rotation", 0.0, TILT_TIME * 0.5)


## A chunky pixel phone: ink body, sky screen with a tiny Pip-green hill, home button.
class PhoneIcon:
	extends Control

	const SIZE: Vector2 = Vector2(24, 40)
	const INK: Color = Color("4a2a33")
	const BODY: Color = Color("fff3dc")
	const SCREEN: Color = Color("8cc8ee")
	const HILL: Color = Color("4f9a3a")
	const SUN: Color = Color("ffb833")

	func _ready() -> void:
		size = SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		# Outline with clipped corners, then the body, screen and details.
		draw_rect(Rect2(1, 0, SIZE.x - 2, SIZE.y), INK)
		draw_rect(Rect2(0, 1, SIZE.x, SIZE.y - 2), INK)
		draw_rect(Rect2(2, 2, SIZE.x - 4, SIZE.y - 4), BODY)
		draw_rect(Rect2(4, 6, SIZE.x - 8, SIZE.y - 14), SCREEN)
		draw_rect(Rect2(4, SIZE.y - 14, SIZE.x - 8, 6), HILL)
		draw_rect(Rect2(SIZE.x - 9, 9, 3, 3), SUN)
		draw_rect(Rect2(9, 3, 6, 1), INK)
		draw_rect(Rect2(10, SIZE.y - 6, 4, 3), INK)
