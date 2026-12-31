extends EnemyAbility
class_name AbVineWhip
## VINE LASHER - High-low whip (Drayton, Dec 20 2026, picked from three directions for the redesign), thrown by
## its two whip vines (the Thorn hydra model: each vine about 6.7 m with a lesser trap on its end). Its close attack:
## the plant starts it whenever you are within max_range (6.5 m). A committed pair, then an opening:
##   1. FIRST  - the vine on the start side winds up alone (WIND_STD) and sweeps across the front. Which height comes
##               first is random (Drayton: "swap up which height it hits with first"):
##               low  - it lies flat and scrapes the floor, kicking up soil, while the plant crouches down at the floor
##                      (`vine_whip_low`: a creak bending down); the sweep skims the floor out to REACH: jump it.
##               high - it rears up tall, head shaking, while the plant stretches up (`vine_whip_high`: the creak
##                      bending up); the sweep snaps across at head height (HIGH_Y, out to HIGH_REACH): slide under.
##   2. SECOND - the other vine winds up at the other height on the far side (WIND_QUICK) and sweeps back.
##   3. BITE   - both vine heads bite into the floor in front (`vine_chomp`). The plant is stuck, Exposed, for
##               STUCK s (longer while you hold it), then rips them free.
## Sometimes (`thrice`), if neither sweep hurt you, the first vine winds up again (WIND_QUICK) for a third, at either height, before
## the bite.
## A dash or slide out of the swept area also counts (an exit counter, like the Toad's swipe). Running back out of
## reach early in the wind-up avoids it but gives nothing; the Latch covers the range past it. The Toad teaches each
## height alone (low swipe: jump, high tongue: duck); this asks for both, a beat apart, in either order. The model's
## clips (`whip_l`/`whip_r` low first, `whip_hl`/`whip_hr` high first, `stuck`, `rip`; vine_rig.py) follow this
## timeline: keep W_* there in step with the constants here.

const SWEEP := 0.42              # each sweep (vine_rig.W_SWEEP)
const SECOND_WIND := WIND_QUICK  # first sweep's end to the second one's start (vine_rig.W_HIGH)
@export var thrice := 0.35
const BITE_GAP := 0.15           # second sweep's end to the jaws in the soil (vine_rig.W_BITE)
const W_HALF := deg_to_rad(75.0) # each sweep runs from W_HALF on one side to W_HALF on the other
const REACH := 7.0               # the low vine's head reaches ~6.7 m from the middle; plus your width
const HIGH_REACH := 6.4          # the high one rises first, so reaches ~6.1 m
const CLEAR_HEIGHT := 0.45       # feet this high clear the low sweep (the Sentry ring's): a jump is over it from
                                 # 0.12 s to 0.82 s after take-off
const JUMP_WINDOW := 0.8         # a jump up to this long before the sweep reaches you counts (Shockwave, SandWave)
const SLIDE_WINDOW := 0.6        # a slide up to this long before the high sweep counts while it keeps you under it
                                 # (a slide lasts Player.SLIDE_MAX_TIME 0.5 s)
const HIGH_Y := 1.6              # the high sweep's line above the Lasher's feet (the Toad's tongue height)
const STUCK := 2.0               # stuck in the floor, Exposed
const STUCK_MAX := 4.0           # a hold keeps it there, up to this long in all
const RIP := 0.45                # tearing the jaws back out
const KNOCK_LOW := 5.0
const KNOCK_HIGH := 3.0
const SOIL := Color(0.36, 0.28, 0.2)
const BITE_AT := 5.8             # the heads bite the floor this far in front, BITE_SIDE either side (vine_rig.v_bite)
const BITE_SIDE := 1.1

# each height's creak, at the first wind-up's length and the second's
const CUE_LOW := preload("res://audio/sfx/enemy/vine_whip_low.wav")
const CUE_LOW_QUICK := preload("res://audio/sfx/enemy/vine_whip_low_q.wav")
const CUE_HIGH := preload("res://audio/sfx/enemy/vine_whip_high.wav")
const CUE_HIGH_LONG := preload("res://audio/sfx/enemy/vine_whip_high_l.wav")

enum Phase { FIRST_WIND, FIRST, SECOND_WIND, SECOND, BITE, STUCK, RIP }

var _phase := Phase.FIRST_WIND
var _t := 0.0                    # time since the attack started
var _side := 1.0                 # +1: the first sweep starts on your right (`whip_r`), -1 on your left
var _high_first := false         # the first sweep is the high one
var _scrape := 0.0
var _dir := Vector3.FORWARD      # locked aim
var _locked := false
var _resolved := false           # this sweep has met you (hit, dodged or evaded)
var _stuck_t := 0.0
var _third := false              # this is the third sweep (it runs as FIRST_WIND and FIRST again)
var _wind_from := 0.0            # when the first or third wind-up began
var _landed := false             # a sweep hurt you
var _stuck_time := 0.0
var _spray := 0.0

