class_name StompDetector
extends Area2D
## Thin area across the TOP of an enemy. Emits stomped(by) when a falling CharacterBody2D
## (the player) enters it from above. Origins are at the feet, so "from above" means
## by.global_position.y <= global_position.y + tolerance.
## Defaults: collision_layer = 0, collision_mask = Layers.PLAYER.
## Place it with its origin on the enemy's top edge, e.g. position = Vector2(0, -16) and
## ShapeUtil.add_rect(detector, Vector2(16, 6)).

signal stomped(by: Node2D)

const DEFAULT_TOLERANCE: float = 6.0

## How far below the detector origin the stomper's feet may be and still count.
@export var tolerance: float = DEFAULT_TOLERANCE
## Minimum downward speed (px/s) for a stomp.
@export var min_fall_speed: float = 0.0
@export var active: bool = true


func _init() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER
	monitorable = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


## Pure stomp test (unit-testable).
static func is_stomp(
	velocity: Vector2,
	stomper_feet_y: float,
	detector_y: float,
	tolerance_px: float,
	min_speed: float = 0.0
) -> bool:
	return velocity.y > min_speed and stomper_feet_y <= detector_y + tolerance_px


## Checks bodies already overlapping (e.g. after re-activation).
func recheck() -> void:
	for body: Node2D in get_overlapping_bodies():
		_on_body_entered(body)


func _on_body_entered(body: Node2D) -> void:
	if not active or not (body is CharacterBody2D):
		return
	var character := body as CharacterBody2D
	if is_stomp(
		character.velocity,
		character.global_position.y,
		global_position.y,
		tolerance,
		min_fall_speed
	):
		stomped.emit(character)
