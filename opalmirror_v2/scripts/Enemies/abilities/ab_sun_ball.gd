extends EnemyAbility
class_name AbSunBall
## SCARAB QUEEN - the sun ball (Dec 22 2026; Drayton: "combo buildups, unique mechanics, and skill expression"). It flies off,
## lands, and packs a ball of burning sand, then shoves it at you, and the two of you hit it back and forth (SunBall):
##   OFF     flies to a spot STAND_AWAY m from you with a clear line, and lands
##   ROLL    ROLL_TIME packing the ball: room to breathe
##   SERVE   the first of the fight, and any after it till you have hit one back, it only rolls to your feet, where it lies smouldering;
##           from then on it shoves it at you, SPEED m/s, the same as every shove after it
##   RALLY   you strike it on its way in, it catches the ball on its shovel, and shoves it back so that it reaches you on your weapon's own beat
##           after your last strike: the rally is your string, every strike a link, and a rally longer than your weapon's loop has to be
##           Encored to stay whole. When your weapon needs longer (a slow head, the recovery after a finisher) it holds the ball that
##           much longer; the ball itself never changes its pace. It takes `rallies` strikes (more as its health falls; marks on the
##           boss bar). It scuttles back to keep its distance from you, so the ball always has a way to fly.
##   FLIP    the last strike is too hot to bat: it takes the ball in the face and lands on its back, Exposed for DOWN_BASE s and DOWN_LINK more
##           for every link of your string (up to DOWN_MAX). A counter is primed so the string carries over to it.
##   LOST    you missed the ball: it breaks on you or behind you, the fight goes on, and the next rally asks for one strike fewer
##           (never under MIN_RALLY): Drayton's rule for a failed cycle, "doesn't reset but it does lose some progress".

@export var rallies: Array[int] = [3, 4, 5]
## The burst's own damage, as a share of its full health.
@export var burst_share := 0.05

enum Phase { OFF, LAND, ROLL, SERVE, RALLY, FLIP, FLIPPED, RIGHT, LOST, RISE }

const BALL := preload("res://scenes/enemies/sun_ball.tscn")
const ROLL_CUE := preload("res://audio/sfx/enemy/sunroller_roll.wav")
const STAND_AWAY := 8.4
const ROOM := 1.0                 # m the ball needs to roll at the least, from its shovel to the end of your weapon,
const RUSH := 0.45                # and it wants the time of your swing before the ball is on you, this share of your running at it included
const LEEWAY := 0.8               # (a little less is still fair)
const SPARE := 2.0                # and it scuttles off to keep this much more
const PATIENCE := 2.4             # and after this long of you staying there lets it crumble
const SCUTTLE := 11.0             # m/s, faster than you walk
const OFF_TIME := 2.0             # at most this long getting there
const LAND_TIME := 0.6
const ROLL_TIME := 2.0
const SERVE_AT := 0.45            # the serve clip shoves here
const SPEED := 5.6                # m/s a return comes at you while your combo runs
const SLOWEST := 3.0              # the serve's least, when you have closed in
const FASTEST := 8.0              # ...or up to this, for a quick weapon
const READ := 0.35                # s you have to see a shove that needs a fresh swing (the serve, a return after a finisher) before you must click
const BAT_AT := 0.25              # the bat clip meets the ball here
const STICK := 0.16                # s the blade sticks in the ball (SunBall.take_hit), and your next swing starts that much later
const OUT_SHARE := 0.42           # of your beat, the way out
const OUT_MAX := 0.45
const MIN_RALLY := 2
const FRONT := 2.0                # the ball's middle sits this far in front of its own
const DOWN_BASE := 4.0
const DOWN_LINK := 0.2
const DOWN_MAX := 7.0
const FLIP_LAND := 0.6            # flip, right: lands here (scarab_boss_rig.py)
const FLIP_LEN := 0.95
const RIGHT_LEN := 0.95
const RISE_TIME := 0.6
const LOST_TIME := 0.7
const GOLD := Color(1.0, 0.72, 0.28)

var _taught := false              # you have hit a ball back this fight: until then its serve only rolls one to your feet (SunBall.settle)

var phase := Phase.OFF
var hits := 0                     # your strikes this rally
var need := 3
var down := 0.0                   # how long it stays on its back
var _mercy := 0
var _t := 0.0
var _spot := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _ball: SunBall = null
var _batted := false
var _landed := false
var _hover := 0.0
var _death_clip := ""
var _grit := 0.0
var _out := 0.0                   # the way out's length this time
var _fresh := true                # this shove has to be met with a fresh swing
var _due := 0.0                   # RALLY: s till the ball should be where your next swing meets it
var _bat_t := 0.0                 # when the bat clip began
var _held := 0.0                  # how long you have kept too near for it to shove
var _to := Vector3.ZERO           # where it scuttles to
var _think := 0.0


