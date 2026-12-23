class_name AbPillarRing
extends EnemyAbility
## THE OPALBUSTER BOSS - he claps his two fists of crystal together like a bell and every pillar that stands answers, nearest
## first, BEAT apart (PillarBeam has the warnings and the dodges). He doesn't stand and watch: once he has clapped he comes
## after you, and leaves you to it. As many beams as pillars, so leaving them all up costs.

const BEAT := 1.25                   # s from one beam to the next
const REST := 0.25
const CUE := preload("res://audio/sfx/enemy/opal_wreck.wav")

var boss: OpalBoss
var _t := 0.0
var _clapped := false


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 60.0
	windup = WIND_STD


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	enemy.stop()
	_t = 0.0
	_clapped = false
	boss.quiet()
	enemy.play_attack_anim("clash", windup)
	boss.glow.charge("RL", windup, 0.05)
	enemy.telegraph(windup + PillarBeam.WARN)
	play_cue(CUE, -4.0, maxf(CUE.get_length() - windup, 0.0))


func physics_process(delta: float):
	enemy.stop()
	_t += delta
	if not enemy.player_alive():
		finish()
		return
	enemy.winding = maxf(windup - _t, 0.0)
	enemy.strike_in = 99.0
	if not _clapped and _t >= windup:
		_clap()
	if _t >= windup + REST:
		finish()


func _clap() -> void:
	_clapped = true
	var at := enemy.floor_point() + enemy.direction_to_player().slide(Vector3.UP).normalized() * 2.7 \
			+ Vector3.UP * enemy.body_height * 1.02
	FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 26, 7.0, 0.13)
	FX.debris(enemy.get_parent(), at, OpalPillar.COLOR, 12, 4.5, 0.13, -10.0, 0.6)
	Sfx.play_at("opal_crash", at, -2.0, 1.25)
	Sfx.play_at("wall_ring", at, 0.0, 0.85)
	enemy.player.add_shake(0.4)
	boss.volley(BEAT)


func exit():
	boss.glow.off()
	super.exit()
