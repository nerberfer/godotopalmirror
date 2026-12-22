extends EnemyAbility
class_name AbBlinded
## THE UNBLINKING SENTRY - every eye shut (SentryEyes hands over to this; never picked). The tower slumps open, Exposed,
## and its hide no longer turns blows aside: the time to spend the combo you built dodging. The more eyes the last blow
## shut together, the longer it lies open. Then it rears up, its eyes fly open and it slams back together: a ring to jump
## (the floor Sentry's slam), and the next stage of the fight.

const WAVE := preload("res://scripts/World/shockwave.gd")
const CHARGE := preload("res://audio/sfx/enemy/sentry_ring_charge.wav")
const SLUMP := 0.7                 # falling open; Exposed from its end
@export var blind_time := 5.5
const PER_EYE := 0.75              # s more for each further eye the last blow shut at once
const RING_SPEED := 8.0
const RING_REACH := 11.0

enum Phase { SLUMP, BLIND, WAKE, RING }
var phase := Phase.SLUMP
var _t := 0.0
var _len := 0.0
var _wave: Node3D = null
var eyes: SentryEyes


func _init() -> void:
	dodged_by = ["jump"]
	committed = true
	damage_mult = 1.0
	windup = WIND_STD


func usable(_dist: float, _sees: bool) -> bool:
	return false


func enter():
	eyes = enemy.get_node("Eyes") as SentryEyes
	phase = Phase.SLUMP
	_t = 0.0
	_wave = null
	_len = blind_time + PER_EYE * maxi(eyes.shut_at_once - 1, 0)
	enemy.stop()
	enemy.strike_in = 99.0
	enemy.winding = 0.0
	enemy.hide_mult = 1.0
	enemy.expose(SLUMP + _len, true)
	enemy.play_anim("slump", 1.0, true)
	Sfx.play_at("sentry_blinded", enemy.center(), 3.0)


func process(delta: float):
	_t += delta
	match phase:
		Phase.SLUMP:
			if _t >= SLUMP:
				phase = Phase.BLIND
				_t = 0.0
				enemy.play_anim("blind", 1.0, true)
				FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6, Color(0.78, 0.6, 0.48))
				Sfx.play_at("crumble_block", enemy.center(), 2.0, 0.7)
				if enemy.player_alive():
					enemy.player.add_shake(0.4)
		Phase.BLIND:
			if _t >= _len:
				phase = Phase.WAKE
				_t = 0.0
				enemy.close_weak()
				enemy.hide_mult = SentryEyes.HIDE
				eyes.reopen()
				Sfx.play_at("eye_open", enemy.center(), 4.0, 0.8)
				play_cue(CHARGE)
				enemy.play_attack_anim("wake", windup)
				enemy.winding = windup
				enemy.strike_in = windup + maxf(enemy.distance_to_player() - 1.0, 0.0) / RING_SPEED
		Phase.WAKE:
			enemy.winding = maxf(windup - _t, 0.0)
			if _t >= windup:
				phase = Phase.RING
				_t = 0.0
				enemy.winding = 0.0
				_ring()
		Phase.RING:
			enemy.strike_in = _wave.time_to_contact(enemy.player) if is_instance_valid(_wave) and enemy.player_alive() else 99.0
			if _t >= 0.9:
				finish()


func _ring() -> void:
	play_cue(AbBlast.IMPACT, -2.0)
	var origin := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), origin, 1.6)
	_wave = WAVE.new()
	enemy.get_parent().add_child(_wave)
	_wave.setup(origin, RING_SPEED, RING_REACH, enemy.attack_damage * damage_mult, enemy)
	_wave.set_color(AbBlast.SAND)
	_wave.use_shards(AbBlast.SHARD, AbBlast.CRACK)
	if enemy.player_alive() and enemy.distance_to_player() < 16.0:
		enemy.player.add_shake(0.5)


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	enemy.close_weak()
	enemy.hide_mult = SentryEyes.HIDE
	if eyes and eyes.blind():
		eyes.reopen()                  # (cut short, by a test: never left blind and guarded)
