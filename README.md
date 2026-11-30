# Skyhop

[![CI](https://github.com/sami-m-g/skyhop/actions/workflows/ci.yml/badge.svg)](https://github.com/sami-m-g/skyhop/actions/workflows/ci.yml)
![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478cbf?logo=godotengine&logoColor=white)
![License: MIT](https://img.shields.io/badge/code-MIT-green)
![Assets: original, generated](https://img.shields.io/badge/assets-original%20%2F%20generated-lightgrey)

**Pip hops across the sky islands.** Skyhop is an original 2D side-scrolling platformer
built in Godot 4.7 with GDScript. Run, jump, bounce off Bumblers, kick Shellback shells,
bump loot blocks for Sun Coins and Power Seeds, and reach the goal flag before the
timer runs out.

The game is small on purpose. The point is the engineering around it: clean
architecture, tuned game feel, accessibility, automated tests, CI/CD and one-command
setup. It is meant to be read as much as played.

> **Play in the browser:** `https://sami-m-g.github.io/skyhop/` (deployed from `main` by CI)

| Title | Meadow Hop |
|---|---|
| ![Title screen](docs/screenshots/title.png) | ![Level 1, Meadow Hop](docs/screenshots/level1.png) |
| **Sunset Ridge** | **Pause** |
| ![Level 2, Sunset Ridge](docs/screenshots/level2.png) | ![Pause menu](docs/screenshots/pause.png) |

## Features

### Game feel
- Jump physics come from designer-friendly numbers (jump height and time to apex), not
  magic gravity values. See `MovementStats`.
- Double jump (one lower air jump, restored on landing and stomps; tunable via
  `MovementStats.air_jumps`), coyote time, jump buffering, variable jump height (jump cut), apex hang, a faster fall,
  corner correction and skid turns.
- Hit-stop, trauma-based screenshake, squash and stretch, and score popups.
- A camera with look-ahead and a vertical dead zone, so small hops don't move the screen.

### Accessibility
- Full **remapping** for keyboard and gamepad, with conflict detection and swap. Prompts
  follow the last device you used ("Press [Space]" or "Press (A)").
- Options to **reduce screenshake** and **reduce flashing** (invincibility frames show as a
  steady fade instead of a flicker).
- **Game speed** at 100%, 80% or 60%, and **UI scale** at 100%, 125% or 150%.
- **High contrast** mode: outlined enemies and hazards, plus a colorblind-safe HUD.
- A **jump toggle** mode (tap for a full jump) and an **infinite lives** assist.
- Every menu works with keyboard and gamepad alone. Settings apply live and are saved.

### Architecture
- A typed **signal bus** (`Events`) decouples gameplay, HUD, audio, camera and saving.
- **Node-based state machines** (`StateMachine`/`State`) drive the player. The F3 debug
  overlay shows every machine's current state.
- Small **components** (`HealthComponent`, `Hitbox`, `Hurtbox`, `StompDetector`) are
  combined in code.
- **Data-driven levels**: ASCII layouts plus a `LevelData` resource, parsed by a pure,
  unit-tested `LevelBuilder`.
- **Versioned saves** with migrations (`SaveService`) and atomic JSON writes.
- An **asset fallback**: `ArtRegistry` and `AudioService` generate placeholders, so the
  game runs from a fresh clone with no downloads at all.
- **Static typing everywhere.** Unsafe and untyped code fails to compile.

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Move | A / D or Left / Right | D-Pad or Left Stick | ◀ / ▶ buttons (bottom left) |
| Crouch / down | S or Down | D-Pad Down or Left Stick Down | |
| Jump (hold for higher) | Space, Z, ↑ or W | A (bottom face button) | ↑ button (bottom right) |
| Run (hold) / throw seed when powered (press) | Shift or X | X or B (left/right face button) | » button (bottom right) |
| Pause | Esc or P | Start | ❚❚ button (top right) |
| Menu confirm / back | Enter, Space / Esc | A / B | Tap the menu button |
| Debug overlay | F3 | | |

Everything except the debug overlay and the touch buttons can be remapped in
**Settings → Controls**. The touch buttons support multitouch (hold ▶, » and ↑ together);
**Settings → Touch** sets when they show (Auto / On / Off), their size, opacity and a
left-handed layout. On Auto they appear on phones and tablets from the start, or on the
first tap elsewhere, and hide again when a key or gamepad button is used.

## Play on mobile

Skyhop runs in mobile browsers on phones and tablets (Safari on iOS/iPadOS, Chrome on
Android) at `https://sami-m-g.github.io/skyhop/`.

- **Hold the phone sideways.** On a phone in portrait a "Rotate your device" card covers
  the game and pauses it; turn back to landscape and tap **Resume**. Tablets (600+ CSS px
  wide) can also play upright, letterboxed. The card never shows on desktop.
- **Touch controls** appear at once on phones and tablets (including iPad) and keep clear
  of the notch and the home indicator. See the Touch column in [Controls](#controls).
- **Fills the screen.** On touch devices the 384x216 view scales fractionally to the full
  screen height instead of stopping at the nearest whole multiple.
- **Fullscreen:** the title screen has a **Fullscreen** button where the browser allows it
  (Android, iPad and desktop browsers; iPhone Safari can't make a page fullscreen).
- **Install it** for a full-screen, landscape app with its own icon: on Android, Chrome's
  menu → **Install app** / **Add to Home screen**; on iPhone and iPad, Safari's Share
  button → **Add to Home Screen**. After one full load the game also plays offline.

The web build is single-threaded on purpose, so it needs no cross-origin isolation headers
and works on plain static hosting such as GitHub Pages. For web development, the custom
loading screen lives in `web/shell.html` and the offline page in `web/offline.html`. The
PWA service worker is skipped on `localhost` (so `make dev` never serves stale cached
files); add `?pwa=1` to the URL to test it locally.

## Quickstart

```sh
git clone https://github.com/sami-m-g/skyhop.git && cd skyhop
brew install --cask godot      # Godot 4.7.x (the exact version is in .godot-version)
brew install pipx && pipx ensurepath   # bootstrap installs gdtoolkit with pipx
tools/bootstrap.sh             # GUT, gdtoolkit, export templates (art/audio are committed)
make run
```

`tools/bootstrap.sh` is idempotent and strict (`set -euo pipefail`). Pick steps with
`--only gut,gdtoolkit` or `--skip templates`, and use `--help` for the full list. Its
`assets` step never downloads art or sound; it only regenerates the generated assets if
they are missing.

## Art and audio pipeline

Every sprite, tile, backdrop, UI skin, font, sound effect and music track is **original
and generated by committed, deterministic Python** (fixed seeds; re-running gives
byte-identical files). The generated PNG/OGG files are committed too, so a fresh clone
plays immediately.

```sh
python3 -m venv tools/.venv && tools/.venv/bin/pip install pillow numpy scipy
make assets        # runs tools/art/gen_*.py and tools/audio/gen_*.py, then a Godot import
```

| Generator | Output |
|---|---|
| `tools/art/gen_characters.py` | Pip (small and powered), Bumbler, Shellback sheets + `characters.json` |
| `tools/art/gen_props.py` | coin, loot block, brick + debris, Power Seed, spring, checkpoint, flag, ... |
| `tools/art/gen_tiles.py` | meadow and dusk tilesets (47-mask autotiles, variants, decor) |
| `tools/art/gen_backgrounds.py` | 5-layer parallax backdrops per theme |
| `tools/art/gen_fx.py`, `gen_ui.py` | particle strips; UI skin, pixel font, logo |
| `tools/audio/gen_sfx.py` | every SFX id, levelled by loudest 100 ms window, peak limited |
| `tools/audio/gen_music.py` | title, two level loops (seamless) and three jingles |

Shared helpers are `tools/art/pixel.py` (48-colour palette, outlines, dithering, sheets,
manifests) and `tools/audio/synth.py` (chip voices, FM, filters, reverb, OGG encoding via
ffmpeg). Previews go to `/tmp/skyhop-preview/`. Art rules and the audio direction are in
[docs/ART_DIRECTION.md](docs/ART_DIRECTION.md); file and id contracts in
[docs/ASSET_CONTRACT.md](docs/ASSET_CONTRACT.md). Rendering is pixel-perfect: the
384x216 frame is drawn once and scaled by an integer, with 2D pixel snapping.

## Commands

| Command | What it does |
|---|---|
| `make run` | Play the game |
| `make edit` | Open the Godot editor |
| `make test` | Headless import, then GUT unit tests (JUnit XML in `build/reports/`) |
| `make lint` | `gdformat --check` and `gdlint` on `src/` and `tests/` |
| `make fmt` | Format all GDScript in place |
| `make check` | Lint and test, the same as CI |
| `make assets` | Regenerate all art and audio from `tools/art` and `tools/audio`, then import |
| `make export-web` | Web build in `build/web/` (single-threaded, works on GitHub Pages) |
| `make export-all` | Web, Linux, Windows and macOS builds in `build/<platform>/` |
| `make dev` | Live-reload web build on http://localhost:8000 (`tools/dev_server.py`) |
| `make clean` | Remove `build/` and `.godot/` |

Raw commands, if you don't use make:

```sh
godot --headless --path . --import
godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
godot --headless --path . --export-release "Web" build/web/index.html
```

## Architecture

```mermaid
flowchart LR
    subgraph Autoloads
        Events((Events<br/>signal bus))
        GameState
        Settings
        SaveService
        AudioService
        ArtRegistry
        InputDevice
        TimeScale
        SceneRouter
    end

    subgraph Level["Level scene"]
        LevelBuilder -->|parses| LevelData[(LevelData<br/>.tres + ASCII)]
        LevelBuilder --> Tiles[TileMapLayers]
        LevelBuilder --> Entities
        Player -->|StateMachine| States[Idle / Run / Jump /<br/>Fall / Hurt / Dead / Goal]
        Entities --> Enemies[Bumbler / Shellback]
        Entities --> Props[Coins / Blocks / Flag ...]
        Camera[GameCamera]
    end

    subgraph UI
        HUD
        Menus[Title / Pause / Settings /<br/>Results]
    end

    Player & Enemies & Props -->|report facts| GameState
    GameState -->|emits| Events
    Player & Enemies & Props -->|juice| Events
    Events --> HUD
    Events --> AudioService
    Events --> Camera
    Events --> TimeScale
    GameState --> SaveService
    Settings -->|remaps| InputMap[(InputMap)]
    Settings --> Events
    Menus --> SceneRouter
    Player & Enemies & Props -. sprites .-> ArtRegistry
```

Actors never reference HUD, audio or each other's concrete classes. They report facts to
`GameState` or emit requests on `Events` (shake, hit-stop), and listeners react. See
[docs/architecture.md](docs/architecture.md) for the patterns and
[docs/CONTRACTS.md](docs/CONTRACTS.md) for every public API, signal, group and layer.

## Project layout

```
.
├── src/
│   ├── autoload/     Events, GameState, Settings, SaveService, AudioService, ArtRegistry, ...
│   ├── core/         pure helpers: StateMachine, LevelData/Legend/Catalog, JsonUtil, ...
│   ├── components/   HealthComponent, Hitbox, Hurtbox, StompDetector, UiScaler, ...
│   ├── actors/       player/ (Pip, MovementStats), enemies/ (Bumbler, Shellback)
│   ├── props/        coin, loot/brick blocks, power seed, spring, spike, checkpoint, flag
│   ├── levels/       level runtime, LevelBuilder, data/ (*.tres + ASCII *.txt)
│   ├── camera/       GameCamera
│   └── ui/           title, level select, HUD, pause, settings, results
├── tests/unit/       GUT tests (pure logic + integration guards)
├── assets/           generated art/ and audio/ (committed; regenerate with make assets)
├── tools/            art/ and audio/ generators, bootstrap.sh, dev_server.py
├── docs/             architecture.md, CONTRACTS.md
├── .github/          CI, export, release workflows; templates; dependabot
├── export_presets.cfg  Web, Linux, Windows Desktop, macOS → build/<platform>/
└── Makefile
```

## CI/CD

`.github/workflows/ci.yml` runs on every push and PR:

1. **lint**: `gdformat --check` and `gdlint`.
2. **test**: headless import and GUT in the `barichello/godot-ci` container. The image
   tag is read from `.godot-version`. A JUnit report is uploaded and published on the PR.
3. **export**: a matrix of Web, Linux, Windows and macOS, uploaded as artifacts
   (`export.yml`, a reusable workflow).
4. **pages**: on `main`, deploys the web build to GitHub Pages.

Pushing a `v*` tag runs `release.yml`, which exports every platform and attaches the
builds to a GitHub Release. Dependabot keeps the pinned action versions current.

To enable Pages, go to **Settings → Pages → Source: GitHub Actions**.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). In short: run `make check`, write
[Conventional Commits](https://www.conventionalcommits.org/), and keep `docs/CONTRACTS.md`
in sync with public APIs.

## Credits and license

- Code: [MIT](LICENSE) © 2026 Skyhop contributors.
- Art, music and sound: original, generated by the code in `tools/art` and `tools/audio`
  (part of this repository, same license as the code).
- Unit testing: [GUT](https://github.com/bitwes/Gut) (MIT). Linting:
  [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) (MIT).
- Built with [Godot Engine](https://godotengine.org) (MIT).

Skyhop is an original work. Its characters, names and levels are not affiliated with any
other game or company.
