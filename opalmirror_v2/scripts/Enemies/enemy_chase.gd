extends State
class_name EnemyChase
## Follow the navmesh toward the player and pick an attack when one fits.

## How close to get before standing still (metres). Melee enemies want to be close.
@export var stop_distance: float = 1.6
## Hold this distance band instead of closing in (0 = off): come in past keep_max, back off inside
## keep_min, strafe between. Melee attacks still fire if you rush it (Toad Leaper: tongue range).
@export var keep_min: float = 0.0
@export var keep_max: float = 0.0

var _repath := 0.0
var _dir := Vector3.ZERO
var _strafe := 1.0
var _strafe_t := 0.0
var _hold := false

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
		_hold = false
		if keep_max > 0.0:
			var dist := enemy.distance_to_player()
			var to := enemy.direction_to_player()
			_strafe_t -= 0.2
			if _strafe_t <= 0.0:
				_strafe_t = randf_range(1.2, 2.5)
				_strafe = -_strafe
			if dist < keep_min:
				_dir = -to
				_hold = true
			elif dist <= keep_max:
				_dir = to.cross(Vector3.UP) * _strafe
				_hold = true
		var ability := enemy.pick_ability()
		if ability != "":
			emit_signal("Transitioned", self, ability)

func physics_process(_delta: float):
	if _hold:
		enemy.move(_dir, enemy.walk_speed)
		if enemy.is_on_wall():
			_strafe = -_strafe
	elif enemy.distance_to_player() < stop_distance:
		enemy.stop()
	else:
		enemy.move(_dir, enemy.run_speed)
