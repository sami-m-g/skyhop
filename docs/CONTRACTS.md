# Skyhop: Contracts (single source of truth)

Builders read only this file. Everything here already exists in code unless marked
**BUILDER CREATES**. If this file and the code disagree, tell the orchestrator. Do not
work around the difference silently.

Engine: Godot 4.7.2, GDScript, static typing. These warnings are errors: `untyped_declaration`,
`unsafe_property_access`, `unsafe_method_access`, `unsafe_call_argument`. `unsafe_cast` is a
warning. Use tabs, lines of 100 chars or fewer, and gdlint naming.

- **Never reference another builder's `class_name`.** Builders work in parallel, so the
  class may not exist yet and the parse check would fail. Talk to other actors through
  `ActorApi` (duck-typed, warning-free), `Groups`, `Events`, and the autoloads.
- To call an optional method on an untyped `Node`, use `ActorApi.invoke(node, &"m", [args])` or
  `node.call(&"m", ...)` after `node.has_method(&"m")`. Never write `node.m()`.
- Viewport is 384x216 (pixel art, integer scale). One tile is 18 px. Physics runs at 60 ticks/s.
- Parse-check: `godot --headless --path /Users/msgorgi/code/super-mario --check-only --script res://path.gd`.
  Note: in `--check-only` mode, autoload names (`Events`, `GameState`, and others) report
  "Identifier not found". **That error is expected there and can be ignored.** Every other
  error must be fixed.

---

## 1. Project settings (project.godot)

- Main scene: `res://src/ui/title/title_screen.tscn`
- Viewport 384x216, window 1152x648. Stretch mode `canvas_items`, aspect `keep`, scale mode
  `integer`, nearest filter, GL Compatibility renderer.
- On phones and tablets (`Handheld.detect()`, also behind `RotateOverlay.is_handheld()` and
  `InputDevice.is_mobile_platform()`), RotateOverlay switches the root
  window to fractional scaling, and to aspect `expand` while its portrait card is shown.
- Web export: custom shell `web/shell.html` (keeps Godot's `$GODOT_*` placeholders and a
  `</body>` tag for the dev server), PWA on (offline page `web/offline.html`, landscape,
  fullscreen, icons from `tools/art/gen_icon.py`), cross-origin isolation **off**, threads
  off.
- Audio buses `Master`, `Music`, and `SFX` are created at runtime by AudioService.
- Autoload order: Events, AudioService, Settings, InputDevice, TimeScale, SaveService,
  GameState, ArtRegistry, SceneRouter, DebugOverlay, RotateOverlay.

### Canvas layer numbers (use these)
| Layer | Owner |
|---|---|
| -10 | level parallax/background (optional) |
| 5 | PostFx grade/vignette (`PostFx.LAYER`, multiplies the layers below it) |
| 10 | HUD |
| 11 | TouchControls (hosted by the HUD) |
| 50 | pause menu |
| 60 | results overlay (level_complete) |
| 70 | settings menu when opened as an overlay |
| 126 | PlayerDebugOverlay (added by Level) |
| 120 | RotateOverlay "Rotate your device" card (autoload, phones and tablets only) |
| 127 | DebugOverlay (autoload) |
| 128 | SceneRouter fade (autoload) |

---

## 2. Core constants (`src/core`, all `class_name`, static)

### InputActions (`res://src/core/input_actions.gd`)
```
enum Device { KEYBOARD = 0, GAMEPAD = 1, TOUCH = 2 }  # TOUCH: on-screen controls, never remapped
const MOVE_LEFT := &"move_left"      # A / Left / D-Pad Left / Left Stick
const MOVE_RIGHT := &"move_right"    # D / Right / D-Pad Right / Left Stick
const MOVE_DOWN := &"move_down"      # S / Down / D-Pad Down / Left Stick Down
const JUMP := &"jump"                # Space / Z / Up / W / A
const RUN_ACTION := &"run_action"    # Shift / X / X(2) / B(1). Hold = run, press = throw seed.
const PAUSE := &"pause"              # Esc / P / Start
const DEBUG_TOGGLE := &"debug_toggle"  # F3 (handled by DebugOverlay)
const UI_ACCEPT, UI_CANCEL, UI_UP, UI_DOWN, UI_LEFT, UI_RIGHT  # &"ui_*"
const REMAPPABLE: Array[StringName] = [MOVE_LEFT, MOVE_RIGHT, MOVE_DOWN, JUMP, RUN_ACTION, PAUSE]
static func get_display_name(action: StringName) -> String
```

### Groups (`res://src/core/groups.gd`)
| Const | Value | Members |
|---|---|---|
| `Groups.PLAYER` | `&"player"` | the Player root (CharacterBody2D) |
| `Groups.ENEMIES` | `&"enemies"` | Bumbler and Shellback roots |
| `Groups.PICKUPS` | `&"pickups"` | coin, power seed |
| `Groups.BUMPABLE` | `&"bumpable"` | loot block, brick block (implement `bump(by_player)`) |
| `Groups.HAZARDS` | `&"hazards"` | spikes |
| `Groups.PROJECTILES` | `&"projectiles"` | seed shots, moving shells |
| `Groups.KICKABLE` | `&"kickable"` | a resting shell (implements `kick(direction)`) |
| `Groups.STATE_MACHINES` | `&"state_machines"` | automatic, joined by every StateMachine |
| `Groups.LEVEL` | `&"level"` | the Level root |
| `Groups.CAMERA` | `&"camera"` | the GameCamera |

### Layers (`res://src/core/layers.gd`): bitmasks, assign directly
| Const | Bit | Who is ON this layer | Typical mask |
|---|---|---|---|
| `WORLD` | 1 | tiles, blocks, solid props (StaticBody2D) | none |
| `PLAYER` | 2 | Player CharacterBody2D | `WORLD` |
| `ENEMIES` | 3 | enemy CharacterBody2D | `WORLD \| ENEMIES` (turn on bump) |
| `PICKUPS` | 4 | coin / power seed Area2D | `PLAYER` (detect the player body) |
| `HAZARDS` | 5 | Hitboxes that hurt the player (enemy bodies, spikes, moving shell) | none |
| `PLAYER_HURTBOX` | 6 | Player Hurtbox | `HAZARDS` |
| `ENEMY_HURTBOX` | 7 | enemy Hurtboxes | `PROJECTILES` |
| `PROJECTILES` | 8 | Hitboxes that hurt enemies (seed shot, moving shell) | none |

Trigger areas for props (checkpoint, goal flag, spring, prompt zones) use layer 0 and mask
`Layers.PLAYER`. `static func bit(layer_number: int) -> int`.

### ScenePaths (`res://src/core/scene_paths.gd`): exact paths builders must create
```
TITLE          res://src/ui/title/title_screen.tscn
LEVEL_SELECT   res://src/ui/level_select/level_select.tscn
HUD            res://src/ui/hud/hud.tscn
PAUSE_MENU     res://src/ui/pause/pause_menu.tscn
SETTINGS_MENU  res://src/ui/settings/settings_menu.tscn
LEVEL_COMPLETE res://src/ui/results/level_complete.tscn
GAME_OVER      res://src/ui/results/game_over.tscn
LEVEL          res://src/levels/level.tscn
PLAYER         res://src/actors/player/player.tscn
BUMBLER        res://src/actors/enemies/bumbler.tscn
SHELLBACK      res://src/actors/enemies/shellback.tscn
COIN           res://src/props/coin.tscn
LOOT_BLOCK     res://src/props/loot_block.tscn
BRICK_BLOCK    res://src/props/brick_block.tscn
POWER_SEED     res://src/props/power_seed.tscn
CHECKPOINT     res://src/props/checkpoint.tscn
GOAL_FLAG      res://src/props/goal_flag.tscn
SPRING         res://src/props/spring.tscn
SPIKE          res://src/props/spike.tscn
```
Camera script: `res://src/camera/game_camera.gd` (see section 7).
Always reference scenes through `ScenePaths.X`, never with a literal path. Scenes should be
minimal `.tscn` files (root node plus script) that build their children in code.

