extends EnemyAbility
class_name AbRampage
## OPALBUSTER - Rampage (Dec 20 2026; Amethyst, floors 5-6). Three committed club blows in one flowing move, each read
## from its wind-up and each asking for a different move, then an opening:
##   1. SLAM  - both fists go straight up over its head as it stamps toward you (WIND_STD, `opal_slam_cue`), it bounds in
##              and they come down into the floor in front of it: a strip SLAM_HALF either side of its aim, SLAM_REACH
##              long. Dash or slide sideways out of the strip to counter. Running into it, a dash included, hurts.
##   2. LOW   - its left fist never leaves the floor: it is dragged round behind it, spitting sparks (GAP_LOW,
##              `opal_low_cue`), then ripped across the front at the shins from its left to its right: jump it to counter.
##   3. HIGH  - that swing carries it round: arms flung wide, a roar (GAP_HIGH, `opal_high_cue`), then the right
##              club hooks across at head height (HIGH_Y): slide or crouch under it to counter.
##   4. REEL  - the haymaker carries it round and it overbalances: dazed for REEL s, not Exposed, (a hold stops that
##              clock, up to REEL_MAX), then it gathers itself.
## Sometimes (`fourth`), if none of the three hurt you, both fists go up once more (AbSlam, `ends_combo`) and the reel comes after that.
## Which club is coming (Drayton, Dec 23 2026: "it is hard to read. can we take the visual effects from the work on it's boss"):
## as each blow winds up its club heats up, lights the floor and leaves a trail (ClubGlow); the slam cracks the floor; the low
## club drags sparks, then a wave of crystal follows it round (ClubWave).
## A dash or slide out of a sweep's area is an exit counter too. Backing off doesn't work: it stays on you
## (physics_process). So nobody else attacks meanwhile (`alone`, Enemy.floor_taken). The counter primed by the first dodge waits for the rest
## (MeleeCombo.keep_counter), so dodging all three chains into ONE counter that carries every move you dodged with
## (MeleeCombo._chain_dodges: each adds to the combo). The Vine Lasher's whip asked for jump then duck; this
## adds the sidestep in front. The model's `rampage` clip follows this timeline: keep opalbuster_rig.R_* in step.

const SLAM_REACH := 3.5          # the club lands ~2.4 m out (1.9 m in the model, x its model_scale 1.25); plus your width and its follow-through
const SLAM_HALF := 1.0           # half the strip's width (plus yours)
# The three come about a beat apart, 0.9 to 1 s from one to the next (Drayton, Dec 24 2026, picked "One flowing 3-hit combo"; WIND_QUICK
# after each blow's end before, 1.1 to 1.3 s, so it read as three attacks)
const GAP_LOW := 0.7             # the slam to the low sweep's start (opalbuster_rig.R_GAP_LOW)
const GAP_HIGH := 0.55           # the low sweep's end to the haymaker's start (R_GAP_HIGH)
const SWEEP := 0.42              # each sweep (opalbuster_rig.R_SWEEP)
const W_HALF := deg_to_rad(75.0) # each sweep runs from W_HALF on one side to W_HALF on the other
const REACH := 3.8               # the clubs reach ~2.6-3.1 m from its middle (model_scale 1.25); plus your width
const CLEAR_HEIGHT := 0.55       # feet this high clear the low sweep (the Vine Lasher's)
const HIGH_Y := 1.6              # the haymaker's line above its feet (the Toad's tongue and the Lasher's high whip)
const REEL := 1.8                # overbalanced (not Exposed since Dec 23 2026, Drayton: only running into a crystal exposes it)
const REEL_MAX := 3.2            # a hold keeps it there, up to this long in all
const STAMP := Vector2(0.2, 0.6) # s into the slam's wind-up that it stamps toward you, if you're further than...
const NEAR := 3.4               # ... this
const STEP_IN := 0.4             # s before a blow comes it bounds or strides in with it...
const STEP_IN_TO := 2.9          # ... to here
const LUNGE := 16.0              # ... at most this fast (m/s): neither running nor dashing straight back gets you away
const FOLLOW := 10.0             # m/s it runs after you between blows and while a sweep crosses
const SLAM_LOCK := 0.22          # s before the slam its aim locks, too late to walk out of the strip; a dash or slide in time locks it at once
const FOURTH_NEAR := 5.0         # m: a fourth blow comes only if you are this near
const TRAIL := 0.3               # s a club's path stays in the air
const SCAR := 1.0                # s the floor stays cracked where the slam came down
const KNOCK_SLAM := 6.0
const KNOCK_LOW := 5.0
const KNOCK_HIGH := 4.0
const CRYSTAL := Color(0.95, 0.5, 0.85)
const STONE := Color(0.5, 0.42, 0.5)

