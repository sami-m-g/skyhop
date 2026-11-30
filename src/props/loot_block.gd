class_name LootBlock
extends BumpBlock
## Loot block: bumped from below it releases its contents once, then becomes a used block.
## configure({"contents": "coin" | "power_seed", "cell": Vector2i}).

const CONTENTS_COIN: String = "coin"
const CONTENTS_POWER_SEED: String = "power_seed"
## Softer than GlowHalo.RUNE: the 32 px halo peeks out around the stone block.
const RUNE_GLOW: Color = Color(1.0, 0.82, 0.35, 0.5)

var contents: String = CONTENTS_COIN
var used: bool = false

var _halo: GlowHalo


func _ready() -> void:
	contents = JsonUtil.get_string(_params, "contents", contents)
	super._ready()
	# The rune shimmer is drawn in the loot_block frames; a warm halo makes it glow.
	_halo = GlowHalo.attach(sprite, RUNE_GLOW, true, Vector2(0.0, -SIZE * 0.5), 0.3)


func bump(by_player: Node2D) -> void:
	if used:
		# Empty blocks only thud.
		AudioService.play_sfx(&"bump", 0.02, -4.0)
		return
	used = true
	if _halo != null:
		_halo.flare(2.2, 0.3)
	do_basic_bump(_on_bump_finished)
	if contents == CONTENTS_POWER_SEED:
		_spawn_power_seed(by_player)
	else:
		CoinPopFx.spawn(get_parent(), get_top())
		GameState.collect_coin(get_top())


func _initial_sprite_id() -> StringName:
	return &"loot_block"


func _animations() -> Dictionary:
	return {&"idle": &"loot_block", &"used": &"loot_block_used"}


func _on_bump_finished() -> void:
	sprite.play(&"used")
	if _halo != null:
		_halo.queue_free()
		_halo = null


func _spawn_power_seed(by_player: Node2D) -> void:
	AudioService.play_sfx(&"power_seed_appear")
	var scene := load(ScenePaths.POWER_SEED) as PackedScene
	var host := get_parent()
	if scene == null or host == null:
		return
	var seed_node := scene.instantiate()
	var away := 1.0
	if by_player != null and by_player.global_position.x > global_position.x:
		away = -1.0
	ActorApi.configure(seed_node, {"emerge": true, "direction": away})
	var seed_2d := seed_node as Node2D
	if seed_2d != null:
		var host_2d := host as Node2D
		seed_2d.position = host_2d.to_local(global_position) if host_2d != null else global_position
	host.add_child.call_deferred(seed_node)
