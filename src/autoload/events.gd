extends Node
## Global typed signal bus (autoload "Events").
## Systems talk through these signals so HUD, audio, camera and save code never reference
## actors directly. Who emits each signal is documented in docs/CONTRACTS.md.
## Signals are emitted from other scripts, hence the unused_signal suppressions.

# --- Economy (emitted by GameState) ---
@warning_ignore("unused_signal")
signal coin_collected(world_position: Vector2)
@warning_ignore("unused_signal")
signal coins_changed(coins: int)
@warning_ignore("unused_signal")
signal score_changed(score: int)
## For floating "+100" popups. world_position is where the points were earned.
@warning_ignore("unused_signal")
signal score_awarded(points: int, world_position: Vector2)
@warning_ignore("unused_signal")
signal lives_changed(lives: int)
@warning_ignore("unused_signal")
signal extra_life_gained

# --- Player ---
## Emitted by the Level after it spawns (or respawns) the player.
@warning_ignore("unused_signal")
signal player_spawned(player: Node2D)
## Emitted by the Player when it spends an air (double) jump.
@warning_ignore("unused_signal")
signal player_air_jumped(world_position: Vector2)
## Emitted by GameState.set_powered when the value actually changes.
@warning_ignore("unused_signal")
signal player_powered_changed(powered: bool)
## Emitted by the Player when a hit is absorbed (power lost, i-frames start).
@warning_ignore("unused_signal")
signal player_damaged
## Emitted once by the Player at the moment of death (before its death animation).
@warning_ignore("unused_signal")
signal player_died

# --- World ---
## Emitted by GameState.defeat_enemy. enemy_kind: &"bumbler" or &"shellback".
@warning_ignore("unused_signal")
signal enemy_defeated(enemy_kind: StringName, world_position: Vector2, points: int)
## Emitted by loot/brick blocks when bumped from below.
@warning_ignore("unused_signal")
signal block_bumped(world_position: Vector2)
## Emitted by GameState.set_checkpoint.
@warning_ignore("unused_signal")
signal checkpoint_reached(world_position: Vector2)

# --- Level flow ---
## Emitted by GameState.start_attempt (every level load, including respawns).
@warning_ignore("unused_signal")
signal level_started(level_id: StringName)
## Emitted by GameState.complete_level.
@warning_ignore("unused_signal")
signal level_completed(result: LevelResult)
## Emitted by GameState.lose_life when no lives remain.
@warning_ignore("unused_signal")
signal game_over
## Emitted by GameState.tick_timer when the displayed whole second changes.
@warning_ignore("unused_signal")
signal timer_changed(seconds_left: int)
## Emitted once per attempt by GameState when time drops below TIME_WARNING_SECONDS.
@warning_ignore("unused_signal")
signal time_running_out
## Emitted by the pause menu.
@warning_ignore("unused_signal")
signal game_paused(paused: bool)
## Tutorial prompts (emitted by the Level). template contains {action} tokens.
@warning_ignore("unused_signal")
signal prompt_shown(template: String)
@warning_ignore("unused_signal")
signal prompt_hidden

# --- Juice (consumers must respect accessibility settings) ---
## 0..1 trauma added to the camera. GameCamera scales it by Settings.shake_multiplier().
@warning_ignore("unused_signal")
signal screenshake_requested(trauma: float)
## Brief freeze-frame in seconds, handled by the TimeScale autoload.
@warning_ignore("unused_signal")
signal hit_stop_requested(duration: float)

# --- Systems ---
## device is an InputActions.Device value. Emitted by the InputDevice autoload.
@warning_ignore("unused_signal")
signal input_device_changed(device: int)
## key is the Settings property name that changed, e.g. &"music_volume".
## After reset_to_defaults or load, key is &"all".
@warning_ignore("unused_signal")
signal settings_changed(key: StringName)
## Emitted by Settings when an action's bindings change (&"all" after a reset).
@warning_ignore("unused_signal")
signal bindings_changed(action: StringName)