func _init() -> void:
	committed = true
	needs_sight = false
	max_range = 40.0


func enter():
	if not enemy.killed.is_connected(_on_killed):
		enemy.killed.connect(_on_killed)
	_hover = enemy.hover_height
	_ball = null
	hits = 0
	_fresh = true
	var hp := enemy.health_component
	need = maxi(rallies[clampi(int((1.0 - hp.health / hp.MaxHealth) * 3.0), 0, 2)] - _mercy, MIN_RALLY)
	phase = Phase.OFF
	_t = 0.0
	_spot = AbSunPass.start_spot(enemy, STAND_AWAY)
	enemy.hover_height = 1.0
	enemy.play_anim("fly", 1.1, true)


func _go(p: Phase, anim: String) -> void:
	phase = p
	_t = 0.0
	enemy.play_anim(anim, 1.0, true)


func process(delta: float):
	_t += delta
	match phase:
		Phase.OFF:
			if not enemy.player_alive():
				finish()
				return
			var off := _spot - enemy.global_position
			off.y = 0.0
			if off.length() < 0.7 or _t > OFF_TIME:
				_landed = false
				enemy.flying = false
				phase = Phase.LAND
				_t = 0.0
		Phase.LAND:
			if not _landed:
				if enemy.is_on_floor() or _t > 1.0:
					_landed = true
					_t = 0.0
					enemy.play_anim("land", 1.0, true)
					_thud(0.7)
			elif _t >= LAND_TIME:
				_begin_roll()
		Phase.ROLL:
			_roll_step(delta)
			if _t >= ROLL_TIME and (not _taught or _room(delta)):
				_go(Phase.SERVE, "serve")
				_batted = false
				_ball.mode = SunBall.Mode.HELD
				enemy.telegraph(SERVE_AT)
		Phase.SERVE:
			if not _batted:
				enemy.strike_in = SERVE_AT - _t + _flight()
				_hold_ball(1.0)
				if _t >= SERVE_AT and _taught and enemy.distance_to_player() < _nearest() - LEEWAY:
					_crumble()             # you ran it down while it was pushing
				elif _t >= SERVE_AT:
					_batted = true
					_shove(maxf(_ball.way() / _flight(), SLOWEST))
			elif _t >= 1.0:
				_go(Phase.RALLY, "stand")
		Phase.RALLY:
			_rally_step(delta)
		Phase.FLIP:
			if _t < FLIP_LAND + 0.5 and enemy.player_alive():
				enemy.player.melee.keep_counter()
			if not _landed and _t >= FLIP_LAND:
				_landed = true
				_thud(1.2)
			if _t >= FLIP_LEN:
				_go(Phase.FLIPPED, "flipped")
		Phase.FLIPPED:
			if _t >= down - FLIP_LEN:
				enemy.close_weak()
				_go(Phase.RIGHT, "right")
				_landed = false
		Phase.RIGHT:
			if not _landed and _t >= FLIP_LAND:
				_landed = true
				_restore_death()
				_thud(0.6)
			if _t >= RIGHT_LEN:
				_take_off()
		Phase.LOST:
			if _t >= LOST_TIME:
				_take_off()
		Phase.RISE:
			if _t >= RISE_TIME:
				finish()
	if phase in [Phase.SERVE, Phase.RALLY]:
		_mark()


## The closest you may be when it shoves the ball: so that you have the time of your swing before it is on you, whatever the weapon.
func _nearest() -> float:
	var rush := maxf(-enemy.player.velocity.dot(enemy.direction_to_player()), 0.0)
	var closing := (SLOWEST + RUSH * rush) * (enemy.player.melee.fresh_hit_in() + 0.1)
	var arm := _ball.stand_off() if is_instance_valid(_ball) else 2.6
	return FRONT + maxf(arm + ROOM, SunBall.TOUCH + closing)


## Far enough from you to shove the ball? Kept too near for PATIENCE, it lets the ball crumble: no harm to you, no strike off the next.
func _room(delta: float) -> bool:
	if enemy.distance_to_player() >= _nearest():
		_held = 0.0
		return true
	_held += delta
	if _held > PATIENCE:
		_crumble()
	return false


func _crumble() -> void:
	_drop_ball(0.6)
	enemy.boss_marks.clear()
	enemy.strike_in = 99.0
	_go(Phase.LOST, "stand")


