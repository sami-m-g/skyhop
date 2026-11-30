class_name PlayerDebugOverlay
extends CanvasLayer
## Level-side F3 debug panel focused on the player: FPS, FSM state, velocity, on_floor,
## coyote/buffer timers, power and i-frames. Its visibility follows the global DebugOverlay
## autoload (which owns the F3 toggle), and it sits in the top-right corner so the two panels
## never overlap. The Level adds it with PlayerDebugOverlay.new().

const REFRESH_INTERVAL: float = 0.1
const PANEL_WIDTH: float = 118.0

var _panel: PanelContainer
var _label: Label
var _refresh_left: float = 0.0


func _init() -> void:
	name = "PlayerDebugOverlay"
	layer = 126
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.modulate = Color(1, 1, 1, 0.85)
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	add_child(_panel)
	_label = Label.new()
	_label.add_theme_font_size_override(&"font_size", 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	visible = false


func _process(delta: float) -> void:
	visible = DebugOverlay.visible
	if not visible:
		return
	_panel.position = Vector2(get_viewport().get_visible_rect().size.x - PANEL_WIDTH - 2.0, 2.0)
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = REFRESH_INTERVAL
	_label.text = build_text(get_tree().get_first_node_in_group(Groups.PLAYER))


## Panel text for a player node (null-safe; public for tests).
static func build_text(node: Node) -> String:
	var lines: PackedStringArray = ["FPS %d" % Engine.get_frames_per_second()]
	var body := node as CharacterBody2D
	if body == null or not is_instance_valid(body):
		lines.append("no player")
		return "\n".join(lines)
	var machine := body.get_node_or_null(^"StateMachine") as StateMachine
	var state_name := String(machine.current_state_name) if machine != null else "?"
	lines.append("state %s" % state_name)
	lines.append("vel (%.0f, %.0f)" % [body.velocity.x, body.velocity.y])
	lines.append("on_floor %s" % ("yes" if body.is_on_floor() else "no"))
	var player := body as Player
	if player != null:
		lines.append("coyote %.2f  buf %.2f" % [player.coyote_left, player.jump_buffer_left])
		(
			lines
			. append(
				(
					"powered %s  inv %s"
					% [
						"yes" if player.is_powered() else "no",
						"yes" if player.is_invincible() else "no",
					]
				)
			)
		)
	return "\n".join(lines)
