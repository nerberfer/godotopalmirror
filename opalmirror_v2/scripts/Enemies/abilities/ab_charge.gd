extends EnemyAbility
class_name AbCharge
## OPALBUSTER - Wrecker charge (Dec 20 2026; the game's first combo breaker, `breaker`: landing it ends your string).
##   WINDUP (WIND_HEAVY 1.75 s, committed, `opal_wreck`: a bellow, two stamps and scrapes, and the breakers' dissonant
##          crystal drone): it rears up and roars, drops low and scrapes its foot, and its crystals burn breaker
##          red (BREAKER_COLOR). Nothing is drawn on the floor (Drayton, Dec 21 2026: a red chevron lane was dropped).
##   RUN:   it barrels at you, slow for a stride (FROM), then faster than you can run (SPEED), the floor shaking harder the
##          nearer it is, its horns down and burning red (Drayton, Dec 24 2026: "the charge is not very threatening"; it ran at
##          one 11 m/s), steering (STEER rad/s) along the navmesh path, so it runs round walls and
##          props between you (Drayton, Dec 21 2026: it ran into whatever stood in its way), quicker (STEER_PATH)
##          while the path bends, until DODGE_TIME before it reaches you, then holds its line. Crystal pillars aren't
##          in the navmesh, so a pillar between you still stops it. Walking can't clear it; a dash or slide out
##          of its path late (a lane exit, like the Scarab's dive) dodges it and primes a counter. Running into it hurts, mid-dash too (no
##          contact dodge), and ends your string.
##          It keeps clear of walls and props on the way (Drayton, Dec 23 2026: "it should path around stuff in the middle of
##          the room and avoid crashing into a wall"): it looks LOOK m ahead, turns to the nearest clear way (_avoid),
##          slower the sharper the turn, and with a wall before it and you not in between it digs in and skids (BRAKE).
##   CRASH: only a CrystalPillar stuns it (Drayton, the same day; its own thrown crystals grow them; the pillar shatters):
##          stunned for STUN s, and a boss Exposed (a hold stops that clock, up to STUN_MAX): bait it into one.
##   SKID:  missing, or pulling up short of a wall, it skids to a halt and turns round, no opening. If it hasn't hit you it
##          wheels about, drives its fists into the floor and comes again (Drayton, Dec 24 2026): RUNS in all, WHEEL s of
##          wind-up on top of the skid.

const SPEED := 16.0
const FROM := 7.0                # m/s it sets off at
const SPEED_UP := 0.55           # s from that to SPEED
const RUNS := 2                  # it comes again after a miss
const WHEEL := 0.95              # s, that wind-up (after the skid: 1.65 s from the miss)
const AGAIN_FROM := 1.05         # s into its wind-up clip that one starts at: fists in the floor
const LAUNCH_AT := 2.0           # s into the clip it launches (opalbuster_rig WRECK_AT)
const AGAIN_MIN := 3.5           # m away you must be for that
const PAST := 2.5                # m past you it pulls up
const RUN_MAX := 1.3             # s at most
const STEER := 2.2               # rad/s it turns toward you while running
const HIT_R := 0.9               # contact: its body radius plus this
const STEER_PATH := 4.0          # rad/s while the path to you bends round something
const LOOK := 6.0                # m ahead it looks for walls and props
const BRAKE := 1.9               # m short of a wall it digs in (its skid takes ~0.9)
const PROBE_R := 0.45            # just inside its body, so a wall it brushes along doesn't count
const ROOM_R := 0.62             # the room it wants on its way round something (its shoulders)
const TURN_ROUND := 8.0          # rad/s it turns to keep clear
const SLOW := 4.5                # m/s at the sharpest of those turns
const ROUND_MORE := 1.2          # s more it may run while it is going round something
const LANE_HALF := 1.2           # judged lane (an exit counter needs your old spot inside it)
const STUN := 2.4
const STUN_MAX := 4.0
const SKID := 0.7
const KNOCK := 14.0
const CRYSTAL := Color(0.95, 0.5, 0.85)
const STONE := Color(0.55, 0.5, 0.55)

const CUE := preload("res://audio/sfx/enemy/opal_wreck.wav")

