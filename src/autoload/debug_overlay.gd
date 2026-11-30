extends CanvasLayer
## F3 debug overlay (autoload "DebugOverlay"): FPS, time scale, and the current state of
## every StateMachine in the tree (they join Groups.STATE_MACHINES automatically).

const REFRESH_INTERVAL: float = 0.1

var _label: Label
var _refresh_left: float = 0.0


func _ready() -> void:
	layer = 127
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.position = Vector2(2, 2)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate = Color(1, 1, 1, 0.85)
	add_child(panel)
	_label = Label.new()
	_label.add_theme_font_size_override(&"font_size", 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_label)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.DEBUG_TOGGLE):
		visible = not visible
		_refresh_left = 0.0
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = REFRESH_INTERVAL
	_label.text = build_text()


## Overlay text (public for tests).
func build_text() -> String:
	var lines: PackedStringArray = [
		"FPS %d  scale %.2f" % [Engine.get_frames_per_second(), Engine.time_scale],
		"device %s" % ("gamepad" if InputDevice.is_gamepad() else "keyboard"),
	]
	for node: Node in get_tree().get_nodes_in_group(Groups.STATE_MACHINES):
		var machine := node as StateMachine
		if machine == null:
			continue
		var owner_name := String(machine.actor.name) if machine.actor != null else "?"
		lines.append("%s: %s" % [owner_name, machine.current_state_name])
	var player := get_tree().get_first_node_in_group(Groups.PLAYER) as CharacterBody2D
	if player != null:
		lines.append("vel (%.0f, %.0f)" % [player.velocity.x, player.velocity.y])
	return "\n".join(lines)
