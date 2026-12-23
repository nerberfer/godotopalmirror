class_name AbPillarRing
extends EnemyAbility
## THE OPALBUSTER BOSS, from his second stage - he knocks his two fists of crystal together, twice short and once hard, and every
## crystal that stands answers, once, nearest first, BEAT apart (PillarBeam has the warnings and the dodges; Drayton, Dec 23 2026:
## "i'm fine with you crystal attack suggestion for claps"). He stands off and turns with you until the last has fired: one thing
## to dodge at a time, and yours to hit if you can get to him through it. As many beams as crystals.

const BEAT := 1.1                    # s from one beam to the next
const REST := 0.3
const KNOCKS := [0.42, 0.76]         # opalbuster_rig.KNOCKS
const CUE := preload("res://audio/sfx/enemy/opal_wreck.wav")

var boss: OpalBoss
var _t := 0.0
var _clapped := false
var _knock := 0
var _down := 0.0                     # s until his arms are down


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
	_knock = 0
	if boss.pillars().is_empty():                  # nobody to answer: on with the next thing
		enemy.attack_timer = 0.0
		emit_signal("Transitioned", self, return_state)
		return
	boss.quiet()
	enemy.play_attack_anim("clash", windup)
	boss.glow.charge("RL", windup, 0.05)
	enemy.telegraph(windup + PillarBeam.WARN)
	play_cue(CUE, -4.0, maxf(CUE.get_length() - windup, 0.0))


func physics_process(delta: float):
	if _t > OpalBoss.GIVE_FOR or not boss.give_ground(_t):
		enemy.face_lock = Vector3.ZERO
		enemy.stop()
	_t += delta
	if not enemy.player_alive():
		finish()
		return
	enemy.winding = maxf(windup - _t, 0.0)
	enemy.strike_in = 99.0
	if _knock < KNOCKS.size() and _t >= float(KNOCKS[_knock]):
		_knock += 1
		var at := _between()
		FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 8, 4.0, 0.1)
		Sfx.play_at("opal_knuckle", at, 4.0, 1.3)
	if not _clapped and _t >= windup:
		_clap()
		_t = windup
	if _clapped and boss.answering():
		_t = windup + 0.5                              # (his arms are down again: he stands and turns with you)
		if enemy._anim == "clash" and _down <= 0.0:
			enemy.play_anim(enemy.idle_anim)
		_down -= delta
	if _t >= windup + 0.5 + REST:
		finish()


## Where his fists meet.
func _between() -> Vector3:
	return enemy.floor_point() + enemy.direction_to_player().slide(Vector3.UP).normalized() * 2.7 + Vector3.UP * enemy.body_height * 1.02


func _clap() -> void:
	_clapped = true
	_down = 0.5
	var at := _between()
	FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 26, 7.0, 0.13)
	FX.debris(enemy.get_parent(), at, OpalPillar.COLOR, 12, 4.5, 0.13, -10.0, 0.6)
	Sfx.play_at("opal_crash", at, -2.0, 1.25)
	Sfx.play_at("wall_ring", at, 0.0, 0.85)
	enemy.player.add_shake(0.4)
	boss.volley(BEAT)


func exit():
	boss.glow.off()
	super.exit()
