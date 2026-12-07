extends State
class_name EnemyKite
## Ranged enemies: hold a comfortable distance, strafe, and attack when one fits.

@export var min_range: float = 4.0
@export var max_range: float = 8.0

var _repath := 0.0
var _dir := Vector3.ZERO
var _strafe_sign := 1.0
var _strafe_t := 0.0

func enter():
	enemy.play_anim("float", 1.0)

func process(delta: float):
	if not enemy.player_alive():
		emit_signal("Transitioned", self, "EnemyWander")
		return
	var dist := enemy.distance_to_player()
	if dist > enemy.chase_distance * 1.6:
		emit_signal("Transitioned", self, "EnemyWander")
		return

	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.0, 2.5)
		_strafe_sign = -_strafe_sign

	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.25
		var to_player := enemy.direction_to_player()
		if dist > max_range:
			_dir = enemy.path_direction_to_player()
		elif dist < min_range:
			_dir = -to_player
		else:
			_dir = to_player.cross(Vector3.UP) * _strafe_sign
		var ability := enemy.pick_ability()
		if ability != "":
			emit_signal("Transitioned", self, ability)

func physics_process(_delta: float):
	enemy.move(_dir, enemy.run_speed)
	if enemy.is_on_wall():
		_strafe_sign = -_strafe_sign