# the timeline, from enter()
var _t_first := 0.0
var _t_second := 0.0
var _t_bite := 0.0


func _init() -> void:
	committed = true
	windup = WIND_STD
	clip_windup = WIND_STD
	dodged_by = ["jump"]


func enter():
	enemy.stop()
	_side = 1.0 if randf() < 0.5 else -1.0
	_high_first = randf() < 0.5
	_t = 0.0
	_third = false
	_landed = false
	_wind_from = 0.0
	_t_first = windup
	_t_second = _t_first + SWEEP + SECOND_WIND
	_t_bite = _t_second + SWEEP + BITE_GAP
	_phase = Phase.FIRST_WIND
	_locked = false
	_resolved = false
	_stuck_t = 0.0
	_stuck_time = 0.0
	_scrape = 0.0
	dodged_by = [_move_for(_high_first)]
	enemy.telegraph(windup)
	enemy.play_attack_anim(("whip_h" if _high_first else "whip_") + ("r" if _side > 0.0 else "l"), windup)
	play_cue(CUE_HIGH_LONG if _high_first else CUE_LOW, -5.0 if _high_first else -4.0)


func _move_for(high: bool) -> String:
	return "slide" if high else "jump"


## Is the sweep now (or being wound up) the high one?
func _high_now() -> bool:
	return _high_first == (_phase <= Phase.FIRST)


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
		Phase.FIRST_WIND:
			_aim(_t_first)
			_wind_tell(delta, (_t - _wind_from) / (_t_first - _wind_from))
			if _t >= _t_first:
				_start_sweep(Phase.FIRST)
		Phase.FIRST:
			_sweep(prev, _t_first, -_side)
			if _t >= _t_first + SWEEP and _third:
				_phase = Phase.BITE
				enemy.strike_in = 99.0
				enemy.play_anim("stuck", 1.0, true)      # (down into the bite from wherever the vines are)
			elif _t >= _t_first + SWEEP:
				_phase = Phase.SECOND_WIND
				_locked = false
				_resolved = false
				dodged_by = [_move_for(not _high_first)]
				enemy.face_lock = Vector3.ZERO           # turns with you while the other vine winds up
				enemy.telegraph(_t_second - _t)
				enemy.winding = maxf(_t_bite - _t, 0.0)
				play_cue(CUE_LOW_QUICK if _high_first else CUE_HIGH, -4.0 if _high_first else -7.0)
		Phase.SECOND_WIND:
			_aim(_t_second)
			_wind_tell(delta, (_t - _t_first - SWEEP) / SECOND_WIND)
			if _t >= _t_second:
				_start_sweep(Phase.SECOND)
		Phase.SECOND:
			_sweep(prev, _t_second, _side)
			if _t >= _t_second + SWEEP and not _landed and goes_on(thrice, WIND_QUICK + SWEEP * 0.5):
				_start_third()
			elif _t >= _t_second + SWEEP:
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


func _start_third() -> void:
	_third = true
	_high_first = randf() < 0.5
	_phase = Phase.FIRST_WIND
	_locked = false
	_resolved = false
	_wind_from = _t
	_t_first = _t + WIND_QUICK
	_t_bite = _t_first + SWEEP + BITE_GAP
	dodged_by = [_move_for(_high_first)]
	enemy.face_lock = Vector3.ZERO
	enemy.telegraph(WIND_QUICK)
	enemy.play_attack_anim(("whip_h" if _high_first else "whip_") + ("r" if _side > 0.0 else "l"), WIND_QUICK)
	enemy.winding = maxf(_t_bite - _t, 0.0)
	play_cue(CUE_HIGH if _high_first else CUE_LOW_QUICK, -7.0 if _high_first else -4.0)


## The wind-up's tell beyond the pose (the plant crouches for low, stretches for high, vine_rig.crouch/rise): a low
## vine scrapes the floor where its head lies, kicking up soil, faster as the sweep nears; a high one sheds leaves.
func _wind_tell(delta: float, u: float) -> void:
	_scrape -= delta
	if _scrape > 0.0 or u < 0.15:
		return
	_scrape = lerpf(0.16, 0.05, clampf(u, 0.0, 1.0))
	var first := _phase == Phase.FIRST_WIND
	var vine := (0 if _side > 0.0 else 1) if first else (1 if _side > 0.0 else 0)
	var head := _vine_head(vine)
	if head == Vector3.INF:
		return
	if _high_now():
		FX.puffs(enemy.get_parent(), head, Color(0.45, 0.55, 0.22, 0.7), 2, 0.6, 0.12)
	else:
		var at := Vector3(head.x, enemy.floor_point().y + 0.1, head.z)
		FX.debris(enemy.get_parent(), at, SOIL, 3, 2.2, 0.11, -9.0, 0.35)
		if randf() < 0.5:
			FX.puffs(enemy.get_parent(), at, Color(SOIL, 0.6), 1, 0.8, 0.2)


