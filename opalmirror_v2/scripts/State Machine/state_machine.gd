extends Node
class_name StateMachine

@export var InitialState: State

var current_state: State = null

var states: Dictionary = {}

func _ready() -> void:
	for child in get_children():
		if child is State:
			states[child.name.to_lower()] = child
			child.Transitioned.connect(on_child_transitioned)

	if InitialState:
		current_state = InitialState
		# wait one frame so the owner (and the player) are fully ready
		await get_tree().process_frame
		if current_state == InitialState:
			InitialState.enter()

func _process(delta: float) -> void:
	if current_state and not _stunned():
		current_state.process(delta)

func _physics_process(delta: float) -> void:
	if current_state and not _stunned():
		current_state.physics_process(delta)

## A stunned owner doesn't think: no chasing, no wind-ups, no attacks.
func _stunned() -> bool:
	var o := get_parent()
	return o != null and o.has_method("is_stunned") and o.is_stunned()

## Switch state directly by node name (case-insensitive).
func transition_to(new_state_name: String) -> void:
	var new_state: State = states.get(new_state_name.to_lower())
	if new_state == null:
		push_warning("StateMachine: no state named '%s'" % new_state_name)
		return
	if current_state:
		current_state.exit()
	current_state = new_state
	new_state.enter()

func on_child_transitioned(state, new_state_name):
	if state != current_state:
		return
	transition_to(new_state_name)
