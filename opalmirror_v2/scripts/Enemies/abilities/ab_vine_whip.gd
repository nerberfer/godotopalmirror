extends EnemyAbility
class_name AbVineWhip
## VINE LASHER - High-low whip (Drayton, Dec 20 2026, picked from three directions for the redesign), thrown by
## its two whip vines (the Thorn hydra model: each vine about 5.7 m with a lesser trap on its end).
## A committed pair, then an opening:
##   1. LOW  - the vine on the start side winds back along the floor (WIND_STD, `vine_whip_low`: a creak bending
##             down) while the other rears up on the far side, then the low vine skims the floor across the front
##             (W_HALF either side, out to REACH): jump it to counter.
##   2. HIGH - the reared vine snaps back across at head height (WIND_QUICK later, `vine_whip_high`: the creak
##             bending up; HIGH_Y, out to HIGH_REACH): slide or crouch under it to counter.
##   3. BITE - both vine heads bite into the floor in front (`vine_chomp`). The plant is stuck, Exposed, for
##             STUCK s (longer while you hold it), then rips them free.
## A dash or slide out of the swept area also counts (an exit counter, like the Toad's swipe). The vines reach far
## enough that the plant starts this whenever you are within max_range (5 m); running back out of reach in the
## wind-up avoids it but gives nothing, and the Snare covers the range past it. The Toad teaches each half alone (low swipe: jump, high tongue: duck); this
## asks for both, a beat apart. The model's clips (`whip_l`/`whip_r`, `stuck`, `rip`; vine_rig.py) follow
## this timeline: keep W_* there in step with the constants here.

const SWEEP := 0.42              # each sweep (vine_rig.W_SWEEP)
const HIGH_WIND := WIND_QUICK    # low sweep's end to the high one's start (vine_rig.W_HIGH)
const BITE_GAP := 0.15           # high sweep's end to the jaws in the soil (vine_rig.W_BITE)
const W_HALF := deg_to_rad(75.0) # each sweep runs from W_HALF on one side to W_HALF on the other
const REACH := 6.1               # the low vine's head reaches ~5.75 m from the middle; plus your width
const HIGH_REACH := 5.4          # the high one rises first, so reaches ~5.0 m
const CLEAR_HEIGHT := 0.55       # feet this high clear the low sweep (AbSandSweep's)
const HIGH_Y := 1.6              # the high sweep's line above the Lasher's feet (the Toad's tongue height)
const STUCK := 2.0               # stuck in the floor, Exposed
const STUCK_MAX := 4.0           # a hold keeps it there, up to this long in all
const RIP := 0.45                # tearing the jaws back out
const KNOCK_LOW := 5.0
const KNOCK_HIGH := 3.0
const SOIL := Color(0.36, 0.28, 0.2)
const BITE_AT := 4.3             # the heads bite the floor this far in front, BITE_SIDE either side
const BITE_SIDE := 0.8

const CUE_LOW := preload("res://audio/sfx/enemy/vine_whip_low.wav")
const CUE_HIGH := preload("res://audio/sfx/enemy/vine_whip_high.wav")

enum Phase { LOW_WIND, LOW, HIGH_WIND, HIGH, BITE, STUCK, RIP }

var _phase := Phase.LOW_WIND
var _t := 0.0                    # time since the attack started
var _side := 1.0                 # +1: the low sweep starts on your right (`whip_r`), -1 on your left
var _dir := Vector3.FORWARD      # locked aim
var _locked := false
var _resolved := false           # this sweep has met you (hit, dodged or evaded)
var _stuck_t := 0.0
var _stuck_time := 0.0
var _spray := 0.0

# the timeline, from enter()
var _t_low := 0.0
var _t_high := 0.0
var _t_bite := 0.0


func _init() -> void:
	committed = true
	windup = WIND_STD
	dodged_by = ["jump"]


