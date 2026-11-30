class_name SeedShot
extends CharacterBody2D
## Pip's Power Seed projectile. Bounces along the ground, knocks out enemies it touches, and
## pops on walls, on a hit, when it leaves the screen, or after LIFETIME seconds.
## Origin is the centre of the seed. Spawned by Player with configure({"direction": ±1}).

const SPEED: float = 190.0
const GRAVITY: float = 900.0
const BOUNCE_SPEED: float = 190.0
const MAX_FALL: float = 360.0
const LIFETIME: float = 3.0
const RADIUS: float = 4.0

var direction: float = 1.0
var hitbox: Hitbox

var _sprite: AnimatedSprite2D
var _age: float = 0.0
var _popped: bool = false


## Level/Player spawn protocol: runs before _ready.
func configure(params: Dictionary) -> void:
	var dir := JsonUtil.get_float(params, "direction", 1.0)
	direction = -1.0 if dir < 0.0 else 1.0


func _ready() -> void:
	add_to_group(Groups.PROJECTILES)
	collision_layer = 0
	collision_mask = Layers.WORLD
	velocity = Vector2(direction * SPEED, 40.0)
	ShapeUtil.add_circle(self, RADIUS)

	# The 4 seed_shot frames are pre-rotated, so the spin never rotates pixel art.
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.sprite_frames = ArtRegistry.build_sprite_frames({&"spin": &"seed_shot"}, 16.0)
	_sprite.flip_h = direction < 0.0
	add_child(_sprite)
	_sprite.play(&"spin")
	GlowHalo.attach(self, GlowHalo.SEED, false, Vector2.ZERO, 0.15)

	hitbox = Hitbox.new()
	hitbox.name = "Hitbox"
	hitbox.setup(Layers.PROJECTILES, Vector2(RADIUS * 2.0, RADIUS * 2.0))
	hitbox.hit_landed.connect(_on_hit_landed)
	add_child(hitbox)

	var notifier := VisibleOnScreenNotifier2D.new()
	notifier.rect = Rect2(-RADIUS, -RADIUS, RADIUS * 2.0, RADIUS * 2.0)
	notifier.screen_exited.connect(queue_free)
	add_child(notifier)


func _physics_process(delta: float) -> void:
	if _popped:
		return
	_age += delta
	if _age >= LIFETIME:
		pop()
		return
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)
	velocity.x = direction * SPEED
	move_and_slide()
	if is_on_wall():
		AudioService.play_sfx(&"bump", 0.15, -10.0)
		pop()
		return
	if is_on_floor():
		velocity = bounce_velocity(velocity)


## Bounce velocity after touching the floor (pure; tests).
static func bounce_velocity(current: Vector2) -> Vector2:
	return Vector2(current.x, -BOUNCE_SPEED)


## Small puff, then free. Safe to call more than once.
func pop() -> void:
	if _popped:
		return
	_popped = true
	hitbox.active = false
	set_deferred(&"collision_mask", 0)
	DustPuff.spawn(get_parent(), global_position, DustPuff.Kind.JUMP)
	var tween := create_tween()
	tween.tween_property(_sprite, ^"scale", Vector2(1.6, 1.6), 0.08)
	tween.parallel().tween_property(_sprite, ^"modulate:a", 0.0, 0.08)
	tween.tween_callback(queue_free)


func _on_hit_landed(hurtbox: Hurtbox) -> void:
	# The enemy's Hurtbox normally calls kill_by_projectile itself (docs/CONTRACTS.md). As a
	# fallback (idempotent), knock out enemies that did not react.
	var target := hurtbox.actor
	if ActorApi.is_enemy(target) and not ActorApi.enemy_is_defeated(target):
		ActorApi.enemy_kill_by_projectile(target, direction)
	pop.call_deferred()
