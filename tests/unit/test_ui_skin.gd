extends GutTest
## UI skin (UiTheme + ui.json): the generated pixel fonts load as integer-scaled bitmap
## fonts, the normal theme uses 9-slice textures that tile (never stretch), high contrast
## stays flat, and every skin id the theme asks for ships in the manifest.

@warning_ignore_start("unsafe_call_argument")

const SKIN_IDS: Array[StringName] = [
	&"ui_panel",
	&"ui_panel_gold",
	&"ui_hud_plate",
	&"ui_inset",
	&"ui_tab",
	&"ui_tab_selected",
	&"ui_tab_hover",
	&"ui_card",
	&"ui_card_hover",
	&"ui_card_disabled",
	&"ui_button",
	&"ui_button_hover",
	&"ui_button_pressed",
	&"ui_button_focus",
	&"ui_button_disabled",
	&"ui_button_focus_ring",
	&"ui_focus_frame",
	&"ui_slider_track",
	&"ui_slider_fill",
	&"ui_slider_fill_focus",
	&"ui_switch_on",
	&"ui_switch_off",
	&"icon_heart",
	&"icon_coin",
	&"icon_seed",
	&"icon_timer",
	&"icon_pip",
	&"icon_check_on",
	&"icon_check_off",
	&"icon_grabber",
	&"icon_grabber_focus",
	&"ui_logo",
]


func before_each() -> void:
	UiTheme.clear_cache()


func after_all() -> void:
	UiTheme.clear_cache()


func test_every_skin_id_ships_in_the_manifest() -> void:
	for id: StringName in SKIN_IDS:
		assert_true(ArtRegistry.has_manifest_sprite(id), "ui.json has %s" % id)


func test_hud_icons_are_12px() -> void:
	for id: StringName in [&"icon_heart", &"icon_coin", &"icon_seed", &"icon_timer"]:
		assert_eq(ArtRegistry.get_sprite_size(id), Vector2i(12, 12), String(id))


func test_pixel_fonts_load_with_integer_scaling() -> void:
	for font: Font in [UiTheme.get_font(), UiTheme.get_outline_font()]:
		var file := font as FontFile
		assert_not_null(file, "bitmap FontFile")
		if file == null:
			continue
		assert_eq(file.fixed_size, 8)
		assert_eq(file.fixed_size_scale_mode, TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY)
		assert_eq(file.get_height(8), 10.0)
		assert_gt(file.get_string_size("Skyhop", HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, 10.0)
	assert_ne(UiTheme.get_font(), UiTheme.get_outline_font())


func test_font_sizes_are_multiples_of_the_design_size() -> void:
	for size: int in [
		UiTheme.FONT_SIZE,
		UiTheme.FONT_SIZE_SMALL,
		UiTheme.FONT_SIZE_HEADER,
		UiTheme.FONT_SIZE_TITLE,
		UiTheme.FONT_SIZE_HUD
	]:
		assert_eq(size % 8, 0, "font size %d" % size)


func test_normal_theme_uses_tiled_nine_slices() -> void:
	var theme := UiTheme.build(false)
	var box := theme.get_stylebox(&"normal", &"Button") as StyleBoxTexture
	assert_not_null(box, "Button normal is a StyleBoxTexture")
	if box == null:
		return
	assert_eq(box.axis_stretch_horizontal, StyleBoxTexture.AXIS_STRETCH_MODE_TILE)
	assert_eq(box.axis_stretch_vertical, StyleBoxTexture.AXIS_STRETCH_MODE_TILE)
	assert_eq(box.region_rect.size, Vector2(24, 16))
	assert_gt(box.texture_margin_left, 0.0)
	var panel := theme.get_stylebox(&"panel", &"PanelContainer") as StyleBoxTexture
	assert_not_null(panel)
	if panel != null:
		assert_eq(panel.texture_margin_top, 8.0)
	assert_true(theme.get_stylebox(&"focus", &"Button") is StyleBoxTexture)
	assert_true(theme.has_icon(&"checked", &"CheckButton"))
	assert_true(theme.has_icon(&"grabber", &"HSlider"))


func test_high_contrast_theme_stays_flat() -> void:
	var theme := UiTheme.build(true)
	assert_true(theme.get_stylebox(&"normal", &"Button") is StyleBoxFlat)
	assert_true(theme.get_stylebox(&"panel", &"PanelContainer") is StyleBoxFlat)
	assert_eq(theme.get_color(&"font_color", &"Label"), UiPalette.HC_TEXT)


func test_text_variations_exist() -> void:
	var theme := UiTheme.build(false)
	for variation: StringName in [
		&"TitleLabel", &"HeaderLabel", &"SmallLabel", &"HudLabel", &"OverlayLabel", &"HudPlate"
	]:
		assert_ne(theme.get_type_variation_base(variation), &"", String(variation))
	assert_eq(theme.get_font(&"font", &"HudLabel"), UiTheme.get_outline_font())


func test_skin_box_reads_patch_margins_and_handles_unknown_ids() -> void:
	assert_null(UiTheme.skin_box(&"no_such_skin_id"))
	var box := UiTheme.skin_box(&"ui_panel", [1, 2, 3, 4])
	assert_not_null(box)
	if box == null:
		return
	assert_eq(box.texture_margin_left, 8.0)
	assert_eq(box.content_margin_left, 1.0)
	assert_eq(box.content_margin_bottom, 4.0)
