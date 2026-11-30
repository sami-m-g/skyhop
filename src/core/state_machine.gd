class_name StateMachine
extends Node
## Generic node-based finite state machine.
##
## Usage (scene or code):
##   var fsm := StateMachine.new()
##   fsm.name = "StateMachine"
##   add_child(fsm)                 # actor defaults to the parent
##   fsm.add_state(IdleState.new())  # node name must be set, e.g. "Idle"
##   fsm.start(&"Idle")
## If State nodes are children in a .tscn and initial_state is set, it starts in _ready.

signal state_changed(from_state: StringName, to_state: StringName)

## Started automatically in _ready if set.
@export var initial_state: State
## The node the states control. Defaults to the parent.
@export var actor: Node
## When false, nothing runs automatically; call physics_tick/tick/forward_input yourself.
@export var auto_process: bool = true

var current_state: State
var previous_state_name: StringName = &""
## Name of the active state, or &"" before start(). Shown by the DebugOverlay.
var current_state_name: StringName:
	get:
		if current_state == null:
			return &""
		return current_state.name

var _states: Dictionary[StringName, State] = {}


func _ready() -> void:
	add_to_group(Groups.STATE_MACHINES)
	if actor == null:
		actor = get_parent()
	for child: Node in get_children():
		if child is State:
			_register(child as State)
	if initial_state != null and current_state == null:
		start(initial_state.name)


## Registers a state (adding it as a child if it has no parent). Returns it for chaining.
func add_state(state: State) -> State:
	if state.get_parent() == null:
		add_child(state)
	_register(state)
	return state


func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


func get_state(state_name: StringName) -> State:
	return _states.get(state_name, null)


func get_state_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for key: StringName in _states.keys():
		names.append(key)
	return names


## Enters the given state without calling exit() on any previous state.
func start(state_name: StringName, msg: Dictionary = {}) -> void:
	current_state = null
	transition_to(state_name, msg)


## Exits the current state and enters state_name. Returns false if it is unknown.
## Transitioning to the current state re-enters it (exit + enter).
func transition_to(state_name: StringName, msg: Dictionary = {}) -> bool:
	var next: State = _states.get(state_name, null)
	if next == null:
		push_warning("StateMachine: unknown state '%s' on %s" % [state_name, _actor_name()])
		return false
	var from_name := current_state_name
	if current_state != null:
		current_state.exit()
		previous_state_name = from_name
	current_state = next
	next.enter(msg)
	state_changed.emit(from_name, state_name)
	return true


func tick(delta: float) -> void:
	if current_state != null:
		current_state.update(delta)


func physics_tick(delta: float) -> void:
	if current_state != null:
		current_state.physics_update(delta)


func forward_input(event: InputEvent) -> void:
	if current_state != null:
		current_state.handle_input(event)


func _process(delta: float) -> void:
	if auto_process:
		tick(delta)


func _physics_process(delta: float) -> void:
	if auto_process:
		physics_tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if auto_process:
		forward_input(event)


func _register(state: State) -> void:
	if _states.get(state.name, null) == state:
		return
	state.machine = self
	if state.actor == null:
		state.actor = actor if actor != null else get_parent()
	_states[state.name] = state
	state.transition_requested.connect(_on_transition_requested.bind(state))


func _on_transition_requested(to_state: StringName, msg: Dictionary, sender: State) -> void:
	if sender != current_state:
		return
	transition_to(to_state, msg)


func _actor_name() -> String:
	if actor == null:
		return String(name)
	return String(actor.name)
