# CLAUDE.md: conventions for agents working on Skyhop

Skyhop is an original 2D platformer in **Godot 4.7.2 / GDScript** (hero Pip, enemies
Bumbler and Shellback, Power Seed, Sun Coins). Never use names, characters, music or
level layouts from existing commercial games.

## Read first
- `docs/CONTRACTS.md` is the source of truth for public APIs, Events signals, groups,
  physics layers, scene paths, sprite and sfx ids, and the level legend. If you change
  any of these, update CONTRACTS.md in the same change.
- `docs/architecture.md` explains why things are shaped this way.

## Commands
```sh
make test     # headless import + GUT (tests/unit), JUnit in build/reports/junit.xml
make lint     # gdformat --check + gdlint (src, tests)
make fmt      # auto-format
make check    # lint + test (what CI runs)
godot --headless --path . --check-only --script res://path/to/file.gd   # parse-check one file
```
In `--check-only` mode, autoload names (`Events`, `Settings`, ...) report "Identifier
not found". That error is expected there; fix every other one.
`tools/bootstrap.sh` downloads GUT, assets and tooling. Don't run it unless asked.

## GDScript rules
- Static typing everywhere. `untyped_declaration` and `unsafe_*` warnings are **errors**.
  Type every var, parameter and return. Use `as` casts, and `is` checks before them.
- Tabs, lines of 100 chars or fewer, gdlint naming: snake_case functions and vars,
  PascalCase classes, UPPER_CASE consts, past-tense signals (`coin_collected`).
- Use `class_name` for public types. Build child nodes in code. Keep `.tscn` minimal
  (root + script), text format=3, and omit uids.
- Use Godot 4 APIs: `TileMapLayer`, `signal.connect(callable)`, `create_tween()`,
  `FileAccess`, `JSON.parse_string`.

## Architecture rules
- Talk through `Events` (signal bus) and autoload APIs. Actors report facts to
  `GameState` and never touch the HUD or audio directly.
- Cross-actor calls go through `ActorApi`, never another actor's `class_name`.
- Art goes through `ArtRegistry.get_frames/get_texture(id)`. Sound goes through
  `AudioService.play_sfx(id)`. Missing assets must never be errors; placeholders exist.
- Scene changes use `SceneRouter.change_scene(ScenePaths.X)`, never literal paths.
- Only `TimeScale` writes `Engine.time_scale`. Juice is requested via
  `Events.screenshake_requested` / `hit_stop_requested`.
- Respect accessibility settings: `reduce_flash`, `reduce_shake` (via the camera),
  `high_contrast` (`HighContrastOutline`), `ui_scale` (`UiScaler`), `jump_toggle_mode`.
- Entity origins are bottom-center (feet). One tile is 18 px. Viewport is 384x216.

## Tests
- GUT tests live in `tests/unit/test_*.gd` and `extends GutTest`. Test pure logic
  directly. Use fresh instances of autoload scripts (`preload(...).new()`) and temp
  `user://test_tmp/` paths. Never write the real save or settings files.
- Use `watch_signals` with `assert_signal_emitted*` / `assert_signal_emit_count` for events.
- Add a test with every bug fix in logic code.

## Repo hygiene
- Conventional Commits (`feat(player): ...`, `fix(save): ...`).
- Don't commit `addons/gut/`, `assets/kenney|fonts/`, `build/` or `.godot/`
  (all git-ignored). Do commit `*.uid` files, and the generated `assets/art/` and
  `assets/audio/` (regenerate with `make assets`; see `docs/ASSET_CONTRACT.md`).
- Add user-facing changes to `CHANGELOG.md` under "Unreleased".
