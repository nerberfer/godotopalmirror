extends EnemyAbility
class_name AbSunBall
## SCARAB SUNROLLER - the sun ball (Dec 22 2026; Drayton: "combo buildups, unique mechanics, and skill expression"). It flies off,
## lands, and packs a ball of burning sand, then shoves it at you, and the two of you hit it back and forth (SunBall):
##   OFF     flies to a spot STAND_AWAY m from you with a clear line, and lands
##   ROLL    ROLL_TIME packing the ball: room to breathe, and to close in a little
##   SERVE   shoves it: it reaches you SERVE_FLY later
##   RALLY   you strike it on its way in and it bats it back. Each return comes in on your weapon's own beat after your last strike, so the
##           rally is your string: every strike is a link, and a rally longer than your weapon's loop has to be Encored to stay whole.
##           It takes `rallies` strikes (more as its health falls; marks on the boss bar), a step nearer you with every bat.
##           After a finisher your weapon needs longer, so the ball comes back in a high lob.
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
const STAND_AWAY := 8.0
const TOO_NEAR := 4.6             # it backs off, still rolling, if you come closer than this
const OFF_TIME := 2.0             # at most this long getting there
const LAND_TIME := 0.6
const ROLL_TIME := 2.0
const SERVE_AT := 0.45            # the serve clip shoves here
const SERVE_FLY := 1.15
const BAT_AT := 0.25              # the bat clip meets the ball here
const OUT_SHARE := 0.42           # of your beat, the way out; the rest is the way back
const OUT_MAX := 0.45
const BACK_MIN := 0.5
const LOB_SPARE := 0.25           # s more than the soonest a fresh swing could meet it
const STEP_UP := 0.8              # m nearer you with every bat, to NEAREST
const NEAREST := 5.0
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
var _back := 1.0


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
			if _t >= ROLL_TIME:
				_go(Phase.SERVE, "serve")
				_batted = false
				_ball.mode = SunBall.Mode.HELD
				enemy.telegraph(SERVE_AT)
		Phase.SERVE:
			if not _batted:
				enemy.strike_in = SERVE_AT - _t + SERVE_FLY
				_hold_ball(1.0)
				if _t >= SERVE_AT:
					_batted = true
					_shove(SERVE_FLY)
			elif _t >= 1.0:
				_go(Phase.RALLY, "stand")
		Phase.RALLY:
			_rally_step()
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


func physics_process(_delta: float):
	match phase:
		Phase.OFF:
			var off := _spot - enemy.global_position
			off.y = 0.0
			enemy.move(off, minf(off.length() * 4.0, 9.0))
		Phase.ROLL:
			if enemy.distance_to_player() < TOO_NEAR:
				enemy.move(-_fwd, 2.6)
			else:
				enemy.stop()
			_face()
		Phase.SERVE, Phase.RALLY:
			_face()
			if enemy._anim == "bat" and enemy.distance_to_player() > NEAREST:
				enemy.move(_fwd, STEP_UP / 0.75)
			else:
				enemy.stop()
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


func _shove(time: float) -> void:
	var at := _ball.center()
	FX.debris(enemy.get_parent(), at, SunBall.SAND, 14, 3.5, 0.12)
	FX.burst(enemy.get_parent(), at, GOLD, 10 + 3 * hits, 4.0, 0.14)
	Sfx.play_at("sunroller_bat", at, 1.0, 1.0 + 0.06 * hits)
	_ball.come(time)


func _on_struck(_melee: bool) -> void:
	hits += 1
	_ball.glow(float(hits) / need)
	var at := _ball.center()
	var melee := enemy.player.melee
	var beat := clampf(melee._beat_len() / maxf(melee._current_speed(), 0.05), 0.7, 1.7)
	_out = minf(beat * OUT_SHARE, OUT_MAX)
	# after a finisher it comes back in a high lob, in time for a fresh swing (an Encore's quicker one brings it in sooner)
	_back = maxf(maxf(melee.next_hit_in() + LOB_SPARE, beat) - _out if melee.next_hit_in() > beat * 1.2 else beat - _out, BACK_MIN)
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


func _rally_step() -> void:
	if _ball == null or not is_instance_valid(_ball):
		return
	if _ball.mode == SunBall.Mode.OUT:
		enemy.strike_in = 99.0
		_ball._goal = _front()
		if hits < need and not _batted and _ball._left <= BAT_AT:
			_batted = true
			enemy.play_anim("bat", 1.0, true)
	else:
		enemy.strike_in = _ball.strike_in
		if enemy._anim == "bat" and _t > 0.0 and _ball._u > 0.6:
			enemy.play_anim("stand")
	if hits >= need and enemy.player_alive():
		enemy.player.melee.keep_counter()


func _on_arrived() -> void:
	if hits < need:
		_shove(_back)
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
