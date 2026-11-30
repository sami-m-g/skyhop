class_name UiTheme
extends RefCounted
## Builds the Skyhop UI Theme in code (normal and high-contrast variants, cached).
##
## Normal mode is the wood-and-parchment skin from assets/art/manifest/ui.json (9-slice
## StyleBoxTextures, tiled, never stretched) with the generated pixel font
## (assets/art/ui/font_skyhop*.fnt, 8 px, drawn only at integer multiples). Missing art
## falls back to flat boxes, so the UI never breaks. High contrast keeps flat black/white
## boxes with a thick yellow focus ring, but still uses the pixel font.
## Apply with `root.theme = UiTheme.get_theme(hc)`; UiKit.setup_root does this and swaps
## the theme live when Settings.high_contrast changes.
##
## Type variations: TitleLabel, HeaderLabel, SmallLabel, HudLabel, OverlayLabel,
## BadgeLabel, CardButton, DimPanel, ModalPanel, HudPlate.
## Text on parchment is dark ink; use OverlayLabel / HudLabel (white, ink outline) for
## text drawn straight over the world or a sky.

const FONT_PATH: String = "res://assets/art/ui/font_skyhop.fnt"
const FONT_OUTLINE_PATH: String = "res://assets/art/ui/font_skyhop_outline.fnt"
const LEGACY_FONT_PATH: String = "res://assets/fonts/kenney_pixel.ttf"
## The pixel font is designed at 8 px: every size is a multiple of 8.
const FONT_SIZE: int = 8
const FONT_SIZE_SMALL: int = 8
const FONT_SIZE_HEADER: int = 16
const FONT_SIZE_TITLE: int = 24
const FONT_SIZE_HUD: int = 8
const FOCUS_WIDTH: int = 2
## Focus brackets sit this far outside the focused control.
const FOCUS_EXPAND: float = 3.0

static var _cache: Dictionary[bool, Theme] = {}
static var _font: Font
static var _outline_font: Font
static var _font_checked: bool = false


## Cached Theme for the given contrast mode.
static func get_theme(high_contrast: bool = false) -> Theme:
	if not _cache.has(high_contrast):
		_cache[high_contrast] = build(high_contrast)
	return _cache[high_contrast]


## Drops cached themes and fonts (tests, or after ArtRegistry.clear()).
static func clear_cache() -> void:
	_cache.clear()
	_font = null
	_outline_font = null
	_font_checked = false


## Builds a fresh Theme (use get_theme() in game code).
static func build(high_contrast: bool = false) -> Theme:
	var theme := Theme.new()
	var font := get_font()
	if font != null:
		theme.default_font = font
	theme.default_font_size = FONT_SIZE
	_add_labels(theme, high_contrast)
	if high_contrast:
		_add_flat_buttons(theme)
		_add_flat_panels(theme)
		_add_flat_ranges(theme)
		_add_flat_tabs(theme)
	else:
		_add_skin_buttons(theme)
		_add_skin_panels(theme)
		_add_skin_ranges(theme)
		_add_skin_tabs(theme)
	_add_layout(theme)
	_add_popups(theme, high_contrast)
	return theme


## The plain pixel font (white glyphs, tinted by font_color), else the legacy TTF, else
## null (engine default).
static func get_font() -> Font:
	_load_fonts()
	return _font


## The pixel font with a baked 1 px ink outline and drop shadow (HUD, headers, titles).
## Falls back to get_font().
static func get_outline_font() -> Font:
	_load_fonts()
	return _outline_font if _outline_font != null else _font


static func _load_fonts() -> void:
	if _font_checked:
		return
	_font_checked = true
	_font = _load_bitmap_font(FONT_PATH)
	_outline_font = _load_bitmap_font(FONT_OUTLINE_PATH)
	if _font != null:
		return
	if ResourceLoader.exists(LEGACY_FONT_PATH):
		_font = load(LEGACY_FONT_PATH) as Font
	elif FileAccess.file_exists(LEGACY_FONT_PATH):
		var file := FontFile.new()
		if file.load_dynamic_font(LEGACY_FONT_PATH) == OK:
			file.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			file.hinting = TextServer.HINTING_NONE
			_font = file


static func _load_bitmap_font(path: String) -> FontFile:
	if not ResourceLoader.exists(path):
		return null
	var file := load(path) as FontFile
	if file == null:
		return null
	# Only ever scale the 8 px bitmap by whole numbers (8, 16, 24 ...): no mixels.
	file.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	file.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return file