enum Phase { WINDUP, RUN, STUNNED, SKID }
var _phase := Phase.WINDUP
var _t := 0.0
var _dir := Vector3.FORWARD
var _hit := false
var _locked := false
var _start := Vector3.ZERO
var _stun_t := 0.0
var _stun_time := 0.0
var _skid_v := Vector3.ZERO
var _path_dir := Vector3.ZERO
var _repath := 0.0
var _ran := 0.0                 # s it has been running
var _still := 0.0               # s it has been running on the spot
var steer := STEER
var knock := KNOCK
var _left := 0                   # runs left after this one
var _struck := false             # it hit you
var _step := 0.0                 # s to its next footfall
var _light: OmniLight3D
var _more := 0.0                # of ROUND_MORE
var _rounding := false           # on its way round something (it turns faster and doesn't lock on until lined up)


func _init() -> void:
	windup = WIND_HEAVY
	breaker = true
	committed = true
	dodged_by = []


func enter():
	_left = RUNS - 1
	_wind(windup, 0.0)


## Its wind-up, from `from` s into the clip.
func _wind(time: float, from: float) -> void:
	_phase = Phase.WINDUP
	_t = time
	_struck = false
	_hit = false
	_locked = false
	enemy.stop()
	var m := enemy.model as EnemyModel
	if m:
		m.start_at["wreck_windup"] = from
		m.strike_at["wreck_windup"] = LAUNCH_AT - from
	enemy.play_attack_anim("wreck_windup", time)
	enemy.telegraph(time)
	play_cue(CUE, -2.0, maxf(CUE.get_length() - time, 0.0) if from > 0.0 else 0.0)
	_aim()


## Its feet pulled out from under it.
func hook_open() -> bool:
	return _phase == Phase.RUN

func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			_aim()
			_tint(0.35 + 0.65 * clampf(1.0 - _t / (windup if _left == RUNS - 1 else WHEEL), 0.0, 1.0))
			if _t <= 0.0:
				_launch()
		Phase.RUN:
			if not _hit and enemy.player_alive():   # lands when it reaches you (Enemy.strike_in)
				var to := enemy.player.global_position - enemy.global_position
				to.y = 0.0
				# heading straight at you (or locked): how far along its line; still on its way round: how far
				var ahead := to.dot(_dir) if _locked or not _rounding else to.length()
				enemy.strike_in = _time_to(maxf(ahead - enemy.body_radius - HIT_R, 0.0)) if ahead > -0.5 else 99.0
			else:
				enemy.strike_in = 99.0
			if not _hit and enemy.player_alive():
				var flat := enemy.player.global_position - enemy.global_position
				flat.y = 0.0
				if flat.length() < enemy.body_radius + HIT_R and absf(enemy.height_gap()) < 1.6:
					_hit = true
					_struck = true
					enemy.hit_player(damage_mult, knock)  # a breaker: this ends your string (Enemy.hit_player)
					enemy.player.add_shake(1.0)
				elif _left_lane():
					_hit = true
			if _t <= 0.0:
				_skid()
		Phase.STUNNED:
			if not enemy.is_held():
				_stun_t += delta
			_stun_time += delta
			if _stun_t >= STUN or _stun_time >= STUN_MAX:
				finish()
		Phase.SKID:
			if _t <= 0.0:
				if _comes_again():
					_left -= 1
					_wind(WHEEL, AGAIN_FROM)
				else:
					finish()


func physics_process(delta: float):
	match _phase:
		Phase.RUN:
			_steer(delta)
			if _rounding and _more > 0.0 and not _hit:            # (past you it only runs out)
				_more -= delta
				_t += delta
			enemy.move(_dir, _avoid(delta))
			_ran += delta
			_thunder(delta)
			if _ran > 0.08:
				for i in enemy.get_slide_collision_count():
					var c := enemy.get_slide_collision(i)
					if c.get_collider() is CrystalPillar:
						(c.get_collider() as CrystalPillar).shatter()
						_crash()
						return
				_still = _still + delta if enemy.get_real_velocity().slide(Vector3.UP).length() < 2.0 else 0.0
				var set_on := _locked or _hit or not enemy.player_alive()      # (before that it slows and turns away from walls)
				if _still > 0.3 or _past() or set_on and (enemy.wall_hit_normal().dot(_dir) < -0.7 or _wall_ahead()):
					_skid()
		Phase.SKID:
			_skid_v = _skid_v.move_toward(Vector3.ZERO, 14.0 * delta)
			_grind(delta)
			enemy.move(_skid_v.normalized() if _skid_v.length() > 0.01 else _dir, _skid_v.length())
		_:
			enemy.stop()


