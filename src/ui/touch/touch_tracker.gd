class_name TouchTracker
extends RefCounted
## Pure multitouch bookkeeping for the on-screen controls (no nodes, no Input calls).
## Each finger is tracked by its touch index, so several buttons can be held at once
## (right + run + jump). Every operation returns a Delta with the actions that became held
## or released; TouchControls turns those into Input.action_press / action_release.
##
## Rules:
## - A finger goes down on the button whose hit area contains it (nearest centre wins where
##   hit areas overlap). A finger that lands on no button is ignored.
## - Dragging onto another button switches to it (slide from left to right, or roll the
##   thumb from run to jump). Dragging onto empty space keeps the button held, so a thumb
##   that drifts never drops a held jump or run.
## - An action stays held while any finger holds one of its buttons.


## Actions that changed state in one operation.
class Delta:
	extends RefCounted
	var pressed: Array[StringName] = []
	var released: Array[StringName] = []

	func is_empty() -> bool:
		return pressed.is_empty() and released.is_empty()


## Button id -> action.
var _actions: Dictionary[StringName, StringName] = {}
## Button id -> hit rectangle (viewport units).
var _hits: Dictionary[StringName, Rect2] = {}
## Touch index -> button id.
var _fingers: Dictionary[int, StringName] = {}


## Adds or replaces a button. hit is in the same units as the touch positions.
func set_button(id: StringName, action: StringName, hit: Rect2) -> void:
	_actions[id] = action
	_hits[id] = hit


## Updates only the hit area of an existing button (layout changes keep held fingers).
func set_hit(id: StringName, hit: Rect2) -> void:
	if _actions.has(id):
		_hits[id] = hit


func get_hit(id: StringName) -> Rect2:
	return _hits.get(id, Rect2())


func get_button_ids() -> Array[StringName]:
	return _actions.keys()


## The button under pos, or &"" if none. Overlapping hit areas go to the nearest centre.
func button_at(pos: Vector2) -> StringName:
	var best: StringName = &""
	var best_distance := INF
	for id: StringName in _hits:
		var hit := _hits[id]
		if not hit.has_point(pos):
			continue
		var distance := hit.get_center().distance_squared_to(pos)
		if distance < best_distance:
			best_distance = distance
			best = id
	return best


## A finger touched down at pos.
func press(index: int, pos: Vector2) -> Delta:
	var before := held_actions()
	var id := button_at(pos)
	if id == &"":
		_fingers.erase(index)
	else:
		_fingers[index] = id
	return _diff(before)


## A finger moved to pos.
func move(index: int, pos: Vector2) -> Delta:
	if not _fingers.has(index):
		return Delta.new()
	var id := button_at(pos)
	if id == &"" or id == _fingers[index]:
		return Delta.new()
	var before := held_actions()
	_fingers[index] = id
	return _diff(before)


## A finger lifted (or was cancelled).
func release(index: int) -> Delta:
	if not _fingers.has(index):
		return Delta.new()
	var before := held_actions()
	_fingers.erase(index)
	return _diff(before)


## Lifts every finger (pause, focus loss, hiding the controls).
func release_all() -> Delta:
	var before := held_actions()
	_fingers.clear()
	return _diff(before)


func is_button_held(id: StringName) -> bool:
	return id in _fingers.values()


func is_action_held(action: StringName) -> bool:
	return action in held_actions()


func finger_count() -> int:
	return _fingers.size()


## Held actions, each listed once, in button order.
func held_actions() -> Array[StringName]:
	var held: Array[StringName] = []
	for id: StringName in _actions:
		var action := _actions[id]
		if is_button_held(id) and not action in held:
			held.append(action)
	return held


func _diff(before: Array[StringName]) -> Delta:
	var after := held_actions()
	var delta := Delta.new()
	for action: StringName in after:
		if not action in before:
			delta.pressed.append(action)
	for action: StringName in before:
		if not action in after:
			delta.released.append(action)
	return delta
