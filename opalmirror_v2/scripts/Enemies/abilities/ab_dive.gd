extends EnemyAbility
class_name AbDive
## SCARAB SWARMER - Dive. Stops in the air, rears back with its wings flared high, then
## rams in a straight line at where you stood when it committed. Side-step once it
## flares; it overshoots, then climbs back up to rejoin the swarm.

@export var dive_speed: float = 15.0
@export var dive_time: float = 0.7
@export var hit_radius: float = 1.1

enum Phase { WINDUP, DIVE, RECOVER }
var _phase := Phase.WINDUP
var _t := 0.0
var _dir := Vector3.ZERO
var _hit := false


func _init() -> void:
	dodged_by = ["dash", "slide"]

func enter():
	_phase = Phase.WINDUP
	_t = windup
	_hit = false
	enemy.stop()
	enemy.play_attack_anim("dive_windup", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			if _t <= 0.0:
				_launch()
		Phase.DIVE:
			if not _hit and enemy.player_alive():   # lands when it reaches you (Enemy.strike_in)
				enemy.strike_in = maxf(enemy.center().distance_to(enemy.player.global_position) - hit_radius - 0.5, 0.0) / dive_speed
			elif _hit:
				enemy.strike_in = 99.0
			if not _hit and enemy.player_alive() and enemy.center().distance_to(enemy.player.global_position) < hit_radius + 0.5:
				_hit = true
				enemy.hit_player(damage_mult, 6.0)
			if _t <= 0.0 or (enemy.get_slide_collision_count() > 0 and _t < dive_time - 0.1):
				_end_dive()
		Phase.RECOVER:
			if _t <= 0.0:
				finish()

func physics_process(_delta: float):
	if _phase != Phase.DIVE:
		enemy.stop()

func _launch() -> void:
	if not enemy.player_alive():
		finish()
		return
	_phase = Phase.DIVE
	_t = dive_time
	var target := enemy.player.global_position + Vector3.DOWN * 0.4
	_dir = (target - enemy.center()).normalized()
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = _dir * dive_speed
	enemy.play_anim("dive", 1.0, true)

func _end_dive() -> void:
	_phase = Phase.RECOVER
	_t = 0.45
	enemy.kinematic = false
	enemy.unstoppable = false
	enemy.velocity = Vector3.ZERO
	enemy.play_anim("fly", 1.0)

func exit():
	super()
	enemy.kinematic = false