## How fast it goes by now, and how long until it has gone `far`.
func _pace(ran: float) -> float:
	return lerpf(FROM, SPEED, smoothstep(0.0, SPEED_UP, ran))


func _time_to(far: float) -> float:
	var t := 0.0
	while far > 0.0 and _ran + t < SPEED_UP:
		far -= _pace(_ran + t) / 60.0
		t += 1.0 / 60.0
	return t + maxf(far, 0.0) / _pace(SPEED_UP)


## It ran by you: it pulls up instead of running the room's length.
func _past() -> bool:
	return enemy.player_alive() and _ran > 0.3 and not _rounding and (_locked or _hit) \
			and (enemy.player.global_position - enemy.global_position).slide(Vector3.UP).dot(_dir) < -PAST


func _comes_again() -> bool:
	if _struck or _left <= 0 or not enemy.player_alive() or enemy.is_held():
		return false
	var gap := enemy.distance_to_player()
	return gap >= AGAIN_MIN and gap <= max_range and absf(enemy.height_gap()) < 1.6


## Every stride shakes the floor, more the nearer it is, and throws up dust and splinters of crystal behind it.
func _thunder(delta: float) -> void:
	if _light == null:
		_light = OmniLight3D.new()
		_light.light_color = BREAKER_COLOR
		_light.omni_range = 6.5
		_light.position.y = 1.4
		enemy.add_child(_light)
	_light.light_energy = 3.2 * clampf(_ran / 0.3, 0.0, 1.0)
	_step -= delta
	if _step > 0.0:
		return
	_step = 0.13
	var lvl := enemy.get_parent()
	var at := enemy.floor_point() - _dir * 0.4 + _dir.cross(Vector3.UP) * randf_range(-0.6, 0.6)
	FX.puffs(lvl, at + Vector3.UP * 0.1, STONE, 4, 1.4, 0.2, -0.5, 0.6)
	FX.debris(lvl, at + Vector3.UP * 0.1, STONE, 5, 3.6, 0.1, -11.0, 0.5)
	FX.burst(lvl, enemy.center() - _dir * 0.5, BREAKER_COLOR.lightened(0.25), 5, 2.5, 0.12, 0.5, 0.4)
	if enemy.player_alive():
		enemy.player.add_shake(0.3 * clampf(1.0 - enemy.distance_to_player() / 11.0, 0.0, 1.0))


## Its claws tear up the floor as it pulls up.
func _grind(delta: float) -> void:
	_step -= delta
	if _step > 0.0 or _skid_v.length() < 2.0:
		return
	_step = 0.08
	var at := enemy.floor_point() + _dir * 0.5 + _dir.cross(Vector3.UP) * randf_range(-0.7, 0.7) + Vector3.UP * 0.1
	FX.debris(enemy.get_parent(), at, STONE, 5, 3.0, 0.1, -11.0, 0.5)
	FX.puffs(enemy.get_parent(), at, STONE, 3, 1.0)


func _unlit() -> void:
	if is_instance_valid(_light):
		_light.queue_free()
	_light = null


func _aim() -> void:
	var d := _way_round()                         # round a corner, it sets off along the way round
	if d == Vector3.ZERO:
		d = enemy.direction_to_player()
	d.y = 0.0
	if d.length() > 0.01:
		_dir = d.normalized()


## Nothing in the way: the path runs straight at you (so it may lock on and you can dodge it).
func _direct() -> bool:
	var to := enemy.player.global_position - enemy.global_position
	to.y = 0.0
	return _path_dir == Vector3.ZERO or to.length() < 0.1 or _path_dir.angle_to(to.normalized()) <= 0.2