const CUE_SLAM := preload("res://audio/sfx/enemy/opal_slam_cue.wav")
const CUE_LOW := preload("res://audio/sfx/enemy/opal_low_cue.wav")
const CUE_HIGH := preload("res://audio/sfx/enemy/opal_high_cue.wav")

enum Phase { SLAM_WIND, LOW_WIND, LOW, HIGH_WIND, HIGH, REEL }

@export var fourth := 0.35
var reel_next := false           # back from the fourth blow: straight to the reel
var _hp := 0.0                   # your health as it began
var reach_k := 1.0               # a bigger body's reach (AbDuel)
var _phase := Phase.SLAM_WIND
var _t := 0.0                    # time since the attack started
var _dir := Vector3.FORWARD      # locked aim
var _locked := false
var _resolved := false           # this blow has met you (hit, dodged or evaded)
var _reel_t := 0.0
var _reel_time := 0.0
var _spark := 0.0
var glow: ClubGlow               # which club is coming
var _wave: ClubWave
var _wind_from := 0.0            # when this blow's wind-up began, from enter()

# the timeline, from enter()
var _t_slam := 0.0
var _t_low := 0.0
var _t_high := 0.0
var _t_end := 0.0


func _init() -> void:
	committed = true
	alone = true
	windup = WIND_STD
	dodged_by = []


func enter():
	enemy.stop()
	if reel_next:
		reel_next = false
		_reel()
		return
	_hp = enemy.player.health_component.health if enemy.player_alive() else 0.0
	_t = 0.0
	_t_slam = windup
	_t_low = _t_slam + GAP_LOW
	_t_high = _t_low + SWEEP + GAP_HIGH
	_t_end = _t_high + SWEEP
	_phase = Phase.SLAM_WIND
	_locked = false
	_resolved = false
	dodged_by = []
	enemy.telegraph(windup)
	enemy.play_attack_anim("rampage", windup)
	play_cue(CUE_SLAM, -4.0)
	if glow == null and enemy.model is EnemyModel:
		glow = ClubGlow.new()
		glow.trail = TRAIL
		enemy.add_child(glow)
		glow.setup(enemy.model as EnemyModel)
	_heat("RL", 0.0, _t_slam, 0.1)


## The club `side` heats up for the blow that comes at `at`, and leaves a trail for `swing` s.
func _heat(side: String, from: float, at: float, swing: float) -> void:
	_wind_from = from
	if glow:
		glow.charge(side, at - from, swing)


## When the blow being wound up comes, from enter().
func _due() -> float:
	return {Phase.SLAM_WIND: _t_slam, Phase.LOW_WIND: _t_low, Phase.HIGH_WIND: _t_high}.get(_phase, 0.0)


## How much nearer it will step before the blow comes.
func _step_left() -> float:
	return clampf(enemy.distance_to_player() - STEP_IN_TO, 0.0, LUNGE * clampf(_due() - _t, 0.0, STEP_IN))


## It stays on you (Drayton, Dec 23 2026: "can we have him stay on you so you aren't able to back off and are forced to dodge
## the combo?"), and it only moves with a foot off the floor in the clip: a stamp toward you as its fists go up, a bound in with
## the slam, a stride into each sweep.
func physics_process(_delta: float):
	if _phase == Phase.REEL or not enemy.player_alive():
		enemy.stop()
		return
	if _phase in [Phase.LOW, Phase.HIGH]:
		_close_in(0.1, FOLLOW)
		return
	var left := _due() - _t
	var far := enemy.distance_to_player()
	if left < STEP_IN:
		_close_in(left * 0.5, LUNGE)       # (there early, so stepping back at the last moment is no use)
	elif _phase == Phase.SLAM_WIND and _t > STAMP.x and _t < STAMP.y and far > NEAR:
		enemy.move(enemy.direction_to_player() if enemy.can_see_player() else enemy.path_direction_to_player(), minf((far - NEAR) * 12.0, FOLLOW))
	else:
		enemy.stop()


