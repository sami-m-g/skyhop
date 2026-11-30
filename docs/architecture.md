# Skyhop architecture

This document explains *why* the code is shaped the way it is. For exact signatures,
groups, layers and scene paths, see [CONTRACTS.md](CONTRACTS.md), the single source of
truth.

## Goals

1. **Readable**: a new contributor can find where something happens in under a minute.
2. **Decoupled**: gameplay, presentation (HUD, audio, camera) and persistence can change
   independently.
3. **Testable**: rules that matter (movement math, scoring, saves, settings, level
   parsing) are pure functions or plain objects that run headless in milliseconds.
4. **Always runnable**: a fresh clone plays without downloading anything.

## Layers

```
autoload/    services with global lifetime (one instance each)
core/        pure helpers and data types (no scene-tree dependencies)
components/  reusable nodes combined into actors (health, hit/hurt boxes, stomp)
actors/      Player, enemies           ─┐
props/       blocks, coins, springs ... ├─ gameplay, built from components
levels/      level runtime and builder ─┘
camera/, fx/ presentation reacting to events
ui/          screens and HUD
```

Dependencies point **down** this list. `core` depends on nothing. Gameplay depends on
`core`, `components` and autoload APIs. Nothing depends on `ui`.

## Signal bus (`Events`)

`Events` is an autoload that only declares typed signals. Emitters don't know who
listens, and listeners don't know who emits.

- **Facts flow through `GameState`.** A coin calls `GameState.collect_coin(pos)`. GameState
  updates the score and coins, then emits `coin_collected`, `coins_changed` and
  `score_awarded`. The HUD, AudioService and save code react. The coin never touches
  any of them.
- **Requests are signals too.** `screenshake_requested` and `hit_stop_requested` let any
  actor ask for juice. `GameCamera` and `TimeScale` decide how, and they apply the
  accessibility settings (`Settings.shake_multiplier()`), so emitters don't have to.
- **One owner per sound.** AudioService plays the sounds tied to global events (coins,
  1-ups, jingles). Actors play only their own action sounds. CONTRACTS.md has the table,
  so nothing plays twice.

Why not direct references? A direct reference (`$"../HUD".update_score()`) breaks as
soon as the scene tree changes, and it makes headless tests drag in the HUD. With the
bus, each piece can be tested on its own. The cost is discoverability, and CONTRACTS.md
pays that back by listing every signal with its emitter.

Cross-actor calls (the player bouncing off an enemy, a block knocking out an enemy) go
through `ActorApi`, a small duck-typed facade. Actors never reference each other's
`class_name`. Teams can then build actors in parallel, and the parse check stays clean.

## Finite state machines

`StateMachine` and `State` are plain nodes. A state's node name is its id (`Idle`, `Run`,
`Jump`, `Fall`, `Hurt`, `Dead`, `Goal`).

- `enter(msg)` / `exit()` hooks. Transitions carry a `msg` dictionary for context, such as
  `{"buffered_jump": true}`.
- A state asks to leave with `request_transition()`. The machine ignores requests from
  states that aren't active, which prevents a stale state from causing a "double
  transition".
- `auto_process = false` lets the actor call `fsm.physics_tick(delta)` and then
  `move_and_slide()` itself. The order of input, state logic and physics stays
  deterministic.
- Each machine joins the `state_machines` group, so the F3 `DebugOverlay` lists every
  actor's live state with no extra wiring.

## Components

Actors are built from small nodes in code (`.new()`, set properties, `add_child`), not
from deep scene inheritance:

| Component | Responsibility |
|---|---|
| `HealthComponent` | hit points and invincibility frames. Pure logic with signals (`damaged`, `died`, ...) |
| `Hitbox` | *deals* damage (monitorable). Knows whether it is `stompable` |
| `Hurtbox` | *receives* damage (monitoring). Forwards `hurt(hitbox)` |
| `StompDetector` | a thin strip on top of an enemy. The `is_stomp()` check is a pure static function |
| `HighContrastOutline` | applies the outline shader when high contrast is on |
| `UiScaler` | applies `Settings.ui_scale` live to a UI root |

Physics layers say *what an area is*, and masks say *what it is looking for*. The layer
table in CONTRACTS.md is the whole collision matrix in one place.

## Data-driven levels

