class_name Hud
extends CanvasLayer
## In-level HUD (layer 10): lives, Sun Coins, power indicator, score and timer, plus
## tutorial prompts, "+N" score popups and a level-name banner. Reads GameState once in
## _ready, then updates only from Events. Values "pop" when they change.
## Hosts the on-screen TouchControls (layer 11) and makes room for them while they show:
## the top bar ends before the pause button and prompts rise above the bottom buttons.

const LAYER: int = 10
const POPUP_RISE: float = 16.0
const POPUP_TIME: float = 0.7
const BANNER_HOLD: float = 1.3
const BAR_MARGIN: float = 4.0
const PROMPT_TOP: float = -40.0
const PROMPT_BOTTOM: float = -8.0

## The on-screen controls hosted by the HUD (always present; hidden unless touch is used).
var touch_controls: TouchControls

var _root: Control
var _lives_label: Label
var _coins_label: Label
var _score_label: Label
var _time_label: Label
var _time_caption: Label
var _power_icon: TextureRect
var _power_label: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _banner: Label
var _popup_layer: Control
var _bar_margin: MarginContainer
var _prompt_area: Control
var _prompt_template: String = ""
var _time_warning: bool = false
var _prompt_tween: Tween
var _banner_tween: Tween


func _ready() -> void:
	layer = LAYER
	_build()
	_read_initial_state()
	_connect_events()
	_add_touch_controls()


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	UiKit.setup_root(_root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top"]:
		margin.add_theme_constant_override(side, int(BAR_MARGIN))
	_root.add_child(margin)
	_bar_margin = margin
	var bar := HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override(&"separation", 6)
	margin.add_child(bar)

	# Left plate: lives, Sun Coins, power.
	var stats := _add_plate(bar)
	_lives_label = _add_counter(stats, &"icon_heart", "Lives")
	_coins_label = _add_counter(stats, &"icon_coin", "Sun Coins")
	_power_icon = UiKit.make_icon(&"icon_seed")
	_power_icon.tooltip_text = "Power Seed"
	stats.add_child(_power_icon)
	_power_label = UiKit.make_label("", &"HudLabel")
	_power_label.custom_minimum_size = Vector2(22, 0)
	stats.add_child(_power_label)

	# Centre plate: score.
	bar.add_child(_spacer())
	var score_row := _add_plate(bar)
	score_row.add_child(_caption("SCORE"))
	_score_label = UiKit.make_label("000000", &"HudLabel", HORIZONTAL_ALIGNMENT_CENTER)
	score_row.add_child(_score_label)
	bar.add_child(_spacer())

	# Right plate: timer.
	var time_row := _add_plate(bar)
	var clock := UiKit.make_icon(&"icon_timer")
	clock.tooltip_text = "Time"
	time_row.add_child(clock)
	_time_caption = _caption("TIME")
	time_row.add_child(_time_caption)
	_time_label = UiKit.make_label("000", &"HudLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	_time_label.custom_minimum_size = Vector2(18, 0)
	time_row.add_child(_time_label)

	var prompt_area := CenterContainer.new()
	prompt_area.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	prompt_area.offset_top = PROMPT_TOP
	prompt_area.offset_bottom = PROMPT_BOTTOM
	prompt_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(prompt_area)
	_prompt_area = prompt_area
	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false
	prompt_area.add_child(_prompt_panel)
	_prompt_label = UiKit.make_label("", &"", HORIZONTAL_ALIGNMENT_CENTER)
	_prompt_panel.add_child(_prompt_label)

	_banner = UiKit.make_label("", &"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_banner.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	# Upper third of the screen, clear of Pip and the playfield centre.
	_banner.offset_top = -72.0
	_banner.offset_bottom = -52.0
	_banner.modulate.a = 0.0
	_root.add_child(_banner)

	# Score popups live outside the scaled root so they line up with world positions.
	_popup_layer = Control.new()
	_popup_layer.name = "Popups"
	_popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.theme = UiTheme.get_theme(Settings.high_contrast)
	add_child(_popup_layer)


func _add_touch_controls() -> void:
	touch_controls = TouchControls.new()
	touch_controls.name = "TouchControls"
	touch_controls.layout_changed.connect(_on_touch_layout_changed)
	add_child(touch_controls)


## Keeps the HUD clear of the touch buttons (offsets are in the UiScaler-scaled root's units).
func _on_touch_layout_changed(shown: bool, pad_top: float, pause_rect: Rect2) -> void:
	var factor := maxf(0.1, _root.scale.x)
	var view := get_viewport().get_visible_rect().size
	var right := BAR_MARGIN
	var bottom := PROMPT_BOTTOM
	if shown:
		right = maxf(BAR_MARGIN, (view.x - pause_rect.position.x) / factor)
		bottom = minf(PROMPT_BOTTOM, -(view.y - pad_top) / factor - 2.0)
	_bar_margin.add_theme_constant_override(&"margin_right", roundi(right))
	_prompt_area.offset_bottom = bottom
	_prompt_area.offset_top = bottom + (PROMPT_TOP - PROMPT_BOTTOM)


func _add_counter(row: HBoxContainer, icon_id: StringName, tooltip: String) -> Label:
	var icon := UiKit.make_icon(icon_id)
	icon.tooltip_text = tooltip
	row.add_child(icon)
	var label := UiKit.make_label("x00", &"HudLabel")
	label.custom_minimum_size = Vector2(18, 0)
	row.add_child(label)
	return label


## A translucent plum plate (HudPlate) in the bar; returns the row inside it.
func _add_plate(bar: HBoxContainer) -> HBoxContainer:
	var plate := PanelContainer.new()
	plate.theme_type_variation = &"HudPlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	plate.add_child(row)
	return row


func _caption(text: String) -> Label:
	var label := UiKit.make_label(text, &"HudLabel")
	label.add_theme_color_override(&"font_color", UiPalette.GOLD)
	return label


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _read_initial_state() -> void:
	_set_lives(GameState.lives, false)
	_set_coins(GameState.coins, false)
	_set_score(GameState.score, false)
	_set_powered(GameState.is_powered(), false)
	_set_time(ceili(GameState.time_left), false)
	_apply_palette()


func _connect_events() -> void:
	Events.lives_changed.connect(func(value: int) -> void: _set_lives(value, true))
	Events.coins_changed.connect(func(value: int) -> void: _set_coins(value, true))
	Events.score_changed.connect(func(value: int) -> void: _set_score(value, true))
	Events.player_powered_changed.connect(func(on: bool) -> void: _set_powered(on, true))
	Events.timer_changed.connect(func(value: int) -> void: _set_time(value, true))
	Events.time_running_out.connect(_on_time_running_out)
	Events.score_awarded.connect(_on_score_awarded)
	Events.level_started.connect(_on_level_started)
	Events.game_paused.connect(_on_game_paused)
	Events.prompt_shown.connect(_on_prompt_shown)
	Events.prompt_hidden.connect(_on_prompt_hidden)
	Events.input_device_changed.connect(func(_d: int) -> void: _refresh_prompt())
	Events.bindings_changed.connect(func(_a: StringName) -> void: _refresh_prompt())
	Events.settings_changed.connect(_on_settings_changed)


func _set_lives(value: int, animate: bool) -> void:
	_lives_label.text = "x%d" % value
	if animate:
		UiKit.pop(_lives_label)


func _set_coins(value: int, animate: bool) -> void:
	_coins_label.text = "x%02d" % value
	if animate:
		UiKit.pop(_coins_label, 1.25)


func _set_score(value: int, animate: bool) -> void:
	_score_label.text = "%06d" % value
	if animate:
		UiKit.pop(_score_label, 1.15)


func _set_powered(on: bool, animate: bool) -> void:
	# Not color-only: the label text also changes.
	_power_icon.modulate = Color.WHITE if on else Color(1.0, 1.0, 1.0, 0.3)
	_power_label.text = "POW" if on else "--"
	if animate:
		UiKit.pop(_power_icon, 1.5, 0.3)


func _set_time(seconds: int, animate: bool) -> void:
	_time_label.text = "%03d" % maxi(0, seconds)
	var warning := seconds <= GameState.TIME_WARNING_SECONDS and seconds > 0
	if warning != _time_warning:
		_time_warning = warning
		_apply_palette()
	if animate and _time_warning:
		UiKit.pop(_time_label, 1.2)


func _apply_palette() -> void:
	var hc := Settings.high_contrast
	var color := UiPalette.warn(hc) if _time_warning else UiPalette.text(hc)
	_time_label.add_theme_color_override(&"font_color", color)
	_time_caption.text = "HURRY!" if _time_warning else "TIME"
	var caption_color := UiPalette.warn(hc) if _time_warning else UiPalette.GOLD
	if hc and not _time_warning:
		caption_color = UiPalette.text(hc)
	_time_caption.add_theme_color_override(&"font_color", caption_color)
	_popup_layer.theme = UiTheme.get_theme(hc)


func _on_time_running_out() -> void:
	_time_warning = true
	_apply_palette()
	if not Settings.reduce_flash:
		var blink := _time_label.create_tween().set_loops(3)
		blink.tween_property(_time_label, ^"modulate:a", 0.3, 0.12)
		blink.tween_property(_time_label, ^"modulate:a", 1.0, 0.12)


func _on_score_awarded(points: int, world_position: Vector2) -> void:
	var screen := get_viewport().get_canvas_transform() * world_position
	var label := UiKit.make_label("+%d" % points, &"HudLabel", HORIZONTAL_ALIGNMENT_CENTER)
	label.add_theme_font_size_override(&"font_size", UiTheme.FONT_SIZE_SMALL)
	label.add_theme_color_override(&"font_color", UiPalette.GOLD)
	_popup_layer.add_child(label)
	label.reset_size()
	label.position = screen - Vector2(label.size.x * 0.5, 24.0)
	var tween := label.create_tween().set_parallel()
	(
		tween
		. tween_property(label, ^"position:y", label.position.y - POPUP_RISE, POPUP_TIME)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)
	tween.tween_property(label, ^"modulate:a", 0.0, POPUP_TIME * 0.5).set_delay(POPUP_TIME * 0.5)
	tween.chain().tween_callback(label.queue_free)


func _on_level_started(level_id: StringName) -> void:
	if level_id == &"":
		return
	_banner.text = UiKit.level_title(level_id)
	_banner.modulate.a = 0.0
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = _banner.create_tween()
	var tween := _banner_tween
	tween.tween_property(_banner, ^"modulate:a", 1.0, 0.25)
	tween.tween_interval(BANNER_HOLD)
	tween.tween_property(_banner, ^"modulate:a", 0.0, 0.4)


func _on_prompt_shown(template: String) -> void:
	_prompt_template = template
	_refresh_prompt()
	_prompt_panel.visible = true
	if _prompt_tween != null:
		_prompt_tween.kill()
	_prompt_panel.modulate.a = 0.0
	_prompt_tween = _prompt_panel.create_tween()
	_prompt_tween.tween_property(_prompt_panel, ^"modulate:a", 1.0, 0.2)


func _on_prompt_hidden() -> void:
	_prompt_template = ""
	if _prompt_tween != null:
		_prompt_tween.kill()
	_prompt_tween = _prompt_panel.create_tween()
	_prompt_tween.tween_property(_prompt_panel, ^"modulate:a", 0.0, 0.25)
	_prompt_tween.tween_callback(_prompt_panel.hide)


func _refresh_prompt() -> void:
	if _prompt_template.is_empty():
		return
	_prompt_label.text = InputDevice.format_prompt(_prompt_template)


func _on_settings_changed(key: StringName) -> void:
	if key == &"high_contrast" or key == Settings.KEY_ALL:
		_apply_palette()


## The level-title banner would freeze half-faded behind the pause menu: drop it.
func _on_game_paused(paused: bool) -> void:
	if paused and _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
		_banner.modulate.a = 0.0
