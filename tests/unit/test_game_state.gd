extends GutTest
## GameState: coin -> life rollover, scoring, power, checkpoints, lives and the timer.
## Uses a fresh instance so the running game's autoload state is untouched.

const GameStateScript := preload("res://src/autoload/game_state.gd")

var state: GameStateScript


func before_each() -> void:
	state = GameStateScript.new()
	autofree(state)
	state.new_game()


func test_new_game_resets_run() -> void:
	state.score = 999
	state.coins = 42
	state.lives = 1
	state.set_powered(true)
	state.set_checkpoint(Vector2(10, 20))
	state.new_game()
	assert_eq(state.score, 0)
	assert_eq(state.coins, 0)
	assert_eq(state.lives, GameStateScript.START_LIVES)
	assert_false(state.is_powered())
	assert_false(state.has_checkpoint)


func test_apply_coins_pure_rollover() -> void:
	assert_eq(GameStateScript.apply_coins(0, 1, 100), Vector2i(1, 0))
	assert_eq(GameStateScript.apply_coins(99, 1, 100), Vector2i(0, 1))
	assert_eq(GameStateScript.apply_coins(99, 3, 100), Vector2i(2, 1))
	assert_eq(GameStateScript.apply_coins(50, 250, 100), Vector2i(0, 3))
	assert_eq(GameStateScript.apply_coins(5, -3, 100), Vector2i(5, 0), "negative is ignored")
	assert_eq(GameStateScript.apply_coins(5, 3, 0), Vector2i(8, 0), "per_life 0 never grants")


func test_hundredth_coin_grants_a_life() -> void:
	state.coins = 99
	watch_signals(Events)
	var gained := state.add_coins(1)
	assert_eq(gained, 1)
	assert_eq(state.coins, 0)
	assert_eq(state.lives, GameStateScript.START_LIVES + 1)
	assert_signal_emitted(Events, "extra_life_gained")
	assert_signal_emitted_with_parameters(Events, "coins_changed", [0])


func test_collect_coin_adds_coin_points_and_level_coins() -> void:
	watch_signals(Events)
	state.collect_coin(Vector2(36, 72))
	assert_eq(state.coins, 1)
	assert_eq(state.level_coins, 1)
	assert_eq(state.score, GameStateScript.POINTS_COIN)
	assert_signal_emitted_with_parameters(Events, "coin_collected", [Vector2(36, 72)])
	assert_signal_emitted_with_parameters(
		Events, "score_awarded", [GameStateScript.POINTS_COIN, Vector2(36, 72)]
	)


func test_add_score_ignores_non_positive_and_popups_need_position() -> void:
	watch_signals(Events)
	state.add_score(0)
	state.add_score(-50)
	assert_eq(state.score, 0)
	state.add_score(100)
	assert_eq(state.score, 100)
	assert_signal_emit_count(Events, "score_changed", 1)
	assert_signal_not_emitted(Events, "score_awarded", "no world position, no popup")


func test_defeat_enemy_scores_and_reports() -> void:
	watch_signals(Events)
	state.defeat_enemy(&"bumbler", Vector2.ZERO, GameStateScript.POINTS_STOMP)
	assert_eq(state.score, GameStateScript.POINTS_STOMP)
	assert_signal_emitted_with_parameters(
		Events, "enemy_defeated", [&"bumbler", Vector2.ZERO, GameStateScript.POINTS_STOMP]
	)


func test_lives_are_capped() -> void:
	state.lives = GameStateScript.MAX_LIVES
	watch_signals(Events)
	state.add_life()
	assert_eq(state.lives, GameStateScript.MAX_LIVES)
	assert_signal_not_emitted(Events, "extra_life_gained")


func test_power_change_emits_only_on_change() -> void:
	watch_signals(Events)
	state.set_powered(true)
	state.set_powered(true)
	assert_true(state.is_powered())
	assert_signal_emit_count(Events, "player_powered_changed", 1)


func test_checkpoint_set_and_select_level_resets_it() -> void:
	watch_signals(Events)
	state.set_checkpoint(Vector2(180, 198))
	state.set_checkpoint(Vector2(180, 198))
	assert_true(state.has_checkpoint)
	assert_eq(state.checkpoint_position, Vector2(180, 198))
	assert_signal_emit_count(Events, "checkpoint_reached", 1, "same checkpoint only once")
	state.select_level(&"level_02")
	assert_false(state.has_checkpoint)
	assert_eq(state.checkpoint_position, Vector2.ZERO)
	assert_eq(state.current_level_id, &"level_02")


func test_start_attempt_keeps_checkpoint() -> void:
	state.set_checkpoint(Vector2(90, 90))
	state.start_attempt(120.0)
	assert_true(state.has_checkpoint, "respawning keeps the checkpoint")
	assert_eq(state.level_coins, 0)
	assert_true(state.timer_running)


func test_life_loss_drops_power_and_ends_game_at_zero() -> void:
	state.set_powered(true)
	assert_false(state.apply_life_loss(false))
	assert_eq(state.lives, GameStateScript.START_LIVES - 1)
	assert_false(state.is_powered())
	state.lives = 1
	watch_signals(Events)
	assert_true(state.apply_life_loss(false))
	assert_eq(state.lives, 0)
	assert_signal_emitted(Events, "game_over")


func test_infinite_lives_assist_keeps_lives() -> void:
	assert_false(state.apply_life_loss(true))
	assert_eq(state.lives, GameStateScript.START_LIVES)


func test_timer_counts_down_warns_once_and_reports_time_up_once() -> void:
	state.start_attempt(61.0)
	watch_signals(Events)
	assert_false(state.tick_timer(0.5))
	assert_false(state.tick_timer(0.6))
	assert_signal_emit_count(Events, "time_running_out", 1)
	assert_false(state.tick_timer(30.0))
	assert_signal_emit_count(Events, "time_running_out", 1)
	assert_true(state.tick_timer(100.0), "time-up is reported on the frame it happens")
	assert_false(state.tick_timer(1.0), "and only once")
	assert_eq(state.time_left, 0.0)


func test_time_bonus() -> void:
	assert_eq(GameStateScript.compute_time_bonus(12.2), 13 * GameStateScript.TIME_BONUS_PER_SECOND)
	assert_eq(GameStateScript.compute_time_bonus(-5.0), 0)


func test_complete_level_builds_result_without_persisting() -> void:
	state.select_level(&"level_01")
	state.start_attempt(100.0)
	state.collect_coin(Vector2.ZERO)
	state.tick_timer(40.0)
	var before := state.score
	var result := state.complete_level(false)
	assert_eq(result.level_id, &"level_01")
	assert_eq(result.next_level_id, &"level_02")
	assert_eq(result.coins, 1)
	assert_almost_eq(result.time_taken, 40.0, 0.001)
	assert_eq(result.time_bonus, 60 * GameStateScript.TIME_BONUS_PER_SECOND)
	assert_eq(state.score, before + result.time_bonus)
	assert_eq(result.total_score, state.score)
	assert_false(state.timer_running)
	assert_eq(state.last_result, result)
