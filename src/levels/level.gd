class_name Level
extends Node2D
## Runtime root of a playable level (res://src/levels/level.tscn).
## Loads LevelData for GameState.current_level_id, builds it with LevelBuilder, spawns Pip at
## '@' or the checkpoint, adds the camera, HUD and pause menu, runs the level timer, and owns
## the death -> respawn / game over and completion -> results flow (docs/CONTRACTS.md §8).

const CAMERA_SCRIPT_PATH: String = "res://src/camera/game_camera.gd"
## Seconds between Events.player_died and respawn / game over (real time).
const RESPAWN_DELAY: float = 1.6
## Seconds between Events.level_completed and the results overlay (real time).
const RESULTS_DELAY: float = 2.0
## Pip dies when its feet go this far below the bottom row.
const FALL_MARGIN: float = 36.0
## Tiles of camera headroom above row 0 (spring launches stay framed).
const CAMERA_HEADROOM_TILES: int = 4

var data: LevelData
var builder: LevelBuilder
var layout: LevelLayout
var player: Node2D
var camera: Camera2D
var hud: Node
var pause_menu: Node
var post_fx: PostFx

var _dying: bool = false
var _completed: bool = false


func _ready() -> void:
	add_to_group(Groups.LEVEL)
	if GameState.current_level_id == &"":
		GameState.select_level(LevelCatalog.first_level_id())
	data = LevelCatalog.load_data(GameState.current_level_id)
	if data == null:
		push_error("Level: no data for '%s'" % GameState.current_level_id)
		SceneRouter.change_scene.call_deferred(ScenePaths.TITLE)
		return
	builder = LevelBuilder.new()
	layout = builder.build(self, data)
	_spawn_player()
	_spawn_camera()
	_add_atmosphere()
	_add_ui()
	Events.player_died.connect(_on_player_died)
	Events.level_completed.connect(_on_level_completed)
	Events.player_powered_changed.connect(_on_player_powered_changed)
	GameState.start_attempt(data.time_limit)
	AudioService.play_music(data.music_id)
	if player != null:
		Events.player_spawned.emit(player)


func _physics_process(delta: float) -> void:
	if data == null or _completed:
		return
	if GameState.tick_timer(delta) and player != null:
		ActorApi.player_kill(player)
	if player != null and not _dying and is_below_map(player.global_position.y):
		if not ActorApi.player_is_dead(player):
			ActorApi.player_kill(player)


## True once a feet y position is past the bottom of the map plus FALL_MARGIN.
func is_below_map(feet_y: float) -> bool:
	return feet_y > float(layout.get_pixel_size().y) + FALL_MARGIN


## Where Pip appears: the checkpoint if one was reached, else the '@' anchor.
func get_spawn_position() -> Vector2:
	if GameState.has_checkpoint:
		return GameState.checkpoint_position
	return layout.get_player_start_position()


func get_world_rect() -> Rect2i:
	return builder.get_world_rect(CAMERA_HEADROOM_TILES)


func _spawn_player() -> void:
	var node := builder.instantiate(ScenePaths.PLAYER)
	player = node as Node2D
	if player == null:
		if node != null:
			node.free()
		push_error("Level: the player scene is missing or is not a Node2D")
		return
	player.position = get_spawn_position()
	builder.actors_root.add_child(player)


func _spawn_camera() -> void:
	camera = _make_camera()
	camera.name = "Camera"
	var rect := get_world_rect()
	if camera.has_method(&"set_limits"):
		camera.call(&"set_limits", rect)
	else:
		camera.limit_left = rect.position.x
		camera.limit_top = rect.position.y
		camera.limit_right = rect.end.x
		camera.limit_bottom = rect.end.y
	if player == null:
		camera.position = layout.get_player_start_position()
		add_child(camera)
	elif camera.has_method(&"set_target"):
		camera.call(&"set_target", player)
		add_child(camera)
	else:
		# Fallback camera: ride on the player.
		player.add_child(camera)
	camera.make_current()
	ActorApi.invoke(camera, &"snap_to_target")


func _make_camera() -> Camera2D:
	if ResourceLoader.exists(CAMERA_SCRIPT_PATH):
		var script := load(CAMERA_SCRIPT_PATH) as GDScript
		if script != null and script.can_instantiate():
			var instance: Variant = script.new()
			var cam := instance as Camera2D
			if cam != null:
				return cam
			if instance is Node:
				(instance as Node).free()
	push_warning("Level: %s not found, using a plain Camera2D" % CAMERA_SCRIPT_PATH)
	var fallback := Camera2D.new()
	fallback.add_to_group(Groups.CAMERA)
	fallback.position_smoothing_enabled = true
	return fallback


## Theme lighting (PostFx grade + vignette, canvas layer 5, under the HUD) and ambience
## (meadow pollen / dusk fireflies drifting over the backdrop).
func _add_atmosphere() -> void:
	post_fx = PostFx.install(self, data.theme)
	add_child(AmbientParticles.create(data.theme))


func _on_player_powered_changed(powered: bool) -> void:
	if powered and post_fx != null:
		post_fx.flash(Color(1.0, 0.95, 0.75), 0.3)


func _add_ui() -> void:
	hud = builder.instantiate(ScenePaths.HUD)
	if hud != null:
		add_child(hud)
	pause_menu = builder.instantiate(ScenePaths.PAUSE_MENU)
	if pause_menu != null:
		add_child(pause_menu)
	add_child(PlayerDebugOverlay.new())


func _wait_real(seconds: float) -> void:
	# process_always so a stray pause cannot strand the flow; ignore_time_scale so
	# hit-stop and the game-speed assist do not stretch it.
	await get_tree().create_timer(seconds, true, false, true).timeout


func _on_player_died() -> void:
	if _dying or _completed:
		return
	_dying = true
	GameState.stop_timer()
	await _wait_real(RESPAWN_DELAY)
	if not is_inside_tree():
		return
	if GameState.lose_life():
		SceneRouter.change_scene(ScenePaths.GAME_OVER)
	else:
		SceneRouter.reload()


func _on_level_completed(result: LevelResult) -> void:
	if _completed or _dying:
		return
	_completed = true
	# GameState.complete_level already recorded best time / coins and the unlock via
	# SaveService.record_level_result; make sure the unlock happened even if persist=false.
	if result != null and result.next_level_id != &"":
		if not SaveService.is_level_unlocked(result.next_level_id):
			SaveService.unlock_level(result.next_level_id)
	await _wait_real(RESULTS_DELAY)
	if not is_inside_tree():
		return
	var results := builder.instantiate(ScenePaths.LEVEL_COMPLETE)
	if results != null:
		add_child(results)
