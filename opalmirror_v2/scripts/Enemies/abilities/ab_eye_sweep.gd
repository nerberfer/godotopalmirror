extends EnemyAbility
class_name AbEyeSweep
## THE UNBLINKING SENTRY - the sweeping stare: it wrings itself round until its eyes look out on every side, then turns
## like a lighthouse, each open eye a beam at its own height (EyeBeam): jump the low one, dash the curtain, slide under
## the high one, again and again as they come round. Shut eyes are missing from it. First stage: two beams at most
## (the low and the high), and slowly; later all three, faster, and in the last stage it stops and comes back the other way.
## After a gust it can come with the wind still blowing (AbEyeGust): then it ends as you get to the tower, or goes back to
## the gust's shots if you haven't by its end.

const TURN := [1.45, 1.6, 1.75]        # rad/s, by stage
const TURNS := [1.2, 1.5, 1.05]        # times round (the last stage: each way)
const LONE := 1.3                      # a single beam turns this much faster
const LEAD := 1.9                      # rad between you and the first beam as it lets go
const SPREAD := 1.75                   # rad between three beams: jump, dash, slide, then a breath
const WIND := 2.0
const AIM_LOCK := 0.5                  # it stops following you round this long before it lets go
const SPIN_UP := 0.45                  # s to reach full speed, or to turn about
const FADE := 0.3
const REST := 1.0
const UNWIND := 0.7
const CUE := preload("res://audio/sfx/enemy/eye_sweep_charge.wav")
const ROAR := preload("res://audio/sfx/enemy/eye_sweep.wav")

enum Phase { WIND, SWEEP, REST }
var phase := Phase.WIND
var eyes: SentryEyes
var beams: Array[EyeBeam] = []
var _of: Array[int] = []               # each beam's eye
var _off: Array[float] = []            # ... and its angle from the foot's
var _t := 0.0
var _yaw := 0.0
var _way := 1.0
var _speed := 0.0
var _gone := 0.0                       # rad turned this way round
var _legs := 1
var _home_turn := 5.0
var _windy := false                    # it started in the wind


func _init() -> void:
	committed = true
	max_range = 30.0
	cooldown = 0.0
	damage_mult = 0.8
	windup = WIND


func enter():
	eyes = enemy.get_node("Eyes") as SentryEyes
	eyes.staring = true
	enemy.stop()
	enemy.play_anim("wring", 1.0, true)
	play_cue(CUE, -3.0)
	_windy = eyes.wind > 0.0
	phase = Phase.WIND
	_t = 0.0
	_speed = 0.0
	_gone = 0.0
	_way = 1.0 if randf() < 0.5 else -1.0
	_legs = 2 if eyes.stage >= 2 else 1
	var to := enemy.direction_to_player()
	_yaw = atan2(to.x, to.z)
	var m := enemy.model as EnemyModel
	if m:
		_home_turn = m.turn_speed
		m.turn_speed = 60.0                 # the body is where the beams say, not trailing after
	_pick_beams()
	enemy.winding = WIND
	enemy.strike_in = WIND + LEAD / float(TURN[eyes.stage])


## One beam a height: the low eye, a middle one, the top one, from the foot up.
func _pick_beams() -> void:
	_free_beams()
	var open := eyes.open_eyes()
	var use: Array[int] = []
	for want: Array in [[3], [1, 2], [0]]:
		for i: int in want:
			if i in open:
				use.append(i)
				break
	if eyes.stage == 0 and use.size() > 2:
		use.remove_at(1)
	for k in use.size():
		_of.append(use[k])
		_off.append(k * (PI if use.size() == 2 else SPREAD))
		var b := EyeBeam.new()
		b.kind = SentryEyes.KIND[use[k]]
		b.damage = enemy.attack_damage * damage_mult
		b.source = enemy
		b.source_name = enemy.display_name
		enemy.get_parent().add_child(b)
		b.global_position = enemy.floor_point()
		b.judged.connect(eyes.on_judged)
		eyes.track(b)
		beams.append(b)


func process(_delta: float):
	pass