### StateMachine / State (`res://src/core/state_machine.gd`, `state.gd`)
```
class_name State extends Node          # node name == state name, e.g. "Idle" -> &"Idle"
signal transition_requested(to_state: StringName, msg: Dictionary)
var machine: StateMachine
var actor: Node                        # cast: var player := actor as CharacterBody2D
func enter(_msg: Dictionary) -> void
func exit() -> void
func update(_delta: float) -> void            # from _process
func physics_update(_delta: float) -> void    # from _physics_process
func handle_input(_event: InputEvent) -> void # from _unhandled_input
func request_transition(to_state: StringName, msg: Dictionary = {}) -> void
func is_active() -> bool

class_name StateMachine extends Node
signal state_changed(from_state: StringName, to_state: StringName)
@export var initial_state: State
@export var actor: Node               # defaults to parent
@export var auto_process: bool = true # false: call physics_tick/tick/forward_input yourself
var current_state: State
var current_state_name: StringName    # read-only, shown by DebugOverlay
var previous_state_name: StringName
func add_state(state: State) -> State # set state.name first
func has_state(state_name: StringName) -> bool
func get_state(state_name: StringName) -> State
func get_state_names() -> Array[StringName]
func start(state_name: StringName, msg: Dictionary = {}) -> void
func transition_to(state_name: StringName, msg: Dictionary = {}) -> bool
func tick(delta: float) -> void
func physics_tick(delta: float) -> void
func forward_input(event: InputEvent) -> void
```
Tip: an actor usually sets `auto_process = false` and calls `fsm.physics_tick(delta)` from its
own `_physics_process`, then `move_and_slide()`, so the order stays deterministic.

### Other core helpers
- `ActorApi` (`actor_api.gd`) provides duck-typed cross-actor calls. See sections 5 and 6.
  - `is_player(node) -> bool`, `is_enemy(node) -> bool`, `find_player(tree) -> Node2D`,
    `get_velocity(node) -> Vector2`
  - `player_bounce(p, strength := -1.0)`, `player_power_up(p)`,
    `player_take_damage(p, source: Node2D = null)`, `player_kill(p)`,
    `player_is_powered(p) -> bool`, `player_is_dead(p) -> bool`
  - `enemy_stomp(e, by: Node2D)`, `enemy_kill_by_projectile(e, direction := 0.0)`,
    `enemy_is_defeated(e) -> bool`
  - `bump(target, by_player: Node2D) -> bool`, `kick(target, direction: float)`,
    `configure(node, params: Dictionary)`, `invoke(node, method, args := []) -> Variant`
- `ShapeUtil`: `add_rect(parent, size, offset := ZERO)`,
  `add_rect_bottom(parent, size, bottom_y := 0.0, x_offset := 0.0)`,
  `add_circle(parent, radius, offset := ZERO)`. Each returns a CollisionShape2D.
- `JsonUtil`: `get_float/get_int/get_bool/get_string(data, key, fallback)`,
  `get_dict(data, key)`, `get_array(data, key)`, `read_json_file(path) -> Dictionary`,
  `write_json_file(path, data) -> bool` (atomic).
- `InputEventCodec`: `event_to_dict(e) -> Dictionary`, `dict_to_event(d) -> InputEvent`,
  `normalize(e)`, `events_equal(a, b) -> bool`, `device_of(e) -> int` (-1 = ignore),
  `event_to_text(e) -> String` (e.g. "Space", "A", "D-Pad Left").
- `Handheld` (`handheld.gd`): the single phone/tablet rule. `detect() -> bool` (native
  mobile, or a touch browser on Android / iOS / iPadOS; iPadOS reports a Mac user agent, so
  `web_macos` + touchscreen counts) and the pure `is_handheld_web(android, ios, macos,
  touchscreen) -> bool`. Touch laptops on Windows, Linux and ChromeOS count as desktop.
- `LevelData`, `LevelLegend`, `LevelCatalog`, `LevelResult` are covered in section 8.

---

## 3. Events autoload: every signal

Emit with `Events.x.emit(...)`. Connect with `Events.x.connect(callable)`.

| Signal | Emitted by | Notes |
|---|---|---|
| `coin_collected(world_position: Vector2)` | GameState.collect_coin | AudioService plays `coin` |
| `coins_changed(coins: int)` | GameState | 0..99 |
| `score_changed(score: int)` | GameState | |
| `score_awarded(points: int, world_position: Vector2)` | GameState.add_score | HUD floats "+N" |
| `lives_changed(lives: int)` | GameState | |
| `extra_life_gained` | GameState | AudioService plays `one_up` |
| `player_spawned(player: Node2D)` | Level | camera and HUD hook up here |
| `player_powered_changed(powered: bool)` | GameState.set_powered | |
| `player_damaged` | Player | a hit was absorbed (power lost) |
| `player_air_jumped(world_position)` | Player | each double jump; plays `double_jump` |
| `player_died` | Player | once, at the start of death; AudioService plays death jingle |
| `enemy_defeated(enemy_kind: StringName, world_position: Vector2, points: int)` | GameState.defeat_enemy | kinds `&"bumbler"`, `&"shellback"` |
| `block_bumped(world_position: Vector2)` | loot/brick block | |
| `checkpoint_reached(world_position: Vector2)` | GameState.set_checkpoint | AudioService plays `checkpoint` |
| `level_started(level_id: StringName)` | GameState.start_attempt | |
| `level_completed(result: LevelResult)` | GameState.complete_level | AudioService plays a jingle |
| `game_over` | GameState.lose_life | |
| `timer_changed(seconds_left: int)` | GameState.tick_timer | |
| `time_running_out` | GameState | once below 60 s |
| `game_paused(paused: bool)` | PauseMenu | |
| `prompt_shown(template: String)` | Level | template contains `{action}` tokens |
| `prompt_hidden` | Level | |
| `screenshake_requested(trauma: float)` | anyone | 0..1; GameCamera multiplies it by `Settings.shake_multiplier()` |
| `hit_stop_requested(duration: float)` | anyone | TimeScale autoload; capped at 0.25 s |
| `input_device_changed(device: int)` | InputDevice | `InputActions.Device` value |
| `settings_changed(key: StringName)` | Settings | property name, or `&"all"` |
| `bindings_changed(action: StringName)` | Settings | action, or `&"all"` |

Recommended juice values: a stomp uses `hit_stop 0.06` and `shake 0.15`. Player damage uses
`hit_stop 0.1` and `shake 0.4`. A brick break uses `shake 0.2`. Death uses `shake 0.5`.

---

## 4. Autoload APIs