func enter():
	enemy.stop()
	_side = 1.0 if randf() < 0.5 else -1.0
	_t = 0.0
	_t_low = windup
	_t_high = _t_low + SWEEP + HIGH_WIND
	_t_bite = _t_high + SWEEP + BITE_GAP
	_phase = Phase.LOW_WIND
	_locked = false
	_resolved = false
	_stuck_t = 0.0
	_stuck_time = 0.0
	dodged_by = ["jump"]
	enemy.telegraph(windup)
	enemy.play_attack_anim("whip_r" if _side > 0.0 else "whip_l", windup)
	play_cue(CUE_LOW, -4.0)


func physics_process(_delta: float):
	enemy.stop()


func process(delta: float):
	if not enemy.player_alive() and _phase < Phase.BITE:
		finish()
		return
	var prev := _t
	_t += delta
	# the clip is timed to this: keep `winding` up until the bite lands so a hold never slows it
	enemy.winding = maxf(_t_bite - _t, 0.0) if _phase < Phase.STUCK else 0.0
	match _phase:
		Phase.LOW_WIND:
			_aim(_t_low)
			if _t >= _t_low:
				_start_sweep(Phase.LOW)
		Phase.LOW:
			_sweep(prev, _t_low, -_side)
			if _t >= _t_low + SWEEP:
				_phase = Phase.HIGH_WIND
				_locked = false
				_resolved = false
				dodged_by = ["slide"]
				enemy.face_lock = Vector3.ZERO           # turns with you while it rears up
				enemy.telegraph(_t_high - _t)
				enemy.winding = maxf(_t_bite - _t, 0.0)
				play_cue(CUE_HIGH, -7.0)
		Phase.HIGH_WIND:
			_aim(_t_high)
			if _t >= _t_high:
				_start_sweep(Phase.HIGH)
		Phase.HIGH:
			_sweep(prev, _t_high, _side)
			if _t >= _t_high + SWEEP:
				_phase = Phase.BITE
				enemy.strike_in = 99.0
		Phase.BITE:
			if _t >= _t_bite:
				_bite()
		Phase.STUCK:
			if not enemy.is_held():
				_stuck_t += delta
			_stuck_time += delta
			if _stuck_t >= STUCK or _stuck_time >= STUCK_MAX:
				_phase = Phase.RIP
				_stuck_t = 0.0
				enemy.play_anim("rip", 1.0, true)
				for side in [-1.0, 1.0]:
					FX.debris(enemy.get_parent(), _bite_point(side) + Vector3.UP * 0.2, SOIL, 8, 3.5, 0.14, -9.0, 0.5)
				Sfx.play_at("vine_lash", _bite_point(), -2.0, 1.15)
		Phase.RIP:
			_stuck_t += delta
			if _stuck_t >= RIP:
				finish()


## Before the lock the sweep turns with you; DODGE_TIME before it comes it locks, and the model faces it.
func _aim(sweep_at: float) -> void:
	if not _locked:
		_dir = enemy.direction_to_player()
		_dir.y = 0.0
		_dir = _dir.normalized() if _dir.length() > 0.01 else Vector3.FORWARD
		if _t >= sweep_at - MeleeCombo.DODGE_TIME:
			_locked = true
			enemy.face_lock = _dir
	_track(sweep_at, -_side if _phase == Phase.LOW_WIND else _side)


func _start_sweep(phase: Phase) -> void:
	_phase = phase
	_resolved = false
	if not _locked:
		_locked = true
		enemy.face_lock = _dir
	_spray = 0.0
	Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 1.05 if phase == Phase.LOW else 1.2)


## The edge's angle from the locked aim, `sign` the way it travels: from -sign * W_HALF to +sign * W_HALF.
func _edge(t: float, start: float, sign: float) -> float:
	var u := clampf((t - start) / SWEEP, 0.0, 1.0)
	return sign * W_HALF * (2.0 * u * u * (3.0 - 2.0 * u) - 1.0)


func _bearing(pos: Vector3) -> float:
	var rel := pos - enemy.global_position
	rel.y = 0.0
	return _dir.signed_angle_to(rel, Vector3.UP)


func _in_area(pos: Vector3) -> bool:
	var rel := pos - enemy.global_position
	rel.y = 0.0
	var reach := HIGH_REACH if _phase in [Phase.HIGH_WIND, Phase.HIGH] else REACH
	return rel.length() <= reach and absf(_bearing(pos)) <= W_HALF + 0.15


