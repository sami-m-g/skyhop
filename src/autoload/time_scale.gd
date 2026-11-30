extends Node
## Owns Engine.time_scale (autoload "TimeScale"). Combines the accessibility game speed
## (Settings.game_speed) with brief hit-stop freezes requested via
## Events.hit_stop_requested. Nothing else should write Engine.time_scale.

## Time scale used during a hit-stop (not 0, so tweens/physics keep a pulse).
const HIT_STOP_SCALE: float = 0.05
const MAX_HIT_STOP: float = 0.25

var _hit_stop_left: float = 0.0
var _last_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()
	Events.hit_stop_requested.connect(hit_stop)
	Events.settings_changed.connect(_on_settings_changed)
	refresh()


func _process(_delta: float) -> void:
	# Measure real time: delta is scaled by Engine.time_scale.
	var now := Time.get_ticks_usec()
	var real_delta := float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	if _hit_stop_left > 0.0:
		_hit_stop_left = maxf(0.0, _hit_stop_left - real_delta)
		if _hit_stop_left == 0.0:
			refresh()


## Freezes gameplay for duration real seconds (clamped to MAX_HIT_STOP).
func hit_stop(duration: float) -> void:
	if duration <= 0.0:
		return
	_hit_stop_left = maxf(_hit_stop_left, minf(duration, MAX_HIT_STOP))
	refresh()


func is_hit_stopped() -> bool:
	return _hit_stop_left > 0.0


## Recomputes Engine.time_scale from the game speed and hit-stop state.
func refresh() -> void:
	var scale := Settings.game_speed
	if _hit_stop_left > 0.0:
		scale *= HIT_STOP_SCALE
	Engine.time_scale = scale


func _on_settings_changed(key: StringName) -> void:
	if key == &"game_speed" or key == Settings.KEY_ALL:
		refresh()
