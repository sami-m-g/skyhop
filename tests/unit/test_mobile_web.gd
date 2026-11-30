extends GutTest
## Mobile web: the RotateOverlay rules (portrait detection, card scale) and guards on the Web
## export preset (custom shell, PWA without cross-origin isolation, single-threaded build).

# GUT asserts take untyped (Variant) arguments; ConfigFile values are Variants too.
@warning_ignore_start("unsafe_call_argument")

const RotateOverlayScript := preload("res://src/ui/rotate_overlay.gd")
const PRESETS_PATH: String = "res://export_presets.cfg"
const SHELL_PATH: String = "res://web/shell.html"
const SHELL_PLACEHOLDERS: Array[String] = [
	"$GODOT_URL",
	"$GODOT_CONFIG",
	"$GODOT_THREADS_ENABLED",
	"$GODOT_HEAD_INCLUDE",
	"$GODOT_PROJECT_NAME",
]


func test_portrait_only_when_taller_than_wide() -> void:
	assert_true(RotateOverlayScript.is_portrait(Vector2i(1179, 2556)))
	assert_false(RotateOverlayScript.is_portrait(Vector2i(2556, 1179)))
	assert_false(RotateOverlayScript.is_portrait(Vector2i(800, 800)), "square is not portrait")


func test_never_shows_on_desktop() -> void:
	assert_false(RotateOverlayScript.should_show(false, Vector2i(600, 1200), 1.0))
	assert_true(RotateOverlayScript.should_show(true, Vector2i(500, 1200), 1.0))
	assert_false(RotateOverlayScript.should_show(true, Vector2i(1200, 600), 1.0))


func test_phone_portrait_shows_but_tablet_portrait_plays_letterboxed() -> void:
	# iPhone 15 portrait: 393 x 852 CSS px at DPR 3.
	assert_true(RotateOverlayScript.should_show(true, Vector2i(1179, 2556), 3.0))
	# iPad Air portrait: 820 x 1180 CSS px at DPR 2; iPad mini: 744 x 1133.
	assert_false(RotateOverlayScript.should_show(true, Vector2i(1640, 2360), 2.0))
	assert_false(RotateOverlayScript.should_show(true, Vector2i(1488, 2266), 2.0))
	# A bogus ratio of 0 is treated as 1 rather than dividing by zero.
	assert_true(RotateOverlayScript.should_show(true, Vector2i(400, 900), 0.0))


func test_headless_is_not_handheld() -> void:
	assert_false(RotateOverlayScript.is_handheld())
	assert_false(Handheld.detect())


func test_ipad_mac_user_agent_with_touch_counts_as_handheld() -> void:
	assert_true(Handheld.is_handheld_web(false, false, true, true), "iPadOS reports macOS")
	assert_false(Handheld.is_handheld_web(false, false, true, false), "a real Mac")
	assert_true(Handheld.is_handheld_web(true, false, false, true))
	assert_true(Handheld.is_handheld_web(false, true, false, false))
	assert_false(Handheld.is_handheld_web(false, false, false, true), "touch laptop")


func test_card_scale_is_a_clamped_integer() -> void:
	# iPhone portrait with the expand aspect: 384 x ~832 art units.
	assert_eq(RotateOverlayScript.card_scale(Vector2(384, 832)), 2)
	assert_eq(RotateOverlayScript.card_scale(Vector2(100, 100)), 1, "never below 1")
	assert_eq(RotateOverlayScript.card_scale(Vector2(4000, 4000)), 3, "capped")


func test_web_preset_is_a_single_threaded_pwa_with_the_custom_shell() -> void:
	var config := ConfigFile.new()
	assert_eq(config.load(PRESETS_PATH), OK, "export_presets.cfg loads")
	var options := _web_options_section(config)
	assert_ne(options, "", "a Web preset exists")
	if options.is_empty():
		return
	assert_eq(str(config.get_value(options, "html/custom_html_shell", "")), SHELL_PATH)
	assert_eq(config.get_value(options, "variant/thread_support", true), false)
	assert_eq(config.get_value(options, "progressive_web_app/enabled", false), true)
	assert_eq(
		config.get_value(options, "progressive_web_app/ensure_cross_origin_isolation_headers"),
		false,
		"no COOP/COEP headers: GitHub Pages can't send them and the build doesn't need them"
	)
	for key: String in ["icon_144x144", "icon_180x180", "icon_512x512"]:
		var icon := str(config.get_value(options, "progressive_web_app/" + key, ""))
		assert_true(ResourceLoader.exists(icon), "%s exists (%s)" % [key, icon])


func test_shell_keeps_the_godot_placeholders() -> void:
	var html := FileAccess.get_file_as_string(SHELL_PATH)
	assert_ne(html, "", "web/shell.html is readable")
	for placeholder: String in SHELL_PLACEHOLDERS:
		assert_true(html.contains(placeholder), "shell keeps %s" % placeholder)
	assert_true(html.contains("</body>"), "dev server injects live reload before </body>")
	assert_true(html.contains("viewport-fit=cover"), "mobile viewport meta")


func _web_options_section(config: ConfigFile) -> String:
	for section: String in config.get_sections():
		if section.begins_with("preset.") and section.count(".") == 1:
			if str(config.get_value(section, "platform", "")) == "Web":
				return section + ".options"
	return ""
