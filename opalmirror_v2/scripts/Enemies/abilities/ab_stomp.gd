extends EnemyAbility
class_name AbStomp
## GEODEBACK - Quake Stomp. Rears up on its hind legs and crashes down, sending a
## shockwave ring rolling outward along the floor. JUMP over the ring to avoid it.
## Being right underneath when it lands hurts too.

const SHOCKWAVE := preload("res://scripts/World/shockwave.gd")

@export var wave_speed: float = 8.0
@export var wave_range: float = 9.0
@export var close_radius: float = 2.6

var _t := 0.0
var _struck := false


func _init() -> void:
	dodged_by = ["jump"]

func enter():
	_t = windup
	_struck = false
	enemy.stop()
	enemy.play_attack_anim("stomp", windup)
	enemy.telegraph(windup)

func process(delta: float):
	_t -= delta
	if not _struck and _t <= 0.0:
		_struck = true
		var origin := enemy.floor_point()
		var wave := SHOCKWAVE.new()
		wave.max_radius = wave_range
		enemy.get_parent().add_child(wave)
		wave.setup(origin, wave_speed, wave_range, enemy.attack_damage * damage_mult * 0.8, enemy)
		FX.dust_ring(enemy.get_parent(), origin, 1.8)
		if enemy.distance_to_player() < close_radius:
			enemy.hit_player(damage_mult, 9.0)
		if enemy.player and enemy.distance_to_player() < 16.0:
			enemy.player.add_shake(0.9)
	if _struck and _t <= -0.6:
		finish()

func physics_process(_delta: float):
	enemy.stop()
