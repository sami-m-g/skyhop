class_name LevelComplete
extends CanvasLayer
## Results overlay (layer 60), added by the Level after Events.level_completed. Reads
## GameState.last_result, tallies the time bonus into the score (sfx `tally`, skippable with
## accept/jump), shows a NEW BEST badge, then offers Next / Retry / Level Select / Title.

const LAYER: int = 60
const TALLY_MIN: float = 0.8
const TALLY_MAX: float = 2.2
const TALLY_SFX_INTERVAL_MS: int = 70

var _result: LevelResult
var _time_left_label: Label
var _bonus_label: Label
var _score_label: Label
var _badge: Label
var _button_row: HBoxContainer
var _buttons: Array[Control] = []
var _tally_tween: Tween
var _tallying: bool = false
var _last_tally_ms: int = 0
var _leaving: bool = false


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_result = GameState.last_result
	if _result == null:
		_result = _placeholder_result()
	_build()
	_start_tally.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not _tallying:
		return
	if (
		event.is_action_pressed(InputActions.UI_ACCEPT)
		or event.is_action_pressed(InputActions.JUMP)
	):
		get_viewport().set_input_as_handled()
		_finish_tally()


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	add_child(root)
	UiKit.setup_root(root)
	UiKit.make_dim(root)
	var box := UiKit.make_centered_panel(root, &"", 220.0)
	box.add_child(UiKit.make_label("Level Clear!", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(
		UiKit.make_label(
			UiKit.level_title(_result.level_id), &"SmallLabel", HORIZONTAL_ALIGNMENT_CENTER
		)
	)

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_add_row(grid, "Time", UiKit.format_time(_result.time_taken))
	var best_value := UiKit.format_time(_result.best_time)
	_add_row(grid, "Best", best_value)
	_add_row(grid, "Sun Coins", "x%02d" % _result.coins)
	_time_left_label = _add_row(grid, "Time left", "%03d" % ceili(_result.time_left))
	_bonus_label = _add_row(grid, "Time bonus", "0")
	_score_label = _add_row(grid, "Score", "%06d" % _start_score())

	_badge = UiKit.make_label("NEW BEST!", &"BadgeLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_badge.visible = false
	box.add_child(_badge)

	_button_row = HBoxContainer.new()
	_button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_button_row.modulate.a = 0.0
	box.add_child(_button_row)
	if _result.next_level_id != &"":
		_button_row.add_child(UiKit.make_button("Next", _on_next_pressed))
	_button_row.add_child(UiKit.make_button("Retry", _on_retry_pressed))
	_button_row.add_child(UiKit.make_button("Levels", _on_levels_pressed))
	_button_row.add_child(UiKit.make_button("Title", _on_title_pressed, UiKit.SFX_BACK))
	for child: Node in _button_row.get_children():
		var button := child as Button
		if button != null:
			button.custom_minimum_size = Vector2(48, 0)
			button.disabled = true
			_buttons.append(button)


func _add_row(grid: GridContainer, caption: String, value: String) -> Label:
	var caption_label := UiKit.make_label(caption, &"SmallLabel")
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(caption_label)
	var value_label := UiKit.make_label(value, &"", HORIZONTAL_ALIGNMENT_RIGHT)
	value_label.custom_minimum_size = Vector2(70, 0)
	grid.add_child(value_label)
	return value_label


func _start_score() -> int:
	return maxi(0, _result.total_score - _result.time_bonus)


func _start_tally() -> void:
	if _result.time_bonus <= 0:
		_finish_tally()
		return
	_tallying = true
	var duration := clampf(_result.time_left / 100.0, TALLY_MIN, TALLY_MAX)
	_tally_tween = create_tween().set_ignore_time_scale(true)
	_tally_tween.tween_interval(0.3)
	_tally_tween.tween_method(_set_tally, 0.0, 1.0, duration)
	_tally_tween.tween_callback(_finish_tally)


func _set_tally(progress: float) -> void:
	var bonus := roundi(_result.time_bonus * progress)
	var seconds := roundi(ceilf(_result.time_left) * (1.0 - progress))
	_time_left_label.text = "%03d" % seconds
	_bonus_label.text = str(bonus)
	_score_label.text = "%06d" % (_start_score() + bonus)
	var now := Time.get_ticks_msec()
	if now - _last_tally_ms >= TALLY_SFX_INTERVAL_MS:
		_last_tally_ms = now
		AudioService.play_sfx(&"tally", 0.02, -6.0)


func _finish_tally() -> void:
	if _tally_tween != null:
		_tally_tween.kill()
		_tally_tween = null
	_tallying = false
	_time_left_label.text = "000" if _result.time_bonus > 0 else _time_left_label.text
	_bonus_label.text = str(_result.time_bonus)
	_score_label.text = "%06d" % _result.total_score
	UiKit.pop(_score_label, 1.2)
	if _result.is_new_best:
		_show_badge()
	_show_buttons()


func _show_badge() -> void:
	_badge.visible = true
	UiKit.pop(_badge, 1.6, 0.35)
	if Settings.reduce_flash:
		return
	var pulse := _badge.create_tween().set_loops().set_ignore_time_scale(true)
	pulse.tween_property(_badge, ^"modulate", Color(1.0, 1.0, 1.0, 0.75), 0.5)
	pulse.tween_property(_badge, ^"modulate", Color.WHITE, 0.5)


func _show_buttons() -> void:
	for button: Control in _buttons:
		(button as Button).disabled = false
	UiKit.chain_horizontal(_buttons)
	var fade := _button_row.create_tween().set_ignore_time_scale(true)
	fade.tween_property(_button_row, ^"modulate:a", 1.0, 0.2)
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


func _go(level_id: StringName, path: String) -> void:
	if _leaving:
		return
	_leaving = true
	if level_id != &"":
		GameState.select_level(level_id)
	SceneRouter.change_scene(path)


func _on_next_pressed() -> void:
	_go(_result.next_level_id, ScenePaths.LEVEL)


func _on_retry_pressed() -> void:
	_go(_result.level_id, ScenePaths.LEVEL)


func _on_levels_pressed() -> void:
	_go(&"", ScenePaths.LEVEL_SELECT)


func _on_title_pressed() -> void:
	_go(&"", ScenePaths.TITLE)


## Used only when the scene runs standalone (no completed level).
func _placeholder_result() -> LevelResult:
	var result := LevelResult.new()
	result.level_id = GameState.current_level_id
	if result.level_id == &"":
		result.level_id = LevelCatalog.first_level_id()
	result.next_level_id = LevelCatalog.next_level_id(result.level_id)
	result.time_taken = 83.25
	result.time_left = 120.0
	result.coins = 12
	result.time_bonus = GameState.compute_time_bonus(result.time_left)
	result.total_score = GameState.score + result.time_bonus
	result.best_time = result.time_taken
	result.is_new_best = true
	return result
