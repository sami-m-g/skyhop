class_name BrickDebris
extends Sprite2D
## One chunk of a broken brick (the 9x9 brick_debris frames). Flies, tumbles, falls and frees
## itself. Purely visual. Tumbling flips the chunk in 90-degree steps instead of rotating it,
## so the pixel art never shows mixels.

const GRAVITY: float = 900.0
const LIFETIME: float = 1.2
## Seconds between tumble steps.
const TUMBLE_STEP: float = 0.08

var velocity: Vector2 = Vector2.ZERO
var spin: float = 0.0
var _age: float = 0.0
var _tumble: float = 0.0
var _step: int = 0


## Spawns four chunks around world_center (block center).
static func burst(host: Node, world_center: Vector2) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var chunks := ArtRegistry.get_frames(&"brick_debris")
	var quarters: Array[Vector2] = [
		Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)
	]
	for i: int in quarters.size():
		var quarter := quarters[i]
		var piece := BrickDebris.new()
		piece.texture = chunks[i % chunks.size()]
		piece.velocity = Vector2(quarter.x * 70.0, -260.0 if quarter.y < 0.0 else -170.0)
		piece.spin = quarter.x
		host.add_child(piece)
		piece.global_position = world_center + quarter * 4.5


func _ready() -> void:
	z_index = 30


func _physics_process(delta: float) -> void:
	_age += delta
	velocity.y += GRAVITY * delta
	position += velocity * delta
	_tumble += delta
	if _tumble >= TUMBLE_STEP:
		_tumble -= TUMBLE_STEP
		_step = posmod(_step + (1 if spin >= 0.0 else -1), 4)
		# 0: as drawn, 1: flip h, 2: flip both (180 degrees), 3: flip v.
		flip_h = _step == 1 or _step == 2
		flip_v = _step == 2 or _step == 3
	if _age >= LIFETIME:
		queue_free()
	elif _age > LIFETIME * 0.7:
		modulate.a = 1.0 - (_age - LIFETIME * 0.7) / (LIFETIME * 0.3)
