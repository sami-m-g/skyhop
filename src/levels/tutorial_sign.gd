class_name TutorialSign
extends Node2D
## A small wooden sign (origin = bottom-center of its cell) that marks a tutorial prompt.
## The prompt is a template such as "Press {jump} to jump". The sign owns the trigger: a
## column-shaped Area2D. When Pip enters it, Events.prompt_shown(template) fires; leaving
## fires Events.prompt_hidden. The HUD is the single presenter of the text (CONTRACTS
## section 9): it formats it with InputDevice.format_prompt and re-renders it on device or
## binding changes. While active, the sign's board edge is highlighted.

const TILE: float = 18.0
## Board edge color while Pip is inside the prompt zone.
const ACTIVE_EDGE: Color = Color(1.0, 0.92, 0.2)
## Modulate of the sign art while Pip is inside the prompt zone.
const ACTIVE_TINT: Color = Color(1.3, 1.22, 0.9)
## Trigger width in tiles, starting one tile left of the sign.
const ZONE_TILES: int = 5

const POST_COLOR: Color = Color(0.45, 0.3, 0.18)
const BOARD_COLOR: Color = Color(0.82, 0.62, 0.38)
const BOARD_EDGE: Color = Color(0.36, 0.22, 0.12)

## Prompt template with {action} tokens.
var template: String = ""
## Height of the trigger column (pixels, measured up from the sign's origin).
var zone_height: float = 400.0

var _zone: Area2D
var _player_inside: bool = false


func _ready() -> void:
	z_index = -1
	_build_zone()


func _exit_tree() -> void:
	if _player_inside:
		Events.prompt_hidden.emit()


func _draw() -> void:
	if ArtRegistry.has_manifest_sprite(&"tutorial_sign"):
		var texture := ArtRegistry.get_texture(&"tutorial_sign")
		var size := texture.get_size()
		# Brighten (warm) while the prompt is showing; the art is never scaled.
		var tint := ACTIVE_TINT if _player_inside else Color.WHITE
		draw_texture(texture, Vector2(-floorf(size.x * 0.5), -size.y), tint)
		return
	draw_rect(Rect2(-1.0, -10.0, 2.0, 10.0), POST_COLOR)
	var board := Rect2(-7.0, -17.0, 14.0, 9.0)
	if _player_inside:
		draw_rect(board.grow(1.0), ACTIVE_EDGE)
	else:
		draw_rect(board, BOARD_EDGE)
	draw_rect(board.grow(-1.0), BOARD_COLOR)
	# A tiny "!" so the sign reads as "information" without text.
	draw_rect(Rect2(-0.5, -15.5, 1.0, 4.0), BOARD_EDGE)
	draw_rect(Rect2(-0.5, -10.5, 1.0, 1.0), BOARD_EDGE)


## The rendered text for the current device (also used by tests).
func get_display_text() -> String:
	return InputDevice.format_prompt(template)


func is_showing() -> bool:
	return _player_inside


func _build_zone() -> void:
	_zone = Area2D.new()
	_zone.name = "PromptZone"
	_zone.collision_layer = 0
	_zone.collision_mask = Layers.PLAYER
	_zone.monitorable = false
	var width := ZONE_TILES * TILE
	ShapeUtil.add_rect(
		_zone, Vector2(width, zone_height), Vector2(width * 0.5 - TILE * 1.5, -zone_height * 0.5)
	)
	_zone.body_entered.connect(_on_body_entered)
	_zone.body_exited.connect(_on_body_exited)
	add_child(_zone)


func _on_body_entered(body: Node2D) -> void:
	if not ActorApi.is_player(body) or _player_inside:
		return
	_player_inside = true
	queue_redraw()
	Events.prompt_shown.emit(template)


func _on_body_exited(body: Node2D) -> void:
	if not ActorApi.is_player(body) or not _player_inside:
		return
	_player_inside = false
	queue_redraw()
	Events.prompt_hidden.emit()
