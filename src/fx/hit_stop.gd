class_name HitStop
extends RefCounted
## Hit-stop ("freeze frame") helpers.
## The TimeScale autoload is the ONLY writer of Engine.time_scale (docs/CONTRACTS.md): it
## listens for Events.hit_stop_requested, drops the time scale briefly, then restores
## Settings.game_speed. This class only offers a typed, intention-revealing way to ask.

## Recommended durations (seconds of real time).
const STOMP: float = 0.06
const PLAYER_HIT: float = 0.1
const HEAVY: float = 0.15


## Requests a freeze of duration real seconds (TimeScale caps it at 0.25 s).
static func request(duration: float) -> void:
	if duration > 0.0:
		Events.hit_stop_requested.emit(duration)


## Convenience: freeze for a number of 60 Hz frames.
static func request_frames(frames: int) -> void:
	request(float(frames) / 60.0)


## Requests both a hit-stop and camera shake (trauma 0..1).
static func impact(duration: float, trauma: float) -> void:
	request(duration)
	if trauma > 0.0:
		Events.screenshake_requested.emit(trauma)
