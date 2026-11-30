# Changelog

All notable changes to Skyhop are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added (double jump)
- Double jump: one air jump (40 px vs the 58 px ground jump, same rise gravity) with its
  own sound, leaf burst and rise pose. Restored on landing and stomp bounces; a press just
  before landing stays buffered for a ground jump. Tunable in `MovementStats`
  (`air_jumps`, `air_jump_height`, `air_jump_ground_grace`); works with keyboard,
  gamepad, touch and jump toggle mode. Level 1 teaches it at the thin platforms.

### Added (mobile support)
- Mobile web shell: a branded loading screen (pixel logo, progress bar, friendly error
  and offline pages), a full-bleed canvas with no pinch zoom, pull-to-refresh or
  long-press menus, and safe-area aware layout.
- Installable PWA (landscape, fullscreen, 144/180/512 icons) that plays offline after
  the first load. Still single-threaded, with no cross-origin isolation headers.
- "Rotate your device" card on phones held upright; it pauses the level and goes away in
  landscape. Phones and tablets scale the game to the full screen height.
- Fullscreen button on the title screen in browsers that support it (hidden on iPhone).
- Touch controls: on-screen Left/Right, Run/Throw, Jump and Pause buttons with full
  multitouch (hold right + run + jump), variable jump height, pressed states and generous
  hit areas. They appear on phones and tablets or on the first touch, hide when a key or
  gamepad is used, keep clear of notches, and release cleanly on pause and focus loss.
- Touch prompts: tutorial signs read "Tap [JUMP]", "Walk with [<] and [>]" on touch;
  keyboard hints in menus hide on touch, and a tap cancels a rebind capture.
- Settings > Touch: show controls (Auto/On/Off), button size (S/M/L), opacity and a
  left-handed layout. Settings schema v3 (v2 files migrate to the defaults).
- iPad counts as a touch device from the first frame (one shared phone/tablet rule,
  `Handheld`), so the controls show and keyboard hints hide before the first tap.
- Tablets can play in portrait, letterboxed; the rotate card is now only for phones.
- Option pickers ("< value >") step back when the left arrow is tapped or clicked.

### Fixed (mobile)
- Touch buttons now keep clear of the iPhone home indicator: the safe area used the
  project's integer scale even though phones run fractional scaling, which hid most of the
  bottom inset. The safe area is also re-read when the window rotates.

### Fixed (playtest)
- Web build had no audio: the Music/SFX buses were created at runtime, which the Web
  export's sample playback never mirrors. They now ship in `default_bus_layout.tres`
  (regression test: `test_audio_buses`).
- New default keys never reached existing players because settings saved every binding.
  Settings (schema v2) now persist only remapped actions; v1 files drop stale default
  sets on load while keeping genuine remaps.

### Added (playtest)
- Jump on Up arrow and W (alongside Space, Z and gamepad A); prompts list two keyboard
  keys, e.g. "Press [Space / Up] to jump".
- App icon generated from Pip's sprite (`tools/art/gen_icon.py`) for the window, Dock,
  favicon and the macOS/Windows exports.

### Changed (polish pass)
- Pixel-perfect rendering: the game renders at 384x216 and scales by an integer, with 2D
  pixel snapping and a pixel-rounded camera, so scrolling no longer shows uneven "mixel"
  pixels. Pip's death spin, the seed shot and brick debris use drawn frames or flips
  instead of rotating the art.
- The levels now use the lighting grade and vignette, pollen and fireflies, glow halos
  on coins, the Power Seed, seed shots and loot-block runes, and particle bursts for
  stomps, coins, bricks, power-ups and sliding shells; a soft flash on power-up.
- Title, level select and game over have living backdrops: drifting parallax, a strip
  of real ground with Pip running, ambience and the menu grade.
- Props animate: waving goal flag with a sun finial, checkpoint raise and wave, pulsing
  loot-block rune, bobbing Power Seed, spring compress, coins that no longer spin in
  lockstep, the tutorial sign art. Enemies play their defeated, shell spin, wobble and
  peek animations.
- Art: cleaner meadow sky (flat tones with thin dither seams), smoothed mountains with
  clean snow caps, contour furrows instead of blocky dither on the hills, a darker near
  tree line; calmer soil with clustered texture, more varied pebbles and roots, a tufted
  grass fringe; a sunset rim light on dusk stone; muted bush decoration; a redesigned
  terracotta brick (irregular stones, plum mortar); a bouncier Pip run cycle.
- Audio: music sits about 3.5 dB lower so stomps, kicks and bumps cut through; SFX are
  levelled by their loudest 100 ms window, so gameplay sounds match within about 1 dB;
  softer throw, skid and enemy-hit noise; one combined `hurt` sound when losing the Power
  Seed; a `die` sting in the death jingle's key; the game-over jingle waits for the death
  jingle; music ducks while paused; the title theme is 24 bars with a counter-melody.
