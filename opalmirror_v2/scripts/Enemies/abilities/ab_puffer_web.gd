extends AbPuffer
class_name AbPufferWeb
## SPOREMOTHER - the Spore Puffer's web, spun bigger (SporeWeb): dash through it and its three pods stick to your weapon.
## `hang`: she kicks it over your head instead, to hang open behind you until the end of the chain.

@export var hang := false
const CUE := preload("res://audio/sfx/enemy/spore_web.wav")
const RATE := [1.3, 1.5, 1.65]     # how much faster than the puffer she spins it, by stage (1.85, 1.6, 1.45 s)
const NEXT_AT := 0.45             # s before it reaches you that her next attack begins, from the second stage
const HANG_AFTER := 0.25           # s from that kick to her next attack
const ROOM := 5.0                 # m she wants between you when she kicks it
var _web: SporeWeb
var _fired := false
var _rate := 1.0


func _init() -> void:
	super()
	dodged_by = ["dash"]
	windup = SporeWeb.KICK_AT


func enter():
	_t = 0.0
	_fired = false
	_rate = RATE[mini(boss().stage, 2)]
	windup = SporeWeb.KICK_AT / _rate
	enemy.stop()
	enemy.play_attack_anim("web", windup)
	enemy.telegraph(windup)
	if hang:
		enemy.strike_in = 99.0
	play_cue(CUE, -2.0)
	_cue_player.pitch_scale = _rate
	_web = SporeWeb.new()
	enemy.get_parent().add_child(_web)
	_web.hold(enemy, enemy.attack_damage * damage_mult)
	boss().own(_web)


func step(_delta: float) -> void:
	if not _fired:
		if is_instance_valid(_web):
			_web.set_spin_time(_t * _rate)
		if _t >= windup:
			_fired = true
			_kick()
		return
	# hers to wait for: the next attack starts once this one has reached you
	if hang:
		enemy.strike_in = 99.0
		if _t >= windup + HANG_AFTER:
			done()
		return
	enemy.strike_in = _web.eta(enemy.player) if is_instance_valid(_web) else 99.0
	if boss().stage > 0 and not boss().last_of_chain() and enemy.strike_in < NEXT_AT and _t >= windup + 0.3:
		done()
		return
	if (not is_instance_valid(_web) or _web._done or _t > windup + 6.0) and _t >= windup + 0.5:
		done()


func _kick() -> void:
	if not is_instance_valid(_web):
		return
	if not enemy.player_alive():
		_web.tear()
		return
	if hang:
		boss().hung = _web
		_web.park(boss().hang_spot())
		return
	_web.kick(enemy.player.camera.global_position + Vector3.DOWN * SporeWeb.CHEST_DROP - _web.global_position)
	boss().call_web(to_you().length() / SporeWeb.SPEED)


func exit():
	super()
	if not _fired and is_instance_valid(_web):
		_web.tear()
	_web = null


## Too close and it would be kicked from beside you, with no time to dash: she draws back as she spins.
func physics_process(_delta: float) -> void:
	var gap := to_you() if enemy.player_alive() else Vector3.ZERO
	if not _fired and _t > 0.15 and gap.length() > 0.1 and gap.length() < ROOM:
		enemy.move(-gap, minf((ROOM - gap.length()) * 4.0, 5.0))
	else:
		enemy.stop()