### GameState (`res://src/autoload/game_state.gd`)
Run-wide state. Actors report facts here, and GameState emits Events.
```
const START_LIVES := 3, MAX_LIVES := 99, COINS_PER_LIFE := 100
const POINTS_COIN := 50, POINTS_STOMP := 100, POINTS_SHELL_KICK := 200,
      POINTS_PROJECTILE_KILL := 200, POINTS_BRICK := 50, POINTS_POWER_SEED := 1000,
      TIME_BONUS_PER_SECOND := 10, TIME_WARNING_SECONDS := 60
var score: int; var coins: int; var lives: int; var powered: bool
var current_level_id: StringName
var has_checkpoint: bool; var checkpoint_position: Vector2   # feet position for respawn
var level_coins: int; var time_left: float; var time_elapsed: float; var timer_running: bool
var last_result: LevelResult
func new_game() -> void                          # score/coins/lives reset, power off
func select_level(level_id: StringName) -> void  # call before changing to ScenePaths.LEVEL
func start_attempt(time_limit: float) -> void    # Level._ready, every load/respawn
func tick_timer(delta: float) -> bool            # Level._physics_process; true once at time-up
func stop_timer() -> void
func collect_coin(world_position: Vector2) -> void   # +1 coin, +50 pts, emits coin_collected
func add_coins(amount: int) -> int               # returns lives gained
func add_score(points: int, world_position: Vector2 = Vector2.INF) -> void
func add_life(amount: int = 1) -> void
func defeat_enemy(enemy_kind: StringName, world_position: Vector2, points: int) -> void
func is_powered() -> bool
func set_powered(value: bool) -> void            # the source of truth for power state
func set_checkpoint(world_position: Vector2) -> void
func clear_checkpoint() -> void
func lose_life() -> bool                         # true => game over (respects infinite_lives)
func apply_life_loss(infinite_lives: bool) -> bool
func complete_level(persist: bool = true) -> LevelResult
static func compute_time_bonus(seconds_left: float) -> int
static func apply_coins(current: int, amount: int, per_life: int) -> Vector2i  # (coins, lives+)
```

### SaveService (`res://src/autoload/save_service.gd`)
This stores versioned JSON at `user://save.json`. The file looks like
`{"version":1,"best_times":{id:sec},"coins_per_level":{id:int},"unlocked_levels":[id,...]}`.
```
const SCHEMA_VERSION := 1, DEFAULT_PATH := "user://save.json"
var data: Dictionary; var autosave: bool = true
static func default_data() -> Dictionary
func load_save(path: String = "") -> Dictionary
func save(path: String = "") -> bool
func reset(path: String = "") -> void
func migrate(raw: Dictionary) -> Dictionary      # public wrapper of _migrate (tests)
func get_best_time(level_id: StringName) -> float   # -1.0 if never completed
func get_coins_for_level(level_id: StringName) -> int
func is_level_unlocked(level_id: StringName) -> bool
func get_unlocked_levels() -> Array[StringName]
func unlock_level(level_id: StringName) -> void
func record_level_result(level_id: StringName, time_taken: float, coins: int) -> bool
```

### Settings (`res://src/autoload/settings.gd`)
Settings are saved to `user://settings.json` and applied live. Each property setter applies
the value, emits `Events.settings_changed(&"<property>")`, and autosaves (deferred).
```
const GAME_SPEEDS: Array[float] = [1.0, 0.8, 0.6]
const UI_SCALES: Array[float] = [1.0, 1.25, 1.5]
const KEY_ALL := &"all"; const DEFAULTS: Dictionary
var master_volume: float = 1.0   # linear 0..1
var music_volume: float = 0.7
var sfx_volume: float = 0.9
var fullscreen: bool = false
var vsync: bool = true            # persisted under "display"; applied via DisplayServer
var reduce_shake: bool = false   # GameCamera: use shake_multiplier()
var reduce_flash: bool = false   # no white flashes; i-frames use steady 50% alpha, not flicker
var game_speed: float = 1.0      # applied to Engine.time_scale by TimeScale
var ui_scale: float = 1.0        # use the UiScaler component
var high_contrast: bool = false  # use the HighContrastOutline component; HUD uses high-contrast palette
var jump_toggle_mode: bool = false # tap = full jump; press jump again while rising to cut it
var infinite_lives: bool = false # handled inside GameState.lose_life
# Touch section (schema v3, "touch" in the file; v2 files migrate to these defaults)
const TOUCH_AUTO := 0; const TOUCH_ON := 1; const TOUCH_OFF := 2
const TOUCH_SIZES: Array[float] = [0.8, 1.0, 1.25]   # S / M / L
const TOUCH_OPACITIES: Array[float] = [0.4, 0.55, 0.7, 0.85, 1.0]
var touch_controls: int = TOUCH_AUTO  # AUTO = shown while InputDevice is TOUCH
var touch_size: float = 1.0
var touch_opacity: float = 0.7        # idle buttons; pressed buttons are opaque
var touch_left_handed: bool = false   # Jump/Run on the left, movement on the right
var autosave: bool = true
func load_settings(path: String = "") -> void
func save_settings(path: String = "") -> bool
func reset_to_defaults() -> void     # values + bindings
func reset_bindings() -> void
func apply_all() -> void
func shake_multiplier() -> float     # 0.0 if reduce_shake else 1.0
func to_dict() -> Dictionary
func from_dict(raw: Dictionary) -> void
# Remapping (device = InputActions.Device)
func get_events(action: StringName) -> Array[InputEvent]
func get_binding(action: StringName, device: int, slot: int = 0) -> InputEvent  # null if none
func get_binding_text(action: StringName, device: int) -> String
func find_conflict(action: StringName, event: InputEvent) -> StringName  # &"" if none
func rebind(action: StringName, event: InputEvent, slot: int = 0) -> void
func rebind_with_swap(action: StringName, event: InputEvent, slot: int = 0) -> StringName
```
Rebind UI flow:
1. Capture the next InputEventKey, InputEventJoypadButton, or InputEventJoypadMotion with
   |axis| >= 0.5. Ignore Esc while capturing; Esc cancels the capture.
2. Call `find_conflict`.
3. If a conflict exists, ask "Swap with X?" and call `rebind_with_swap`. Otherwise call `rebind`.

### InputDevice (`res://src/autoload/input_device.gd`)
```
var current: int                         # InputActions.Device (TOUCH from the start on mobile)
func is_gamepad() -> bool
func is_touch() -> bool
func handle_event(event: InputEvent) -> bool            # switch on a deliberate input
func set_device(device: int) -> void
static func device_for_event(event: InputEvent) -> int  # -1 for touch-emulated mouse, releases
static func is_mobile_platform() -> bool                # Handheld.detect() (iPad included)
static func has_touchscreen() -> bool
func get_action_label(action: StringName) -> String     # "Space" / "A"
func format_prompt(template: String) -> String          # "Press {jump}" -> "Press [Space]"
```
Re-render prompts on `Events.input_device_changed` and `Events.bindings_changed`.
On TOUCH, tokens use the button labels from `InputActions.get_touch_label()` (`[JUMP]`,
`[RUN]`, `[<]`, `[>]`, ASCII only) and "Press {" reads "Tap {". `InputGlyph` labels
(menu key hints) hide themselves on TOUCH unless `hide_on_touch = false`.

