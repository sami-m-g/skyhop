class_name KillZone
extends Area2D
## Strip under the map. Kills the player instantly (pit death) and frees enemies and
## pickups that fall in, so nothing keeps simulating off-screen forever.

const DEPTH: float = 36.0
## Extends past both level edges so nothing slips around it.
const SIDE_MARGIN: float = 200.0


func _init() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER | Layers.ENEMIES | Layers.PICKUPS
	monitorable = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


## width: level width in px. top_y: where the zone starts (level height + margin).
func setup(width: float, top_y: float) -> void:
	ShapeUtil.add_rect(
		self, Vector2(width + SIDE_MARGIN * 2.0, DEPTH), Vector2(width * 0.5, top_y + DEPTH * 0.5)
	)


func _on_body_entered(body: Node2D) -> void:
	if ActorApi.is_player(body):
		if not ActorApi.player_is_dead(body):
			ActorApi.player_kill(body)
	elif ActorApi.is_enemy(body):
		body.queue_free()


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group(Groups.PICKUPS):
		area.queue_free()
