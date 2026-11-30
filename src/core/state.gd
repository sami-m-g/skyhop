class_name State
extends Node
## Base class for one state of a StateMachine. The node name is the state name
## (e.g. a node called "Idle" is the state &"Idle").
##
## Override the virtual methods. Request a change with request_transition(&"Run")
## (or machine.transition_to(&"Run")). Cast `actor` to your concrete type, e.g.
##   var player: Player:
##       get: return actor as Player

## Emitted to ask the owning StateMachine to switch states.
signal transition_requested(to_state: StringName, msg: Dictionary)

## The owning machine (set when the state is registered).
var machine: StateMachine
## The node this state controls (the machine's actor, by default its parent).
var actor: Node


## Called when the state becomes active. msg carries optional data from the previous state.
func enter(_msg: Dictionary) -> void:
	pass


## Called right before the state stops being active.
func exit() -> void:
	pass


## Called from the machine's _process while active.
func update(_delta: float) -> void:
	pass


## Called from the machine's _physics_process while active.
func physics_update(_delta: float) -> void:
	pass


## Called from the machine's _unhandled_input while active.
func handle_input(_event: InputEvent) -> void:
	pass


func request_transition(to_state: StringName, msg: Dictionary = {}) -> void:
	transition_requested.emit(to_state, msg)


func is_active() -> bool:
	return machine != null and machine.current_state == self