### Touch controls (`res://src/ui/touch/`)
`TouchControls` (CanvasLayer 11, created by the HUD) draws Left, Right, Run/Throw, Jump
and Pause and drives the actions with `Input.action_press/action_release` (Pause sends an
`InputEventAction`). Pure helpers: `TouchTracker` (per-finger bookkeeping, returns
pressed/released action deltas) and `TouchLayout` (rects, hit areas, safe area). Held
actions are released on `game_paused`, focus loss, hiding and `_exit_tree`. It emits
`layout_changed(shown, pad_top, pause_rect)` so the HUD can keep clear of the buttons.
```gdscript
signal layout_changed(shown: bool, pad_top: float, pause_rect: Rect2)
const LAYER: int = 11
const ACTIONS: Dictionary[StringName, StringName]   # TouchLayout id -> InputActions action
var tracker: TouchTracker
static func should_show(mode: int, device: int) -> bool  # Settings.TOUCH_* x Device
func is_active() -> bool
func refresh() -> void      # re-evaluate visibility (settings, device, paused, finished)
func release_all() -> void  # lift every finger and release held actions
func relayout() -> void     # recompute rects from the view, safe area and settings
```
Safe area: `DisplayServer.get_display_safe_area()` natively, CSS `env(safe-area-inset-*)`
on web (needs `viewport-fit=cover`). `TouchLayout.safe_rect(view, window, insets_px,
integer_scale)` converts window-pixel insets to view units, minus what the letterbox bars
already cover; `integer_scale` must reflect the live `root.content_scale_stretch` (phones
run fractional). The window size is polled, since with aspect `keep` a rotation does not
emit `size_changed`.

### TimeScale (`res://src/autoload/time_scale.gd`)
TimeScale is the only writer of `Engine.time_scale`. It listens to `hit_stop_requested` and
`settings_changed`.
`func hit_stop(duration: float) -> void`, `func is_hit_stopped() -> bool`, `func refresh() -> void`.
UI tweens that must ignore slow-mo should use `create_tween().set_ignore_time_scale(true)`.

### AudioService (`res://src/autoload/audio_service.gd`)
```
const BUS_MASTER := &"Master", BUS_MUSIC := &"Music", BUS_SFX := &"SFX"
var current_music_id: StringName
func ensure_buses() -> void
func set_bus_volume_linear(bus_name: StringName, linear: float) -> void
func play_sfx(id: StringName, pitch_variation: float = 0.06, volume_db: float = 0.0) -> void
func play_music(id: StringName, fade_time: float = 0.8) -> void    # crossfade; same id = no-op
func stop_music(fade_time: float = 0.5) -> void
func play_jingle(id: StringName) -> void                         # stops music, plays once
func is_music_playing() -> bool
func preview_music_volume() -> void   # settings slider feedback on the Music bus
func play_ui_auto(id: StringName) -> bool  # UiSounds; skipped if a ui_* sfx just played
func has_sfx_file(id: StringName) -> bool  # a real file exists (not the placeholder)
```
The same SFX id never starts twice in one frame. SFX are synthesized by
`tools/audio/gen_sfx.py` (`make assets`).
Files: `res://assets/audio/sfx/<id>.ogg` and `res://assets/audio/music/<id>.ogg`. A missing
file is never an error. SFX fall back to a generated blip, and music is silent.

**SFX ids**: `jump, jump_big, land, skid, coin, one_up, stomp, kick, bump, brick_break,
power_seed_appear, power_up, power_down, throw, enemy_hit, spring, checkpoint, flag, tally,
time_warning, pause, ui_move, ui_accept, ui_back, hurt, die, countdown, countdown_go,
shell_bounce`

**Music ids**: `title, level_grass, level_sky` (loop). `jingle_level_complete, jingle_death,
jingle_game_over` (one-shot).

AudioService plays these automatically. **Do not also play them yourself:**
| Event | Sound |
|---|---|
| `coin_collected` | `coin` |
| `extra_life_gained` | `one_up` |
| `checkpoint_reached` | `checkpoint` |
| `time_running_out` | `time_warning` |
| `game_paused(true)` | `pause`; the Music bus is ducked by `PAUSE_DUCK_DB` until `game_paused(false)` |
| `player_damaged` | `hurt` (one sound: hit plus a shrinking tail; the player plays nothing else) |
| `player_died` | `jingle_death` plus a `die` sting |
| `level_completed` | `jingle_level_complete` |
| `game_over` | `jingle_game_over` (waits for `jingle_death` to finish if it is still playing) |

**UiSounds** (`res://src/ui/ui_sounds.gd`, a child of AudioService) listens to
`SceneTree.node_added`: every `BaseButton` gets `ui_accept` on `pressed`, and focusable
controls outside a UiKit root get `ui_move` on focus. These automatic sounds are deferred
and dropped when the screen already played a `ui_*` sound, so explicit calls win. Opt a node
out with `set_meta(UiSounds.MUTE_META, true)`.

Everything else is played by its owner:
- Player: `jump`/`jump_big`, `land`, `skid`, `power_up`, `throw` (`power_down` is kept as
  an id but no longer played)
- Enemies: `stomp`, `kick`, `enemy_hit`
- Blocks: `bump`, `brick_break`, `power_seed_appear`
- Spring: `spring`
- Goal flag: `flag`
- Results screen: `tally`
- UI: `ui_move` on focus change, `ui_accept`, and `ui_back`

Music is started by: Title `play_music(&"title")`, Level `play_music(level_data.music_id)`,
and level select keeping `title`.

### ArtRegistry (`res://src/autoload/art_registry.gd`)
Data-driven: JSON manifests in `res://assets/art/manifest/` map ids to frames of generated
sheets. Formats, files and the full id list per creator are in `docs/ASSET_CONTRACT.md`;
style rules in `docs/ART_DIRECTION.md`. Pure parsing lives in `ArtManifest`
(`src/core/art_manifest.gd`), placeholders in `ArtPlaceholders` (`src/core/art_placeholders.gd`).
```
const TILE_SIZE := 18, CHAR_SIZE := 24, PIP_FRAME_SIZE := Vector2i(24, 32)
const TILESET_SOURCE_ID := 0, TERRAIN_SET := 0, DEFAULT_THEME := &"meadow"
const THEMES := [&"meadow", &"dusk"]; THEME_ALIASES: &"grass" -> &"meadow", &"sky" -> &"dusk"
func get_texture(id: StringName) -> Texture2D          # first frame (AtlasTexture)
func get_frames(id: StringName) -> Array[Texture2D]
func has_sprite(id: StringName) -> bool                # manifest or placeholder
func has_manifest_sprite(id: StringName) -> bool       # real art loaded
func get_sprite_ids() -> Array[StringName]
func get_region(id: StringName, frame: int = 0) -> Rect2i
func get_sprite_size(id: StringName) -> Vector2i       # (18,18) props, (24,24) enemies, (24,32) Pip
func get_animation_fps(id: StringName) -> float
func get_animation_loop(id: StringName) -> bool
func get_animation_offset(id: StringName) -> Vector2   # extra offset on top of feet anchoring
func get_sprite_meta(id: StringName) -> Dictionary     # extra manifest keys (patch_margin, ...)
func is_sheet_loaded(sheet_kind: int) -> bool          # SHEET_TILES / SHEET_CHARS
func build_sprite_frames(animations: Dictionary, fps: float = 8.0, loop: bool = true,
		use_manifest_timing: bool = true) -> SpriteFrames
     # animations: {&"idle": &"pip_idle"}; manifest fps/loop win unless use_manifest_timing=false
func resolve_theme(theme: StringName) -> StringName
func build_tileset(theme: StringName = &"meadow") -> TileSet  # cached per theme; physics
     # layer 0 = Layers.WORLD; terrain set 0 from the manifest's terrains (peering bits)
func paint_tiles(layer: TileMapLayer, cells: Dictionary[Vector2i, StringName],
		theme: StringName = &"meadow", bounds: Rect2i = Rect2i()) -> void   # autotiles
func resolve_tile_coords(tile_id, cell, cells, theme := &"meadow", bounds := Rect2i()) -> Vector2i
func get_tile_coords(tile_id: StringName, theme: StringName = &"meadow") -> Vector2i  # base tile
func get_tile_collision(tile_id, theme := &"meadow") -> String   # "solid" | "one_way" | "none"
func get_background_layers(theme: StringName) -> Array[Dictionary]
     # back to front: {id, texture, motion_scale, offset, autoscroll, repeat, z}; [] = none
func get_motion_scale(id: StringName) -> Vector2
func get_theme_background(theme: StringName) -> Color  # manifest clear_color or built-in
func make_outline_material(color: Color, cell_size: Vector2 = Vector2.ZERO) -> ShaderMaterial
func cell_size_of(item: CanvasItem) -> Vector2  # atlas frame size, keeps outline in-frame
func register_manifest(data: Dictionary, texture_override: Texture2D = null) -> int
func load_manifests(force: bool = false) -> void; func clear(rescan: bool = true) -> void
```
Any id without a manifest (or whose texture is missing) uses a generated placeholder. The
game always runs without art.

