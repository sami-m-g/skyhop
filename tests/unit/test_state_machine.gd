extends GutTest
## StateMachine: registration, start, transitions, re-entry and forwarding.

# GUT asserts take untyped (Variant) arguments, and Godot 4.7 reports passing any
# Variant value (dictionary lookups, JSON data) as unsafe_call_argument.
@warning_ignore_start("unsafe_call_argument")

var fsm: StateMachine
var idle: StubState
var run: StubState
var jump: StubState


func before_each() -> void:
	fsm = StateMachine.new()
	fsm.name = "StateMachine"
	fsm.auto_process = false
	add_child_autofree(fsm)
	idle = fsm.add_state(StubState.new("Idle")) as StubState
	run = fsm.add_state(StubState.new("Run")) as StubState
	jump = fsm.add_state(StubState.new("Jump")) as StubState


func test_registers_states_by_node_name() -> void:
	assert_true(fsm.has_state(&"Idle"))
	assert_true(fsm.has_state(&"Run"))
	assert_false(fsm.has_state(&"Swim"))
	assert_eq(fsm.get_state(&"Jump"), jump)
	assert_eq(fsm.get_state_names().size(), 3)
	assert_eq(idle.machine, fsm)


func test_actor_defaults_to_parent() -> void:
	assert_eq(fsm.actor, self)
	assert_eq(idle.actor, self)


func test_joins_state_machines_group() -> void:
	assert_true(fsm.is_in_group(Groups.STATE_MACHINES))


func test_start_enters_without_exit() -> void:
	fsm.start(&"Idle", {"why": "spawn"})
	assert_eq(fsm.current_state, idle)
	assert_eq(fsm.current_state_name, &"Idle")
	assert_eq(idle.entered, 1)
	assert_eq(idle.exited, 0)
	assert_eq(idle.last_msg.get("why"), "spawn")
	assert_true(idle.is_active())


func test_transition_exits_old_and_enters_new() -> void:
	fsm.start(&"Idle")
	watch_signals(fsm)
	assert_true(fsm.transition_to(&"Run", {"speed": 3}))
	assert_eq(idle.exited, 1)
	assert_eq(run.entered, 1)
	assert_eq(run.last_msg.get("speed"), 3)
	assert_eq(fsm.previous_state_name, &"Idle")
	assert_false(idle.is_active())
	assert_signal_emitted_with_parameters(fsm, "state_changed", [&"Idle", &"Run"])


func test_transition_to_same_state_reenters() -> void:
	fsm.start(&"Idle")
	fsm.transition_to(&"Idle")
	assert_eq(idle.entered, 2)
	assert_eq(idle.exited, 1)


func test_unknown_state_is_rejected_and_keeps_current() -> void:
	fsm.start(&"Idle")
	assert_false(fsm.transition_to(&"Swim"))
	assert_eq(fsm.current_state, idle)


func test_request_transition_from_active_state() -> void:
	fsm.start(&"Idle")
	idle.request_transition(&"Jump", {"buffered": true})
	assert_eq(fsm.current_state, jump)
	assert_eq(jump.last_msg.get("buffered"), true)


func test_request_transition_from_inactive_state_is_ignored() -> void:
	fsm.start(&"Idle")
	run.request_transition(&"Jump")
	assert_eq(fsm.current_state, idle)
	assert_eq(jump.entered, 0)


func test_ticks_and_input_reach_only_the_active_state() -> void:
	fsm.start(&"Run")
	fsm.physics_tick(1.0 / 60.0)
	fsm.tick(1.0 / 60.0)
	fsm.forward_input(InputEventKey.new())
	assert_eq(run.physics_ticks, 1)
	assert_eq(run.updates, 1)
	assert_eq(run.inputs, 1)
	assert_eq(idle.physics_ticks, 0)


func test_ticks_before_start_are_safe() -> void:
	fsm.physics_tick(0.016)
	fsm.tick(0.016)
	assert_eq(fsm.current_state_name, &"")


class StubState:
	extends State

	var entered: int = 0
	var exited: int = 0
	var physics_ticks: int = 0
	var updates: int = 0
	var inputs: int = 0
	var last_msg: Dictionary = {}

	func _init(state_name: String) -> void:
		name = state_name

	func enter(msg: Dictionary) -> void:
		entered += 1
		last_msg = msg

	func exit() -> void:
		exited += 1

	func update(_delta: float) -> void:
		updates += 1

	func physics_update(_delta: float) -> void:
		physics_ticks += 1

	func handle_input(_event: InputEvent) -> void:
		inputs += 1