func physics_process(delta: float):
	enemy.stop()
	_t += delta
	match phase:
		Phase.WIND:
			var u := clampf(_t / WIND, 0.0, 1.0)
			if _t < WIND - AIM_LOCK and enemy.player_alive():
				# the beam that comes first starts LEAD short of you
				var to := enemy.direction_to_player()
				var first: float = _off.max() if _way > 0.0 and not _off.is_empty() else 0.0
				_yaw = lerp_angle(_yaw, atan2(to.x, to.z) - _way * LEAD - first, 1.0 - exp(-delta * 5.0))
			_wring(smoothstep(0.1, 0.8, u))
			for i in 4:
				eyes.flare[i] = u * u if i in _of else 0.0
			_step(delta, false, 0.7 * smoothstep(0.35, 0.8, u))
			enemy.winding = maxf(WIND - _t, 0.0)
			if _t >= WIND:
				phase = Phase.SWEEP
				enemy.winding = 0.0
				enemy.play_anim("sweep", 1.0, true)
				play_cue(ROAR, -5.0)
				Sfx.play_at("sentry_gaze", enemy.center(), 2.0, 0.8)
				if enemy.player_alive():
					enemy.player.add_shake(0.3)
		Phase.SWEEP:
			var top: float = TURN[eyes.stage] * (LONE if beams.size() == 1 else 1.0)
			var goal: float = TAU * float(TURNS[eyes.stage])
			var stopping := _gone >= goal and _legs > 1
			_speed = move_toward(_speed, 0.0 if stopping else _way * top, top / SPIN_UP * delta)
			_yaw += _speed * delta
			_gone += absf(_speed) * delta
			if stopping and is_zero_approx(_speed):
				_legs -= 1
				_way = -_way
				_gone = 0.0
				Sfx.play_at("eye_strain", enemy.center(), 3.0, 0.6)
			_step(delta, true, 1.0)
			var soon := eyes.next_shot()
			enemy.strike_in = soon
			if soon < 50.0:
				enemy.player.melee.keep_counter()       # the whole sweep can chain into one counter
			var there := _windy and eyes.wind <= 0.0          # you made it in through the wind
			if (_gone >= goal and _legs <= 1) or beams.is_empty() or there:
				phase = Phase.REST
				_t = 0.0
				enemy.strike_in = 99.0
				stop_cue()
				eyes.staring = false
				eyes.flare.fill(0.0)
				enemy.face_lock = Vector3.ZERO
				enemy.play_anim("float", 1.0)
				_restore()
		Phase.REST:
			_wring(1.0 - smoothstep(0.0, UNWIND, _t))
			_step(delta, false, maxf(1.0 - _t / FADE, 0.0), false)
			if _t >= FADE:
				_free_beams()
			if eyes.wind > 0.0 and _t >= UNWIND:              # still out there: the shots again, the wind never dropped
				emit_signal("Transitioned", self, "Gust")
			elif _t >= REST:
				finish()


## Each storey turned so that its eye looks along its beam.
func _wring(k: float) -> void:
	var at := {"low": 0.0, "mid": -1.0, "high": -1.0}
	for j in _of.size():
		at[["high", "mid", "mid", "low"][_of[j]]] = _off[j]
	var high: float = at.high if at.high >= 0.0 else (at.mid if at.mid >= 0.0 else 0.0)
	var mid: float = at.mid if at.mid >= 0.0 else high * 0.5
	var lower := mid if 2 in _of else mid * 0.5             # (its middle eye is on the second storey or the third)
	eyes.twist = Vector3(lower, mid, high) * k


func _step(delta: float, live: bool, strength: float, face: bool = true) -> void:
	if face:
		enemy.face_lock = Vector3(sin(_yaw), 0, cos(_yaw))
	for k in range(beams.size() - 1, -1, -1):
		var b := beams[k]
		if not is_instance_valid(b):
			beams.remove_at(k)
			_of.remove_at(k)
			_off.remove_at(k)
			continue
		if not eyes.is_open(_of[k]):               # you shut that eye: its beam goes out
			b.queue_free()
			eyes.flare[_of[k]] = 0.0
			beams.remove_at(k)
			_of.remove_at(k)
			_off.remove_at(k)
			continue
		b.live = live
		b.strength = strength
		b.eye_at = eyes.point(_of[k])
		b.turn(_yaw + _off[k], delta)


func _free_beams() -> void:
	for b in beams:
		if is_instance_valid(b):
			b.queue_free()
	beams.clear()
	_of.clear()
	_off.clear()


func _restore() -> void:
	var m := enemy.model as EnemyModel
	if m:
		m.turn_speed = _home_turn


func exit():
	super.exit()
	_free_beams()
	_restore()
	if eyes:
		eyes.staring = false
		eyes.flare.fill(0.0)
		eyes.twist = Vector3.ZERO
