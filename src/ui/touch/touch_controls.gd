class_name TouchControls
extends CanvasLayer
## On-screen touch controls (canvas layer 11, just above the HUD, which hosts it): Left and
## Right, Run/Throw, Jump and Pause. Every finger is tracked by its touch index (see
## TouchTracker), so right + run + jump can be held together. Buttons drive the regular
## actions with Input.action_press / action_release, so gameplay code is unchanged and
## holding Jump keeps the variable jump height. Pause sends an InputEventAction so the pause
## menu sees it like a key press.
##
## Visibility follows Settings.touch_controls: AUTO shows the controls while InputDevice is
## TOUCH (from the first tap, or from the start on phones and tablets) and hides them as
## soon as a key or gamepad button is used. Held buttons are released on pause, focus loss,
## hiding and leaving the scene, so actions never stick.

## Emitted when the controls appear, disappear or move. pad_top is the top edge (viewport
## units) of the bottom button row; pause_rect is the pause button's hit area.
signal layout_changed(shown: bool, pad_top: float, pause_rect: Rect2)

const LAYER: int = 11
const ACTIONS: Dictionary[StringName, StringName] = {
	TouchLayout.LEFT: InputActions.MOVE_LEFT,
	TouchLayout.RIGHT: InputActions.MOVE_RIGHT,
	TouchLayout.RUN: InputActions.RUN_ACTION,
	TouchLayout.JUMP: InputActions.JUMP,
	TouchLayout.PAUSE: InputActions.PAUSE,
}
## Seconds after a resize before re-reading the safe area (browsers settle late on rotate).
const RESIZE_SETTLE: float = 0.4
const WEB_INSETS_JS: String = """(function () {
	var d = document.createElement('div');
	d.style.cssText = 'position:fixed;left:0;top:0;visibility:hidden;pointer-events:none;' +
		'padding:env(safe-area-inset-top) env(safe-area-inset-right) ' +
		'env(safe-area-inset-bottom) env(safe-area-inset-left)';
	document.body.appendChild(d);
	var s = getComputedStyle(d);
	var r = [s.paddingLeft, s.paddingTop, s.paddingRight, s.paddingBottom]
		.map(function (v) { return parseFloat(v) || 0; });
	d.remove();
	r.push(window.innerWidth || 0);
	return r.join(',');
})()"""

var tracker: TouchTracker = TouchTracker.new()

var _root: Control
var _buttons: Dictionary[StringName, TouchButton] = {}
var _paused: bool = false
var _finished: bool = false
var _safe_insets_px: Vector4 = Vector4.ZERO
var _last_window_size: Vector2i = Vector2i.ZERO


## Pure visibility rule: mode is a Settings.TOUCH_* value, device an InputActions.Device.
static func should_show(mode: int, device: int) -> bool:
	match mode:
		Settings.TOUCH_ON:
			return true
		Settings.TOUCH_OFF:
			return false
	return device == InputActions.Device.TOUCH


func _ready() -> void:
	layer = LAYER
	# Always processing: finger releases and focus loss must be seen even while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Events.input_device_changed.connect(func(_d: int) -> void: refresh())
	Events.settings_changed.connect(_on_settings_changed)
	Events.game_paused.connect(_on_game_paused)
	Events.level_completed.connect(func(_r: LevelResult) -> void: _on_level_finished())
	get_tree().root.size_changed.connect(_on_window_resized)
	_last_window_size = get_tree().root.size
	_read_safe_area()
	relayout()
	refresh()


## Polled: with the "keep" aspect the root's size_changed does not fire when the window
## rotates or resizes without changing the 384x216 view, but the safe area still moves.
func _process(_delta: float) -> void:
	var window_size := get_tree().root.size
	if window_size != _last_window_size:
		_last_window_size = window_size
		_on_window_resized()


func _exit_tree() -> void:
	release_all()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			release_all()
		NOTIFICATION_APPLICATION_PAUSED:
			release_all()


## True while the controls are on screen and accepting touches.
func is_active() -> bool:
	return visible


## Shows or hides the controls for the current settings, device and game state.
func refresh() -> void:
	var shown := (
		should_show(Settings.touch_controls, InputDevice.current) and not _paused and not _finished
	)
	if not shown:
		release_all()
	if visible != shown:
		visible = shown
	_emit_layout()


## Lifts every finger: releases held actions and redraws the buttons.
func release_all() -> void:
	_apply(tracker.release_all())


