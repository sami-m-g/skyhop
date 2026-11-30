class_name UiPalette
extends RefCounted
## Colorblind-safe UI palette based on the Okabe-Ito set, plus the wood-and-parchment
## skin colours (keys from docs/ART_DIRECTION.md). Meaning is never carried by color
## alone: every colored state also has text or an icon change.

# --- Okabe-Ito base colors ---
const BLACK: Color = Color("000000")
const ORANGE: Color = Color("e69f00")
const SKY_BLUE: Color = Color("56b4e9")
const BLUISH_GREEN: Color = Color("009e73")
const YELLOW: Color = Color("f0e442")
const BLUE: Color = Color("0072b2")
const VERMILLION: Color = Color("d55e00")
const REDDISH_PURPLE: Color = Color("cc79a7")

# --- Standard UI roles ---
const TEXT: Color = Color("f4f1e8")
const TEXT_DIM: Color = Color("aab0c8")
const TEXT_DISABLED: Color = Color("6b7088")
const OUTLINE: Color = Color("10121f")
const PANEL_BG: Color = Color(0.07, 0.09, 0.18, 0.94)
const PANEL_BORDER: Color = SKY_BLUE
const DIM_OVERLAY: Color = Color(0.0, 0.0, 0.05, 0.6)
const BUTTON_BG: Color = Color("2a3466")
const BUTTON_HOVER: Color = Color("3a4a8c")
const BUTTON_PRESSED: Color = BLUE
const BUTTON_DISABLED: Color = Color("252838")
const FOCUS: Color = YELLOW
const ACCENT: Color = Color("ffb833")
const GOOD: Color = BLUISH_GREEN
const WARN: Color = VERMILLION
const COIN: Color = YELLOW

# --- Wood-and-parchment skin (art palette keys in brackets) ---
## Body text on parchment [e].
const INK: Color = Color("4a2a33")
## Secondary text on parchment [r].
const INK_DIM: Color = Color("74402f")
## Text of the focused control [q].
const INK_FOCUS: Color = Color("5c1a35")
## Disabled text on a stone plate [n].
const INK_DISABLED: Color = Color("3d3d5c")
## Light text on dark wood [J].
const PARCHMENT: Color = Color("fff3dc")
const WOOD_DARK: Color = Color("4a2a33")
const WOOD_LIGHT: Color = Color("d39a55")
## Sun gold [Y]: headers, titles, badges.
const GOLD: Color = Color("ffb833")
## Plum drop shadow under titles [x].
const SHADOW: Color = Color(0.29, 0.18, 0.42, 0.85)
## Translucent plum plate behind HUD counters [k].
const HUD_PLATE: Color = Color(0.2, 0.13, 0.25, 0.85)

# --- High-contrast roles ---
const HC_TEXT: Color = Color.WHITE
const HC_TEXT_DIM: Color = Color("e0e0e0")
const HC_PANEL_BG: Color = Color(0.0, 0.0, 0.0, 0.97)
const HC_PANEL_BORDER: Color = Color.WHITE
const HC_BUTTON_BG: Color = Color.BLACK
const HC_BUTTON_HOVER: Color = Color("303030")
const HC_FOCUS: Color = YELLOW
const HC_WARN: Color = ORANGE
const HC_GOOD: Color = SKY_BLUE


static func text(high_contrast: bool) -> Color:
	return HC_TEXT if high_contrast else TEXT


static func text_dim(high_contrast: bool) -> Color:
	return HC_TEXT_DIM if high_contrast else TEXT_DIM


static func warn(high_contrast: bool) -> Color:
	return HC_WARN if high_contrast else WARN


static func good(high_contrast: bool) -> Color:
	return HC_GOOD if high_contrast else GOOD


static func focus(high_contrast: bool) -> Color:
	return HC_FOCUS if high_contrast else FOCUS


static func accent(high_contrast: bool) -> Color:
	return YELLOW if high_contrast else ACCENT
