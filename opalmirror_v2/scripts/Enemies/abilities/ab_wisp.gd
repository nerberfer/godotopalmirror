extends EnemyAbility
class_name AbWisp
## What all the Unbroken Wisp's attacks share (WispBoss hands them out): never picked by weight, committed, and each goes straight on
## into the next of its chain. A counter primed on the way waits for the chain's end (MeleeCombo.keep_counter).

var _t := 0.0


func _init() -> void:
	committed = true
	needs_sight = false
	return_state = "BossHover"


func usable(_dist: float, _sees: bool) -> bool:
	return false


func boss() -> WispBoss:
	return enemy.get_node("Boss") as WispBoss


func process(delta: float):
	_t += delta
	if enemy.player_alive():
		enemy.player.melee.keep_counter()
	step(delta)


func step(_delta: float) -> void:
	pass


## This attack is over.
func done() -> void:
	enemy.calm()
	boss().next(self)


func physics_process(_delta: float):
	enemy.stop()


## It keeps facing the way it faces now, wherever you go (spent or down), until face_lock is cleared.
func stay_facing() -> void:
	var m := enemy.model
	if m == null or m._model == null:
		enemy.face_lock = enemy.direction_to_player()
		return
	var yaw: float = m._model.rotation.y + enemy.global_rotation.y + atan2(m.forward.x, m.forward.z)
	enemy.face_lock = Vector3(sin(yaw), 0.0, cos(yaw))


## Flat, from it to you.
func to_you() -> Vector3:
	var d := enemy.player.global_position - enemy.global_position
	d.y = 0.0
	return d
