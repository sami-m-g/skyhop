class_name Hurtbox
extends Area2D
## An area that RECEIVES damage. Emits hurt(hitbox) when an active Hitbox overlaps it.
## Layer conventions (see Layers):
##   - player:  collision_layer = Layers.PLAYER_HURTBOX, collision_mask = Layers.HAZARDS
##   - enemies: collision_layer = Layers.ENEMY_HURTBOX,  collision_mask = Layers.PROJECTILES
## The owner decides what a hit means (HealthComponent.take_damage, power loss, death...).

signal hurt(hitbox: Hitbox)

## Inactive hurtboxes ignore hits (e.g. while dead).
@export var active: bool = true

## Owner of the hurtbox (defaults to the parent).
var actor: Node


func _init() -> void:
	monitorable = false


func _ready() -> void:
	if actor == null:
		actor = get_parent()
	area_entered.connect(_on_area_entered)


## Convenience for code-built nodes. Returns self for chaining.
func setup(layer: int, mask: int, size: Vector2, offset: Vector2 = Vector2.ZERO) -> Hurtbox:
	collision_layer = layer
	collision_mask = mask
	ShapeUtil.add_rect(self, size, offset)
	return self


## Re-emits hurt for hitboxes that are still overlapping. Call it when invincibility ends,
## because area_entered does not fire again for an area that never left.
func recheck() -> void:
	for area: Area2D in get_overlapping_areas():
		_on_area_entered(area)


func _on_area_entered(area: Area2D) -> void:
	if not active or not (area is Hitbox):
		return
	var hitbox := area as Hitbox
	if not hitbox.active or (hitbox.actor != null and hitbox.actor == actor):
		return
	hurt.emit(hitbox)
	hitbox.hit_landed.emit(self)