## The navmesh's next step toward you, flat; ZERO when there's no path from here (off the navmesh: the next
## point would be on some other floor).
func _way_round() -> Vector3:
	enemy.nav.target_position = enemy.player.global_position
	var d := enemy.nav.get_next_path_position() - enemy.global_position
	if absf(d.y) > 1.5:
		return Vector3.ZERO
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else Vector3.ZERO


## While running it turns toward you, until you're DODGE_TIME away (then it holds its line) or it's past you.
func _steer(delta: float) -> void:
	if _locked or _hit or not enemy.player_alive():
		return
	var want := enemy.player.global_position - enemy.global_position
	want.y = 0.0
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.1
		_path_dir = _way_round()
	if not _direct():
		_rounding = true                             # something stands between: follow the way round it
	elif want.length() > 0.1 and _dir.angle_to(want.normalized()) < 0.2:
		_rounding = false                            # round it and lined up on you again
	if enemy.strike_in < MeleeCombo.DODGE_TIME and not _rounding:
		_locked = true
		enemy.face_lock = _dir
		return
	if want.length() < 0.1 or (want.dot(_dir) < 0.0 and not _rounding):
		return
	var rate := STEER_PATH if _rounding else steer
	if not _direct():
		want = _path_dir
	var ang := _dir.signed_angle_to(want.normalized(), Vector3.UP)
	_dir = _dir.rotated(Vector3.UP, clampf(ang, -rate * delta, rate * delta)).normalized()
	enemy.face_lock = _dir


## Turns it to the nearest clear way to where it is going; returns how fast it may go. Its line held, it only runs.
func _avoid(delta: float) -> float:
	var pace := _pace(_ran)
	if _locked or _hit or not enemy.player_alive():
		return pace
	var to := (enemy.player.global_position - enemy.global_position).slide(Vector3.UP)
	var want := _path_dir if _rounding and _path_dir != Vector3.ZERO else to.normalized()
	var look := minf(LOOK, maxf(to.length() - 0.5, 0.5))         # (nothing beyond you matters yet)
	if _clear(_dir, look, ROOM_R) >= look and (not _rounding or _dir.angle_to(want) < 0.3):
		return pace
	var best := _best_way(want, look, ROOM_R)
	if best == Vector3.ZERO:                                     # (tight: anything it fits through)
		best = _best_way(want, look, PROBE_R)
	if best == Vector3.ZERO:
		best = want
	var ang := _dir.signed_angle_to(best, Vector3.UP)
	_dir = _dir.rotated(Vector3.UP, clampf(ang, -TURN_ROUND * delta, TURN_ROUND * delta)).normalized()
	enemy.face_lock = _dir
	return clampf(_clear(_dir, 2.0, PROBE_R) * 6.0, SLOW * 0.6, lerpf(pace, minf(SLOW, pace), clampf(absf(ang) / 0.8, 0.0, 1.0)))


## The way nearest `want` with `look` m free for a body `r` wide, else the freest; ZERO if it is hemmed in.
func _best_way(want: Vector3, look: float, r: float) -> Vector3:
	var best := Vector3.ZERO
	var room := 0.3
	for i in 13:                                                 # want, then 12 degrees either side, 24...
		var d := want.rotated(Vector3.UP, deg_to_rad(12.0) * ceilf(i * 0.5) * (1.0 if i % 2 else -1.0))
		var c := _clear(d, look, r)
		if c > room + 0.3:
			room = c
			best = d
		if c >= look:
			break
	return best


## A wall or prop close ahead that it can't miss: not a crystal, and you don't stand before it.
func _wall_ahead() -> bool:
	var free := _clear(_dir, BRAKE, PROBE_R, true)
	if free >= BRAKE:
		return false
	var to := (enemy.player.global_position - enemy.global_position).slide(Vector3.UP) if enemy.player_alive() else Vector3.ZERO
	return _hit or to.dot(_dir) <= 0.0 or to.dot(_dir) > free + PROBE_R or absf(to.dot(_dir.cross(Vector3.UP))) > LANE_HALF