## Along its aim to STEP_IN_TO m from you within `time` s, at `top` m/s at most.
func _close_in(time: float, top: float) -> void:
	var way := _dir if _locked else enemy.direction_to_player().slide(Vector3.UP).normalized()
	var gap := (enemy.player.global_position - enemy.global_position).dot(way) - STEP_IN_TO
	if gap > 0.05 and not _resolved:
		enemy.move(way, minf(gap / maxf(time, 0.03), top))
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
			_aim(_t_slam, SLAM_LOCK)
			_track_slam()
			if _t >= _t_slam:
				_slam()
				_scar(1.9, SCAR)
				_phase = Phase.LOW_WIND
				_next(CUE_LOW, -5.0, ["jump"], _t_low)
				_heat("L", _t, _t_low, SWEEP)
		Phase.LOW_WIND:
			_aim(_t_low)
			_track(_t_low, -1.0)
			if _t - _wind_from > 0.1:
				_drag(delta)                     # (its left fist never left the floor)
			if _t >= _t_low:
				_start_sweep(Phase.LOW)
		Phase.LOW:
			_sweep(prev, _t_low, -1.0)
			_drag(delta)
			if _t >= _t_low + SWEEP:
				_phase = Phase.HIGH_WIND
				_next(CUE_HIGH, -7.0, ["slide"], _t_high)
				_heat("R", _t, _t_high, SWEEP)
		Phase.HIGH_WIND:
			_aim(_t_high)
			_track(_t_high, 1.0)
			if _t >= _t_high:
				_start_sweep(Phase.HIGH)
		Phase.HIGH:
			_sweep(prev, _t_high, 1.0)
			if _t >= _t_end:
				var slam := enemy.state_machine.get_node_or_null("Slam") as AbSlam
				if slam and enemy.player_alive() and enemy.player.health_component.health >= _hp and enemy.distance_to_player() < FOURTH_NEAR \
						and goes_on(fourth, slam.windup, slam):
					_cd = cooldown
					slam.ends_combo = true
					emit_signal("Transitioned", self, "Slam")
				else:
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
	play_cue(cue, db, cue.get_length() - (at - _t))      # (its end on the blow)


## Before the lock the blow turns with you; `lock` s before it comes it locks (or as soon as you dash or slide in time to counter), and the model faces it.
func _aim(at: float, lock: float = MeleeCombo.DODGE_TIME) -> void:
	if _locked:
		return
	_dir = enemy.direction_to_player()
	_dir.y = 0.0
	_dir = _dir.normalized() if _dir.length() > 0.01 else Vector3.FORWARD
	var m: MeleeCombo = enemy.player.melee
	var early := m.can_evade() and at - _t + m._last_move_ago <= m._dodge_time()
	if _t >= at - lock or early:
		_locked = true
		enemy.face_lock = _dir


# ---------------------------------------------------------------- the slam
func _in_strip(pos: Vector3, more: float = 0.0) -> bool:
	if not _level_ok(pos):
		return false
	var rel := pos - enemy.global_position
	rel.y = 0.0
	var along := rel.dot(_dir)
	return along > -0.3 and along <= SLAM_REACH * reach_k + more and absf(rel.dot(_dir.cross(Vector3.UP))) <= SLAM_HALF + 0.4


func _track_slam() -> void:
	var p := enemy.player
	enemy.strike_in = maxf(_t_slam - _t, 0.0) if p and _in_strip(p.global_position, _step_left()) else 99.0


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


## A patch of floor cracked by the blow, `far` m in front of it, for `time` s.
func _scar(far: float, time: float) -> void:
	var n := Node3D.new()
	enemy.get_parent().add_child(n)
	n.global_position = enemy.floor_point() + _dir * far
	OpalPillar.floor_cracks(n, 2.6).set_shader_parameter("power", 0.8)
	n.get_tree().create_timer(time).timeout.connect(n.queue_free)


## The left club in the floor: sparks and chips where it is.
func _drag(delta: float) -> void:
	_spark -= delta
	if _spark > 0.0 or glow == null:
		return
	_spark = 0.05
	var at := glow.fist("L", enemy.floor_point())
	at.y = enemy.floor_point().y + 0.12
	FX.burst(enemy.get_parent(), at, PillarBeam.PINK, 4, 4.5, 0.1, -7.0, 0.4)
	FX.debris(enemy.get_parent(), at, STONE, 2, 3.0, 0.12, -9.0, 0.4)


# ---------------------------------------------------------------- the sweeps
func _start_sweep(phase: Phase) -> void:
	_phase = phase
	_resolved = false
	if not _locked:
		_locked = true
		enemy.face_lock = _dir
	if phase == Phase.LOW:
		_wave = ClubWave.start(enemy.get_parent(), enemy.floor_point(), _dir, W_HALF, REACH)
		_wave.get_tree().create_timer(SWEEP + 0.6).timeout.connect(_wave.queue_free)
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


func _in_area(pos: Vector3, more: float = 0.0) -> bool:
	if not _level_ok(pos):
		return false
	var rel := pos - enemy.global_position
	rel.y = 0.0
	return rel.length() <= REACH * reach_k + more and absf(_bearing(pos)) <= W_HALF + 0.15


## strike_in: the time until the club reaches your bearing (99 when it can't).
func _track(start: float, sign: float) -> void:
	var p := enemy.player
	if p == null or not _in_area(p.global_position, _step_left()) or _resolved:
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
	if _phase == Phase.LOW and is_instance_valid(_wave):
		_wave.pass_over(a0, a1, enemy.floor_point())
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


func exit():
	if glow:
		glow.off()
	enemy.play_anim(enemy.idle_anim)
	super.exit()
