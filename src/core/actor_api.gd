class_name ActorApi
extends RefCounted
## Duck-typed calls between nodes written by different builders, so no script needs another
## builder's class_name (Player, Bumbler, LootBlock...). Every call is null-safe and a no-op
## when the target lacks the method. Method names are listed in docs/CONTRACTS.md.

# Player API
const BOUNCE: StringName = &"bounce"
const POWER_UP: StringName = &"power_up"
const TAKE_DAMAGE: StringName = &"take_damage"
const KILL: StringName = &"kill"
const IS_POWERED: StringName = &"is_powered"
const IS_DEAD: StringName = &"is_dead"
# Enemy API
const STOMP: StringName = &"stomp"
const KILL_BY_PROJECTILE: StringName = &"kill_by_projectile"
const IS_DEFEATED: StringName = &"is_defeated"
# Props / spawning
const BUMP: StringName = &"bump"
const KICK: StringName = &"kick"
const CONFIGURE: StringName = &"configure"


static func is_player(node: Node) -> bool:
	return is_instance_valid(node) and node.is_in_group(Groups.PLAYER)


static func is_enemy(node: Node) -> bool:
	return is_instance_valid(node) and node.is_in_group(Groups.ENEMIES)


## The player in the tree, or null.
static func find_player(tree: SceneTree) -> Node2D:
	if tree == null:
		return null
	return tree.get_first_node_in_group(Groups.PLAYER) as Node2D


## velocity of a CharacterBody2D (Vector2.ZERO for anything else).
static func get_velocity(node: Node) -> Vector2:
	var body := node as CharacterBody2D
	return body.velocity if body != null else Vector2.ZERO


# --- Player -------------------------------------------------------------------


## strength < 0 uses the player's stomp bounce (MovementStats.stomp_bounce[_held]).
static func player_bounce(player: Node, strength: float = -1.0) -> void:
	invoke(player, BOUNCE, [strength])


static func player_power_up(player: Node) -> void:
	invoke(player, POWER_UP)


static func player_take_damage(player: Node, source: Node2D = null) -> void:
	invoke(player, TAKE_DAMAGE, [source])


## Instant death (pits, time up).
static func player_kill(player: Node) -> void:
	invoke(player, KILL)


static func player_is_powered(player: Node) -> bool:
	return _as_bool(invoke(player, IS_POWERED))


static func player_is_dead(player: Node) -> bool:
	return _as_bool(invoke(player, IS_DEAD))


# --- Enemies ------------------------------------------------------------------


static func enemy_stomp(enemy: Node, by: Node2D) -> void:
	invoke(enemy, STOMP, [by])


## direction: -1.0 / 1.0 horizontal knock-back direction (0.0 = none).
static func enemy_kill_by_projectile(enemy: Node, direction: float = 0.0) -> void:
	invoke(enemy, KILL_BY_PROJECTILE, [direction])


static func enemy_is_defeated(enemy: Node) -> bool:
	return _as_bool(invoke(enemy, IS_DEFEATED))


# --- Props --------------------------------------------------------------------


## Bumps a block from below. Returns false if target is not bumpable.
static func bump(target: Node, by_player: Node2D) -> bool:
	if not is_instance_valid(target) or not target.has_method(BUMP):
		return false
	target.call(BUMP, by_player)
	return true


static func kick(target: Node, direction: float) -> void:
	invoke(target, KICK, [direction])


## Calls configure(params) if the node has it (level spawn protocol).
static func configure(node: Node, params: Dictionary) -> void:
	invoke(node, CONFIGURE, [params])


## Calls method with args if the node has it; returns its result or null.
static func invoke(node: Object, method: StringName, args: Array = []) -> Variant:
	if not is_instance_valid(node) or not node.has_method(method):
		return null
	return node.callv(method, args)


static func _as_bool(value: Variant) -> bool:
	if value is bool:
		var b: bool = value
		return b
	return false