## Metres free along `dir` (up to `far`) for a body `r` wide, above what it can step over. Crystals don't count, nor do ramps
## or, with `head_on`, walls it would only brush along.
func _clear(dir: Vector3, far: float, r: float, head_on: bool = false) -> float:
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	q.transform.origin = enemy.floor_point() + Vector3.UP * (0.3 + 0.9)
	q.motion = dir * far
	var skip: Array[RID] = [enemy.get_rid()]
	for n in enemy.get_tree().get_nodes_in_group("CrystalPillar"):
		skip.append((n as CollisionObject3D).get_rid())
	q.exclude = skip
	var space := enemy.get_world_3d().direct_space_state
	var k := space.cast_motion(q)
	if k[1] >= 1.0:
		return far
	q.transform.origin += q.motion * k[1]
	q.motion = Vector3.ZERO
	q.margin = 0.04
	var hit := space.get_rest_info(q)
	if not hit.is_empty():
		var n: Vector3 = hit.normal
		if n.y > 0.6 or head_on and n.slide(Vector3.UP).normalized().dot(dir) > -0.55:
			return far
	return far * k[0]


func _launch() -> void:
	if not enemy.player_alive():
		finish()
		return
	_phase = Phase.RUN
	_t = RUN_MAX
	_repath = 0.0
	_more = ROUND_MORE
	_still = 0.0
	_ran = 0.0
	_step = 0.0
	_path_dir = _way_round()
	_rounding = not _direct()
	_start = enemy.global_position
	enemy.unstoppable = true
	enemy.winding = 0.0
	enemy.face_lock = _dir
	var to := enemy.player.global_position - enemy.global_position
	to.y = 0.0
	var ahead := to.dot(_dir) if not _rounding else to.length()
	enemy.strike_in = _time_to(maxf(ahead - enemy.body_radius - HIT_R, 0.0))    # the wind-up's countdown is over: now distance
	enemy.play_anim("charge", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.8)
	Sfx.play_at("whoosh_heavy", enemy.center(), 0.0, 0.75)


## A lane exit: your last dash or slide started in its path, it has reached that spot, and you are clear of it.
func _left_lane() -> bool:
	var melee := enemy.player.melee
	if not melee.can_evade():
		return false
	var o := melee.move_origin - enemy.global_position
	o.y = 0.0
	var side := _dir.cross(Vector3.UP)
	if o.dot(_dir) > enemy.body_radius + HIT_R or absf(o.dot(side)) > LANE_HALF + 0.4:
		return false                                  # not reached your old spot yet, or it wasn't in the lane
	var now := enemy.player.global_position - enemy.global_position
	now.y = 0.0
	if now.length() < enemy.body_radius + HIT_R + 0.2:
		return false
	return melee.try_evade()


func _crash() -> void:
	_phase = Phase.STUNNED
	_unlit()
	_stun_t = 0.0
	_stun_time = 0.0
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.calm(0.15)
	_tint(0.0)
	enemy.play_anim("stunned", 1.0, true)
	if enemy.boss:                               # only bosses are Exposed by their own attacks
		enemy.expose_weak(STUN)
	var at := enemy.center() + _dir * enemy.body_radius
	FX.debris(enemy.get_parent(), at, STONE, 18, 4.0)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.5, CRYSTAL, 10, 3.5, 0.12)
	FX.puffs(enemy.get_parent(), enemy.floor_point() + _dir * 0.6, STONE, 8, 1.5)
	if enemy.player_alive() and enemy.distance_to_player() < 12.0:
		enemy.player.add_shake(0.5)


func _skid() -> void:
	_phase = Phase.SKID
	_unlit()
	_t = SKID
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.calm(0.2)
	_tint(0.0)
	_skid_v = _dir * minf(_pace(_ran) * 0.45, 6.0)
	enemy.play_anim("land", 1.0, true)
	FX.dust_ring(enemy.get_parent(), enemy.floor_point(), 0.6)


## The crystals burn breaker red as the wind-up builds.
func _tint(k: float) -> void:
	var m := enemy.model as EnemyModel
	if m:
		var c := BREAKER_COLOR
		c.a = k
		m.glow_tint = c


func exit():
	super.exit()
	_unlit()
	_tint(0.0)
	enemy.play_anim(enemy.idle_anim)
