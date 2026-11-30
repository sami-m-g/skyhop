class_name Layers
extends RefCounted
## 2D physics layer bitmasks. They match [layer_names] in project.godot.
## Assign them directly: collision_layer = Layers.PLAYER, collision_mask = Layers.WORLD | ...

## Layer 1: tiles, blocks, and solid props.
const WORLD: int = 1 << 0
## Layer 2: the player's CharacterBody2D.
const PLAYER: int = 1 << 1
## Layer 3: enemy CharacterBody2D bodies.
const ENEMIES: int = 1 << 2
## Layer 4: pickup Area2Ds (coins, power seed).
const PICKUPS: int = 1 << 3
## Layer 5: Hitboxes that hurt the player (enemy bodies, spikes, moving shells).
const HAZARDS: int = 1 << 4
## Layer 6: the player's Hurtbox.
const PLAYER_HURTBOX: int = 1 << 5
## Layer 7: enemy Hurtboxes.
const ENEMY_HURTBOX: int = 1 << 6
## Layer 8: Hitboxes that hurt enemies (seed shots, moving shells).
const PROJECTILES: int = 1 << 7


## Converts a 1-based layer number (as shown in the editor) to its bit.
static func bit(layer_number: int) -> int:
	return 1 << (layer_number - 1)
