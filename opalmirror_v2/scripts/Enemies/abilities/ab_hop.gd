extends AbLeap
class_name AbHop
## TOAD LEAPER - Pounce. Crouches, then leaps in a high arc to where you're about to
## be (not where you are) and slams down. Change direction once it's in the air.

@export var lead: float = 0.7
## Shockwave ring on landing (like the Geodeback's stomp): jump it.
@export var wave_speed: float = 7.0
@export var wave_range: float = 6.0

const SHOCKWAVE := preload("res://scripts/World/shockwave.gd")

func _init() -> void:
	dodged_by = ["dash", "slide"]
	min_range = 3.0
	max_range = 12.0
	cooldown = 2.4
	weight = 3.0
	windup = 0.45
	damage_mult = 1.2
	needs_sight = true

func usable(dist: float, sees: bool) -> bool:
	return _cd <= 0.0 and dist >= min_range and dist <= max_range and sees and enemy.player_alive() \
			and absf(enemy.height_gap()) < MAX_GAP and _arc_clear()

func _launch() -> void:
	_phase = Phase.AIR
	_air_t = 0.0
	var p: Player = enemy.player
	var vel := Vector3(p.velocity.x, 0, p.velocity.z)
	var target := p.global_position + Vector3.DOWN + vel * lead
	enemy.kinematic = true
	enemy.unstoppable = true
	enemy.velocity = enemy.ballistic_velocity(target, apex)
	enemy.play_anim("charge", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.9)

func _land() -> void:
	super()
	var wave := SHOCKWAVE.new()
	enemy.get_parent().add_child(wave)
	wave.setup(enemy.floor_point(), wave_speed, wave_range, enemy.attack_damage * damage_mult * 0.6, enemy)
	wave.set_color(Color(0.5, 0.9, 0.35))
