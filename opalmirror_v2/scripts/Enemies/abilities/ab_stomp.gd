extends EnemyAbility
class_name AbStomp
## GEODEBACK - Quake Stomp. Slowly rears up on its hind legs and crashes down, sending a
## shockwave ring rolling outward along the floor. JUMP over the ring to avoid it.
## Being right underneath when it lands hurts too.

const SHOCKWAVE := preload("res://scripts/World/shockwave.gd")

@export var wave_speed: float = 8.0
@export var wave_range: float = 9.0
@export var close_radius: float = 2.6
const ROLL_FROM := 2.5           # m from you at least, for the roll after

## The regular one's rhythm: very slow, then (this often, if the stomp didn't hurt you) a fast roll right after it.
@export var then_roll := 0.5
const CUE := preload("res://audio/sfx/enemy/sand_wave_charge.wav")   # a stone groan that climbs into the blow

var _t := 0.0
var _struck := false
var _hp := 0.0                   # your health as it reared up


func _init() -> void:
	dodged_by = ["jump"]

func enter():
	_t = windup
	_struck = false
	enemy.stop()
	enemy.play_attack_anim("stomp", windup)
	enemy.telegraph(windup)
	_hp = enemy.player.health_component.health if enemy.player_alive() else 0.0
	if enemy.boss:
		Sfx.play_at("golem_stomp", enemy.global_position + Vector3.UP * 0.5)
	else:
		fit_cue(CUE, windup)

func process(delta: float):
	_t -= delta
	if not _struck and _t <= 0.0:
		_struck = true
		var origin := enemy.floor_point()
		if not enemy.boss:
			Sfx.play_at("golem_stomp", origin + Vector3.UP * 0.5)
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
		var roll := enemy.state_machine.get_node_or_null("ShellSpin") as AbShellSpin
		if roll and not enemy.boss and enemy.player_alive() and enemy.distance_to_player() > ROLL_FROM and enemy.can_see_player() \
				and enemy.player.health_component.health >= _hp and goes_on(then_roll, roll.windup + enemy.distance_to_player() / roll.spin_speed, roll):
			_cd = cooldown
			emit_signal("Transitioned", self, "ShellSpin")
			return
		finish()

func physics_process(_delta: float):
	enemy.stop()