A level is a `LevelData` resource (name, time limit, music, theme, tutorial prompts) plus
an ASCII layout:

```
; level_01.txt   (# ground, = platform, ? loot block, o Sun Coin, b Bumbler, @ start, F flag)
..............................
.........?..?P?...............
..............................
.@......o.o.........b......F..
##############....############
```

`LevelBuilder.parse(rows)` is a **pure** function from rows to a `LevelLayout` (tiles,
decor, entities, prompts and warnings). Unit tests cover it, including a lint pass over
every shipped level. `LevelBuilder.build()` then turns the layout into `TileMapLayer`s
and instantiates entities. It calls `configure(params)` *before* `_ready`, so each
entity reads its params during setup.

Why ASCII? It diffs well in PRs, needs no editor plugin, can be reviewed at a glance,
and lets tests assert on exact cells. The legend lives in `LevelLegend`, so adding a
prop means adding one dictionary entry.

## Persistence and migrations

- `SaveService` stores progress in `user://save.json`. `Settings` stores preferences and
  remaps in `user://settings.json`.
- Every document has a `version`. Loading always runs `_migrate(raw)`, which upgrades
  step by step (`if version < 2: ...`) and repairs missing or invalid sections, so a
  corrupt or hand-edited file degrades to defaults instead of crashing.
- Writes are **atomic**: write `*.tmp`, then rename, so a crash mid-write can't destroy a
  save.
- Every disk method takes an optional path, so tests use temporary files and never touch
  the player's data.
- Input remaps are stored as small device-agnostic dictionaries (`InputEventCodec`), not
  as serialized engine objects, so they survive engine upgrades.

## Testing approach

Tests use [GUT](https://github.com/bitwes/Gut) and live in `tests/unit/`. Run them with
`make test`.

- **Pure logic first.** `MovementStats` math, `GameState.apply_coins`, time bonus,
  `StompDetector.is_stomp` and `LevelBuilder.parse` are static or side-effect free.
  Tests call them directly.
- **Fresh instances over globals.** Tests create their own instance of an autoload script
  (`preload("res://src/autoload/game_state.gd").new()`), so they never leak state into the
  running game or into each other. Settings, which owns the global `InputMap`, is the
  exception: its tests snapshot and restore it.
- **Signals are part of the API.** `watch_signals()` asserts that the right `Events` fire
  the right number of times. For example, the time-warning signal fires exactly once.
- **Integration guards** check that every `ScenePaths` scene exists and loads, and that
  every shipped level parses without warnings, has one start and one flag.
- CI runs the tests headless in the pinned Godot container and publishes the JUnit
  report on the PR.

The rule of thumb: if a bug would be caught only by playing, try to extract the rule into
a pure function and test that.

## ArtRegistry and AudioService fallbacks

Every sprite, tile and sound is requested **by id** (`&"pip_run"`, `&"coin"`):

- `ArtRegistry` maps ids to frames of generated sheets through JSON manifests
  (`assets/art/manifest/`, see `docs/ASSET_CONTRACT.md`). The art itself is produced by
  committed, deterministic generators (`make assets`). Any id without a manifest falls
  back to a generated placeholder (colored shapes per id), so the code never depends on
  art being present.
- `AudioService` maps ids to `.ogg` files. A missing SFX becomes a short generated blip,
  and missing music is silent. A missing file is never an error.

Why bother:

1. **A clone is playable immediately.** No download is needed to run, test or review a PR.
2. **CI stays reliable.** Tests and exports don't depend on a third-party website being up.
3. **Licensing stays clean.** Art and audio are original and generated from source in
   `tools/art` and `tools/audio`; nothing is downloaded.
4. **One place to change art.** Swapping a sprite means editing a generator and its
   manifest, not hunting through scenes.

## Time and pausing

`TimeScale` is the only writer of `Engine.time_scale`. It combines the accessibility
game-speed setting with short hit-stops, so the two never fight. UI tweens that must
ignore slow motion use `set_ignore_time_scale(true)`. Menus that run during pause use
`PROCESS_MODE_ALWAYS`.

## Scene flow

`SceneRouter` owns every scene change (fade or iris transitions). It ignores calls made
during a transition, so double-pressing a menu button can't load twice. It also
unpauses the tree. Nothing calls `change_scene_to_file` directly.
