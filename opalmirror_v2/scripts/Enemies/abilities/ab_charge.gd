extends EnemyAbility
class_name AbCharge
## OPALBUSTER - Wrecker charge (Dec 20 2026; the game's first combo breaker, `breaker`: landing it ends your string).
##   WINDUP (WIND_HEAVY 2.0 s, committed, `opal_wreck`: a bellow, two stamps and scrapes, and the breakers' dissonant
##          crystal drone): it rears up and roars, drops low and scrapes its foot, and its crystals burn breaker
##          red (BREAKER_COLOR). Nothing is drawn on the floor (Drayton, Dec 21 2026: a red chevron lane was dropped).
##   RUN:   it barrels at you at SPEED, steering (STEER rad/s) along the navmesh path, so it runs round walls and
##          props between you (Drayton, Dec 21 2026: it ran into whatever stood in its way), quicker (STEER_PATH)
##          while the path bends, until DODGE_TIME before it reaches you, then holds its line. Crystal pillars aren't
##          in the navmesh, so a pillar between you still stops it. Walking can't clear it; a dash or slide out
##          of its path late (a lane exit, like the Scarab's dive) dodges it and primes a counter. Running into it hurts, mid-dash too (no
##          contact dodge), and ends your string.
##   CRASH: if it runs into a wall or a CrystalPillar (its own thrown crystals grow them; the pillar shatters) it is
##          stunned and Exposed for STUN s (a hold stops that clock, up to STUN_MAX): bait it into one.
##   SKID:  missing with nothing to stop it, it skids to a halt and turns round, no opening.

const SPEED := 11.0
const RUN_MAX := 1.3             # s at most
const STEER := 1.8               # rad/s it turns toward you while running
const HIT_R := 0.9               # contact: its body radius plus this
const STEER_PATH := 4.0          # rad/s while the path to you bends round something
const LANE_HALF := 1.2           # judged lane (an exit counter needs your old spot inside it)
const STUN := 2.4
const STUN_MAX := 4.0
const SKID := 0.7
const KNOCK := 10.0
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
var _rounding := false           # on its way round something (it turns faster and doesn't lock on until lined up)


func _init() -> void:
	windup = WIND_HEAVY
	breaker = true
	committed = true
	dodged_by = []


func enter():
	_phase = Phase.WINDUP
	_t = windup
	_hit = false
	_locked = false
	enemy.stop()
	enemy.play_attack_anim("wreck_windup", windup)
	enemy.telegraph(windup)
	play_cue(CUE, -2.0)
	_aim()


func process(delta: float):
	_t -= delta
	match _phase:
		Phase.WINDUP:
			_aim()
			_tint(0.35 + 0.65 * clampf(1.0 - _t / windup, 0.0, 1.0))
			if _t <= 0.0:
				_launch()
		Phase.RUN:
			if not _hit and enemy.player_alive():   # lands when it reaches you (Enemy.strike_in)
				var to := enemy.player.global_position - enemy.global_position
				to.y = 0.0
				# heading straight at you (or locked): how far along its line; still on its way round: how far
				var ahead := to.dot(_dir) if _locked or not _rounding else to.length()
				enemy.strike_in = maxf(ahead - enemy.body_radius - HIT_R, 0.0) / SPEED if ahead > -0.5 else 99.0
			else:
				enemy.strike_in = 99.0
			if not _hit and enemy.player_alive():
				var flat := enemy.player.global_position - enemy.global_position
				flat.y = 0.0
				if flat.length() < enemy.body_radius + HIT_R and absf(enemy.height_gap()) < 1.6:
					_hit = true
					enemy.hit_player(damage_mult, KNOCK)  # a breaker: this ends your string (Enemy.hit_player)
					enemy.player.add_shake(0.8)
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
				finish()


func physics_process(delta: float):
	match _phase:
		Phase.RUN:
			_steer(delta)
			enemy.move(_dir, SPEED)
			if _t < RUN_MAX - 0.08:
				for i in enemy.get_slide_collision_count():
					var c := enemy.get_slide_collision(i)
					if c.get_collider() is CrystalPillar:
						(c.get_collider() as CrystalPillar).shatter()
						_crash(true)
						return
				if enemy.wall_hit_normal() != Vector3.ZERO:
					_crash(false)
		Phase.SKID:
			_skid_v = _skid_v.move_toward(Vector3.ZERO, 14.0 * delta)
			enemy.move(_skid_v.normalized() if _skid_v.length() > 0.01 else _dir, _skid_v.length())
		_:
			enemy.stop()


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
	var rate := STEER_PATH if _rounding else STEER
	if not _direct():
		want = _path_dir
	var ang := _dir.signed_angle_to(want.normalized(), Vector3.UP)
	_dir = _dir.rotated(Vector3.UP, clampf(ang, -rate * delta, rate * delta)).normalized()
	enemy.face_lock = _dir


func _launch() -> void:
	if not enemy.player_alive():
		finish()
		return
	_phase = Phase.RUN
	_t = RUN_MAX
	_repath = 0.0
	_path_dir = _way_round()
	_rounding = not _direct()
	_start = enemy.global_position
	enemy.unstoppable = true
	enemy.winding = 0.0
	enemy.face_lock = _dir
	var to := enemy.player.global_position - enemy.global_position
	to.y = 0.0
	var ahead := to.dot(_dir) if not _rounding else to.length()
	enemy.strike_in = maxf(ahead - enemy.body_radius - HIT_R, 0.0) / SPEED    # the wind-up's countdown is over: now distance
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


func _crash(pillar: bool) -> void:
	_phase = Phase.STUNNED
	_stun_t = 0.0
	_stun_time = 0.0
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.calm(0.15)
	_tint(0.0)
	enemy.play_anim("stunned", 1.0, true)
	enemy.expose_weak(STUN)
	var at := enemy.center() + _dir * enemy.body_radius
	FX.debris(enemy.get_parent(), at, STONE, 18, 4.0)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.5, CRYSTAL, 10, 3.5, 0.12)
	FX.puffs(enemy.get_parent(), enemy.floor_point() + _dir * 0.6, STONE, 8, 1.5)
	if not pillar:
		Sfx.play_at("opal_crash", at)
	if enemy.player_alive() and enemy.distance_to_player() < 12.0:
		enemy.player.add_shake(0.5)


func _skid() -> void:
	_phase = Phase.SKID
	_t = SKID
	enemy.unstoppable = false
	enemy.strike_in = 99.0
	enemy.face_lock = Vector3.ZERO
	enemy.calm(0.2)
	_tint(0.0)
	_skid_v = _dir * SPEED * 0.45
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
	_tint(0.0)
	enemy.play_anim(enemy.idle_anim)