## Recomputes button rects from the viewport size, safe area and settings.
func relayout() -> void:
	if _root == null:
		return
	var view := _view_size()
	var safe := TouchLayout.safe_rect(view, _window_size(), _safe_insets_px, _integer_scale())
	var size_idx := TouchLayout.size_index(Settings.touch_size)
	var rects := TouchLayout.visual_rects(view, safe, size_idx, Settings.touch_left_handed)
	for id: StringName in rects:
		var button := _buttons[id]
		var rect := rects[id]
		button.position = rect.position
		button.size = rect.size
		var diameter := (
			TouchLayout.PAUSE_SIZES[size_idx]
			if id == TouchLayout.PAUSE
			else TouchLayout.BUTTON_SIZES[size_idx]
		)
		button.configure(id, diameter)
		button.idle_alpha = Settings.touch_opacity
		tracker.set_button(id, ACTIONS[id], TouchLayout.hit_rect(id, rect, view))
	_emit_layout()


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if not visible:
		# InputDevice processes events after this layer; let the first tap in AUTO mode
		# switch the device (and show the controls) right away.
		if event is InputEventScreenTouch and event.is_pressed():
			InputDevice.handle_event(event)
		if not visible:
			return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			var on_button := tracker.button_at(touch.position) != &""
			_apply(tracker.press(touch.index, touch.position))
			if on_button:
				get_viewport().set_input_as_handled()
		else:
			_apply(tracker.release(touch.index))
	else:
		var drag := event as InputEventScreenDrag
		_apply(tracker.move(drag.index, drag.position))


func _apply(delta: TouchTracker.Delta) -> void:
	for action: StringName in delta.released:
		if action == InputActions.PAUSE:
			_send_action(action, false)
		else:
			Input.action_release(action)
	for action: StringName in delta.pressed:
		if action == InputActions.PAUSE:
			_send_action(action, true)
		else:
			Input.action_press(action)
	for id: StringName in _buttons:
		_buttons[id].pressed = tracker.is_button_held(id)


## Pause goes through the event pipeline: PauseMenu listens in _unhandled_input.
func _send_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	for id: StringName in ACTIONS:
		var button := TouchButton.new()
		button.name = String(id).capitalize()
		_root.add_child(button)
		_buttons[id] = button


func _emit_layout() -> void:
	if _root == null:
		return
	var pad_top := _view_size().y
	for id: StringName in TouchLayout.PAD_IDS:
		pad_top = minf(pad_top, _buttons[id].position.y)
	layout_changed.emit(visible, pad_top, tracker.get_hit(TouchLayout.PAUSE))


func _on_settings_changed(key: StringName) -> void:
	if key == Settings.KEY_ALL or String(key).begins_with("touch_"):
		relayout()
		refresh()


func _on_game_paused(paused: bool) -> void:
	_paused = paused
	refresh()


func _on_level_finished() -> void:
	_finished = true
	refresh()


func _on_window_resized() -> void:
	_read_safe_area()
	relayout()
	# Mobile browsers report the final safe area a moment after rotating.
	await get_tree().create_timer(RESIZE_SETTLE, true, false, true).timeout
	if is_inside_tree():
		_read_safe_area()
		relayout()


func _view_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _window_size() -> Vector2:
	return Vector2(get_tree().root.size)


## Reads the live root window, not ProjectSettings: RotateOverlay switches phones and
## tablets to fractional scaling at runtime.
func _integer_scale() -> bool:
	return get_tree().root.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_INTEGER


## Safe-area insets (left, top, right, bottom) in window pixels.
func _read_safe_area() -> void:
	_safe_insets_px = Vector4.ZERO
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("web"):
		_safe_insets_px = _web_insets()
		return
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return
	var win_pos := DisplayServer.window_get_position()
	var win_end := win_pos + DisplayServer.window_get_size()
	_safe_insets_px = Vector4(
		maxi(0, safe.position.x - win_pos.x),
		maxi(0, safe.position.y - win_pos.y),
		maxi(0, win_end.x - safe.end.x),
		maxi(0, win_end.y - safe.end.y)
	)


## CSS env(safe-area-inset-*) converted to canvas pixels (needs viewport-fit=cover in the
## page's viewport meta to be non-zero; without it the browser keeps the page inside).
func _web_insets() -> Vector4:
	if not ClassDB.class_exists(&"JavaScriptBridge"):
		return Vector4.ZERO
	var result: Variant = JavaScriptBridge.eval(WEB_INSETS_JS, true)
	if not result is String:
		return Vector4.ZERO
	var parts := (result as String).split(",")
	if parts.size() < 5:
		return Vector4.ZERO
	var css_width := parts[4].to_float()
	var ratio := _window_size().x / css_width if css_width > 0.0 else 1.0
	return (
		Vector4(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
		* ratio
	)
