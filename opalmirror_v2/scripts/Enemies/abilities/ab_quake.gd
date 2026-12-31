extends EnemyAbility
class_name AbQuake
## GEODEBACK - Quake. It bellows, rears up and slams down, and rings roll out one on the heels of the other (Quake): jumping its Stomp's
## single ring doesn't work here. Swing over them. Drayton picked it, Dec 31 2026; when it may come is HookOnly's.

const CUE := preload("res://audio/sfx/enemy/quake_charge.wav")
const ROAR := 1.2                # s of its bellow, then it rears up for the rest
const AFTER := 2.0

var _t := 0.0
var _reared := false
var _struck := false
var _quake: Quake


func _init() -> void:
	dodged_by = []
	alone = true
	committed = true


func lands_in() -> float:
	return windup + 0.4


func usable(dist: float, sees: bool) -> bool:
	return super.usable(dist, sees) and HookOnly.fair(enemy, lands_in(), true)


func enter():
	_t = windup
	_reared = false
	_struck = false
	HookOnly.begin()
	enemy.stop()
	enemy.play_attack_anim("roar", ROAR)
	enemy.telegraph(windup)
	play_cue(CUE)
	_quake = Quake.new()
	enemy.get_parent().add_child(_quake)
	_quake.setup(enemy, enemy.floor_point(), enemy.attack_damage * damage_mult)


func process(delta: float):
	_t -= delta
	if not _reared and _t <= windup - ROAR:
		_reared = true
		enemy.play_attack_anim("stomp", windup - ROAR)
	if not _struck and _t <= 0.0:
		_struck = true
		enemy.strike_in = 99.0
		if is_instance_valid(_quake):
			_quake.slam()
		FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 2.4)
		Sfx.play_at("quake_roll", enemy.floor_point() + Vector3.UP * 0.5)
		if enemy.player and enemy.distance_to_player() < 20.0:
			enemy.player.add_shake(1.0)
	if _struck and _t <= -AFTER:
		finish()


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	if is_instance_valid(_quake):
		_quake.cancel()
	_quake = null
