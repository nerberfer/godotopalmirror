extends EnemyAbility
class_name AbBlast
## SAND SENTRY - Sandblast (enemy rework, Dec 2026: Sandstone, floors 1-2, teaches dodging on its cue).
## Its answer to being crowded: only used up close, and what it does when it breaks free of a hold.
##   WINDUP (WIND_STD 1.2 s): sand swirls up round its base, a hiss climbs (sand_blast); it keeps
##          turning to you until LOCK before the end, then a line of dust puffs marks where it aims.
##   BLAST: a cone of sand out to `reach`, hitting hard and throwing you back. A dash or jump just
##          before it (through, over, aside or back: `evade`) dodges it and primes a counter;
##          simply walking away just avoids it.
##   VENT:  the blast leaves its eye blazing open for vent_time (about two beats): the weak spot
##          (Enemy.expose_weak) takes extra damage from every weapon. It doesn't attack meanwhile.
## No combo breaker (early-floor enemies have none).

@export var reach: float = 4.5
@export var cone_deg: float = 40.0         # half-angle
@export var vent_time: float = 2.4
## The aim stops turning this long before the blast.
const LOCK := 0.3

enum Phase { WINDUP, VENT }
var _phase := Phase.WINDUP
var _t := 0.0
var _dir := Vector3.FORWARD
var _swirl := 0.0
var _struck := false
var _marked := false


func _init() -> void:
	dodged_by = ["dash", "jump"]
	windup = WIND_STD
	min_range = 0.0
	max_range = 3.5
	cooldown = 3.0
	weight = 3.0
	damage_mult = 1.6

func enter():
	_phase = Phase.WINDUP
	_t = windup
	_struck = false
	_marked = false
	_swirl = 0.0
	enemy.stop()
	enemy.play_attack_anim("charge_fan", windup)
	enemy.telegraph(windup)
	_aim()

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			if _t > LOCK:
				_aim()
			elif not _marked:
				_marked = true                       # the aim locks: mark the line it will blast along
				for i in 4:
					FX.dust_ring(enemy.get_parent(), enemy.floor_point() + _dir * (1.0 + i * 1.0), 0.35 + i * 0.12)
			_swirl -= delta
			if _swirl <= 0.0:
				_swirl = 0.15
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), enemy.body_radius + 0.4 + 0.6 * (1.0 - _t / windup))
			if _t <= 0.0:
				_blast()
		Phase.VENT:
			if _t <= 0.0:
				finish()

func physics_process(_delta: float):
	enemy.stop()

func _aim() -> void:
	if enemy.player_alive():
		_dir = enemy.direction_to_player()
		_dir.y = 0.0
		_dir = _dir.normalized()

func _blast() -> void:
	_phase = Phase.VENT
	_t = vent_time
	enemy.lunge(0.3)
	var base := enemy.floor_point() + Vector3.UP * 1.0
	for i in 5:
		var d := _dir.rotated(Vector3.UP, deg_to_rad(randf_range(-cone_deg, cone_deg)))
		FX.burst(enemy.get_parent(), base + d * (1.0 + i * 0.7), Color(0.85, 0.72, 0.5), 10, 6.0)
	if enemy.player_alive():
		var to := enemy.player.global_position - enemy.global_position
		to.y = 0.0
		var p_feet := enemy.player.global_position.y - 1.0 - enemy.global_position.y
		var ang := rad_to_deg(_dir.angle_to(to.normalized()))
		if to.length() <= reach + 0.4 and ang <= cone_deg and p_feet < 1.6:
			enemy.hit_player(damage_mult, 12.0)
		elif ang <= cone_deg + 30.0:
			evade(to.length(), reach + 0.4)          # jumped over or dodged out of it in time: a counter
		if to.length() < 10.0:
			enemy.player.add_shake(0.5)
	# the blast leaves its eye open
	enemy.expose_weak(vent_time)
	enemy.play_anim("stunned", 1.0, true)
	enemy.calm(0.2)