**Sprite ids** (ids are stable; see ASSET_CONTRACT.md for frames and files):
- Pip (24x32 cells, feet on the bottom row; small Pip fits the bottom 24x24):
  `pip_idle, pip_run, pip_jump, pip_fall, pip_skid, pip_land, pip_hurt, pip_die`,
  `pip_big_idle, pip_big_run, pip_big_jump, pip_big_fall, pip_big_skid, pip_big_land,
  pip_big_hurt, pip_big_die, pip_big_throw`
- Enemies (24x24): `bumbler_walk, bumbler_squashed, bumbler_defeated, shellback_walk,
  shellback_shell, shellback_spin, shellback_peek, shellback_defeated`; extra (real art
  only, no placeholder): `bumbler_surprised, shellback_wobble`
- Props (18x18): `coin`, `power_seed`, `seed_shot`, `heart`, `loot_block` (animated
  shimmer), `loot_block_used`, `brick`, `brick_debris` (9x9), `spring` (frame 0 rest,
  frame 1 compressed), `spring_idle`, `spring_compress`, `flag`, `flag_pole`, `checkpoint`,
  `checkpoint_active`, `spike`, `tutorial_sign`; extra (real art only, no placeholder):
  `checkpoint_raise` (2 frames, lowered -> raised), `flag_pole_top` (pole with sun finial)
- FX: `fx_dust, fx_sparkle, fx_leaf, fx_pollen, fx_impact, fx_glow`; extra (real art
  only, no placeholder): `fx_ring, fx_spark, fx_chunk, fx_firefly, fx_glow_small`. Each
  fx id is its own horizontal strip so particles can animate it (see `FxTextures`)
- Touch (real art only, `manifest/touch.json`, `tools/art/gen_touch.py`):
  `touch_plate_<d>[_pressed]` (d = 18 20 24 30 38; meta `lip`, `press_depth`),
  `touch_icon_<left|right|jump|run>_<24|30|38>`, `touch_icon_pause_<18|20|24>`
- UI: `ui_panel, ui_button, ui_button_focus, ui_button_pressed, ui_focus_frame,
  icon_heart, icon_coin, icon_seed, icon_timer, icon_pip`; extra (real art only):
  `ui_panel_gold, ui_hud_plate, ui_inset, ui_tab, ui_tab_selected, ui_tab_hover, ui_card,
  ui_card_hover, ui_card_disabled, ui_button_hover, ui_button_disabled,
  ui_button_focus_ring, ui_slider_track, ui_slider_fill, ui_slider_fill_focus,
  ui_switch_on/off(_disabled), icon_check_on/off, icon_grabber(_focus),
  icon_arrow_left/right, ui_logo`
- Backdrops: `bg_<theme>_<layer>` (layers `sky, far, clouds, mid, near`; optional meta
  `fireflies: int` adds drifting fireflies in front of that layer)
- Terrain tiles (in the TileSet, per theme): `ground_top, ground, block_solid` (solid),
  `platform` (one-way, top 6 px), `platform_stone` (one-way stone slab, not in the legend)
- Decoration tiles (in the TileSet, no collision): `cloud, bush, hill` (legend; `cloud`
  and `bush` join with E/W neighbours), plus scattered decorations `deco_tuft_a/b/c,
  deco_flower_a/b/c, deco_mushroom_a/b, deco_rock_a/b, deco_fence_l/m/r,
  deco_lantern, deco_lantern_top` that `LevelBuilder.scatter_decor()` places
  deterministically on open `ground_top` cells (never next to entities or prompts)

Sprites are centered by default. With feet-origin actors, set
`sprite.offset.y = -get_sprite_size(id).y / 2` or `sprite.centered = false` plus an offset.

### SceneRouter (`res://src/autoload/scene_router.gd`)
```
signal transition_started(path: String); signal transition_finished(path: String)
enum Transition { FADE = 0, IRIS = 1, NONE = 2 }
var is_transitioning: bool
func change_scene(path: String, transition: int = Transition.FADE, duration: float = 0.35) -> void
func reload(transition: int = Transition.FADE, duration: float = 0.35) -> void
func iris_to(path: String, focus_screen_position: Vector2, duration: float = 0.6) -> void
```
Always use SceneRouter, never `get_tree().change_scene_to_file`. It unpauses the tree. Calls
made during a transition are ignored.

### DebugOverlay (autoload, F3)
Shows FPS, time scale, device, every StateMachine as `actor: state`, and player velocity.
Builders do nothing extra: StateMachines register themselves.

### RotateOverlay (`res://src/ui/rotate_overlay.gd`, layer 120)
Phones and tablets only. While the window is portrait and narrower than
`MIN_PORTRAIT_WIDTH` (600 CSS px, i.e. phones; portrait tablets play letterboxed) it shows a
full-screen "Rotate your device" card, blocks input and holds gameplay: it opens the Level's `pause_menu`
(`open()`), or pauses the tree itself when the menu is blocked (and unpauses on landscape).
```gdscript
static func is_handheld() -> bool   # Handheld.detect()
static func should_show(handheld: bool, window_size: Vector2i, pixel_ratio: float) -> bool
func is_showing() -> bool
```

---

## 5. Components (`src/components`, all `class_name`)

```
class_name HealthComponent extends Node
signal damaged(amount: int, remaining: int); signal healed(amount: int, current: int)
signal died; signal invincibility_started(duration: float); signal invincibility_ended
@export var max_health: int = 1          # setting it refills
@export var invincibility_time: float = 1.0
var current_health: int; var invincible_time_left: float
func take_damage(amount: int = 1) -> bool
func heal(amount: int) -> int
func kill() -> void
func start_invincibility(duration: float) -> void
func tick(delta: float) -> void          # auto in _physics_process
func reset() -> void; func is_dead() -> bool; func is_invincible() -> bool

class_name Hitbox extends Area2D         # DEALS damage (monitorable only)
signal hit_landed(hurtbox: Hurtbox)
@export var damage: int = 1
@export var stompable: bool = false      # true on enemy body hitboxes
@export var active: bool = true
var actor: Node                          # defaults to parent; never hits own actor
func setup(layer: int, size: Vector2, offset: Vector2 = Vector2.ZERO) -> Hitbox
func direction_to_x(target_position: Vector2) -> float   # -1 / 1
func get_top_y() -> float
func is_stomped_by(body: CharacterBody2D, tolerance: float = 6.0) -> bool

class_name Hurtbox extends Area2D        # RECEIVES damage (monitoring only)
signal hurt(hitbox: Hitbox)
@export var active: bool = true
var actor: Node
func setup(layer: int, mask: int, size: Vector2, offset: Vector2 = Vector2.ZERO) -> Hurtbox
func recheck() -> void                   # call when i-frames end

class_name StompDetector extends Area2D  # thin strip on top of an enemy; mask = Layers.PLAYER
signal stomped(by: Node2D)
const DEFAULT_TOLERANCE := 6.0
@export var tolerance: float = 6.0; @export var min_fall_speed: float = 0.0
@export var active: bool = true
static func is_stomp(velocity: Vector2, stomper_feet_y: float, detector_y: float,
		tolerance_px: float, min_speed: float = 0.0) -> bool
func recheck() -> void

class_name HighContrastOutline extends Node  # child of a Sprite2D/AnimatedSprite2D
@export var outline_color: Color

class_name UiScaler extends Node             # child of a UI scene's root Control
func apply() -> void
```
Usage rules:
- Enemies and hazards add a `HighContrastOutline` under their sprite.
- Every UI scene adds a `UiScaler` under its root Control.
- Build these components in code. Create them with `.new()`, set their properties, then
  `add_child`.

