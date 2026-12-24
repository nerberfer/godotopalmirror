extends AbPuffer
class_name AbPufferThrow
## SPOREMOTHER - what she throws at you along a line, one or more to a turn, high or low (read which):
##   CAP    she rears back, a thorned toadstool cap spinning up over her head, and flings it at your head: slide under it (SporeCap).
##   WAVE   she draws up, then slaps every tentacle down, and thorns tear along the floor to you: jump them (Shockwave with an arc).
## Only caps until she first bursts; from then on they are mixed at random, and later a whole volley comes fast, high and low (Drayton, Dec 23
## 2026: "maybe as it goes on it ramps up and introduces more"). Each throw leaves `gap` s between one reaching you and the next, so there
## is always time to land or stand up again.

const CAP_CUE := preload("res://audio/sfx/enemy/mother_cap.wav")
const WAVE_CUE := preload("res://audio/sfx/enemy/mother_wave.wav")
const WAVE := preload("res://scripts/World/shockwave.gd")
const CUE_LEN := 1.1              # s to the throw in both
const FIRST := [1.1, 1.0, 0.92, 0.85]             # s of wind-up, by stage
const CAP_SPEED := [9.5, 10.0, 10.5, 11.0]
const WAVE_SPEED := [9.0, 9.0, 9.5, 10.0]
## s from one reaching you to the next (the Thorn Hydra's numbers: a jump has to come down, a slide has to end), before SLACK.
const GAP := {"wave>cap": 1.05, "cap>wave": 0.8, "cap>cap": 0.95, "wave>wave": 1.0}
const SLACK := [1.2, 1.2, 1.1, 1.0]
const ARC := 0.9                  # rad each side of you the thorns run
const WAVE_FROM := 1.9            # m from her they come up
const REACH := 14.0
const ROOM := 5.2                 # m she wants between you before she throws
const NEXT_AT := 0.35             # s before the last one reaches you that her next attack begins, from the second stage

var shots: Array = []             # still to come: "cap" or "wave"
var kind := ""                    # the one she is winding up ("" once all are away)
var _wind := 1.0
var _cap: SporeCap
var _held: GeodeRing
var _out: Array = []              # caps and waves on their way
var _s := 0
var _hover := 0.0
var _low := 0.0                   # s she still stays down on the floor after the slap


func _init() -> void:
	super()
	dodged_by = ["slide", "jump"]
	windup = FIRST[0]


func enter():
	var b := boss()
	_s = mini(b.stage, 3)
	_hover = enemy.hover_height
	_low = 0.0
	shots = b.take_shots()
	_out.clear()
	_cap = null
	_held = null
	_open(FIRST[_s])


func _open(wind: float) -> void:
	kind = shots.pop_front()
	_wind = wind
	_t = 0.0
	enemy.play_attack_anim(kind, _wind)
	enemy.telegraph(_wind)
	play_cue(CAP_CUE if kind == "cap" else WAVE_CUE, -1.0, maxf(CUE_LEN - _wind, 0.0))
	if kind == "cap":
		_cap = SporeCap.grow(enemy, enemy.attack_damage * damage_mult, CAP_SPEED[_s])
		_cap.hold(_over_head(), 0.0)
	else:
		_held = GeodeRing.new()
		_held.wear(AbPufferDrop.SKIN)
		_held.arc = ARC
		_held.points = 1.0
		_held.tall = 1.25
		_held.setup(GeodeRing.Kind.LOW, REACH, WAVE_FROM)
		enemy.get_parent().add_child(_held)
		_hold_thorns(0.0)


func _over_head() -> Vector3:
	var top: Vector3 = enemy.model.bone_point("Head", enemy.center()) if enemy.model else enemy.center()
	return top + Vector3.UP * 1.15


func _hold_thorns(u: float) -> void:
	_held.global_position = enemy.floor_point() + Vector3.UP * 0.04
	var d := to_you() if enemy.player_alive() else Vector3.BACK
	_held.rotation.y = atan2(d.x, d.z)
	_held.show_held(WAVE_FROM, smoothstep(0.15, 0.9, u))


