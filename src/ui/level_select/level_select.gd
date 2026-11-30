class_name LevelSelect
extends Control
## One card per LevelCatalog level with best time and best Sun Coins from SaveService.
## Locked levels are disabled and say "LOCKED". Back / ui_cancel returns to the title.

const CARD_SIZE: Vector2 = Vector2(120, 78)

var _cards: Array[Control] = []
var _back_button: Button


func _ready() -> void:
	UiKit.setup_root(self)
	AudioService.play_music(&"title")
	_build()
	_focus_first_unlocked()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.UI_CANCEL):
		get_viewport().set_input_as_handled()
		AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
		_go_back()


func _build() -> void:
	MenuBackdrop.install(self, &"dusk", true)
	PostFx.install(self, &"menu")

	var box := UiKit.make_centered_panel(self)
	box.add_theme_constant_override(&"separation", 8)
	box.add_child(UiKit.make_label("Level Select", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 8)
	box.add_child(row)
	for level_id: StringName in LevelCatalog.LEVEL_IDS:
		var card := _make_card(level_id)
		row.add_child(card)
		_cards.append(card)

	_back_button = UiKit.make_button("Back", _go_back, UiKit.SFX_BACK)
	_back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_back_button)

	var hint := InputGlyph.new()
	hint.theme_type_variation = &"SmallLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	hint.template = "{ui_accept} Play   {ui_cancel} Back"
	_wire_focus()


func _make_card(level_id: StringName) -> Button:
	var unlocked := SaveService.is_level_unlocked(level_id)
	var card := Button.new()
	card.theme_type_variation = &"CardButton"
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_ALL
	# Locked cards stay pressable so a click gives "denied" feedback (sound + shake).
	card.set_meta(&"locked", not unlocked)
	if not unlocked:
		card.set_meta(UiSounds.MUTE_META, true)
		card.modulate = Color(0.8, 0.8, 0.85, 1.0)
	card.tooltip_text = UiKit.level_title(level_id)
	card.pressed.connect(_on_card_pressed.bind(level_id))

	var content := VBoxContainer.new()
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 6.0
	content.offset_top = 5.0
	content.offset_right = -6.0
	content.offset_bottom = -5.0
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(content)

	var title := UiKit.make_label(UiKit.level_title(level_id), &"", HORIZONTAL_ALIGNMENT_CENTER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title)
	if not unlocked:
		title.modulate = Color(1.0, 1.0, 1.0, 0.6)
		var lock := UiKit.make_label("LOCKED", &"BadgeLabel", HORIZONTAL_ALIGNMENT_CENTER)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		content.add_child(lock)
		var how := UiKit.make_label(
			"Clear the previous level", &"SmallLabel", HORIZONTAL_ALIGNMENT_CENTER
		)
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(how)
	else:
		var best := SaveService.get_best_time(level_id)
		content.add_child(
			UiKit.make_label(
				"Best " + UiKit.format_time(best), &"SmallLabel", HORIZONTAL_ALIGNMENT_CENTER
			)
		)
		var coin_row := HBoxContainer.new()
		coin_row.alignment = BoxContainer.ALIGNMENT_CENTER
		coin_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin_row.add_child(UiKit.make_icon(&"coin", Vector2(10, 10)))
		var coins := SaveService.get_coins_for_level(level_id)
		coin_row.add_child(UiKit.make_label("x%02d" % coins, &"SmallLabel"))
		content.add_child(coin_row)
	for child: Node in content.get_children():
		var control := child as Control
		if control != null:
			control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card


func _wire_focus() -> void:
	UiKit.chain_horizontal(_cards, true)
	for card: Control in _cards:
		card.focus_neighbor_bottom = card.get_path_to(_back_button)
		card.focus_neighbor_top = card.get_path_to(_back_button)
	var first := _first_unlocked()
	if first != null:
		_back_button.focus_neighbor_top = _back_button.get_path_to(first)
		_back_button.focus_neighbor_bottom = _back_button.get_path_to(first)


func _first_unlocked() -> Control:
	for card: Control in _cards:
		if card.get_meta(&"locked", false) != true:
			return card
	return null


func _focus_first_unlocked() -> void:
	var target := _first_unlocked()
	if target == null:
		target = _back_button
	target.grab_focus.call_deferred()


func _on_card_pressed(level_id: StringName) -> void:
	if not SaveService.is_level_unlocked(level_id):
		_deny(_card_for(level_id))
		return
	AudioService.play_sfx(UiKit.SFX_ACCEPT, 0.0)
	GameState.new_game()
	GameState.select_level(level_id)
	SceneRouter.change_scene(ScenePaths.LEVEL)


func _go_back() -> void:
	SceneRouter.change_scene(ScenePaths.TITLE)


func _card_for(level_id: StringName) -> Control:
	var index := LevelCatalog.LEVEL_IDS.find(level_id)
	return _cards[index] if index >= 0 and index < _cards.size() else null


## Locked card feedback: the back/deny sound and a short horizontal shake.
func _deny(card: Control) -> void:
	AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
	if card == null:
		return
	var home := card.position.x
	var tween := card.create_tween()
	for offset: float in [3.0, -3.0, 2.0, -1.0, 0.0]:
		tween.tween_property(card, ^"position:x", home + offset, 0.04)