---

## 6. Actor and prop protocols

All entity origins are at **bottom-center (the feet)**. Collision shapes therefore sit above
the origin, e.g. `ShapeUtil.add_rect_bottom(self, Vector2(12, 14))`.

### Player (**BUILDER CREATES** `res://src/actors/player/player.tscn` + `player.gd`)
Root is `CharacterBody2D` with `class_name Player`. It joins `Groups.PLAYER`, sets
`collision_layer = Layers.PLAYER`, and `collision_mask = Layers.WORLD`. It loads
`@export var stats: MovementStats = preload("res://src/actors/player/default_movement.tres")`.
Public API (others call it via `ActorApi`):
```
var velocity: Vector2                      # CharacterBody2D built-in
var facing: float                          # -1.0 / 1.0
func is_powered() -> bool                  # returns GameState.is_powered()
func power_up() -> void                    # GameState.set_powered(true), sfx power_up, flash
func take_damage(source: Node2D = null) -> void
	# no-op if invincible/dead. Powered: GameState.set_powered(false), i-frames 1.5 s,
	# Events.player_damaged (AudioService plays `hurt`). Small: die().
func kill() -> void                        # instant death (pit / time-up), ignores i-frames
func bounce(strength: float = -1.0) -> void
	# velocity.y = -strength; strength < 0 => stats.stomp_bounce (stomp_bounce_held if jump
	# held). Enters the airborne state; jump-cut stays allowed only if jump is held.
func is_dead() -> bool
func is_invincible() -> bool
```
- The player must:
  - **Hurt:** have a Hurtbox on `Layers.PLAYER_HURTBOX` with mask `Layers.HAZARDS`. On
    `hurt(hitbox)`, ignore the hit if `hitbox.is_stomped_by(self)`, else call
    `take_damage(hitbox)`.
  - **Bump:** after `move_and_slide()`, if `is_on_ceiling()` while moving up, find the slide
    collision whose normal.y > 0.7 and whose collider is in `Groups.BUMPABLE`, choosing the
    one nearest the player's x. Call `ActorApi.bump(collider, self)` once, then set
    `velocity.y = 0`. (Corner correction runs first.)
  - **Throw:** when powered and `run_action` is just pressed, spawn a seed shot (max 2
    alive). The shot is player-owned at `res://src/actors/player/seed_shot.gd`. It carries a
    Hitbox on `Layers.PROJECTILES`, uses sprite `seed_shot`, bounces on the world, and frees
    itself on `hit_landed` or a wall.
  - **Die:** emit `Events.player_died` once, play the death hop, and disable collisions. The
    Level handles respawn.
  - **Finish:** on `Events.level_completed`, enter a "Goal" state with no input. Pip walks
    right or celebrates.
  - **Settings:** honor `Settings.jump_toggle_mode` and `Settings.reduce_flash`.
  - **State machine:** use a StateMachine with states `Idle, Run, Jump, Fall, Hurt, Dead,
    Goal`, so the DebugOverlay shows them.

### Enemies (**BUILDER CREATES** `bumbler.tscn`, `shellback.tscn` in `res://src/actors/enemies/`)
Root is `CharacterBody2D`. It joins `Groups.ENEMIES`, sets `collision_layer =
Layers.ENEMIES`, and `collision_mask = Layers.WORLD | Layers.ENEMIES`. Enemies walk at about
30 px/s, start moving left (toward the player), and turn at walls. Bumblers also turn at
ledges (`turn_at_ledges`, default true; override with `configure({"turn_at_ledges": false})`);
Shellbacks do not. A `VisibleOnScreenEnabler2D` is recommended so enemies wake on screen.
Components:
- Body `Hitbox`: `Layers.HAZARDS`, `stompable = true`, `damage = 1`.
- `StompDetector` on the top edge. Wire `stomped` to `stomp(by)`.
- `Hurtbox`: `Layers.ENEMY_HURTBOX`, mask `Layers.PROJECTILES`. Wire
  `hurt(hb)` to `kill_by_projectile(hb.direction_to_x(global_position))`.

Public API:
```
const ENEMY_KIND: StringName           # &"bumbler" / &"shellback"
func stomp(by: Node2D = null) -> void
	# Bumbler: squash (bumbler_squashed), disable hitbox, free after 0.5 s.
	# Calls GameState.defeat_enemy(ENEMY_KIND, global_position, GameState.POINTS_STOMP),
	# ActorApi.player_bounce(by), sfx stomp, hit_stop 0.06, shake 0.15.
func kill_by_projectile(direction: float = 0.0) -> void
	# flip upside down, hop, fall off-screen with collisions off, free.
	# GameState.defeat_enemy(kind, pos, GameState.POINTS_PROJECTILE_KILL), sfx enemy_hit.
func is_defeated() -> bool
func configure(params: Dictionary) -> void  # optional "direction": -1/1 (default -1)
```
Shellback-specific behavior:
- Stomping a walking Shellback turns it into a **resting shell**: sprite `shellback_shell`,
  `Groups.KICKABLE`, body hitbox inactive, and points awarded via defeat_enemy.
- A resting shell touched by the player from the side is kicked away from the player. If
  stomped, it is kicked in the player's facing direction. The kick plays sfx `kick`.
  `kick(direction: float)` is also public.
- A **moving shell** (~200 px/s) has a Hitbox on `Layers.HAZARDS | Layers.PROJECTILES`.
  - It hurts the player and kills other enemies through their hurtboxes. Award
    `POINTS_SHELL_KICK` per enemy hit.
  - It bounces off walls.
  - Stomping a moving shell stops it (resting again) and bounces the player.
  - After a kick, the shell's hitbox stays inactive for 0.2 s so it cannot hurt the
    kicking player.

