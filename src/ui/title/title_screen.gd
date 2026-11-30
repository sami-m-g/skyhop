class_name TitleScreen
extends Control
## Main menu: animated Skyhop logo, Play / Level Select / Settings / Fullscreen / Quit.
## Quit is hidden on web builds. Fullscreen shows only in browsers that can fullscreen the
## game canvas (not iPhone Safari, nor an installed PWA already running fullscreen).
## Focus lands on Play whenever the menu is shown.

const BOB_HEIGHT: float = 3.0
const BOB_TIME: float = 1.1

var _menu: VBoxContainer
var _buttons: Array[Control] = []
var _play_button: Button
var _settings_button: Button
var _fullscreen_button: Button
var _logo: Control
var _last_focused: Control


func _ready() -> void:
	UiKit.setup_root(self)
	_build()
	set_process(_fullscreen_button != null)
	AudioService.play_music(&"title")
	_start_animations()
	visibility_changed.connect(_on_visibility_changed)
	_focus_default()


func _build() -> void:
	# Living backdrop: drifting meadow parallax, a ground strip with Pip running, pollen,
	# and the soft menu grade.
	MenuBackdrop.install(self, &"meadow", true)
	PostFx.install(self, &"menu")

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 6)
	center.add_child(column)

	# The logo lives in a plain Control so the bob tween can move it freely.
	var logo_holder := Control.new()
	logo_holder.custom_minimum_size = Vector2(220, 40)
	logo_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(logo_holder)
	_logo = UiKit.make_label("SKYHOP", &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	logo_holder.add_child(_logo)
	_use_logo_art(logo_holder)
	var tagline := UiKit.make_label("A Pip adventure", &"OverlayLabel", HORIZONTAL_ALIGNMENT_CENTER)
	column.add_child(tagline)

	_menu = VBoxContainer.new()
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_menu)
	_play_button = UiKit.make_button("Play", _on_play_pressed)
	_menu.add_child(_play_button)
	_menu.add_child(UiKit.make_button("Level Select", _on_level_select_pressed))
	_settings_button = UiKit.make_button("Settings", _on_settings_pressed)
	_menu.add_child(_settings_button)
	if web_fullscreen_supported():
		_fullscreen_button = UiKit.make_button("", _on_fullscreen_pressed)
		_menu.add_child(_fullscreen_button)
		_update_fullscreen_label()
	var quit := UiKit.make_button("Quit", _on_quit_pressed, UiKit.SFX_BACK)
	quit.visible = not OS.has_feature("web")
	_menu.add_child(quit)
	for child: Node in _menu.get_children():
		var control := child as Control
		if control != null:
			control.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			control.custom_minimum_size = Vector2(110, 0)
			_buttons.append(control)
	UiKit.chain_vertical(_buttons)

	var hint := InputGlyph.new()
	hint.theme_type_variation = &"OverlayLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_right = -4.0
	hint.offset_bottom = -4.0
	add_child(hint)
	hint.template = "{ui_accept} Select"


## True in browsers where the canvas can go fullscreen. iPhone Safari can't, and an installed
## PWA in fullscreen display mode already is.
static func web_fullscreen_supported() -> bool:
	if not OS.has_feature("web") or OS.has_feature("web_ios"):
		return false
	var supported: Variant = JavaScriptBridge.eval(
		(
			"!!(document.fullscreenEnabled || document.webkitFullscreenEnabled)"
			+ " && !matchMedia('(display-mode: fullscreen)').matches"
		),
		true
	)
	# Web booleans can come back as int 1 / 0.
	return str(supported) in ["true", "1"]


static func _is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)


## Swaps the text logo for the generated pixel-art logo (ui_logo) at 2x, when it exists.
func _use_logo_art(holder: Control) -> void:
	if not ArtRegistry.has_manifest_sprite(&"ui_logo"):
		return
	var art := TextureRect.new()
	art.texture = ArtRegistry.get_texture(&"ui_logo")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.custom_minimum_size = Vector2(ArtRegistry.get_sprite_size(&"ui_logo") * 2)
	_logo.queue_free()
	_logo = art
	holder.add_child(art)


func _process(_delta: float) -> void:
	# Polled: the player can also leave fullscreen with Esc or a browser gesture.
	_update_fullscreen_label()


func _start_animations() -> void:
	var bob := _logo.create_tween().set_loops()
	(
		bob
		. tween_property(_logo, ^"position:y", -BOB_HEIGHT, BOB_TIME)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN_OUT)
	)
	(
		bob
		. tween_property(_logo, ^"position:y", BOB_HEIGHT, BOB_TIME)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN_OUT)
	)


func _focus_default() -> void:
	var target: Control = _play_button
	if _last_focused != null and is_instance_valid(_last_focused) and _last_focused.visible:
		target = _last_focused
	target.grab_focus.call_deferred()


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_focus_default()


func _on_play_pressed() -> void:
	GameState.new_game()
	GameState.select_level(LevelCatalog.first_level_id())
	SceneRouter.change_scene(ScenePaths.LEVEL)


func _on_level_select_pressed() -> void:
	SceneRouter.change_scene(ScenePaths.LEVEL_SELECT)


func _on_settings_pressed() -> void:
	_last_focused = _settings_button
	_menu.visible = false
	var settings := UiKit.open_settings_overlay(self)
	settings.closed.connect(_on_settings_closed)


func _on_settings_closed() -> void:
	_menu.visible = true
	_focus_default()


## Web only (desktop builds use Settings > Video). Must run from the button press: browsers
## only allow fullscreen right after a user gesture.
func _on_fullscreen_pressed() -> void:
	if _is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _update_fullscreen_label() -> void:
	if _fullscreen_button == null:
		return
	var text := "Exit Fullscreen" if _is_fullscreen() else "Fullscreen"
	if _fullscreen_button.text != text:
		_fullscreen_button.text = text


func _on_quit_pressed() -> void:
	get_tree().quit()
