class_name UiKit
extends RefCounted
## Small static helpers shared by every Skyhop UI scene: root setup (theme, UiScaler,
## focus sounds), widget factories, focus-neighbor wiring, tweens and formatting.

const ROOT_META: StringName = &"skyhop_ui_root"
const SFX_MOVE: StringName = &"ui_move"
const SFX_ACCEPT: StringName = &"ui_accept"
const SFX_BACK: StringName = &"ui_back"
const SETTINGS_LAYER: int = 70


## Prepares a UI scene's root Control: full rect, theme (live high-contrast swap),
## UiScaler, and ui_move sounds on focus changes inside this root.
static func setup_root(root: Control) -> void:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.set_meta(ROOT_META, true)
	var helper := UiRootHelper.new()
	helper.name = "UiRootHelper"
	root.add_child(helper)
	var scaler := UiScaler.new()
	scaler.name = "UiScaler"
	root.add_child(scaler)


## Button that plays a sound and calls on_pressed. sfx = &"" for silence.
static func make_button(text: String, on_pressed: Callable, sfx: StringName = SFX_ACCEPT) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(96, 0)
	button.pressed.connect(
		func() -> void:
			if sfx != &"":
				AudioService.play_sfx(sfx, 0.0)
			if on_pressed.is_valid():
				on_pressed.call()
	)
	return button


static func make_label(
	text: String,
	variation: StringName = &"",
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## Texture icon from ArtRegistry, drawn at a fixed size with nearest filtering.
static func make_icon(sprite_id: StringName, icon_size: Vector2 = Vector2(12, 12)) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = ArtRegistry.get_texture(sprite_id)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = icon_size
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## A CenterContainer filling its parent, holding a PanelContainer > VBoxContainer.
## Returns the VBoxContainer.
static func make_centered_panel(
	parent: Control, variation: StringName = &"", min_width: float = 0.0
) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = variation
	panel.custom_minimum_size = Vector2(min_width, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	return box


## Full-rect translucent ColorRect that blocks the mouse.
static func make_dim(parent: Control) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = UiPalette.DIM_OVERLAY
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(dim)
	return dim


## Links controls top-to-bottom with focus neighbors (and focus_next/previous).
## Call after the controls are in the same tree. Hidden or disabled entries are skipped.
static func chain_vertical(controls: Array[Control], wrap: bool = true) -> void:
	var list := _focusable(controls)
	for i: int in list.size():
		var current := list[i]
		var prev_index := i - 1
		var next_index := i + 1
		if wrap:
			prev_index = posmod(prev_index, list.size())
			next_index = posmod(next_index, list.size())
		if prev_index >= 0:
			current.focus_neighbor_top = current.get_path_to(list[prev_index])
			current.focus_previous = current.focus_neighbor_top
		if next_index < list.size():
			current.focus_neighbor_bottom = current.get_path_to(list[next_index])
			current.focus_next = current.focus_neighbor_bottom


## Links controls left-to-right with focus neighbors.
static func chain_horizontal(controls: Array[Control], wrap: bool = true) -> void:
	var list := _focusable(controls)
	for i: int in list.size():
		var current := list[i]
		var prev_index := i - 1
		var next_index := i + 1
		if wrap:
			prev_index = posmod(prev_index, list.size())
			next_index = posmod(next_index, list.size())
		if prev_index >= 0:
			current.focus_neighbor_left = current.get_path_to(list[prev_index])
		if next_index < list.size():
			current.focus_neighbor_right = current.get_path_to(list[next_index])


## Keeps focus on the given row of controls only (modal dialogs): left/right cycle,
## up/down stay put.
static func trap_focus(controls: Array[Control]) -> void:
	var count := controls.size()
	for i: int in count:
		var current := controls[i]
		var self_path := current.get_path_to(current)
		var prev_path := current.get_path_to(controls[posmod(i - 1, count)])
		var next_path := current.get_path_to(controls[posmod(i + 1, count)])
		current.focus_neighbor_top = self_path
		current.focus_neighbor_bottom = self_path
		current.focus_neighbor_left = prev_path
		current.focus_neighbor_right = next_path
		current.focus_previous = prev_path
		current.focus_next = next_path


## Grabs focus on the first focusable control (deferred, so it works during _ready).
static func focus_first(controls: Array[Control]) -> void:
	var list := _focusable(controls)
	if not list.is_empty():
		list[0].grab_focus.call_deferred()


## Scale "pop" on a control (pivot centered). Ignores time scale.
static func pop(control: Control, amount: float = 1.3, duration: float = 0.18) -> Tween:
	if control == null or not control.is_inside_tree():
		return null
	control.pivot_offset = control.size * 0.5
	var tween := control.create_tween().set_ignore_time_scale(true)
	(
		tween
		. tween_property(control, ^"scale", Vector2(amount, amount), duration * 0.35)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)
	(
		tween
		. tween_property(control, ^"scale", Vector2.ONE, duration * 0.65)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	return tween


## "mm:ss.cc", or "--:--.--" for a negative (unknown) time.
static func format_time(seconds: float) -> String:
	if seconds < 0.0:
		return "--:--.--"
	var centis := roundi(seconds * 100.0)
	@warning_ignore("integer_division")
	var minutes := centis / 6000
	@warning_ignore("integer_division")
	var secs := (centis / 100) % 60
	return "%02d:%02d.%02d" % [minutes, secs, centis % 100]


## Display name for a level ("1. Sunny Meadow"), with a fallback when data is missing.
static func level_title(level_id: StringName) -> String:
	var number := LevelCatalog.level_number(level_id)
	var level_name := "Level %d" % number
	if ResourceLoader.exists(LevelCatalog.data_path(level_id)):
		var data := LevelCatalog.load_data(level_id)
		if data != null and not data.display_name.is_empty():
			level_name = data.display_name
	return "%d. %s" % [number, level_name]


## Opens the settings menu as an overlay on its own CanvasLayer (layer 70) under host.
## Returns the menu; the layer frees itself when the menu emits `closed`.
static func open_settings_overlay(host: Node) -> SettingsMenu:
	var layer := CanvasLayer.new()
	layer.name = "SettingsLayer"
	layer.layer = SETTINGS_LAYER
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var scene := load(ScenePaths.SETTINGS_MENU) as PackedScene
	var menu := scene.instantiate() as SettingsMenu
	layer.add_child(menu)
	host.add_child(layer)
	menu.closed.connect(layer.queue_free)
	return menu


static func _focusable(controls: Array[Control]) -> Array[Control]:
	var list: Array[Control] = []
	for control: Control in controls:
		if control == null or not control.visible or control.focus_mode == Control.FOCUS_NONE:
			continue
		if control is BaseButton and (control as BaseButton).disabled:
			continue
		list.append(control)
	return list
