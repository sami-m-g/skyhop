class_name ScenePaths
extends RefCounted
## Every scene path in the project. Builders must create scenes at exactly these paths.

# UI
const TITLE: String = "res://src/ui/title/title_screen.tscn"
const LEVEL_SELECT: String = "res://src/ui/level_select/level_select.tscn"
const HUD: String = "res://src/ui/hud/hud.tscn"
const PAUSE_MENU: String = "res://src/ui/pause/pause_menu.tscn"
const SETTINGS_MENU: String = "res://src/ui/settings/settings_menu.tscn"
const LEVEL_COMPLETE: String = "res://src/ui/results/level_complete.tscn"
const GAME_OVER: String = "res://src/ui/results/game_over.tscn"

# Level
const LEVEL: String = "res://src/levels/level.tscn"

# Actors
const PLAYER: String = "res://src/actors/player/player.tscn"
const BUMBLER: String = "res://src/actors/enemies/bumbler.tscn"
const SHELLBACK: String = "res://src/actors/enemies/shellback.tscn"

# Props
const COIN: String = "res://src/props/coin.tscn"
const LOOT_BLOCK: String = "res://src/props/loot_block.tscn"
const BRICK_BLOCK: String = "res://src/props/brick_block.tscn"
const POWER_SEED: String = "res://src/props/power_seed.tscn"
const CHECKPOINT: String = "res://src/props/checkpoint.tscn"
const GOAL_FLAG: String = "res://src/props/goal_flag.tscn"
const SPRING: String = "res://src/props/spring.tscn"
const SPIKE: String = "res://src/props/spike.tscn"