- Locked level cards give feedback (sound and a shake). The level-title banner sits in
  the upper third and clears when pausing.

### Fixed
- `tools/bootstrap.sh` no longer overwrites the generated original SFX and jingles with
  downloaded third-party files; its assets step only regenerates missing generated assets.

### Added
- Wood-and-parchment UI skin for every menu (`tools/art/gen_ui.py`): 9-slice panels,
  parchment buttons with hover/pressed/disabled states and a gold focus rim with corner
  brackets, tabs, slider track and knob, toggle switches, level cards, and HUD plates
  with heart, Sun Coin, Power Seed and clock icons. High contrast keeps flat black/white.
- An original 8 px pixel font (plain and outlined, ASCII 32-126) used by the title, HUD
  and menus, and a pixel-art "SKYHOP" title logo with a sun gradient and a sprout.
- Particle effects (`tools/art/gen_fx.py`, `src/fx/fx_burst.gd`): dust puffs and a
  landing ring, stomp impact star, coin sparkles, power-up leaf burst, brick chunks and a
  shell spark trail; additive glow halos (`GlowHalo`); drifting pollen in the meadow and
  fireflies at dusk (`AmbientParticles`); and a cheap full-screen grade with a soft
  vignette and an optional, off-by-default scanline filter (`PostFx`). All respect
  Reduce flashing and High contrast.
- Hand-tuned, generated pixel art for Pip (small and powered: idle breathing and blink,
  run, jump, fall, skid, land squash, hurt, die, seed throw), the Bumbler and Shellback, and
  every prop (Sun Coin spin, loot block rune shimmer, brick and debris, Power Seed, seed
  shot, spring, checkpoint, goal flag, spikes, tutorial sign). Pip now plays fall, skid,
  land, die and throw animations (`tools/art/gen_characters.py`, `tools/art/gen_props.py`).
- Original synthesized sound effects for every SFX id (`tools/audio/gen_sfx.py`), loudness
  matched and peak limited, plus new `hurt`, `die`, `countdown`, `countdown_go` and
  `shell_bounce` sounds. Buttons and focus changes get UI sounds automatically (UiSounds).
- Generated meadow and dusk-forest tilesets (`tools/art/gen_tiles.py`): seamless blob
  autotiling with grass caps, hanging strands, overhang lips, inner corners, soil variants
  with pebbles and roots, mossy stone masonry, wooden and stone one-way platforms, and
  deterministic ground decorations (tufts, flowers, mushrooms, rocks, fences, lanterns).
- Five-layer parallax backdrops per theme (`tools/art/gen_backgrounds.py`): sky with sun or
  sunset and moon, hazy mountains, drifting clouds, hills with trees or pines, and a near
  foliage line; the dusk forest adds drifting fireflies.
- Data-driven art pipeline: JSON sprite/tileset/backdrop manifests with autotiling and
  themes (meadow, dusk), shared generators (`tools/art/pixel.py`, `tools/audio/synth.py`)
  and `make assets`. See `docs/ART_DIRECTION.md` and `docs/ASSET_CONTRACT.md`.
- Pip, the hero: coyote time, jump buffering, variable jump height, apex hang, corner
  correction, skid turns and a stomp bounce, all tuned through `MovementStats`.
- Enemies: Bumbler (walker) and Shellback (stomp into a kickable shell).
- Props: Sun Coins, loot blocks, brick blocks, Power Seed, springs, spikes, checkpoints
  and the goal flag.
- Two data-driven levels built from ASCII layouts.
- Title, level select, pause (with 3-2-1 resume), settings, results and game over screens.
- Accessibility: full keyboard and gamepad remapping with conflict swap, reduce screen
  shake, reduce flashing, game speed (100/80/60%), UI scale, high-contrast outlines,
  jump toggle mode and an infinite-lives assist.
- Versioned save data with migrations, and persisted settings.
- Kenney CC0 art and audio fetched by `tools/bootstrap.sh`, with generated placeholders
  when assets are missing.
- GUT unit tests, gdlint/gdformat, GitHub Actions CI with JUnit reporting, exports for
  Web/Linux/Windows/macOS, GitHub Pages deployment and tagged releases.

### Fixed
- Exported builds now include the `.txt` level layouts (`include_filter`), guarded by a test.
- macOS universal export: ETC2/ASTC texture import is enabled.
- VSync is a persisted setting; the Music slider previews on the Music bus.
- Spring and stomp "held jump" launches honour jump toggle mode.
- Tutorial prompts are shown once (HUD), not twice; the F3 player panel is added by levels.
- High-contrast outlines stay inside their atlas frame and follow "Reset defaults".
- Enemies falling into pits, and kicked shells leaving the screen, no longer freeze off
  screen and leak.

[Unreleased]: https://github.com/OWNER/skyhop/compare/v0.1.0...HEAD
