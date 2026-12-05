extends State
class_name EnemyChase
## Follow the navmesh toward the player and pick an attack when one fits.

## How close to get before standing still (metres). Melee enemies want to be close.
@export var stop_distance: float = 1.6

var _repath := 0.0
var _dir := Vector3.ZERO

func enter():
	enemy.play_anim("walk", 1.0)
	_repath = 0.0

func process(delta: float):
	if not enemy.player_alive():
		emit_signal("Transitioned", self, "EnemyWander")
		return
	if enemy.distance_to_player() > enemy.chase_distance * 1.6:
		emit_signal("Transitioned", self, "EnemyWander")
		return
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.2
		_dir = enemy.path_direction_to_player()
		var ability := enemy.pick_ability()
		if ability != "":
			emit_signal("Transitioned", self, ability)

func physics_process(_delta: float):
	if enemy.distance_to_player() < stop_distance:
		enemy.stop()
	else:
		enemy.move(_dir, enemy.run_speed)
