class_name GameOver
extends Control
## Game over screen (changed to by the Level). Shows the final score and offers
## Retry (fresh run of the same level) or Title.

var _buttons: Array[Control] = []
var _leaving: bool = false


func _ready() -> void:
	UiKit.setup_root(self)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.UI_CANCEL):
		get_viewport().set_input_as_handled()
		AudioService.play_sfx(UiKit.SFX_BACK, 0.0)
		_on_title_pressed()


func _build() -> void:
	MenuBackdrop.install(self, &"dusk")
	PostFx.install(self, &"dusk")
	# Dim the dusk sky so the result reads clearly on top of it.
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.12, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override(&"separation", 8)
	center.add_child(box)

	var title := UiKit.make_label("GAME OVER", &"TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(title)
	box.add_child(
		UiKit.make_label(
			"Score %06d" % GameState.score, &"OverlayLabel", HORIZONTAL_ALIGNMENT_CENTER
		)
	)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var retry := UiKit.make_button("Retry", _on_retry_pressed)
	row.add_child(retry)
	row.add_child(UiKit.make_button("Title", _on_title_pressed, UiKit.SFX_BACK))
	for child: Node in row.get_children():
		_buttons.append(child as Control)
	UiKit.chain_horizontal(_buttons)

	var hint := InputGlyph.new()
	hint.theme_type_variation = &"OverlayLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	hint.template = "{ui_accept} Select   {ui_cancel} Title"

	title.modulate.a = 0.0
	var tween := title.create_tween()
	tween.tween_property(title, ^"modulate:a", 1.0, 0.6)
	retry.grab_focus.call_deferred()


func _on_retry_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	var level_id := GameState.current_level_id
	if level_id == &"":
		level_id = LevelCatalog.first_level_id()
	GameState.new_game()
	GameState.select_level(level_id)
	SceneRouter.change_scene(ScenePaths.LEVEL)


func _on_title_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	SceneRouter.change_scene(ScenePaths.TITLE)