func step(delta: float) -> void:
	# (down off her hover for the slap, or her tentacles would hit the air over the floor)
	_low = maxf(_low - delta, 0.0)
	enemy.hover_height = 0.05 if kind == "wave" and _t > _wind - 0.2 or _low > 0.0 else _hover
	if kind != "":
		if _t < _wind:
			if is_instance_valid(_cap):
				_cap.hold(_over_head(), _t / _wind)
			elif is_instance_valid(_held):
				_hold_thorns(_t / _wind)
		else:
			_let_go()
	var soon := 99.0
	for x in _out:
		soon = minf(soon, _eta(x))
	enemy.strike_in = minf(soon, _wind - _t + _travel(kind)) if kind != "" else soon
	if kind == "":
		var b := boss()
		if soon > 50.0 and _t > 0.3 or b.stage > 0 and not b.last_of_chain() and soon < NEXT_AT and _t > 0.3:
			done()


func _eta(x: Variant) -> float:
	if not is_instance_valid(x):
		return 99.0
	return x.eta() if x is SporeCap else (x.time_to_contact(enemy.player) if enemy.player_alive() else 99.0)


## Seconds one of these would take to reach you from her.
func _travel(k: String) -> float:
	var d := to_you().length() if enemy.player_alive() else 6.0
	return maxf(d - SporeCap.EDGE, 0.0) / float(CAP_SPEED[_s]) if k == "cap" else maxf(d - WAVE_FROM - 0.8, 0.0) / float(WAVE_SPEED[_s])


func _let_go() -> void:
	var was := kind
	enemy.winding = 0.0
	if was == "cap":
		if is_instance_valid(_cap):
			_cap.cleared.connect(func(at: Vector3) -> void: boss().dodged(at, 1))
			_cap.throw()
			_out.append(_cap)
		_cap = null
		Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 1.0)
	else:
		_send_thorns()
		_low = 0.3
	kind = ""
	if not shots.is_empty():
		var next: String = shots[0]
		_open(maxf(float(GAP[was + ">" + next]) * float(SLACK[_s]) + _travel(was) - _travel(next), 0.7))
	else:
		_t = 0.0


func _send_thorns() -> void:
	var yaw := _held.rotation.y
	_held.rotation.y = 0.0
	var wave := WAVE.new()
	wave.look = _held
	wave.show_from = WAVE_FROM
	wave.arc = ARC
	_held = null
	enemy.get_parent().add_child(wave)
	wave.setup(enemy.floor_point(), WAVE_SPEED[_s], REACH, enemy.attack_damage * damage_mult, enemy)
	wave.rotation.y = yaw
	wave._r = WAVE_FROM
	var b := boss()
	wave.cleared.connect(func() -> void: b.dodged(b.enemy.player.global_position + Vector3.DOWN * 0.8, 1))
	_out.append(wave)
	var front := enemy.floor_point() + to_you().normalized() * WAVE_FROM if enemy.player_alive() else enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 1.6, SporeWeb.COLOR.darkened(0.35))
	FX.debris(enemy.get_parent(), front + Vector3.UP * 0.2, Color(0.4, 0.42, 0.3), 14, 4.0, 0.14, -10.0, 0.6)
	Sfx.play_at("mother_wave_go", front + Vector3.UP * 0.4)
	if enemy.player_alive():
		enemy.player.add_shake(0.15)


func exit():
	super()
	enemy.hover_height = _hover
	if is_instance_valid(_cap):
		_cap.drop()
	_cap = null
	if is_instance_valid(_held):
		_held.queue_free()
	_held = null
	_out.clear()                                     # (what is on its way keeps going)


## With you right under her it would be on you before you could answer: she draws back first.
func physics_process(_delta: float) -> void:
	var gap := to_you() if enemy.player_alive() else Vector3.ZERO
	if kind != "" and _t < _wind - 0.15 and gap.length() > 0.1 and gap.length() < ROOM:
		enemy.move(-gap, minf((ROOM - gap.length()) * 4.0, 6.0))
	else:
		enemy.stop()
