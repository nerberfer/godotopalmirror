class_name AbClubs
extends AbRampage
## THE OPALBUSTER BOSS - the Rampage's blows (AbRampage: slam = sidestep, low = jump, high = slide) in an order of their own
## every time, never one twice running, 3, 4 or 5 of them by stage. Each keeps its own wind-up, cue and swing, so what
## you learned from the Opalbuster still reads, and its own place for the club while it waits: over his right shoulder = slam, on
## the floor at his left = low, out level at his right = high (the clips club_*). Clean dodges chain into one counter.

const BLOWS := [3, 4, 5]
const CLIP_AT := 1.2             # where each blow lands in its clip (opalbuster_rig CLUB_AT)
const FIST := {"slam": "R", "low": "L", "high": "R"}
# He sways back out of your face as he winds up, so you see the club, and lunges back in with the blow
const BACK_TO := 5.8             # (out of your reach: you get at him by dodging the blow, not by swinging through his wind-up)
const BACK_SPEED := 8.0
const LUNGE_TO := 3.2
const LUNGE := 0.24              # s before it lands
const LUNGE_SPEED := 13.0
const FOLLOW := 7.8              # m/s: run from him and he keeps up (you run 6.2)
const AFTER_SLAM := 0.25
const BREATH := 0.6
const BEAM_GAP := 1.3            # s he only stalks you between two blows while a pillar fires (PillarBeam)

var boss: OpalBoss
var plan: Array[String] = []
var _i := 0
var _at := 0.0                   # when this blow lands (or its sweep starts)
var _swinging := false
var _over := false
var _rest := 0.0                 # s of BEAM_GAP left


func enter():
	boss = enemy.get_node("Boss") as OpalBoss
	reach_k = enemy.body_height / 2.9
	enemy.stop()
	plan.clear()
	while plan.size() < int(BLOWS[boss.stage]):
		var bag: Array[String] = ["slam", "low", "high"]
		bag.shuffle()
		if not plan.is_empty() and bag[0] == plan.back():
			bag.reverse()
		for k in bag:
			if plan.size() < int(BLOWS[boss.stage]):
				plan.append(k)
	_i = 0
	_t = 0.0
	_over = false
	_rest = 0.0
	_wind(WIND_STD)


func _wind(wind: float) -> void:
	var k := plan[_i]
	_at = _t + wind
	_swinging = false
	_t_end = _at + (0.0 if k == "slam" else SWEEP)
	_phase = {"slam": Phase.SLAM_WIND, "low": Phase.LOW_WIND, "high": Phase.HIGH_WIND}[k]
	var none: Array[String] = []
	var jump: Array[String] = ["jump"]
	var slide: Array[String] = ["slide"]
	var cue: AudioStream = {"slam": CUE_SLAM, "low": CUE_LOW, "high": CUE_HIGH}[k]
	_next(cue, {"slam": -4.0, "low": -5.0, "high": -7.0}[k], {"slam": none, "low": jump, "high": slide}[k], _at)
	if cue.get_length() > wind + 0.1:
		play_cue(cue, -4.0, cue.get_length() - wind)
	var m := enemy.model as EnemyModel
	if m:
		m.start_at["club_" + k] = CLIP_AT - wind
	enemy.play_anim("blow_" + k, 1.0, true)
	boss.glow.charge(String(FIST[k]), wind, 0.1 if k == "slam" else SWEEP)


## Between two blows, for a pillar to fire in.
func resting() -> bool:
	return _rest > 0.0 or _over


func physics_process(_delta: float):
	if _rest > 0.0 and enemy.player_alive():
		var w := boss.way_to(enemy.player.global_position)
		if w.w > BACK_TO:
			enemy.move(Vector3(w.x, 0, w.z), enemy.run_speed)
		else:
			enemy.stop()
		return
	if _over or _swinging or not enemy.player_alive():
		enemy.stop()
		return
	var left := _at - _t
	if not _locked:                                # sways back facing you
		enemy.face_lock = enemy.direction_to_player().slide(Vector3.UP).normalized()
	var d := enemy.distance_to_player()
	var to := enemy.direction_to_player().slide(Vector3.UP).normalized()
	if left < LUNGE and d > LUNGE_TO:
		enemy.move(_dir if _locked else to, minf((d - LUNGE_TO) / maxf(left, 0.03), LUNGE_SPEED))
	elif left > LUNGE + 0.2 and d < BACK_TO:
		enemy.move(-to, BACK_SPEED)
	elif left > LUNGE and d > BACK_TO + 0.5:
		var w := boss.way_to(enemy.player.global_position)
		enemy.move(Vector3(w.x, 0, w.z), minf(FOLLOW, (d - BACK_TO) * 6.0))
	else:
		enemy.stop()


func process(delta: float):
	if not enemy.player_alive():
		finish()
		return
	if _rest > 0.0:
		_rest -= delta
		enemy.player.melee.keep_counter()
		if _rest <= 0.0:
			_wind(WIND_QUICK)
		return
	var prev := _t
	_t += delta
	if _over:
		enemy.winding = 0.0
		if _t >= _at + BREATH:
			finish()
		return
	enemy.winding = maxf(_t_end - _t, 0.0)
	if _i > 0 or _swinging:
		enemy.player.melee.keep_counter()
	var k := plan[_i]
	var sign := -1.0 if k == "low" else 1.0
	if not _swinging:
		_aim(_at)
		if k == "slam":
			_t_slam = _at
			_track_slam()
		else:
			_track(_at, sign)
		if _t < _at:
			return
		if k == "slam":
			_slam()
			_done()
			return
		_swinging = true
		_start_sweep(Phase.LOW if k == "low" else Phase.HIGH)
		return
	_sweep(prev, _at, sign)
	if _t >= _at + SWEEP:
		_done()


func _done() -> void:
	var was := plan[_i]
	_i += 1
	if _i < plan.size() and boss.beam_waits():
		_rest = BEAM_GAP
		_locked = false
		_swinging = false
		enemy.face_lock = Vector3.ZERO
		enemy.strike_in = 99.0
		enemy.winding = 0.0
		enemy.play_anim("walk", 1.0)
		return
	if _i < plan.size():
		_wind(WIND_QUICK + (AFTER_SLAM if was == "slam" else 0.0))
		return
	_over = true
	_at = _t
	_locked = false
	enemy.face_lock = Vector3.ZERO
	enemy.strike_in = 99.0
	_phase = Phase.REEL


func exit():
	boss.glow.off()
	enemy.face_lock = Vector3.ZERO
	super.exit()
