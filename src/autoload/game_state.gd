extends Node
## Run-wide game state (autoload "GameState"): score, coins, lives, power, current level,
## checkpoint and the level timer. Actors report gameplay facts through these methods;
## GameState updates its fields and emits the matching Events signals.
## All logic is plain methods on fields, so tests can instantiate this script with
## preload("res://src/autoload/game_state.gd").new() and call them without a scene tree.

const START_LIVES: int = 3
const MAX_LIVES: int = 99
const COINS_PER_LIFE: int = 100

const POINTS_COIN: int = 50
const POINTS_STOMP: int = 100
const POINTS_SHELL_KICK: int = 200
const POINTS_PROJECTILE_KILL: int = 200
const POINTS_BRICK: int = 50
const POINTS_POWER_SEED: int = 1000
const TIME_BONUS_PER_SECOND: int = 10
const TIME_WARNING_SECONDS: int = 60

var score: int = 0
var coins: int = 0
var lives: int = START_LIVES
var powered: bool = false

var current_level_id: StringName = &""
var has_checkpoint: bool = false
var checkpoint_position: Vector2 = Vector2.ZERO

## Coins collected during the current attempt.
var level_coins: int = 0
var time_left: float = 0.0
var time_elapsed: float = 0.0
var timer_running: bool = false

## Result of the most recent complete_level(), for the results screen.
var last_result: LevelResult

var _last_whole_second: int = -1
var _warned_time: bool = false


## Starts a fresh run (title "Play", "Retry" after game over).
func new_game() -> void:
	score = 0
	coins = 0
	lives = START_LIVES
	set_powered(false)
	clear_checkpoint()
	level_coins = 0
	last_result = null
	Events.score_changed.emit(score)
	Events.coins_changed.emit(coins)
	Events.lives_changed.emit(lives)


## Chooses the level to play next and clears its checkpoint. Call before changing to
## ScenePaths.LEVEL. Re-selecting the current level keeps nothing from the old attempt.
func select_level(level_id: StringName) -> void:
	current_level_id = level_id
	clear_checkpoint()
	level_coins = 0


## Called by the Level in _ready on every load (including respawns after death).
## Resets the timer and per-attempt coin count. Keeps the checkpoint.
func start_attempt(time_limit: float) -> void:
	level_coins = 0
	time_left = maxf(0.0, time_limit)
	time_elapsed = 0.0
	timer_running = true
	_warned_time = false
	_last_whole_second = ceili(time_left)
	Events.level_started.emit(current_level_id)
	Events.timer_changed.emit(_last_whole_second)


## Advances the level timer. Returns true only on the frame the time runs out.
func tick_timer(delta: float) -> bool:
	if not timer_running:
		return false
	time_elapsed += delta
	time_left = maxf(0.0, time_left - delta)
	var whole := ceili(time_left)
	if whole != _last_whole_second:
		_last_whole_second = whole
		Events.timer_changed.emit(whole)
	if not _warned_time and time_left <= TIME_WARNING_SECONDS and time_left > 0.0:
		_warned_time = true
		Events.time_running_out.emit()
	if time_left <= 0.0:
		timer_running = false
		return true
	return false


func stop_timer() -> void:
	timer_running = false


## One Sun Coin picked up (coins, loot blocks). Adds points and may grant lives.
func collect_coin(world_position: Vector2) -> void:
	add_coins(1)
	add_score(POINTS_COIN, world_position)
	Events.coin_collected.emit(world_position)


## Adds coins; every COINS_PER_LIFE coins grants a life. Returns lives gained.
func add_coins(amount: int) -> int:
	if amount <= 0:
		return 0
	var result := apply_coins(coins, amount, COINS_PER_LIFE)
	coins = result.x
	level_coins += amount
	Events.coins_changed.emit(coins)
	for _i: int in result.y:
		add_life()
	return result.y


## Adds points. world_position (if finite) is used for score popups.
func add_score(points: int, world_position: Vector2 = Vector2.INF) -> void:
	if points <= 0:
		return
	score += points
	Events.score_changed.emit(score)
	if world_position.is_finite():
		Events.score_awarded.emit(points, world_position)


func add_life(amount: int = 1) -> void:
	var before := lives
	lives = mini(MAX_LIVES, lives + amount)
	if lives != before:
		Events.lives_changed.emit(lives)
		Events.extra_life_gained.emit()


## Called by enemies when they are defeated (stomp, projectile, shell).
func defeat_enemy(enemy_kind: StringName, world_position: Vector2, points: int) -> void:
	add_score(points, world_position)
	Events.enemy_defeated.emit(enemy_kind, world_position, points)


func is_powered() -> bool:
	return powered


## Sets the power state. Emits player_powered_changed only when it changes.
func set_powered(value: bool) -> void:
	if powered == value:
		return
	powered = value
	Events.player_powered_changed.emit(powered)


## Called by a checkpoint prop. Emits checkpoint_reached only for a new position.
func set_checkpoint(world_position: Vector2) -> void:
	if has_checkpoint and checkpoint_position.is_equal_approx(world_position):
		return
	has_checkpoint = true
	checkpoint_position = world_position
	Events.checkpoint_reached.emit(world_position)


func clear_checkpoint() -> void:
	has_checkpoint = false
	checkpoint_position = Vector2.ZERO


## Called by the Level after the player's death. Removes a life (unless the
## "infinite lives" assist is on) and drops power. Returns true if the game is over.
func lose_life() -> bool:
	return apply_life_loss(Settings.infinite_lives)


## Testable core of lose_life().
func apply_life_loss(infinite_lives: bool) -> bool:
	stop_timer()
	set_powered(false)
	if not infinite_lives:
		lives = maxi(0, lives - 1)
		Events.lives_changed.emit(lives)
	if lives <= 0:
		Events.game_over.emit()
		return true
	return false


## Called once by the goal flag. Stops the timer, adds the time bonus, records the result
## in SaveService (unless persist is false) and emits Events.level_completed.
func complete_level(persist: bool = true) -> LevelResult:
	stop_timer()
	var result := LevelResult.new()
	result.level_id = current_level_id
	result.next_level_id = LevelCatalog.next_level_id(current_level_id)
	result.time_taken = time_elapsed
	result.time_left = time_left
	result.coins = level_coins
	result.time_bonus = compute_time_bonus(time_left)
	add_score(result.time_bonus)
	result.total_score = score
	var previous_best := SaveService.get_best_time(current_level_id)
	result.is_new_best = previous_best < 0.0 or time_elapsed < previous_best
	result.best_time = time_elapsed if result.is_new_best else previous_best
	if persist:
		SaveService.record_level_result(current_level_id, time_elapsed, level_coins)
	clear_checkpoint()
	last_result = result
	Events.level_completed.emit(result)
	return result


## Pure: bonus points for the seconds remaining.
static func compute_time_bonus(seconds_left: float) -> int:
	return maxi(0, ceili(seconds_left)) * TIME_BONUS_PER_SECOND


## Pure: returns Vector2i(new_coin_count, lives_gained).
static func apply_coins(current: int, amount: int, per_life: int) -> Vector2i:
	var total := current + maxi(0, amount)
	if per_life <= 0:
		return Vector2i(total, 0)
	@warning_ignore("integer_division")
	var gained := total / per_life
	return Vector2i(total % per_life, gained)
