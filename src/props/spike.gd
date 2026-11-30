class_name Spike
extends Node2D
## Spike hazard: a static Hitbox on Layers.HAZARDS (not stompable) that hurts Pip on contact.

const SIZE: float = 18.0
const HITBOX_SIZE: Vector2 = Vector2(14.0, 8.0)
const OUTLINE_COLOR: Color = Color(1.0, 0.3, 0.3, 1.0)

var hitbox: Hitbox


func _ready() -> void:
	add_to_group(Groups.HAZARDS)
	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = ArtRegistry.get_texture(&"spike")
	sprite.offset = Vector2(0.0, -SIZE * 0.5)
	add_child(sprite)
	var outline := HighContrastOutline.new()
	outline.outline_color = OUTLINE_COLOR
	sprite.add_child(outline)

	hitbox = Hitbox.new()
	hitbox.name = "Hitbox"
	hitbox.stompable = false
	hitbox.damage = 1
	hitbox.setup(Layers.HAZARDS, HITBOX_SIZE, Vector2(0.0, -HITBOX_SIZE.y * 0.5))
	add_child(hitbox)
