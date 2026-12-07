extends Node
class_name State
signal Transitioned(state: State, new_state_name: String)

## The Enemy this state controls (StateMachine's parent).
var enemy: Enemy:
	get:
		return get_parent().get_parent() as Enemy

func enter():
	pass

func exit():
	pass

func process(_delta: float):
	pass

func physics_process(_delta: float):
	pass
