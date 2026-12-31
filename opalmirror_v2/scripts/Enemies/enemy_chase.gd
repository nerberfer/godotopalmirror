extends State
class_name EnemyChase
## Follow the navmesh toward the player and pick an attack when one fits.

## How close to get before standing still (metres). Melee enemies want to be close.
@export var stop_distance: float = 1.6
## Hold this distance band instead of closing in (0 = off): come in past keep_max, back off inside
## keep_min, strafe between. Melee attacks still fire if you rush it (Toad Leaper: tongue range).
@export var keep_min: float = 0.0
@export var keep_max: float = 0.0
## Spacing test: with no band set, a melee enemy hovers just outside its close attacks' reach,
## steps in only when one is ready, and drifts back out after (0 = off: walks into your face).
@export var hover: bool = true
const HOVER_IN := 0.4            # m past its longest close attack's reach...
const HOVER_OUT := 1.6           # ...to this far past it
const HOVER_MAX_REACH := 4.0     # attacks reaching further than this aren't "close" (rings, lobs)

var _repath := 0.0
var _dir := Vector3.ZERO
var _strafe := 1.0
var _strafe_t := 0.0
var _hold := false
var _blind := false              # a boss with a pillar between you: it walks on round it, close as you are, instead of standing there
var _close: Array = []           # close attacks (start at 0 m, reach <= HOVER_MAX_REACH), for hovering
var _reach := 0.0

func enter():
	enemy.play_anim("walk", 1.0)
	_repath = 0.0
	if _close.is_empty() and hover and keep_max <= 0.0:
		for c in enemy.state_machine.get_children():
			var ab := c as EnemyAbility
			if ab and ab.min_range < 1.0 and ab.max_range <= HOVER_MAX_REACH:
				_close.append(ab)
				_reach = maxf(_reach, ab.max_range)

func process(delta: float):
	if not enemy.player_alive():
		emit_signal("Transitioned", self, "EnemyWander")
		return
	if enemy.distance_to_player() > enemy.chase_distance * 1.6:
		emit_signal("Transitioned", self, "EnemyWander")
		return
	if enemy.boss and enemy.out_of_pit():
		_dir = Vector3.ZERO                       # you've climbed out of its pit: it waits below
		_hold = true
		return
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.2
		_dir = enemy.path_direction_to_player()
		_hold = false
		_blind = enemy.boss and not enemy.can_see_player()
		if _blind and enemy.height_gap() > EnemyWander.BOSS_WAKE_GAP + 1.0:
			_dir = -enemy.direction_to_player()   # right under the ledge you're up on: out from under it, to where it sees you
			_hold = true
		if keep_max > 0.0 and enemy.can_see_player():      # (behind cover it comes round to where it sees you, or it stood there for good)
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
		elif not _close.is_empty() and not _close_ready():
			# nothing to hit you with yet: hang just outside its reach, strafing, instead of
			# standing in your face (comes back in once an attack is ready)
			var dist := enemy.distance_to_player()
			var to := enemy.direction_to_player()
			_strafe_t -= 0.2
			if _strafe_t <= 0.0:
				_strafe_t = randf_range(1.2, 2.5)
				_strafe = -_strafe
			if dist < _reach + HOVER_IN:
				_dir = (-to + to.cross(Vector3.UP) * _strafe * 0.4).normalized()
				_hold = true
			elif dist <= _reach + HOVER_OUT:
				_dir = to.cross(Vector3.UP) * _strafe
				_hold = true
		var ability := enemy.pick_ability()
		if ability != "":
			emit_signal("Transitioned", self, ability)

## A close attack could start now (off cooldown, and the enemy is free to attack).
func _close_ready() -> bool:
	if enemy.attack_timer > 0.0:
		return false
	for ab in _close:
		if ab._cd <= 0.0:
			return true
	return false


func physics_process(_delta: float):
	if enemy.still():
		enemy.stop()
	elif _hold:
		enemy.move(_dir, enemy.walk_speed)
		if enemy.is_on_wall():
			_strafe = -_strafe
	elif enemy.distance_to_player() < stop_distance and not _blind:
		enemy.stop()
	else:
		enemy.move(_dir, enemy.run_speed)