### Props (**BUILDER CREATES** in `res://src/props/`)
| Scene | Root / layers | Behavior |
|---|---|---|
| `coin.tscn` | Area2D, layer `PICKUPS`, mask `PLAYER`, `Groups.PICKUPS` | spins (`coin` frames). On player body enter: `GameState.collect_coin(global_position)`, pop tween, free |
| `loot_block.tscn` | StaticBody2D, layer `WORLD`, `Groups.BUMPABLE`, 18x18 above origin | `configure({"contents": "coin" \| "power_seed", "cell": Vector2i})`. `bump(by_player: Node2D)`: bump tween, sfx `bump`, `Events.block_bumped`, and knock out enemies standing on top via `ActorApi.enemy_kill_by_projectile`. Coin: pop-up coin fx + `GameState.collect_coin`. Power seed: spawn `ScenePaths.POWER_SEED` on top, sfx `power_seed_appear`. Then it becomes `loot_block_used` and further bumps only thud |
| `brick_block.tscn` | StaticBody2D, layer `WORLD`, `Groups.BUMPABLE` | `bump(by_player)`: if `GameState.is_powered()`, break into 4 debris pieces, sfx `brick_break`, `GameState.add_score(POINTS_BRICK, pos)`, shake 0.2, free. Else bump tween + sfx `bump`. Knocks out enemies on top either way |
| `power_seed.tscn` | Area2D, layer `PICKUPS`, mask `PLAYER`, `Groups.PICKUPS` | rises out of the block (0.5 s), then slides at about 50 px/s with gravity, turning at walls (raycasts or a child CharacterBody2D). On player: `ActorApi.player_power_up(player)`, `GameState.add_score(GameState.POINTS_POWER_SEED, pos)`, free |
| `checkpoint.tscn` | Area2D, layer 0, mask `PLAYER` | on player: `GameState.set_checkpoint(global_position)`, switch to `checkpoint_active`. In `_ready`, start active if `GameState.has_checkpoint` and the position matches |
| `goal_flag.tscn` | Node2D + Area2D (pole about 8 tiles tall above origin) | the first time the player touches it: sfx `flag`, flag slides down, `GameState.complete_level()` (once only) |
| `spring.tscn` | Area2D, layer 0, mask `PLAYER` (plus an optional StaticBody2D base) | the player lands on it (velocity.y > 0, feet above the spring's top): `ActorApi.player_bounce(player, 420.0)` (480 if jump held), compress animation, sfx `spring` |
| `spike.tscn` | Node2D + Hitbox, layer `HAZARDS`, `Groups.HAZARDS`, not stompable | static; add HighContrastOutline |

Detect the player with `ActorApi.is_player(body)` in `body_entered`.

### Level spawn protocol
For each entity char at `cell`:
1. `var node := (load(path) as PackedScene).instantiate()`
2. `node.position = LevelLegend.cell_to_anchor(cell)`
3. `ActorApi.configure(node, params)`. Params are `LevelLegend.get_entity_params(c)` plus
   `"cell": cell`. **configure runs BEFORE `_ready`.** Store the params and apply them in
   `_ready`.
4. `entities.add_child(node)`

Cache loaded PackedScenes per path.

---

## 7. GameCamera (**BUILDER CREATES** `res://src/camera/game_camera.gd`)
```
class_name GameCamera extends Camera2D     # joins Groups.CAMERA
func set_target(target: Node2D) -> void
func set_limits(world_rect: Rect2i) -> void   # pixels; sets limit_left/top/right/bottom
func snap_to_target() -> void                 # after spawn/respawn (no smoothing jump)
func add_trauma(amount: float) -> void        # trauma 0..1, shake = trauma^2
```
- Listens to `Events.screenshake_requested` and calls `add_trauma(trauma *
  Settings.shake_multiplier())`.
- Horizontal look-ahead follows facing and velocity, with a vertical dead zone (don't follow
  small jumps). Use `position_smoothing`, or a custom lerp in `_physics_process`.
- The Level creates the camera with `GameCamera.new()`. The level builder may reference
  `GameCamera` directly if the same builder owns both. Otherwise use
  `load("res://src/camera/game_camera.gd")`.

---

## 8. Levels

### Data (`res://src/core/level_data.gd`, `level_catalog.gd`, `level_legend.gd`)
```
class_name LevelData extends Resource
@export var id: StringName                 # &"level_01"
@export var display_name: String
@export var time_limit: float = 300.0
@export var music_id: StringName = &"level_grass"
@export var theme: StringName = &"grass"   # &"grass" (= meadow) | &"sky" (= dusk); &"meadow" / &"dusk" also accepted
@export_file("*.txt") var layout_path: String
@export_multiline var layout: String       # fallback when layout_path is empty
@export var prompts: Array[String]         # for digit chars '1'..'9'
func get_rows() -> PackedStringArray
static func parse_rows(text: String) -> PackedStringArray
func get_prompt(digit_char: String) -> String

class_name LevelCatalog
const LEVEL_IDS: Array[StringName] = [&"level_01", &"level_02"]
static func first_level_id() -> StringName
static func data_path(level_id: StringName) -> String   # res://src/levels/data/<id>.tres
static func load_data(level_id: StringName) -> LevelData
static func next_level_id(level_id: StringName) -> StringName   # &"" if last
static func level_number(level_id: StringName) -> int

class_name LevelResult extends RefCounted
var level_id, next_level_id: StringName; var time_taken, time_left, best_time: float
var coins, time_bonus, total_score: int; var is_new_best: bool
```
**BUILDER CREATES** these files:
- `res://src/levels/data/level_01.tres` and `level_02.tres` (LevelData)
- `res://src/levels/data/level_01.txt` and `level_02.txt` (ASCII layouts)

### ASCII legend (`LevelLegend`; one char per 18x18 cell; row 0 at the top)
| Char | Meaning |
|---|---|
| `.` or space | empty |
| `#` | ground. Painted `ground_top` when the cell above is not `#`, else `ground` |
| `=` | one-way platform |
| `X` | solid block (`block_solid`) |
| `~` `*` `h` | decoration: cloud, bush, hill (background layer, no collision) |
| `?` | loot block containing a coin |
| `P` | loot block containing a Power Seed |
| `B` | brick block |
| `o` | Sun Coin |
| `b` | Bumbler |
| `s` | Shellback |
| `^` | spike |
| `S` | spring |
| `C` | checkpoint |
| `F` | goal flag |
| `@` | player start (exactly one) |
| `1`-`9` | tutorial prompt trigger column (see LevelData.prompts) |

Lines starting with `;` are comments. Rows may differ in length. The level width is the
longest row. Guidelines: 12 rows (216 px) is one screen of height, so use 13-15 rows. The
bottom row is mostly `#`, with gaps as pits.

### Level runtime (**BUILDER CREATES** `res://src/levels/level.tscn` + `level.gd`, `class_name Level`)
On `_ready`, the Level:
1. Joins `Groups.LEVEL`.
2. Resolves `GameState.current_level_id`. If it is empty, it calls
   `GameState.select_level(LevelCatalog.first_level_id())` so the scene runs standalone.
3. Loads the LevelData.
4. Sets the clear color or background from `ArtRegistry.get_theme_background(theme)`.
5. Builds the decor and terrain `TileMapLayer`s from `ArtRegistry.build_tileset()`.
6. Adds invisible walls at x=0 and x=width.
7. Spawns entities (section 6).
8. Spawns the Player at `GameState.checkpoint_position` if `GameState.has_checkpoint`,
   otherwise at the `@` anchor.
9. Creates the GameCamera with limits.
10. Adds `ScenePaths.HUD` and `ScenePaths.PAUSE_MENU` instances.
11. Creates prompt-trigger Area2Ds that emit `Events.prompt_shown(template)` and
    `prompt_hidden`.
12. Calls `GameState.start_attempt(data.time_limit)`, then
    `AudioService.play_music(data.music_id)`, then `Events.player_spawned.emit(player)`.

Each physics frame, the Level:
- Calls `GameState.tick_timer(delta)`. When it returns true, it calls
  `ActorApi.player_kill(player)`.
- Kills the player when the player's y exceeds level height + 36.

Death flow: on `Events.player_died`, wait about 1.6 s (ignoring time scale), then call
`GameState.lose_life()`:
- If it returns true (game over): `SceneRouter.change_scene(ScenePaths.GAME_OVER)`.
- Otherwise: `SceneRouter.reload()`. The checkpoint is kept.

Completion: on `Events.level_completed(result)`, wait about 2.0 s, then add a
`ScenePaths.LEVEL_COMPLETE` instance as a child. It reads `GameState.last_result`.

---

## 9. UI (**BUILDER CREATES**; all keyboard and gamepad navigable, with `grab_focus()` on open)

| Scene | Root | Spawned by | Behavior |
|---|---|---|---|
| `title_screen.tscn` | Control (or CanvasLayer > Control) | main scene | `AudioService.play_music(&"title")`. **Play**: `GameState.new_game()`, `GameState.select_level(LevelCatalog.first_level_id())`, `SceneRouter.change_scene(ScenePaths.LEVEL)`. **Level Select**, **Settings** (overlay), **Quit** (hidden when `OS.has_feature("web")`) |
| `level_select.tscn` | Control | Title | one button per `LevelCatalog.LEVEL_IDS`. Locked levels are disabled (`SaveService.is_level_unlocked`). Shows best time and coins. Choosing one: `GameState.new_game()`, `select_level(id)`, change to LEVEL. Back goes to TITLE |
| `hud.tscn` | CanvasLayer (layer 10) | Level | score, coins, lives, timer, level name. Reads GameState in `_ready`, then Events. Shows prompts (`InputDevice.format_prompt`) and "+N" popups from `score_awarded`. Uses the high-contrast palette when `Settings.high_contrast` is on. Hosts `TouchControls` and shifts the top bar and prompts clear of them |
| `pause_menu.tscn` | CanvasLayer (layer 50), `process_mode = ALWAYS` | Level | Toggles on `InputActions.PAUSE`, but not during a transition, after `player_died`, or after `level_completed`. Sets `get_tree().paused` and emits `Events.game_paused`. **Resume** runs a 3-2-1 countdown (ignores time scale). **Restart**: `GameState.select_level(GameState.current_level_id)` then `SceneRouter.reload()`. **Settings** (overlay). **Quit to Title** |
| `settings_menu.tscn` | Control, `class_name SettingsMenu`, `process_mode = ALWAYS`, `signal closed` | Title / Pause (added as a child, freed on `closed`) | Tabs Audio, Controls, Accessibility, Video, Touch. Controls has rebinding with conflict swap, per-device columns, and "Reset to defaults" |
| `level_complete.tscn` | CanvasLayer (layer 60) | Level | reads `GameState.last_result`. Tallies the time bonus (sfx `tally`). **Next** (if `next_level_id != &""`): `select_level(next)` then change to LEVEL. **Level Select**, **Title** |
| `game_over.tscn` | Control | SceneRouter (from Level) | **Retry**: `GameState.new_game()`, `select_level(GameState.current_level_id)`, change to LEVEL. **Title** |

Every UI root Control adds a `UiScaler`. Menus play `ui_move`, `ui_accept`, and `ui_back`.
Theme: `UiTheme.get_theme(high_contrast)` (`res://src/ui/theme/theme_builder.gd`) builds
the wood-and-parchment skin from `manifest/ui.json` and the generated 8 px pixel fonts
(`UiTheme.get_font()`, `get_outline_font()`; use font sizes 8/16/24 only). `UiKit.setup_root`
applies it; it is not set project-wide (`main_theme.tres` is a stale export). Label
variations: default and `SmallLabel` are dark ink for parchment panels; use `OverlayLabel`
(white, ink outline) or `HudLabel` for text drawn straight over the world or a sky;
`HeaderLabel`/`TitleLabel` are gold outlined; `HudPlate` is the HUD's translucent plate.

### VFX and post (`src/fx`, all `class_name`, built in code, Compatibility-safe)
```
FxBurst.spawn(host, world_pos, FxBurst.Kind.X, tint := WHITE, toward := UP, amount_scale := 1.0)
  # Kind: DUST, LAND_RING, IMPACT, SPARKLE, COIN_SPARKLE, LEAF_BURST, BRICK_DEBRIS, GLOW_PUFF
FxBurst.land(host, feet, strength := 1.0)   # dust + landing ring
FxBurst.stomp(host, pos)                    # impact star + sparkles + dust
FxBurst.coin(host, pos)                     # gold sparkle burst + glow puff
FxBurst.power_up(host, pos)                 # leaf burst + sparkles + glow puff
FxBurst.brick(host, center)                 # terracotta chunks + dust
FxBurst.trail(node, offset := (0, -3)) -> CPUParticles2D   # shell spark trail; toggle emitting
GlowHalo.attach(parent, tint := GlowHalo.COIN, big := false, offset := ZERO, pulse := 0.25)
  # additive halo behind parent; tints COIN, SEED, RUNE, FIREFLY; flare(); hidden in HC
AmbientParticles.create(theme) -> AmbientParticles  # add to the level once; pollen/fireflies
PostFx.install(host, theme) -> PostFx        # layer 5; set_theme(), set_scanlines(), flash()
FxTextures.strip(id) / frame_count(id) / particle_material(id, additive)
DustPuff.spawn(parent, pos, DustPuff.Kind.JUMP|LAND|SKID, facing)   # LAND adds the ring
```
`reduce_flash` dims and thins bright bursts, stops halo breathing and firefly blink and
softens `PostFx.flash()`. `high_contrast` hides halos, thins ambience and turns the grade
off. CRT scanlines are off by default; PostFx follows a `Settings.crt_filter` bool if one
is added, else `PostFx.scanlines_default`.

## Presentation integration (polish pass)

- Rendering is pixel-perfect: `display/window/stretch/mode="viewport"` (the 384x216 frame is
  rendered once and scaled by an integer), with `snap_2d_transforms_to_pixel` and
  `snap_2d_vertices_to_pixel` on. `GameCamera` keeps an unrounded follow position and
  outputs `global_position` (and the shake offset) rounded to whole pixels. Never rotate or
  scale pixel art by non-integer amounts; use drawn frames or `flip_h`/`flip_v`.
- `Level` installs `PostFx.install(self, data.theme)` and `AmbientParticles.create(theme)`
  (`Level.post_fx`) and flashes the screen when Pip powers up.
- `MenuBackdrop.install(host, theme, ground := false)` (`res://src/ui/menu_backdrop.gd`,
  canvas layer -5): a drifting `ParallaxBackdrop` (`drift_speed`), an optional strip of
  real ground tiles with decor and Pip running, and the theme ambience. Used by the title
  (meadow + ground), level select (dusk + ground) and game over (dusk).
- Props animate their manifest frames: coins (per-cell start frame, `GlowHalo.COIN`, burst
  on collect), loot block (`loot_block` shimmer, rune halo, `used` animation), Power Seed
  (idle frames, halo, `FxBurst.power_up`), checkpoint (`checkpoint_raise` then
  `checkpoint_active`), goal flag (`flag` wave, `flag_pole_top` finial), spring
  (`spring_compress`), seed shot (`seed_shot` frames + small halo), tutorial sign
  (`tutorial_sign` texture), brick debris (the 4 `brick_debris` chunks, tumbling by flips).
- Enemies: stomps and hits spawn `FxBurst.stomp`; defeated enemies play `defeated`
  (`bumbler_defeated`, `shellback_defeated`); Shellback plays `shellback_spin` with a
  `FxBurst.trail` while sliding, `shellback_wobble` before waking and `shellback_peek` on
  waking. `BumpBlock.sprite` is an `AnimatedSprite2D`; subclasses override `_animations()`.
- Level select: locked cards stay focusable (meta `locked`); pressing one plays `ui_back`
  and shakes the card.
