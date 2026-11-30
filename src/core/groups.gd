class_name Groups
extends RefCounted
## Scene-tree group names. Use these constants with add_to_group / is_in_group.

## The Player (exactly one per level).
const PLAYER: StringName = &"player"
## All enemies (Bumbler, Shellback). Members implement the Enemy API in docs/CONTRACTS.md.
const ENEMIES: StringName = &"enemies"
## Collectible pickups (coins, power seeds).
const PICKUPS: StringName = &"pickups"
## Bodies that react to being hit from below. Members implement bump(by_player: Node2D).
const BUMPABLE: StringName = &"bumpable"
## Static hazards (spikes).
const HAZARDS: StringName = &"hazards"
## Player seed shots and kicked shells.
const PROJECTILES: StringName = &"projectiles"
## A resting shell the player can kick. Members implement kick(direction: float).
const KICKABLE: StringName = &"kickable"
## Every StateMachine adds itself; read by the DebugOverlay autoload.
const STATE_MACHINES: StringName = &"state_machines"
## The running Level root node.
const LEVEL: StringName = &"level"
## The active GameCamera.
const CAMERA: StringName = &"camera"
