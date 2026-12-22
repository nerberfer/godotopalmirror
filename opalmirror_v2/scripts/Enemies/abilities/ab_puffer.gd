extends EnemyAbility
class_name AbPuffer
## What all the Sporemother's attacks share (PufferBoss hands them out): never picked by weight, committed, and each goes straight on
## into the next of her chain. A counter primed on the way waits for the chain's end, so all its dodges make one (MeleeCombo.keep_counter).

var _t := 0.0


func _init() -> void:
	committed = true
	needs_sight = false
	return_state = "BossHover"


func usable(_dist: float, _sees: bool) -> bool:
	return false


func boss() -> PufferBoss:
	return enemy.get_node("Boss") as PufferBoss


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


## Flat, from her to you.
func to_you() -> Vector3:
	var d := enemy.player.global_position - enemy.global_position
	d.y = 0.0
	return d
