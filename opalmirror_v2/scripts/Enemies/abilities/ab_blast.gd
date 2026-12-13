extends EnemyAbility
class_name AbBlast
## Sand Sentry lifts and slams down. Only the travelling ring deals damage.
const WAVE := preload("res://scripts/World/shockwave.gd")
const SAND := Color(0.95, 0.71, 0.38)
const SPEED := 8.0
const REACH := 4.5
const SLAM := 0.16
@export var vent_time: float = 2.4

enum Phase { WINDUP, VENT }
var _phase := Phase.WINDUP
var _t := 0.0
var _home_y := 0.0
var _swirl := 0.0
var _wave: WAVE

func _init() -> void:
	dodged_by = ["jump"]
	windup = WIND_STD
	max_range = 3.5
	weight = 3.0
	damage_mult = 1.6

func enter():
	_phase = Phase.WINDUP
	_t = windup
	_swirl = 0.0
	_home_y = enemy.sprite.position.y
	enemy.stop()
	enemy.play_attack_anim("charge_fan", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if _phase == Phase.VENT:
		if _t <= 0.0:
			finish()
		return
	var lift := smoothstep(0.0, windup - SLAM, windup - _t)
	enemy.sprite.position.y = _home_y + 0.65 * lift * smoothstep(0.0, SLAM, _t)
	_swirl -= delta
	if _t > 0.0:
		if _swirl <= 0.0:
			_swirl = 0.15
			FX.dust_ring(enemy.get_parent(), enemy.floor_point(), enemy.body_radius + 1.0 - 0.6 * lift)
		return
	_phase = Phase.VENT
	_t = vent_time
	var origin := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), origin, 1.0)
	_wave = WAVE.new()
	enemy.get_parent().add_child(_wave)
	_wave.setup(origin, SPEED, REACH, enemy.attack_damage * damage_mult, enemy)
	_wave.set_color(SAND)
	enemy.expose_weak(vent_time)
	enemy.play_anim("stunned", 1.0, true)
	enemy.calm(0.2)

func physics_process(_delta: float):
	enemy.stop()
	if _phase == Phase.VENT:
		enemy.strike_in = _wave.time_to_contact(enemy.player) if is_instance_valid(_wave) and enemy.player_alive() else 99.0

func exit():
	if _phase == Phase.WINDUP:
		enemy.sprite.position.y = _home_y
	super.exit()