## The world position of a vine's head (the bone carrying its lesser trap), or INF without a model.
func _vine_head(v: int) -> Vector3:
	if enemy.model == null:
		return Vector3.INF
	for sk in enemy.model.find_children("*", "Skeleton3D", true, false):
		var b: int = (sk as Skeleton3D).find_bone("W%d_9" % v)
		if b >= 0:
			return (sk as Skeleton3D).global_transform * (sk as Skeleton3D).get_bone_global_pose(b).origin
	return Vector3.INF


## Before the lock the sweep turns with you; DODGE_TIME before it comes it locks, and the model faces it.
func _aim(sweep_at: float) -> void:
	if not _locked:
		_dir = enemy.direction_to_player()
		_dir.y = 0.0
		_dir = _dir.normalized() if _dir.length() > 0.01 else Vector3.FORWARD
		if _t >= sweep_at - MeleeCombo.DODGE_TIME:
			_locked = true
			enemy.face_lock = _dir
	_track(sweep_at, -_side if _phase == Phase.FIRST_WIND else _side)


func _start_sweep(phase: Phase) -> void:
	_phase = phase
	_resolved = false
	if not _locked:
		_locked = true
		enemy.face_lock = _dir
	_spray = 0.0
	Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 1.2 if _high_now() else 1.05)


## The edge's angle from the locked aim, `sign` the way it travels: from -sign * W_HALF to +sign * W_HALF.
func _edge(t: float, start: float, sign: float) -> float:
	var u := clampf((t - start) / SWEEP, 0.0, 1.0)
	return sign * W_HALF * (2.0 * u * u * (3.0 - 2.0 * u) - 1.0)


func _bearing(pos: Vector3) -> float:
	var rel := pos - enemy.global_position
	rel.y = 0.0
	return _dir.signed_angle_to(rel, Vector3.UP)


## Only on this storey: feet from 1 m below its floor to LEVEL_UP above it (a double jump's height),
## so the area, strike_in, the dodges and the hit all ignore a player on another level (Codex review,
## Dec 2026: a jump 8 m above it earned a counter). `pos` is a player position (capsule centre).
const LEVEL_UP := 2.5
func _level_ok(pos: Vector3) -> bool:
	var gap := pos.y - Player.FEET - enemy.floor_point().y
	return gap > -1.0 and gap < LEVEL_UP


func _in_area(pos: Vector3) -> bool:
	if not _level_ok(pos):
		return false
	var rel := pos - enemy.global_position
	rel.y = 0.0
	var reach := HIGH_REACH if _high_now() else REACH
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
	if not _high_now():
		_spray -= get_process_delta_time()
		if _spray <= 0.0:                                # soil kicked up where the vine's head skims the floor
			_spray = 0.05
			var tip := enemy.global_position + _dir.rotated(Vector3.UP, a1) * 6.4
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
	elif not _high_now():
		_low_contact(p)
	else:
		_high_contact(p)


func _low_contact(p: Player) -> void:
	var gap := enemy.height_gap()
	if gap >= CLEAR_HEIGHT:
		# over it from a jump: a counter. Judged like the Sentry's ring (Drayton, Dec 20 2026: the jump dodge wasn't
		# registering consistently; with DODGE_TIME and 0.55 m only a jump 0.14-0.35 s before the sweep counted)
		p.melee.try_dodge(["jump"], JUMP_WINDOW)
	elif gap > -1.0 and enemy.can_see_player():
		if Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, KNOCK_LOW, []):
			_landed = true
			p.add_shake(0.3)


func _high_contact(p: Player) -> void:
	var body := p.get_node("CollisionShape3D") as CollisionShape3D
	var half := (body.shape as CapsuleShape3D).height * 0.5
	var line := enemy.global_position.y + HIGH_Y
	if body.global_position.y + half < line - 0.05:
		# slid or crouched under it: a counter if it was a slide within SLIDE_WINDOW (Drayton, Dec 20 2026: with
		# DODGE_TIME a slide started early kept you safe under it but gave no counter)
		p.melee.try_dodge(["slide"], SLIDE_WINDOW)
		return
	if body.global_position.y - half > line + 0.1:
		return                                           # over it
	if not enemy.can_see_player():
		return
	if Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, KNOCK_HIGH, []):
		_landed = true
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
	if not _third:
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
