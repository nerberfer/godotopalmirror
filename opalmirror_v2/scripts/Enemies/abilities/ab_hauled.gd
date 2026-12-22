extends EnemyAbility
class_name AbHauled
## ELDER BURROWER - a counter struck home (every blow hurts it; a counter also does this): it is wrenched a notch out of the sand, whips over and sinks back
## (BurrowerBoss). Never picked; it does nothing here but reel.
const TIME := 0.8

var _t := 0.0


func usable(_dist: float, _sees: bool) -> bool:
	return false


func enter():
	_t = 0.0
	enemy.stop()
	enemy.play_anim("hauled", 1.0, true)


func process(delta: float):
	_t += delta
	if _t >= TIME:
		finish()


func physics_process(_delta: float):
	enemy.stop()
