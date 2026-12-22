extends EnemyAbility
class_name AbRampage
## OPALBUSTER - Rampage (Dec 20 2026; Amethyst, floors 5-6). Three committed club blows a beat apart, each read
## from its wind-up and each asking for a different move, then an opening:
##   1. SLAM  - the right club goes up over its head (WIND_STD, `opal_slam_cue`) and comes down into the floor in
##              front of it: a strip SLAM_HALF either side of its aim, SLAM_REACH long. Dash or slide sideways out
##              of the strip to counter. Running into it, a dash included, hurts.
##   2. LOW   - the body turns and the left club drops low behind it (WIND_QUICK, `opal_low_cue`: the ring bends
##              down), then sweeps across the front at the shins from its left to its right: jump it to counter.
##   3. HIGH  - the right club rears up on its right side (WIND_QUICK, `opal_high_cue`: the ring bends up) and
##              hooks back across at head height (HIGH_Y): slide or crouch under it to counter.
##   4. REEL  - the haymaker carries it round and it overbalances: dazed and Exposed for REEL s (a hold stops that
##              clock, up to REEL_MAX), then it gathers itself.
## A dash or slide out of a sweep's area is an exit counter too. Backing out of reach is safe but gives nothing,
## and it creeps after you while it winds up. The counter primed by the first dodge waits for the rest
## (MeleeCombo.keep_counter), so dodging all three chains into ONE counter that carries every move you dodged with
## (MeleeCombo._dodge_moves: they count toward Full Circle). The Vine Lasher's whip asked for jump then duck; this
## adds the sidestep in front. The model's `rampage` clip follows this timeline: keep opalbuster_rig.R_* in step.

const SLAM_REACH := 3.5          # the club lands ~2.4 m out (1.9 m in the model, x its model_scale 1.25); plus your width and its follow-through
const SLAM_HALF := 1.0           # half the strip's width (plus yours)
const GAP := WIND_QUICK          # one blow's end to the next one's start (opalbuster_rig.R_GAP)
const SWEEP := 0.42              # each sweep (opalbuster_rig.R_SWEEP)
const W_HALF := deg_to_rad(75.0) # each sweep runs from W_HALF on one side to W_HALF on the other
const REACH := 3.8               # the clubs reach ~2.6-3.1 m from its middle (model_scale 1.25); plus your width
const CLEAR_HEIGHT := 0.55       # feet this high clear the low sweep (the Vine Lasher's)
const HIGH_Y := 1.6              # the haymaker's line above its feet (the Toad's tongue and the Lasher's high whip)
const REEL := 1.8                # overbalanced and Exposed
const REEL_MAX := 3.2            # a hold keeps it there, up to this long in all
const CREEP := 1.2               # m/s it shuffles after you while winding up, when you're out of reach
const CREEP_FROM := 2.7          # ...further than this
const KNOCK_SLAM := 6.0
const KNOCK_LOW := 5.0
const KNOCK_HIGH := 4.0
const CRYSTAL := Color(0.95, 0.5, 0.85)
const STONE := Color(0.5, 0.42, 0.5)

const CUE_SLAM := preload("res://audio/sfx/enemy/opal_slam_cue.wav")
const CUE_LOW := preload("res://audio/sfx/enemy/opal_low_cue.wav")
const CUE_HIGH := preload("res://audio/sfx/enemy/opal_high_cue.wav")

enum Phase { SLAM_WIND, LOW_WIND, LOW, HIGH_WIND, HIGH, REEL }

var reach_k := 1.0               # a bigger body's reach (AbClubs)
var _phase := Phase.SLAM_WIND
var _t := 0.0                    # time since the attack started
var _dir := Vector3.FORWARD      # locked aim
var _locked := false
var _resolved := false           # this blow has met you (hit, dodged or evaded)
var _reel_t := 0.0
var _reel_time := 0.0
var _spray := 0.0

# the timeline, from enter()
var _t_slam := 0.0
var _t_low := 0.0
var _t_high := 0.0
var _t_end := 0.0


func _init() -> void:
	committed = true
	windup = WIND_STD
	dodged_by = []


func enter():
	enemy.stop()
	_t = 0.0
	_t_slam = windup
	_t_low = _t_slam + GAP
	_t_high = _t_low + SWEEP + GAP
	_t_end = _t_high + SWEEP
	_phase = Phase.SLAM_WIND
	_locked = false
	_resolved = false
	dodged_by = []
	enemy.telegraph(windup)
	enemy.play_attack_anim("rampage", windup)
	play_cue(CUE_SLAM, -4.0)


func physics_process(_delta: float):
	var creeping := _phase in [Phase.SLAM_WIND, Phase.LOW_WIND, Phase.HIGH_WIND] and not _locked \
			and enemy.player_alive() and enemy.distance_to_player() > CREEP_FROM
	if creeping:
		var d := enemy.direction_to_player()
		d.y = 0.0
		enemy.move(d.normalized(), CREEP)
	else:
		enemy.stop()


