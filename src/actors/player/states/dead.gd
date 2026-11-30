class_name PlayerDeadState
extends PlayerState
## Death: freeze for a beat, hop up, then fall off-screen with collisions off. The spin comes
## from the pip_die frames; the sprite itself is never rotated (no mixels).
## Events.player_died has already been emitted by Player.die(); the Level handles respawn.

const FREEZE_TIME: float = 0.45
const HOP_SPEED: float = 300.0
const GRAVITY: float = 700.0
const MAX_FALL: float = 420.0

var _freeze_left: float = 0.0
var _hopped: bool = false


func enter(_msg: Dictionary) -> void:
	_freeze_left = FREEZE_TIME
	_hopped = false
	player.velocity = Vector2.ZERO
	player.disable_collisions()
	player.play_anim(&"die")
	player.z_index = 10


func physics_update(delta: float) -> void:
	if not _hopped:
		_freeze_left -= delta
		if _freeze_left <= 0.0:
			_hopped = true
			player.velocity = Vector2(0.0, -HOP_SPEED)
		return
	player.velocity.y = minf(player.velocity.y + GRAVITY * delta, MAX_FALL)
