class_name PauseMenu
extends CanvasLayer
## Pause overlay (layer 50, always processing). Toggled by the pause action, and opened
## automatically when the window loses focus. Resume runs a skippable 3-2-1 countdown that
## ignores time scale. Blocked during scene transitions, after player_died and after
## level_completed.

const LAYER: int = 50
const COUNT_STEP: float = 0.45

var _root: Control
var _menu_panel: Control
var _countdown_label: Label
var _resume_button: Button
var _settings_button: Button
var _buttons: Array[Control] = []
var _settings: SettingsMenu
var _count_tween: Tween
var _is_open: bool = false
var _counting: bool = false
var _blocked: bool = false
var _leaving: bool = false


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	Events.player_died.connect(_block)
	Events.level_completed.connect(func(_result: LevelResult) -> void: _block())


func is_open() -> bool:
	return _is_open


## Pauses the game and shows the menu (no-op when pausing is not allowed).
func open() -> void:
	if _is_open or not _can_open():
		return
	_is_open = true
	get_tree().paused = true
	visible = true
	_show_menu()
	Events.game_paused.emit(true)


func _can_open() -> bool:
	return (
		is_inside_tree()
		and not _blocked
		and not _leaving
		and not SceneRouter.is_transitioning
		and not get_tree().paused
	)


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or _settings != null:
		return
	if event.is_action_pressed(InputActions.PAUSE) and not event.is_echo():
		get_viewport().set_input_as_handled()
		if _counting:
			_finish_countdown()
		elif _is_open:
			_start_resume()
		else:
			open()
		return
	if not _is_open:
		return
	if _counting:
		if (
			event.is_action_pressed(InputActions.UI_ACCEPT)
			or event.is_action_pressed(InputActions.JUMP)
		):
			get_viewport().set_input_as_handled()
			_finish_countdown()
	elif event.is_action_pressed(InputActions.UI_CANCEL):
		get_viewport().set_input_as_handled()
		AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
		_start_resume()


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT:
		return
	if _counting:
		# Focus lost mid-countdown: go back to the menu instead of resuming.
		_counting = false
		if _count_tween != null:
			_count_tween.kill()
		_show_menu()
	elif not _is_open:
		open()


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	add_child(_root)
	UiKit.setup_root(_root)
	UiKit.make_dim(_root)

	var box := UiKit.make_centered_panel(_root, &"", 140.0)
	_menu_panel = box.get_parent() as Control
	box.add_child(UiKit.make_label("Paused", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	_resume_button = UiKit.make_button("Resume", _start_resume)
	box.add_child(_resume_button)
	box.add_child(UiKit.make_button("Restart", _on_restart_pressed))
	_settings_button = UiKit.make_button("Settings", _on_settings_pressed)
	box.add_child(_settings_button)
	box.add_child(UiKit.make_button("Quit to Title", _on_quit_pressed, UiKit.SFX_BACK))
	for child: Node in box.get_children():
		if child is Button:
			_buttons.append(child as Control)
	UiKit.chain_vertical(_buttons)
	var hint := InputGlyph.new()
	hint.theme_type_variation = &"SmallLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	hint.template = "{pause} Resume"

	_countdown_label = UiKit.make_label("", &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_countdown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.visible = false
	_root.add_child(_countdown_label)


func _show_menu(focus_target: Control = null) -> void:
	_menu_panel.visible = true
	_countdown_label.visible = false
	var target: Control = _resume_button if focus_target == null else focus_target
	target.grab_focus.call_deferred()


func _start_resume() -> void:
	if not _is_open or _counting:
		return
	_counting = true
	_menu_panel.visible = false
	get_viewport().gui_release_focus()
	_countdown_label.visible = true
	if _count_tween != null:
		_count_tween.kill()
	_count_tween = create_tween().set_ignore_time_scale(true)
	for n: int in [3, 2, 1]:
		_count_tween.tween_callback(_show_count.bind(n))
		_count_tween.tween_interval(COUNT_STEP)
	_count_tween.tween_callback(_finish_countdown)


func _show_count(n: int) -> void:
	_countdown_label.text = str(n)
	AudioService.play_sfx(&"countdown", 0.0)
	UiKit.pop(_countdown_label, 1.4, 0.3)


func _finish_countdown() -> void:
	if _count_tween != null:
		_count_tween.kill()
		_count_tween = null
	_counting = false
	AudioService.play_sfx(&"countdown_go", 0.0)
	_close()


func _close() -> void:
	_is_open = false
	visible = false
	_countdown_label.visible = false
	get_tree().paused = false
	Events.game_paused.emit(false)


func _block() -> void:
	_blocked = true


func _on_restart_pressed() -> void:
	_leave()
	GameState.select_level(GameState.current_level_id)
	SceneRouter.reload()


func _on_settings_pressed() -> void:
	_menu_panel.visible = false
	_settings = UiKit.open_settings_overlay(self)
	_settings.closed.connect(_on_settings_closed)


func _on_settings_closed() -> void:
	_settings = null
	_show_menu(_settings_button)


func _on_quit_pressed() -> void:
	_leave()
	SceneRouter.change_scene(ScenePaths.TITLE)


## Leaving the level: SceneRouter unpauses the tree once the screen is covered.
func _leave() -> void:
	_leaving = true
	get_viewport().gui_release_focus()
	Events.game_paused.emit(false)