## Away from you to the nearest place with a clear way at you, if you have come close.
func _keep_off(delta: float, speed: float) -> void:
	_think -= delta
	if enemy.distance_to_player() >= _nearest() + SPARE:
		enemy.stop()
		return
	if _think <= 0.0:
		_think = 0.15
		_to = AbSunPass.start_spot(enemy, _nearest() + SPARE + 3.0)      # (well past where it stops, so that it never slows down on the way)
	var off := _to - enemy.global_position
	off.y = 0.0
	enemy.move(off, minf(off.length() * 4.0, speed))


func physics_process(delta: float):
	match phase:
		Phase.OFF:
			var off := _spot - enemy.global_position
			off.y = 0.0
			enemy.move(off, minf(off.length() * 4.0, 9.0))
		Phase.ROLL:
			_keep_off(delta, SCUTTLE)
			_face()
		Phase.SERVE, Phase.RALLY:
			_face()
			if enemy.player_alive():
				_keep_off(delta, SCUTTLE * 0.75)
		Phase.FLIP:
			enemy.move(-_fwd, 2.5 * maxf(0.0, 1.0 - _t / FLIP_LAND))
		_:
			enemy.stop()


func _face() -> void:
	if enemy.player_alive():
		_fwd = enemy.direction_to_player()
	enemy.face_lock = _fwd


# ---------------------------------------------------------------- the ball

func _begin_roll() -> void:
	_go(Phase.ROLL, "roll")
	_face()
	enemy.player.melee.keep_counter()
	play_cue(ROLL_CUE, -3.0)
	_ball = BALL.instantiate()
	enemy.get_parent().add_child(_ball)
	_ball.from_boss = enemy
	_ball.damage = enemy.attack_damage * damage_mult
	_ball.struck.connect(_on_struck)
	_ball.arrived.connect(_on_arrived)
	_ball.lost.connect(_on_lost)
	enemy.boss_mark_color = GOLD
	_mark()


func _mark() -> void:
	enemy.boss_marks.clear()
	for i in need:
		enemy.boss_marks.append(0.0 if i < hits else 1.0)


func _roll_step(delta: float) -> void:
	var u := smoothstep(0.0, 0.9, _t / ROLL_TIME)
	_hold_ball(u)
	_ball.roll(_fwd * delta * 3.2 * (0.5 + u))
	_grit -= delta
	if _grit <= 0.0:
		_grit = 0.07
		var at := _ball.center() + Vector3.DOWN * _ball._r * 0.8
		FX.debris(enemy.get_parent(), at + _fwd.cross(Vector3.UP) * randf_range(-0.5, 0.5), SunBall.SAND, 2, 1.6, 0.09)
		if randf() < u:
			FX.burst(enemy.get_parent(), _ball.center(), SunBall.EMBER, 2, 1.5, 0.08)


func _hold_ball(u: float) -> void:
	var r := lerpf(0.14, SunBall.RADIUS, u)
	_ball.size_to(r)
	var at := enemy.global_position + _fwd * (FRONT - 0.5 * (SunBall.RADIUS - r))
	at.y = enemy.floor_point().y + r * 0.92
	_ball.put(at)


func _front() -> Vector3:
	return enemy.global_position + _fwd * FRONT + Vector3.UP * 1.0


func _shove(speed: float) -> void:
	var at := _ball.center()
	FX.debris(enemy.get_parent(), at, SunBall.SAND, 14, 3.5, 0.12)
	FX.burst(enemy.get_parent(), at, GOLD, 10 + 3 * hits, 4.0, 0.14)
	Sfx.play_at("sunroller_bat", at, 1.0, 1.0 + 0.06 * hits)
	if _taught:
		_ball.come(speed)
	else:
		_ball.settle()


func _on_struck(_melee: bool) -> void:
	_taught = true
	hits += 1
	_ball.glow(float(hits) / need)
	var at := _ball.center()
	var melee := enemy.player.melee
	# after a finisher you need a fresh swing: it holds the ball a little and shoves it as slowly as the serve
	_due = melee.next_hit_in() + STICK
	_fresh = melee.finished_loop()
	_out = minf(_due * OUT_SHARE, OUT_MAX)
	if _fresh:
		_due += READ
	_held = 0.0
	FX.debris(enemy.get_parent(), at, SunBall.SAND, 16, 4.0, 0.12)
	FX.burst(enemy.get_parent(), at, GOLD, 12 + 4 * hits, 5.0, 0.15)
	Sfx.play_at("sunball_hit", at, 2.0, 0.9 + 0.35 * hits / need)
	enemy.player.add_shake(0.12 + 0.1 * hits / need)
	_batted = false
	_ball.leave(_front(), _out if hits < need else _out * 0.8)
	if hits >= need:
		down = minf(DOWN_BASE + DOWN_LINK * melee.streak, DOWN_MAX)
		if melee.streak > 0 or melee.phase != "":
			melee.carry_counter()                      # the string goes on where it lies
	if phase == Phase.SERVE:
		_go(Phase.RALLY, "stand")


