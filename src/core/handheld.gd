class_name Handheld
extends RefCounted
## One shared rule for "is this a phone or tablet?", used by InputDevice (start in touch
## mode) and RotateOverlay (fractional scaling, rotate card). Native mobile, or a touch
## browser on Android, iOS or iPadOS. iPadOS Safari reports a Mac user agent, and Macs have
## no touchscreen, so a touch-capable "web_macos" is an iPad. Touch laptops on Windows,
## Linux and ChromeOS count as desktop.


static func detect() -> bool:
	if OS.has_feature("mobile"):
		return true
	if not OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return false
	return is_handheld_web(
		OS.has_feature("web_android"),
		OS.has_feature("web_ios"),
		OS.has_feature("web_macos"),
		DisplayServer.is_touchscreen_available()
	)


## Pure rule for web builds: a touch browser on Android, iOS or iPadOS (Mac UA + touch).
static func is_handheld_web(android: bool, ios: bool, macos: bool, touchscreen: bool) -> bool:
	return android or ios or (macos and touchscreen)