## strike_in: the time until the edge reaches your bearing (99 when it can't).
func _track(start: float, sign: float) -> void:
	var p := enemy.player
	if p == null or not _in_area(p.global_position) or _resolved:
		enemy.strike_in = 99.0                           # nothing coming your way
		return
	var b := clampf(sign * _bearing(p.global_position) / W_HALF, -1.0, 1.0)     # -1 start side .. 1 end side
	var u := 0.5 + 0.5 * b                                                       # share of the smoothstep
	var k := 0.5 - sin(asin(clampf(1.0 - 2.0 * u, -1.0, 1.0)) / 3.0)             # inverse smoothstep
	enemy.strike_in = maxf(start + k * SWEEP - _t, 0.0)


func _sweep(prev: float, start: float, sign: float) -> void:
	_track(start, sign)
	var a0 := _edge(prev, start, sign)
	var a1 := _edge(_t, start, sign)
	if _phase == Phase.LOW:
		_spray -= get_process_delta_time()
		if _spray <= 0.0:                                # soil kicked up where the vine's head skims the floor
			_spray = 0.05
			var tip := enemy.global_position + _dir.rotated(Vector3.UP, a1) * 5.2
			FX.debris(enemy.get_parent(), tip + Vector3.UP * 0.15, SOIL, 3, 2.5, 0.12, -9.0, 0.4)
	if _resolved or not enemy.player_alive():
		return
	var p: Player = enemy.player
	var target := p.global_position
	var evading := false
	if not _in_area(target) and p.melee.can_evade() and _in_area(p.melee.move_origin):
		target = p.melee.move_origin                     # dashed or slid out of it: judge where you were
		evading = true
	if not _in_area(target):
		return
	var rel := target - enemy.global_position
	rel.y = 0.0
	var half := atan2(0.45, maxf(rel.length(), 0.5))    # your width, as an angle from the Lasher
	var b := _bearing(target)
	if b < minf(a0, a1) - half or b > maxf(a0, a1) + half:
		return
	_resolved = true
	enemy.strike_in = 99.0
	if evading:
		p.melee.try_evade()
	elif _phase == Phase.LOW:
		_low_contact(p)
	else:
		_high_contact(p)


func _low_contact(p: Player) -> void:
	var gap := enemy.height_gap()
	if gap >= CLEAR_HEIGHT:
		p.melee.try_dodge(["jump"])                      # jumped it on time: a counter
	elif gap > -1.0 and enemy.can_see_player():
		if Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, KNOCK_LOW, []):
			p.add_shake(0.3)


func _high_contact(p: Player) -> void:
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	var line := enemy.global_position.y + HIGH_Y
	if body.global_position.y + half < line - 0.05:
		p.melee.try_dodge(["slide"])                     # slid or crouched under it on time: a counter
		return
	if body.global_position.y - half > line + 0.1:
		return                                           # over it
	if not enemy.can_see_player():
		return
	if Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, KNOCK_HIGH, []):
		p.add_shake(0.35)


func _bite_point(side: float = 0.0) -> Vector3:
	return enemy.floor_point() + _dir * BITE_AT + _dir.cross(Vector3.UP) * BITE_SIDE * side


## The heads in the soil: dust, a chomp, and it is open to a string.
func _bite() -> void:
	_phase = Phase.STUCK
	_stuck_t = 0.0
	_stuck_time = 0.0
	enemy.winding = 0.0
	enemy.strike_in = 99.0
	enemy.play_anim("stuck", 1.0, true)
	for side in [-1.0, 1.0]:
		var at := _bite_point(side)
		FX.dust_ring(enemy.get_parent(), at, 0.7)
		FX.debris(enemy.get_parent(), at + Vector3.UP * 0.2, SOIL, 10, 3.5, 0.14, -10.0, 0.5)
	Sfx.play_at("vine_chomp", _bite_point(), 3.0, 1.0)
	enemy.expose_weak(STUCK)
	if enemy.player_alive() and enemy.distance_to_player() < 8.0:
		enemy.player.add_shake(0.25)


func exit():
	enemy.play_anim(enemy.idle_anim)
	super.exit()
