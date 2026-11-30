class_name GlowHalo
extends Sprite2D
## Additive halo drawn behind a glowing thing (Sun Coins, the Power Seed, the loot-block
## rune, fireflies). Uses the white fx_glow / fx_glow_small textures tinted by `tint`, with
## a CanvasItemMaterial in BLEND_MODE_ADD (no WorldEnvironment glow, so it is cheap and
## works on the Compatibility renderer). It breathes gently unless Settings.reduce_flash
## is on, and hides entirely in high-contrast mode.
##
##   GlowHalo.attach(coin, GlowHalo.COIN, true, Vector2(0, -9))     # 32 px halo, raised
##   GlowHalo.attach(rune_sprite, GlowHalo.RUNE)                     # 16 px halo

const COIN: Color = Color(1.0, 0.75, 0.25, 0.85)
const SEED: Color = Color(1.0, 0.5, 0.4, 0.8)
const RUNE: Color = Color(1.0, 0.85, 0.35, 0.85)
const FIREFLY: Color = Color(0.85, 1.0, 0.55, 0.8)

## Base tint (alpha = strength).
@export var tint: Color = COIN
## Relative breathing amplitude (0 = steady).
@export var pulse: float = 0.25
## Breaths per second.
@export var pulse_speed: float = 0.8

var _time: float = 0.0


## Adds a halo under parent (drawn behind it). big = 32 px halo, else 16 px.
static func attach(
	parent: Node,
	halo_tint: Color = COIN,
	big: bool = false,
	offset_px: Vector2 = Vector2.ZERO,
	pulse_amount: float = 0.25
) -> GlowHalo:
	var halo := GlowHalo.new()
	halo.tint = halo_tint
	halo.pulse = pulse_amount
	halo.texture = FxTextures.strip(&"fx_glow" if big else &"fx_glow_small")
	halo.position = offset_px
	parent.add_child(halo)
	return halo


func _ready() -> void:
	if texture == null:
		texture = FxTextures.strip(&"fx_glow_small")
	material = FxTextures.additive_material()
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Per-instance phase so rows of coins do not breathe in lockstep.
	_time = fmod(absf(global_position.x) * 0.013 + absf(global_position.y) * 0.007, TAU)
	Events.settings_changed.connect(_on_settings_changed)
	_apply()


func _process(delta: float) -> void:
	if pulse <= 0.0 or Settings.reduce_flash or not visible:
		return
	_time += delta * pulse_speed * TAU
	var k := 1.0 + sin(_time) * pulse
	modulate = Color(tint.r, tint.g, tint.b, clampf(tint.a * k, 0.0, 1.0))


## One-off brighten (e.g. when a block is bumped). Ignored with reduce_flash.
func flare(amount: float = 1.8, duration: float = 0.25) -> void:
	if Settings.reduce_flash or not is_inside_tree():
		return
	var tween := create_tween()
	modulate.a = clampf(tint.a * amount, 0.0, 1.0)
	tween.tween_property(self, ^"modulate:a", tint.a, duration)


func _apply() -> void:
	visible = not Settings.high_contrast
	modulate = tint


func _on_settings_changed(key: StringName) -> void:
	if key in [&"high_contrast", &"reduce_flash", Settings.KEY_ALL]:
		_apply()
