extends EnemyAbility
class_name AbEyeSweep
## THE UNBLINKING SENTRY - the sweeping stare: it wrings itself round until its eyes look out on every side, then turns
## like a lighthouse, two of the three heights a beam (EyeBeam) while an eye of the third shoots into the gaps between
## them: jump the low one, dash the curtain, slide under the high one. Shut eyes are forced open for it. Only once it has
## been blind (SentryEyes.sweeps); in the last stage it stops and comes back the other way.
## After a gust it can come with the wind still blowing (AbEyeGust): then it ends as you get to the tower, or goes back to
## the gust's shots if you haven't by its end.

const TURN := [1.45, 1.6, 1.75]        # rad/s, by stage
const TURNS := [1.2, 1.5, 1.05]        # times round (the last stage: each way)
const LEAD := 1.9                      # rad between you and the first beam as it lets go
const SPREAD := PI                     # rad between the two beams
const TELL := 0.75                     # s the third eye blazes up before it shoots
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
var _shooter := 0                      # the eye without a beam
var _lands := -1.0                     # when its next shot is to reach you (_t; -1: none yet), midway between the beams
var _landed := -99.0                   # ... and the last one
var _told := false
var _rel := {}                         # each eye's turn against the foot, unwrapped
var _windy := false                    # it lets go with you still on your way in through the wind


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
	_windy = false
	_lands = -1.0
	_landed = -99.0
	_told = false
	_rel.clear()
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


## Two of the three heights are beams, the third shoots.
func _pick_beams() -> void:
	_free_beams()
	var use: Array[int] = [3, [1, 2].pick_random(), 0]
	_shooter = use.pop_at(randi() % 3)
	for k in use.size():
		_of.append(use[k])
		_off.append(k * SPREAD)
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
				_t = 0.0
				_windy = eyes.wind > 0.0 and not eyes.close()
				enemy.winding = 0.0
				enemy.play_anim("sweep", 1.0, true)
				play_cue(ROAR, -5.0)
				Sfx.play_at("sentry_gaze", enemy.center(), 2.0, 0.8)
				if enemy.player_alive():
					enemy.player.add_shake(0.3)
		Phase.SWEEP:
			var top: float = TURN[eyes.stage]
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
			_wring(1.0)
			_step(delta, true, 1.0)
			_shoot_between(goal, top)
			var soon := eyes.next_shot()
			enemy.strike_in = soon
			if soon < 50.0:
				enemy.player.melee.keep_counter()       # the whole sweep can chain into one counter
			var there := _windy and eyes.close()            # you made it in through the wind
			if (_gone >= goal and _legs <= 1) or beams.is_empty() or there:
				phase = Phase.REST
				for i: int in _rel:                       # (the shorter way back; twice round, so the storey half as far matches)
					_rel[i] = fposmod(_rel[i] + TAU, 2.0 * TAU) - TAU
				_t = 0.0
				enemy.strike_in = 99.0
				stop_cue()
				eyes.staring = false
				eyes.flare.fill(0.0)
				enemy.face_lock = Vector3.ZERO
				enemy.play_anim("float", 1.0)
				_restore()
		Phase.REST:
			_wring(1.0 - smoothstep(0.0, UNWIND, _t), false)
			_step(delta, false, maxf(1.0 - _t / FADE, 0.0), false)
			if _t >= FADE:
				_free_beams()
			if eyes.wind > 0.0 and _t >= UNWIND:              # the shots again, or its gasp if you got there
				emit_signal("Transitioned", self, "Gust")
			elif _t >= REST:
				finish()


## Where eye `i` looks (world yaw): along its beam, or at you.
func _aim(i: int) -> float:
	var k := _of.find(i)
	if k >= 0:
		return _yaw + _off[k]
	var to := enemy.direction_to_player()
	return atan2(to.x, to.z)


## Each storey turned against the foot (which looks where the low eye does) so that its eye looks where it should.
func _wring(k: float, follow: bool = true) -> void:
	var middle := 2 if 2 in _of or _shooter == 2 else 1
	if follow:
		var foot := _aim(3)
		for i: int in [middle, 0]:
			var was: float = _rel.get(i, 0.0)
			_rel[i] = was + angle_difference(was, _aim(i) - foot)
	var mid: float = _rel.get(middle, 0.0)
	eyes.twist = Vector3(mid if middle == 2 else mid * 0.5, mid, _rel.get(0, 0.0)) * k      # (eye 2 is on the second storey, eye 1 on the third)


## The third eye shoots while the beams turn (Drayton, Dec 22 2026: sweeps "incorporated alongside the shooting attacks"),
## each shot reaching you midway between two beams, so there is always one move at a time.
func _shoot_between(goal: float, top: float) -> void:
	if not enemy.player_alive() or beams.size() < 2 or absf(_speed) < top * 0.5:
		return
	if eyes.close():                                   # only the beams up close
		_lands = -1.0
		eyes.flare[_shooter] = 0.0
		return
	var gap := SPREAD / top
	var soonest := 99.0                                # until a beam comes round to you...
	var kinds := [0, 0]                                # ... and that one's kind, and the other's
	for k in 2:
		var s := fposmod(_way * (_aim(_shooter) - _yaw - _off[k]), TAU) / absf(_speed)
		if s < soonest:
			soonest = s
			kinds = [beams[k].kind, beams[1 - k].kind]
	var travel := maxf(enemy.distance_to_player() - AbEyeVolley.ARC.START, 0.0) / float(AbEyeVolley.SPEED[eyes.stage])
	var n := 0                                         # the gap it aims for: after beam n - 1, before beam n
	if _lands < 0.0:
		var first := maxf(travel + TELL, _landed - _t + gap * 0.6)
		while _between(soonest, gap, n, kinds) < first:
			n += 1
		var mid := _between(soonest, gap, n, kinds)
		if _gone + mid * top > goal:                   # it will have turned about, or stopped
			return
		_lands = _t + mid
		_told = false
	else:
		n = roundi((_lands - _t - soonest) / gap + 0.5)     # (you have moved since)
		_lands = _t + _between(soonest, gap, n, kinds)
	var left := _lands - _t - travel
	if left <= TELL and not _told:
		_told = true
		Sfx.play_at(AbEyeVolley.CALL[SentryEyes.KIND[_shooter]], eyes.point(_shooter), 2.0)
	var u := clampf(1.0 - left / TELL, 0.0, 1.0)
	eyes.flare[_shooter] = u * u
	if left <= 0.0:
		AbEyeVolley.shoot(eyes, _shooter, AbEyeGust.GUST_REACH, damage_mult)
		eyes.flare[_shooter] = 0.0
		_landed = _lands
		_lands = -1.0


## The middle of the gap before the beam `n` from now, eased toward its far or near end where a move needs longer.
func _between(soonest: float, gap: float, n: int, kinds: Array) -> float:
	var next: int = kinds[posmod(n, 2)]
	var was: int = kinds[posmod(n + 1, 2)]
	var ours: int = SentryEyes.KIND[_shooter]
	return soonest + (n - 0.5) * gap + 0.5 * (AbEyeVolley.leeway(was, ours) - AbEyeVolley.leeway(ours, next))


func _step(delta: float, live: bool, strength: float, face: bool = true) -> void:
	if face:
		var foot := _aim(3)
		enemy.face_lock = Vector3(sin(foot), 0, cos(foot))
	for k in range(beams.size() - 1, -1, -1):
		var b := beams[k]
		if not is_instance_valid(b):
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
