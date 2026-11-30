class_name HealthComponent
extends Node
## Hit points with post-hit invincibility. Pure logic: tests can call take_damage()/tick()
## without a scene tree. In the tree, _physics_process calls tick() automatically.

signal damaged(amount: int, remaining: int)
signal healed(amount: int, current: int)
signal died
signal invincibility_started(duration: float)
signal invincibility_ended

## Assigning max_health also refills current_health.
@export_range(1, 99) var max_health: int = 1:
	set(value):
		max_health = maxi(1, value)
		current_health = max_health
## Seconds of invincibility granted after a non-lethal hit (0 disables).
@export_range(0.0, 5.0, 0.05) var invincibility_time: float = 1.0

var current_health: int = 1
var invincible_time_left: float = 0.0


func _physics_process(delta: float) -> void:
	tick(delta)


## Applies damage unless dead or invincible. Returns true if damage was applied.
func take_damage(amount: int = 1) -> bool:
	if amount <= 0 or is_dead() or is_invincible():
		return false
	current_health = maxi(0, current_health - amount)
	damaged.emit(amount, current_health)
	if current_health == 0:
		invincible_time_left = 0.0
		died.emit()
	elif invincibility_time > 0.0:
		start_invincibility(invincibility_time)
	return true


## Restores health up to max. Returns the amount actually healed.
func heal(amount: int) -> int:
	if amount <= 0 or is_dead():
		return 0
	var before := current_health
	current_health = mini(max_health, current_health + amount)
	var gained := current_health - before
	if gained > 0:
		healed.emit(gained, current_health)
	return gained


## Instantly kills, ignoring invincibility (pits, time up).
func kill() -> void:
	if is_dead():
		return
	current_health = 0
	invincible_time_left = 0.0
	died.emit()


func start_invincibility(duration: float) -> void:
	if duration <= 0.0:
		return
	invincible_time_left = maxf(invincible_time_left, duration)
	invincibility_started.emit(duration)


## Advances the invincibility timer.
func tick(delta: float) -> void:
	if invincible_time_left <= 0.0:
		return
	invincible_time_left = maxf(0.0, invincible_time_left - delta)
	if invincible_time_left == 0.0:
		invincibility_ended.emit()


func reset() -> void:
	current_health = max_health
	invincible_time_left = 0.0


func is_dead() -> bool:
	return current_health <= 0


func is_invincible() -> bool:
	return invincible_time_left > 0.0
