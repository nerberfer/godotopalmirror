extends EnemyAbility
class_name AbCharge
## OPALBUSTER - Shoulder Charge. Hunches, scrapes its foot (it keeps aiming at you
## until the last moment), then barrels forward in a straight line.
## Sidestep it: if it slams into a wall it's stunned and wide open.

@export var dash_speed: float = 11.0
@export var max_dash_time: float = 1.1
@export var stun_time: float = 1.6

enum Phase { WINDUP, DASH, STUNNED }
var _phase := Phase.WINDUP
var _t := 0.0
var _dir := Vector3.ZERO
var _hit := false


func _init() -> void:
	dodged_by = ["dash"]

func enter():
	_phase = Phase.WINDUP
	_t = windup
	_hit = false
	enemy.stop()
	enemy.play_attack_anim("charge_windup", windup, 2)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			if _t > 0.15:
				_dir = enemy.direction_to_player()   # aim locks just before launch
			if _t <= 0.0:
				_phase = Phase.DASH
				_t = max_dash_time
				enemy.unstoppable = true
				enemy.play_anim("charge", 1.0, true)
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.6)
		Phase.DASH:
			if not _hit and enemy.player_alive():   # lands when it reaches you (Enemy.strike_in)
				enemy.strike_in = maxf(enemy.distance_to_player() - enemy.body_radius - 1.0, 0.0) / dash_speed
			elif _hit:
				enemy.strike_in = 99.0
			if not _hit and enemy.player_alive() and enemy.distance_to_player() < enemy.body_radius + 1.0:
				_hit = true
				enemy.hit_player(damage_mult, 10.0)
				enemy.player.add_shake(0.7)
			elif not _hit and near_dodge(enemy.distance_to_player(), enemy.body_radius + 1.0):
				_hit = true                          # dashed through just clear of it: still a dodge
			if _t <= 0.0:
				finish()
		Phase.STUNNED:
			if _t <= 0.0:
				finish()

func physics_process(_delta: float):
	match _phase:
		Phase.DASH:
			enemy.move(_dir, dash_speed)
			if enemy.wall_hit_normal() != Vector3.ZERO and _t < max_dash_time - 0.08:
				_crash()
		_:
			enemy.stop()

func _crash() -> void:
	_phase = Phase.STUNNED
	_t = stun_time
	enemy.unstoppable = false
	enemy.damage_taken_mult = 1.5          # punish window
	enemy.calm(0.1)
	enemy.play_anim("stunned", 1.0, true)
	FX.burst(enemy.get_parent(), enemy.center() + _dir * enemy.body_radius, Color(0.75, 0.75, 0.8), 18, 4.0)
	if enemy.player and enemy.distance_to_player() < 12.0:
		enemy.player.add_shake(0.5)