static func make_box(
	bg: Color, border: Color = Color.TRANSPARENT, border_width: int = 0, radius: int = 2
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(4.0)
	box.anti_aliasing = false
	return box


## 9-slice StyleBoxTexture for a ui.json sprite id (patch_margin meta = [l, t, r, b]).
## Edges and centre tile instead of stretching. content = [l, t, r, b] content margins
## (empty = the patch margins). Returns null when the sprite has no real art.
static func skin_box(id: StringName, content: Array = []) -> StyleBoxTexture:
	if not ArtRegistry.has_manifest_sprite(id):
		return null
	var texture := ArtRegistry.get_texture(id)
	var box := StyleBoxTexture.new()
	var atlas := texture as AtlasTexture
	if atlas != null:
		box.texture = atlas.atlas
		box.region_rect = atlas.region
	else:
		box.texture = texture
	var meta := ArtRegistry.get_sprite_meta(id)
	var margin := _four(meta.get("patch_margin", []), 4.0)
	box.texture_margin_left = margin[0]
	box.texture_margin_top = margin[1]
	box.texture_margin_right = margin[2]
	box.texture_margin_bottom = margin[3]
	var expand: float = JsonUtil.get_float(meta, "expand_margin", 0.0)
	box.set_expand_margin_all(expand)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	var inner := margin if content.is_empty() else _four(content, 4.0)
	box.content_margin_left = inner[0]
	box.content_margin_top = inner[1]
	box.content_margin_right = inner[2]
	box.content_margin_bottom = inner[3]
	return box


## Texture for an icon id from ui.json (null when there is no real art).
static func skin_icon(id: StringName) -> Texture2D:
	if not ArtRegistry.has_manifest_sprite(id):
		return null
	return ArtRegistry.get_texture(id)


static func _four(value: Variant, fallback: float) -> Array[float]:
	var out: Array[float] = [fallback, fallback, fallback, fallback]
	if value is Array:
		var list := value as Array
		for i: int in mini(4, list.size()):
			var item: Variant = list[i]
			if item is float or item is int:
				out[i] = item
	elif value is float or value is int:
		var all: float = value
		out = [all, all, all, all]
	return out


# --- Labels -------------------------------------------------------------------------


static func _add_labels(theme: Theme, hc: bool) -> void:
	var outline_font := get_outline_font()
	theme.set_color(&"font_color", &"Label", UiPalette.text(hc) if hc else UiPalette.INK)
	theme.set_color(&"font_outline_color", &"Label", UiPalette.OUTLINE)
	theme.set_constant(&"outline_size", &"Label", 0)
	theme.set_constant(&"line_spacing", &"Label", 1)

	_variation(theme, &"TitleLabel", &"Label")
	theme.set_font(&"font", &"TitleLabel", outline_font)
	theme.set_font_size(&"font_size", &"TitleLabel", FONT_SIZE_TITLE)
	theme.set_color(&"font_color", &"TitleLabel", UiPalette.accent(hc))
	theme.set_color(&"font_shadow_color", &"TitleLabel", UiPalette.SHADOW)
	theme.set_constant(&"shadow_offset_x", &"TitleLabel", 0)
	theme.set_constant(&"shadow_offset_y", &"TitleLabel", 3)

	_variation(theme, &"HeaderLabel", &"Label")
	theme.set_font(&"font", &"HeaderLabel", outline_font)
	theme.set_font_size(&"font_size", &"HeaderLabel", FONT_SIZE_HEADER)
	theme.set_color(&"font_color", &"HeaderLabel", UiPalette.accent(hc))

	_variation(theme, &"SmallLabel", &"Label")
	theme.set_font_size(&"font_size", &"SmallLabel", FONT_SIZE_SMALL)
	theme.set_color(
		&"font_color", &"SmallLabel", UiPalette.text_dim(hc) if hc else UiPalette.INK_DIM
	)

	_variation(theme, &"HudLabel", &"Label")
	theme.set_font(&"font", &"HudLabel", outline_font)
	theme.set_font_size(&"font_size", &"HudLabel", FONT_SIZE_HUD)
	theme.set_color(&"font_color", &"HudLabel", UiPalette.text(hc))

	_variation(theme, &"OverlayLabel", &"Label")
	theme.set_font(&"font", &"OverlayLabel", outline_font)
	theme.set_font_size(&"font_size", &"OverlayLabel", FONT_SIZE)
	theme.set_color(&"font_color", &"OverlayLabel", UiPalette.text(hc))

	_variation(theme, &"BadgeLabel", &"Label")
	theme.set_color(&"font_color", &"BadgeLabel", UiPalette.INK if not hc else UiPalette.BLACK)
	var badge := make_box(UiPalette.GOLD if not hc else UiPalette.YELLOW, UiPalette.OUTLINE, 1, 0)
	badge.set_content_margin_all(2.0)
	badge.content_margin_left = 5.0
	badge.content_margin_right = 5.0
	theme.set_stylebox(&"normal", &"BadgeLabel", badge)

	theme.set_stylebox(&"panel", &"TooltipPanel", _dark_plate())
	theme.set_color(&"font_color", &"TooltipLabel", UiPalette.TEXT)


# --- Skinned (normal) ---------------------------------------------------------------


static func _add_skin_buttons(theme: Theme) -> void:
	var normal: StyleBox = skin_box(&"ui_button", [7, 4, 7, 6])
	if normal == null:
		_add_flat_buttons(theme)
		return
	var hover: StyleBox = skin_box(&"ui_button_hover", [7, 4, 7, 6])
	var pressed: StyleBox = skin_box(&"ui_button_pressed", [7, 5, 7, 5])
	var disabled: StyleBox = skin_box(&"ui_button_disabled", [7, 4, 7, 6])
	var focus: StyleBox = _focus_ring()
	for type: StringName in [&"Button", &"OptionButton"]:
		theme.set_stylebox(&"normal", type, normal)
		theme.set_stylebox(&"hover", type, hover)
		theme.set_stylebox(&"pressed", type, pressed)
		theme.set_stylebox(&"hover_pressed", type, pressed)
		theme.set_stylebox(&"disabled", type, disabled)
		theme.set_stylebox(&"focus", type, focus)
		_button_font_colors(theme, type)
		theme.set_constant(&"h_separation", type, 4)

	# CheckButton: a bare row (label + toggle switch) with focus brackets.
	var bare := StyleBoxEmpty.new()
	bare.set_content_margin_all(2.0)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		theme.set_stylebox(state, &"CheckButton", bare)
		theme.set_stylebox(state, &"CheckBox", bare)
	theme.set_stylebox(&"focus", &"CheckButton", _focus_frame())
	theme.set_stylebox(&"focus", &"CheckBox", _focus_frame())
	_button_font_colors(theme, &"CheckButton")
	_button_font_colors(theme, &"CheckBox")
	theme.set_constant(&"h_separation", &"CheckButton", 4)
	_icon(theme, &"checked", &"CheckButton", &"ui_switch_on")
	_icon(theme, &"unchecked", &"CheckButton", &"ui_switch_off")
	_icon(theme, &"checked_disabled", &"CheckButton", &"ui_switch_on_disabled")
	_icon(theme, &"unchecked_disabled", &"CheckButton", &"ui_switch_off_disabled")
	_icon(theme, &"checked_mirrored", &"CheckButton", &"ui_switch_on")
	_icon(theme, &"unchecked_mirrored", &"CheckButton", &"ui_switch_off")
	_icon(theme, &"checked", &"CheckBox", &"icon_check_on")
	_icon(theme, &"unchecked", &"CheckBox", &"icon_check_off")

	_variation(theme, &"CardButton", &"Button")
	var card: StyleBox = skin_box(&"ui_card", [6, 6, 6, 8])
	var card_hover: StyleBox = skin_box(&"ui_card_hover", [6, 6, 6, 8])
	theme.set_stylebox(&"normal", &"CardButton", card)
	theme.set_stylebox(&"hover", &"CardButton", card_hover)
	theme.set_stylebox(&"pressed", &"CardButton", card_hover)
	theme.set_stylebox(&"hover_pressed", &"CardButton", card_hover)
	theme.set_stylebox(&"disabled", &"CardButton", skin_box(&"ui_card_disabled", [6, 6, 6, 8]))
	theme.set_stylebox(&"focus", &"CardButton", _focus_frame())


static func _button_font_colors(theme: Theme, type: StringName) -> void:
	theme.set_color(&"font_color", type, UiPalette.INK)
	theme.set_color(&"font_hover_color", type, UiPalette.INK)
	theme.set_color(&"font_focus_color", type, UiPalette.INK_FOCUS)
	theme.set_color(&"font_pressed_color", type, UiPalette.INK)
	theme.set_color(&"font_hover_pressed_color", type, UiPalette.INK)
	theme.set_color(&"font_disabled_color", type, UiPalette.INK_DISABLED)
	theme.set_color(&"font_outline_color", type, UiPalette.OUTLINE)
	theme.set_constant(&"outline_size", type, 0)


static func _add_skin_panels(theme: Theme) -> void:
	var panel: StyleBox = skin_box(&"ui_panel", [10, 9, 10, 10])
	if panel == null:
		_add_flat_panels(theme)
		return
	theme.set_stylebox(&"panel", &"PanelContainer", panel)
	theme.set_stylebox(&"panel", &"Panel", panel)

	_variation(theme, &"DimPanel", &"PanelContainer")
	var dim := StyleBoxFlat.new()
	dim.bg_color = UiPalette.DIM_OVERLAY
	theme.set_stylebox(&"panel", &"DimPanel", dim)

	_variation(theme, &"ModalPanel", &"PanelContainer")
	theme.set_stylebox(&"panel", &"ModalPanel", skin_box(&"ui_panel_gold", [11, 10, 11, 11]))

	_variation(theme, &"HudPlate", &"PanelContainer")
	theme.set_stylebox(&"panel", &"HudPlate", _dark_plate())


static func _dark_plate() -> StyleBox:
	var plate: StyleBox = skin_box(&"ui_hud_plate", [5, 3, 5, 3])
	if plate != null:
		return plate
	var flat := make_box(UiPalette.HUD_PLATE, UiPalette.OUTLINE, 1, 2)
	flat.set_content_margin_all(3.0)
	return flat


static func _add_skin_ranges(theme: Theme) -> void:
	var track: StyleBox = skin_box(&"ui_slider_track", [4, 4, 4, 4])
	if track == null:
		_add_flat_ranges(theme)
		return
	theme.set_stylebox(&"slider", &"HSlider", track)
	theme.set_stylebox(&"grabber_area", &"HSlider", skin_box(&"ui_slider_fill", [4, 4, 4, 4]))
	theme.set_stylebox(
		&"grabber_area_highlight", &"HSlider", skin_box(&"ui_slider_fill_focus", [4, 4, 4, 4])
	)
	theme.set_stylebox(&"focus", &"HSlider", _focus_frame())
	_icon(theme, &"grabber", &"HSlider", &"icon_grabber")
	_icon(theme, &"grabber_highlight", &"HSlider", &"icon_grabber_focus")
	_icon(theme, &"grabber_disabled", &"HSlider", &"icon_grabber")
	theme.set_constant(&"center_grabber", &"HSlider", 1)
	theme.set_constant(&"grabber_offset", &"HSlider", 0)

	var scroll := make_box(UiPalette.WOOD_DARK, Color.TRANSPARENT, 0, 2)
	scroll.set_content_margin_all(2.0)
	var grab := make_box(UiPalette.WOOD_LIGHT, UiPalette.OUTLINE, 1, 2)
	var grab_hi := make_box(UiPalette.GOLD, UiPalette.OUTLINE, 1, 2)
	for type: StringName in [&"VScrollBar", &"HScrollBar"]:
		theme.set_stylebox(&"scroll", type, scroll)
		theme.set_stylebox(&"grabber", type, grab)
		theme.set_stylebox(&"grabber_highlight", type, grab_hi)
		theme.set_stylebox(&"grabber_pressed", type, grab_hi)


static func _add_skin_tabs(theme: Theme) -> void:
	var selected: StyleBox = skin_box(&"ui_tab_selected", [7, 4, 7, 3])
	if selected == null:
		_add_flat_tabs(theme)
		return
	var unselected: StyleBox = skin_box(&"ui_tab", [7, 5, 7, 2])
	var hovered: StyleBox = skin_box(&"ui_tab_hover", [7, 5, 7, 2])
	var focus := _focus_frame()
	for type: StringName in [&"TabContainer", &"TabBar"]:
		theme.set_stylebox(&"tab_selected", type, selected)
		theme.set_stylebox(&"tab_unselected", type, unselected)
		theme.set_stylebox(&"tab_hovered", type, hovered)
		theme.set_stylebox(&"tab_focus", type, focus)
		theme.set_color(&"font_selected_color", type, UiPalette.INK)
		theme.set_color(&"font_unselected_color", type, UiPalette.PARCHMENT)
		theme.set_color(&"font_hovered_color", type, UiPalette.INK)
		theme.set_constant(&"tab_separation", type, 1)
	theme.set_stylebox(&"panel", &"TabContainer", skin_box(&"ui_inset", [6, 5, 6, 5]))


## Gold rim + corner brackets around a 9-slice button (drawn over the plate).
static func _focus_ring() -> StyleBox:
	var ring: StyleBox = skin_box(&"ui_button_focus_ring", [0, 0, 0, 0])
	return ring if ring != null else _flat_focus(false)


## Gold corner brackets around any control (sliders, toggles, cards, tabs).
static func _focus_frame() -> StyleBox:
	var frame: StyleBoxTexture = skin_box(&"ui_focus_frame", [0, 0, 0, 0])
	if frame == null:
		return _flat_focus(false)
	frame.draw_center = false
	frame.set_expand_margin_all(FOCUS_EXPAND)
	return frame


static func _icon(theme: Theme, icon_name: StringName, type: StringName, id: StringName) -> void:
	var texture := skin_icon(id)
	if texture != null:
		theme.set_icon(icon_name, type, texture)


# --- Flat (high contrast, or missing art) -------------------------------------------


static func _flat_focus(hc: bool) -> StyleBoxFlat:
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = UiPalette.focus(hc)
	focus.set_border_width_all(FOCUS_WIDTH)
	focus.set_corner_radius_all(3)
	focus.set_expand_margin_all(2.0)
	focus.anti_aliasing = false
	return focus


static func _add_flat_buttons(theme: Theme) -> void:
	var border := UiPalette.HC_PANEL_BORDER
	var normal := make_box(UiPalette.HC_BUTTON_BG, border, 1)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 3.0
	normal.content_margin_bottom = 3.0
	var hover_box := normal.duplicate() as StyleBoxFlat
	hover_box.bg_color = UiPalette.HC_BUTTON_HOVER
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = UiPalette.BUTTON_PRESSED
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = UiPalette.BUTTON_DISABLED
	disabled.border_color = UiPalette.TEXT_DISABLED
	var focus := _flat_focus(true)

	for type: StringName in [&"Button", &"CheckButton", &"CheckBox", &"OptionButton"]:
		theme.set_stylebox(&"normal", type, normal)
		theme.set_stylebox(&"hover", type, hover_box)
		theme.set_stylebox(&"pressed", type, pressed)
		theme.set_stylebox(&"hover_pressed", type, pressed)
		theme.set_stylebox(&"disabled", type, disabled)
		theme.set_stylebox(&"focus", type, focus)
		theme.set_color(&"font_color", type, UiPalette.HC_TEXT)
		theme.set_color(&"font_hover_color", type, UiPalette.HC_TEXT)
		theme.set_color(&"font_focus_color", type, UiPalette.HC_FOCUS)
		theme.set_color(&"font_pressed_color", type, UiPalette.HC_TEXT)
		theme.set_color(&"font_hover_pressed_color", type, UiPalette.HC_TEXT)
		theme.set_color(&"font_disabled_color", type, UiPalette.TEXT_DISABLED)
		theme.set_color(&"font_outline_color", type, UiPalette.OUTLINE)
		theme.set_constant(&"outline_size", type, 0)
		theme.set_constant(&"h_separation", type, 4)

	_variation(theme, &"CardButton", &"Button")
	var card := make_box(UiPalette.HC_BUTTON_BG, border, 1, 4)
	card.set_content_margin_all(6.0)
	var card_hover := card.duplicate() as StyleBoxFlat
	card_hover.bg_color = UiPalette.HC_BUTTON_HOVER
	var card_disabled := card.duplicate() as StyleBoxFlat
	card_disabled.bg_color = UiPalette.BUTTON_DISABLED
	card_disabled.border_color = UiPalette.TEXT_DISABLED
	theme.set_stylebox(&"normal", &"CardButton", card)
	theme.set_stylebox(&"hover", &"CardButton", card_hover)
	theme.set_stylebox(&"pressed", &"CardButton", card_hover)
	theme.set_stylebox(&"disabled", &"CardButton", card_disabled)


static func _add_flat_panels(theme: Theme) -> void:
	var panel := make_box(UiPalette.HC_PANEL_BG, UiPalette.HC_PANEL_BORDER, 2, 4)
	panel.set_content_margin_all(8.0)
	theme.set_stylebox(&"panel", &"PanelContainer", panel)
	theme.set_stylebox(&"panel", &"Panel", panel)

	_variation(theme, &"DimPanel", &"PanelContainer")
	var dim := StyleBoxFlat.new()
	dim.bg_color = UiPalette.DIM_OVERLAY
	theme.set_stylebox(&"panel", &"DimPanel", dim)

	_variation(theme, &"ModalPanel", &"PanelContainer")
	var modal := make_box(UiPalette.HC_PANEL_BG, UiPalette.HC_FOCUS, 2, 4)
	modal.set_content_margin_all(10.0)
	theme.set_stylebox(&"panel", &"ModalPanel", modal)

	_variation(theme, &"HudPlate", &"PanelContainer")
	var plate := make_box(UiPalette.HC_PANEL_BG, UiPalette.HC_PANEL_BORDER, 1, 2)
	plate.set_content_margin_all(3.0)
	theme.set_stylebox(&"panel", &"HudPlate", plate)


static func _add_flat_ranges(theme: Theme) -> void:
	var track := make_box(UiPalette.OUTLINE, UiPalette.HC_TEXT_DIM, 1, 2)
	track.set_content_margin_all(2.0)
	var fill := make_box(UiPalette.YELLOW, Color.TRANSPARENT)
	fill.set_content_margin_all(2.0)
	var fill_focus := fill.duplicate() as StyleBoxFlat
	fill_focus.bg_color = UiPalette.HC_FOCUS
	var focus := _flat_focus(true)
	focus.set_expand_margin_all(3.0)
	theme.set_stylebox(&"slider", &"HSlider", track)
	theme.set_stylebox(&"grabber_area", &"HSlider", fill)
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", fill_focus)
	theme.set_stylebox(&"focus", &"HSlider", focus)
	theme.set_constant(&"center_grabber", &"HSlider", 1)
	theme.set_constant(&"grabber_offset", &"HSlider", 0)


static func _add_flat_tabs(theme: Theme) -> void:
	var border := UiPalette.HC_PANEL_BORDER
	var selected := make_box(UiPalette.HC_BUTTON_HOVER, border, 1)
	selected.content_margin_left = 6.0
	selected.content_margin_right = 6.0
	var unselected := selected.duplicate() as StyleBoxFlat
	unselected.bg_color = UiPalette.HC_BUTTON_BG
	var focus := _flat_focus(true)
	focus.set_expand_margin_all(1.0)
	var tab_panel := make_box(Color(0, 0, 0, 0.25), border, 1, 2)
	tab_panel.set_content_margin_all(6.0)
	for type: StringName in [&"TabContainer", &"TabBar"]:
		theme.set_stylebox(&"tab_selected", type, selected)
		theme.set_stylebox(&"tab_unselected", type, unselected)
		theme.set_stylebox(&"tab_hovered", type, selected)
		theme.set_stylebox(&"tab_focus", type, focus)
		theme.set_color(&"font_selected_color", type, UiPalette.YELLOW)
		theme.set_color(&"font_unselected_color", type, UiPalette.HC_TEXT_DIM)
		theme.set_color(&"font_hovered_color", type, UiPalette.HC_TEXT)
	theme.set_stylebox(&"panel", &"TabContainer", tab_panel)


# --- Shared -------------------------------------------------------------------------


static func _add_layout(theme: Theme) -> void:
	theme.set_constant(&"separation", &"VBoxContainer", 4)
	theme.set_constant(&"separation", &"HBoxContainer", 4)
	theme.set_constant(&"h_separation", &"GridContainer", 6)
	theme.set_constant(&"v_separation", &"GridContainer", 4)


static func _add_popups(theme: Theme, hc: bool) -> void:
	var panel: StyleBox = null if hc else skin_box(&"ui_panel", [8, 8, 8, 8])
	if panel == null:
		panel = make_box(UiPalette.HC_PANEL_BG, UiPalette.focus(hc), 1)
	theme.set_stylebox(&"panel", &"PopupMenu", panel)
	theme.set_color(&"font_color", &"PopupMenu", UiPalette.HC_TEXT if hc else UiPalette.INK)
	theme.set_color(
		&"font_hover_color", &"PopupMenu", UiPalette.focus(hc) if hc else UiPalette.INK_FOCUS
	)


static func _variation(theme: Theme, variation: StringName, base: StringName) -> void:
	theme.set_type_variation(variation, base)