func _rally_step(delta: float) -> void:
	if _ball == null or not is_instance_valid(_ball):
		return
	_due -= delta
	if hits < need and enemy.player_alive():
		var melee := enemy.player.melee
		melee.keep_primed()
		if _fresh and _ball.mode != SunBall.Mode.BACK and melee.armed and not melee._opener:
			_due = minf(_due, _flight())       # an Encore: no need to wait for your weapon to come to rest
	match _ball.mode:
		SunBall.Mode.OUT:
			enemy.strike_in = 99.0
			_ball._goal = _front()
			if hits < need:
				_swing_back(_ball._left + maxf(_due - _ball._left - _flight(), 0.0))
		SunBall.Mode.HELD:
			# caught: on its shovel till it is time
			_ball.put(_front())
			_ball.roll(_fwd * delta * 2.0)
			var left := _due - _flight()
			enemy.strike_in = maxf(left, 0.0) + _flight()
			_swing_back(left)
			if left <= 0.0 and _batted and _t - _bat_t >= BAT_AT and _room(delta):
				_shove(maxf(_ball.way() / _flight(), SLOWEST) if _fresh else clampf(_ball.way() / maxf(_due, 0.05), SPEED, FASTEST))
		_:
			enemy.strike_in = _ball.strike_in
			if enemy._anim == "bat" and _t - _bat_t > 0.75:
				enemy.play_anim("stand")
	if hits >= need and enemy.player_alive():
		enemy.player.melee.keep_counter()


## s the ball needs from its shovel to you: time to see it and swing, or while your combo runs a set pace.
func _flight() -> float:
	if _fresh and enemy.player_alive():
		return enemy.player.melee.fresh_hit_in() + READ
	var gap := maxf(enemy.distance_to_player() - FRONT - _ball.stand_off(), 0.0)
	return gap / SPEED


## The bat clip, begun so that it meets the ball `left` s from now.
func _swing_back(left: float) -> void:
	if not _batted and left <= BAT_AT:
		_batted = true
		_bat_t = _t
		enemy.play_anim("bat", 1.0, true)


func _on_arrived() -> void:
	if hits < need:
		_ball.mode = SunBall.Mode.HELD
		return
	_knock_over()


func _knock_over() -> void:
	var at := _ball.center()
	_drop_ball(1.1)
	_mercy = 0
	_go(Phase.FLIP, "flip")
	_landed = false
	enemy.face_lock = _fwd
	enemy.strike_in = 99.0
	var m = enemy.model
	if m:
		_death_clip = String(m.get("death_clip"))
		m.set("death_clip", "die_flipped")
	FX.burst(enemy.get_parent(), at, GOLD, 26, 7.0, 0.14)
	enemy.player.add_shake(0.7)
	enemy.expose(down, true)
	var atk := Attack.new(enemy.health_component.MaxHealth * burst_share, enemy.player, 0.0)
	atk.slashed = true                                 # (the burst and the fall show it: no white flash)
	enemy.take_hit(atk)


func _on_lost(_hurt: bool) -> void:
	_ball = null
	_mercy += 1
	enemy.boss_marks.clear()
	enemy.strike_in = 99.0
	_go(Phase.LOST, "stand")


func _drop_ball(k: float = 1.0) -> void:
	if _ball and is_instance_valid(_ball):
		_ball.shatter(k)
	_ball = null


func _thud(k: float) -> void:
	var at := enemy.floor_point()
	FX.dust_ring(enemy.get_parent(), at, 1.6 * k, SunBall.SAND)
	FX.debris(enemy.get_parent(), at + Vector3.UP * 0.2, SunBall.SAND, int(14 * k), 3.0, 0.14)
	Sfx.play_at("sunroller_thud", at + Vector3.UP * 0.5, linear_to_db(k))
	if enemy.player_alive() and enemy.distance_to_player() < 14.0:
		enemy.player.add_shake(0.35 * k)


func _take_off() -> void:
	enemy.boss_marks.clear()
	enemy.face_lock = Vector3.ZERO
	enemy.flying = true
	enemy.reset_hover_base()
	enemy.hover_height = _hover
	_go(Phase.RISE, "rise")


func _restore_death() -> void:
	if enemy.model and _death_clip != "":
		enemy.model.set("death_clip", _death_clip)
	_death_clip = ""


func _on_killed(_e: Enemy) -> void:
	_drop_ball(0.6)


func exit():
	super()
	_drop_ball(0.5)
	_restore_death()
	enemy.boss_marks.clear()
	enemy.flying = true
	enemy.hover_height = _hover
	enemy.close_weak()
