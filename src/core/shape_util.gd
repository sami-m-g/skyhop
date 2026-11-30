class_name ShapeUtil
extends RefCounted
## Helpers for building collision shapes in code.
## Entity origins sit at the bottom-center (feet), so use add_rect_bottom for bodies.


## Adds a rectangle CollisionShape2D centered at offset.
static func add_rect(
	parent: Node, size: Vector2, offset: Vector2 = Vector2.ZERO
) -> CollisionShape2D:
	var rect := RectangleShape2D.new()
	rect.size = size
	var shape := CollisionShape2D.new()
	shape.shape = rect
	shape.position = offset
	parent.add_child(shape)
	return shape


## Adds a rectangle whose bottom edge sits at y = bottom_y (default: the node origin).
static func add_rect_bottom(
	parent: Node, size: Vector2, bottom_y: float = 0.0, x_offset: float = 0.0
) -> CollisionShape2D:
	return add_rect(parent, size, Vector2(x_offset, bottom_y - size.y * 0.5))


## Adds a circle CollisionShape2D centered at offset.
static func add_circle(
	parent: Node, radius: float, offset: Vector2 = Vector2.ZERO
) -> CollisionShape2D:
	var circle := CircleShape2D.new()
	circle.radius = radius
	var shape := CollisionShape2D.new()
	shape.shape = circle
	shape.position = offset
	parent.add_child(shape)
	return shape
