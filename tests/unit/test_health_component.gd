extends GutTest
## HealthComponent: damage, invincibility frames, healing and the death signal.

var health: HealthComponent


func before_each() -> void:
	health = HealthComponent.new()
	health.max_health = 3
	health.invincibility_time = 1.0
	# Not added to the tree: tick() is driven manually for deterministic timing.
	autofree(health)
	watch_signals(health)


func test_setting_max_health_refills() -> void:
	assert_eq(health.current_health, 3)
	health.max_health = 5
	assert_eq(health.current_health, 5)
	health.max_health = 0
	assert_eq(health.max_health, 1, "max health is at least 1")


func test_damage_reduces_health_and_starts_iframes() -> void:
	assert_true(health.take_damage(1))
	assert_eq(health.current_health, 2)
	assert_true(health.is_invincible())
	assert_signal_emitted_with_parameters(health, "damaged", [1, 2])
	assert_signal_emitted_with_parameters(health, "invincibility_started", [1.0])


func test_iframes_block_damage_until_they_expire() -> void:
	health.take_damage(1)
	assert_false(health.take_damage(1), "hit during i-frames is ignored")
	assert_eq(health.current_health, 2)
	health.tick(0.6)
	assert_true(health.is_invincible())
	assert_signal_not_emitted(health, "invincibility_ended")
	health.tick(0.6)
	assert_false(health.is_invincible())
	assert_signal_emit_count(health, "invincibility_ended", 1)
	assert_true(health.take_damage(1))
	assert_eq(health.current_health, 1)


func test_lethal_damage_emits_died_once_without_iframes() -> void:
	health.invincibility_time = 0.0
	health.take_damage(5)
	assert_eq(health.current_health, 0)
	assert_true(health.is_dead())
	assert_false(health.is_invincible())
	assert_signal_emit_count(health, "died", 1)
	assert_false(health.take_damage(1), "the dead take no damage")
	health.kill()
	assert_signal_emit_count(health, "died", 1)


func test_kill_ignores_invincibility() -> void:
	health.start_invincibility(5.0)
	health.kill()
	assert_true(health.is_dead())
	assert_signal_emitted(health, "died")


func test_zero_or_negative_damage_is_ignored() -> void:
	assert_false(health.take_damage(0))
	assert_false(health.take_damage(-2))
	assert_eq(health.current_health, 3)
	assert_signal_not_emitted(health, "damaged")


func test_heal_caps_at_max_and_reports_amount() -> void:
	health.take_damage(2)
	assert_eq(health.heal(5), 2)
	assert_eq(health.current_health, 3)
	assert_signal_emitted_with_parameters(health, "healed", [2, 3])
	assert_eq(health.heal(1), 0, "already full")


func test_reset_restores_health_and_clears_iframes() -> void:
	health.take_damage(1)
	health.reset()
	assert_eq(health.current_health, 3)
	assert_false(health.is_invincible())


func test_ticks_in_tree_via_physics_process() -> void:
	var live := HealthComponent.new()
	live.invincibility_time = 0.05
	live.max_health = 2
	add_child_autofree(live)
	live.take_damage(1)
	assert_true(live.is_invincible())
	await wait_physics_frames(10)
	assert_false(live.is_invincible())
