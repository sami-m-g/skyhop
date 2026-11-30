class_name Hitbox
extends Area2D
## An area that DEALS damage. Hurtboxes detect it (Hitbox only needs to be monitorable).
## Layer conventions (see Layers):
##   - hurts the player:  collision_layer = Layers.HAZARDS
##   - hurts enemies:     collision_layer = Layers.PROJECTILES
##   - both (moving shell): Layers.HAZARDS | Layers.PROJECTILES

## Emitted by the Hurtbox that accepted this hit.
signal hit_landed(hurtbox: Hurtbox)

@export var damage: int = 1
## True for enemy bodies: the player ignores this hit while stomping from above.
@export var stompable: bool = false
## Inactive hitboxes are ignored by Hurtboxes.
@export var active: bool = true:
	set(value):
		active = value
		set_deferred(&"monitorable", value)

## Owner of the hitbox (defaults to the parent). Hurtboxes never hit their own actor.
var actor: Node


func _init() -> void:
	monitoring = false
	collision_mask = 0


func _ready() -> void:
	if actor == null:
		actor = get_parent()


## Convenience for code-built nodes. Returns self for chaining.
func setup(layer: int, size: Vector2, offset: Vector2 = Vector2.ZERO) -> Hitbox:
	collision_layer = layer
	ShapeUtil.add_rect(self, size, offset)
	return self


## -1.0 or 1.0: horizontal direction from this hitbox toward target_position.
func direction_to_x(target_position: Vector2) -> float:
	return 1.0 if target_position.x >= global_position.x else -1.0


## Global y of the top edge of the first CollisionShape2D child (global_position.y if none).
func get_top_y() -> float:
	for child: Node in get_children():
		var collision := child as CollisionShape2D
		if collision == null or collision.shape == null:
			continue
		var rect := collision.shape.get_rect()
		return collision.global_position.y + rect.position.y * absf(collision.global_scale.y)
	return global_position.y


## True if body is falling onto this stompable hitbox from above. The Player ignores such
## hits; the enemy's StompDetector (same tolerance) handles the stomp instead.
func is_stomped_by(
	body: CharacterBody2D, tolerance: float = StompDetector.DEFAULT_TOLERANCE
) -> bool:
	if not stompable or body == null:
		return false
	return StompDetector.is_stomp(body.velocity, body.global_position.y, get_top_y(), tolerance)