func process(delta: float):
	if not enemy.player_alive() and _phase < Phase.REEL:
		finish()
		return
	var prev := _t
	_t += delta
	# the clip is timed to this: keep `winding` up until the haymaker ends so a hold never slows it
	enemy.winding = maxf(_t_end - _t, 0.0) if _phase < Phase.REEL else 0.0
	if _phase in [Phase.LOW_WIND, Phase.LOW, Phase.HIGH_WIND, Phase.HIGH]:
		enemy.player.melee.keep_counter()            # a counter from an earlier blow waits for the rest
	match _phase:
		Phase.SLAM_WIND:
			_aim(_t_slam)
			_track_slam()
			if _t >= _t_slam:
				_slam()
				_phase = Phase.LOW_WIND
				_next(CUE_LOW, -5.0, ["jump"], _t_low)
		Phase.LOW_WIND:
			_aim(_t_low)
			_track(_t_low, -1.0)
			if _t >= _t_low:
				_start_sweep(Phase.LOW)
		Phase.LOW:
			_sweep(prev, _t_low, -1.0)
			if _t >= _t_low + SWEEP:
				_phase = Phase.HIGH_WIND
				_next(CUE_HIGH, -7.0, ["slide"], _t_high)
		Phase.HIGH_WIND:
			_aim(_t_high)
			_track(_t_high, 1.0)
			if _t >= _t_high:
				_start_sweep(Phase.HIGH)
		Phase.HIGH:
			_sweep(prev, _t_high, 1.0)
			if _t >= _t_end:
				_reel()
		Phase.REEL:
			if not enemy.is_held():
				_reel_t += delta
			_reel_time += delta
			if _reel_t >= REEL or _reel_time >= REEL_MAX:
				finish()


## The next blow's wind-up: it turns with you again, with its own cue and its own dodge.
func _next(cue: AudioStream, db: float, dodges: Array[String], at: float) -> void:
	_locked = false
	_resolved = false
	dodged_by = dodges
	enemy.face_lock = Vector3.ZERO
	enemy.telegraph(at - _t)
	enemy.winding = maxf(_t_end - _t, 0.0)
	play_cue(cue, db)


## Before the lock the blow turns with you; DODGE_TIME before it comes it locks, and the model faces it.
func _aim(at: float) -> void:
	if _locked:
		return
	_dir = enemy.direction_to_player()
	_dir.y = 0.0
	_dir = _dir.normalized() if _dir.length() > 0.01 else Vector3.FORWARD
	if _t >= at - MeleeCombo.DODGE_TIME:
		_locked = true
		enemy.face_lock = _dir


# ---------------------------------------------------------------- the slam
func _in_strip(pos: Vector3) -> bool:
	if not _level_ok(pos):
		return false
	var rel := pos - enemy.global_position
	rel.y = 0.0
	var along := rel.dot(_dir)
	return along > -0.3 and along <= SLAM_REACH * reach_k and absf(rel.dot(_dir.cross(Vector3.UP))) <= SLAM_HALF + 0.4


func _track_slam() -> void:
	var p := enemy.player
	enemy.strike_in = maxf(_t_slam - _t, 0.0) if p and _in_strip(p.global_position) else 99.0


func _slam() -> void:
	_locked = true
	enemy.face_lock = _dir
	enemy.strike_in = 99.0
	var at := enemy.floor_point() + _dir * 1.9 * reach_k
	FX.dust_ring(enemy.get_parent(), at, 1.0)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.2, STONE, 14, 4.0, 0.15, -10.0, 0.55)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.3, CRYSTAL, 6, 3.5, 0.12, -10.0, 0.5)
	Sfx.play_at("golem_stomp", at, 2.0, 0.9)
	var p: Player = enemy.player
	if enemy.distance_to_player() < 8.0:
		p.add_shake(0.45)
	if _in_strip(p.global_position):
		if enemy.height_gap() < 1.2 and enemy.can_see_player():
			Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, KNOCK_SLAM, [])
	elif p.melee.can_evade() and _in_strip(p.melee.move_origin):
		p.melee.try_evade()                          # dashed or slid out of the strip in time: a counter


# ---------------------------------------------------------------- the sweeps
func _start_sweep(phase: Phase) -> void:
	_phase = phase
	_resolved = false
	if not _locked:
		_locked = true
		enemy.face_lock = _dir
	_spray = 0.0
	Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 0.9 if phase == Phase.LOW else 1.05)


## The club's angle from the locked aim, `sign` the way it travels: from -sign * W_HALF to +sign * W_HALF.
## The low sweep (left club) runs from its left to its right (sign -1), the haymaker (right club) back (sign +1).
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
	return rel.length() <= REACH * reach_k and absf(_bearing(pos)) <= W_HALF + 0.15


## strike_in: the time until the club reaches your bearing (99 when it can't).
func _track(start: float, sign: float) -> void:
	var p := enemy.player
	if p == null or not _in_area(p.global_position) or _resolved:
		enemy.strike_in = 99.0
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
		if _spray <= 0.0:                                # grit and chips kicked up where the club skims the floor
			_spray = 0.05
			var tip := enemy.global_position + _dir.rotated(Vector3.UP, a1) * 2.0
			FX.debris(enemy.get_parent(), tip + Vector3.UP * 0.15, STONE, 3, 2.5, 0.12, -9.0, 0.4)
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
	var half := atan2(0.45, maxf(rel.length(), 0.5))    # your width, as an angle from the Opalbuster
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


# ---------------------------------------------------------------- the opening
func _reel() -> void:
	_phase = Phase.REEL
	_reel_t = 0.0
	_reel_time = 0.0
	enemy.winding = 0.0
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.play_anim("stunned", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.7)
	enemy.expose_weak(REEL)


func exit():
	enemy.play_anim(enemy.idle_anim)
	super.exit()
