extends EnemyAbility
class_name AbSpinRise
## GEODEBACK - Spinning Ascent (traversal). Tucks into its shell and spins, rising
## straight up until it's above your level, glides over to you still spinning
## (touching the shell hurts), then drops. Also how it floats down off a ledge.

@export var min_height_gap := 0.8
@export var rise_speed := 3.2
@export var glide_speed := 5.0
@export var hit_cooldown := 0.7

enum Phase { WITHDRAW, RISE, GLIDE, DROP }
var _phase := Phase.WITHDRAW
var _t := 0.0
var _target_y := 0.0
var _hit_cd := 0.0

func _init() -> void:
	dodged_by = ["dash"]
	min_range = 0.0
	max_range = 12.0
	cooldown = 4.0
	weight = 4.0
	windup = 0.5
	damage_mult = 0.8
	needs_sight = false

func usable(dist: float, _sees: bool) -> bool:
	return _cd <= 0.0 and dist <= max_range and enemy.player_alive() and absf(enemy.height_gap()) > min_height_gap and enemy.height_gap() < 3.0   # not up the vault puzzle

func enter():
	_phase = Phase.WITHDRAW
	_t = windup
	enemy.stop()
	enemy.play_attack_anim("withdraw", windup, 2)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	_hit_cd -= delta
	if _phase == Phase.WITHDRAW and _t <= 0.0:
		_phase = Phase.RISE
		_t = 3.0
		# rise to just above the player's floor (or stay put if they're below us)
		_target_y = maxf(enemy.global_position.y, enemy.player.global_position.y - 1.0 + 0.6)
		enemy.kinematic = true
		enemy.unstoppable = true
		enemy.damage_taken_mult = 0.25
		enemy.play_anim("spin", 1.0, true)
	if _phase in [Phase.RISE, Phase.GLIDE] and _hit_cd <= 0.0 and enemy.player_alive():
		var d := enemy.center().distance_to(enemy.player.global_position)
		if d < enemy.body_radius + 1.1:
			_hit_cd = hit_cooldown
			enemy.hit_player(damage_mult, 9.0)
	if _phase == Phase.DROP and (_t <= 0.0 or enemy.is_on_floor()):
		finish()

func physics_process(delta: float):
	match _phase:
		Phase.RISE:
			enemy.velocity = Vector3(0, rise_speed, 0)
			if enemy.global_position.y >= _target_y or _t <= 0.0:
				_phase = Phase.GLIDE
				_t = 2.5
		Phase.GLIDE:
			var to := enemy.player.global_position - enemy.global_position
			to.y = 0.0
			enemy.velocity = to.normalized() * glide_speed if to.length() > 0.2 else Vector3.ZERO
			if randf() < 0.3:
				FX.burst(enemy.get_parent(), enemy.floor_point() + Vector3.UP * 0.1, Color(0.7, 0.6, 0.85), 1, 0.5)
			if to.length() < 0.8 or _t <= 0.0:
				_drop()
		Phase.DROP:
			pass
		_:
			enemy.stop()

func _drop() -> void:
	_phase = Phase.DROP
	_t = 1.5
	enemy.kinematic = false   # gravity takes over
	enemy.unstoppable = false
	enemy.damage_taken_mult = 1.3    # dizzy on landing: punish window
	enemy.stop()

func exit():
	super()
	enemy.kinematic = false
