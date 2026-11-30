class_name ScorePopup
extends Node2D
## Floating world-space text ("+100", "+3500 TIME") that rises and fades, then frees itself.
##
## The HUD already floats "+N" for every Events.score_awarded (docs/CONTRACTS.md section 9),
## so point popups from spawn_points() are OFF by default to avoid showing the number twice.
## Set world_point_popups = true to show them in world space instead. spawn() always shows.

const RISE: float = 18.0
const DURATION: float = 0.75
const FONT_SIZE: int = 8
const DEFAULT_COLOR: Color = Color(1.0, 0.97, 0.75, 1.0)

static var world_point_popups: bool = false

var text: String = ""
var color: Color = DEFAULT_COLOR

var _label: Label


## Spawns a popup next to anchor (in anchor's parent, so it survives anchor being freed).
static func spawn(
	anchor: Node, world_position: Vector2, popup_text: String, popup_color: Color = DEFAULT_COLOR
) -> ScorePopup:
	if not is_instance_valid(anchor) or not anchor.is_inside_tree():
		return null
	var host := anchor.get_parent()
	if host == null:
		host = anchor
	var popup := ScorePopup.new()
	popup.text = popup_text
	popup.color = popup_color
	host.add_child(popup)
	popup.global_position = world_position
	return popup


## "+N" popup for awarded points; no-op unless world_point_popups is on.
static func spawn_points(anchor: Node, world_position: Vector2, points: int) -> ScorePopup:
	if not world_point_popups or points <= 0:
		return null
	return spawn(anchor, world_position + Vector2(0.0, -20.0), "+%d" % points)


func _ready() -> void:
	z_index = 50
	var settings := LabelSettings.new()
	settings.font_size = FONT_SIZE
	settings.font_color = color
	settings.outline_size = 3
	settings.outline_color = Color(0.1, 0.08, 0.15, 1.0)
	_label = Label.new()
	_label.text = text
	_label.label_settings = settings
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_label.reset_size()
	_label.position = Vector2(-_label.size.x * 0.5, -_label.size.y)

	var tween := create_tween()
	tween.set_parallel(true)
	(
		tween
		. tween_property(self, ^"position:y", -RISE, DURATION)
		. as_relative()
		. set_trans(Tween.TRANS_CUBIC)
		. set_ease(Tween.EASE_OUT)
	)
	tween.tween_property(self, ^"modulate:a", 0.0, DURATION * 0.4).set_delay(DURATION * 0.6)
	tween.chain().tween_callback(queue_free)
