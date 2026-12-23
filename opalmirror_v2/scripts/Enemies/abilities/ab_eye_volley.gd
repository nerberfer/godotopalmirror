extends EnemyAbility
class_name AbEyeVolley
## THE UNBLINKING SENTRY - a volley of its eyes' attacks, one after another on a steady beat, for a chain of dodges.
##   CALL  the eyes blaze up one by one, each with its own note (low, middle, high), in the order they will strike:
##         read it, then dance it.
##   FIRE  each eye winds up with the floor Sentry's own tells and lets go as the last one's shot has passed:
##           top     the arc at head height      slide under it
##           middle  the floor Sentry's eyeball  dash or slide out of its way (it hurts to dash through)
##           bottom  an arc along the floor      jump it
##         Shut eyes strike too, forced open for it (Drayton, Dec 22 2026: "eliminating an eye eliminates the attacks
##         from that eye but it shouldn't"), so every volley can hold all three moves.
##   REST  it draws breath: the time to get in and hit it (SentryEyes: that shuts an eye).

const ARC := preload("res://scripts/World/sand_arc.gd")
const BALL := preload("res://scenes/enemies/projectiles/sand_bolt.tscn")
const CLIP := ["charge_fan", "charge_bolt", "gaze_low"]        # by SentryEyes.Kind
const CALL := ["eye_call_high", "eye_call_mid", "eye_call_low"]
const CUES := [preload("res://audio/sfx/enemy/eye_wind_high.wav"), preload("res://audio/sfx/enemy/eye_wind_mid.wav"),
		preload("res://audio/sfx/enemy/eye_wind_low.wav")]
const CUE_LEN := 1.3
const LENGTH := [[2, 3], [3, 4], [4, 5]]       # shots, by stage: at least, at most
const BEAT := [1.3, 1.2, 1.1]                  # s between shots, by stage
const CALL_GAP := 0.32
const CALL_REST := 0.25                        # after the call, before the first wind-up
const LOW_Y := 0.32                            # the floor arc's line
const ARC_REACH := 15.0
const SPEED := [8.0, 8.8, 9.6]                 # m/s, by stage; all alike, so the beat reaches you as it was sent
const REST := 1.2                              # on top of Enemy.attack_gap

var eyes: SentryEyes
var order: Array[int] = []
var _t := 0.0
var _next := 0                                 # the shot winding up
var _called := 0
var _wound := false
var _first := 0.0                              # when the first shot leaves


func _init() -> void:
	committed = true
	max_range = 30.0
	cooldown = 0.0
	damage_mult = 0.8


func enter():
	eyes = enemy.get_node("Eyes") as SentryEyes
	enemy.stop()
	enemy.play_anim("float", 1.0)
	_make_order()
	_t = 0.0
	_next = 0
	_called = 0
	_wound = false
	_first = order.size() * CALL_GAP + CALL_REST + WIND_STD


func _make_order() -> void:
	var span: Array = LENGTH[eyes.stage]
	_deal(randi_range(span[0], span[1]))


## `n` eyes from shuffled bags of the three moves (one of the two middle eyes in each), never the same move twice running.
func _deal(n: int) -> void:
	order.clear()
	var bag: Array[int] = []
	while order.size() < n:
		if bag.is_empty():
			bag = [0, [1, 2].pick_random(), 3]
			bag.shuffle()
		var k := 0
		if not order.is_empty():
			for j in bag.size():
				if SentryEyes.KIND[bag[j]] != SentryEyes.KIND[order.back()]:
					k = j
					break
		order.append(bag.pop_at(k))


func _beat() -> float:
	return BEAT[eyes.stage]


func _fires_at(k: int) -> float:
	return _first + k * _beat()


## Seconds between shot `k` and the one before it.
func _gap(_k: int) -> float:
	return _beat()


func _wind(k: int) -> float:
	return WIND_STD if k == 0 else minf(_gap(k), WIND_STD)


func process(delta: float):
	_t += delta
	var n := order.size()
	# the call
	if _called < n and _t >= _called * CALL_GAP:
		var i := order[_called]
		Sfx.play_at(CALL[SentryEyes.KIND[i]], eyes.point(i))
		_called += 1
	var calling := _t < _first - WIND_STD
	eyes.staring = calling
	for i in 4:
		eyes.flare[i] = 0.0
	if calling:
		var c := _called - 1
		if c >= 0 and _t < _called * CALL_GAP:
			eyes.flare[order[c]] = 0.75 * clampf(1.0 - (_t - c * CALL_GAP) / CALL_GAP, 0.0, 1.0)
	# the shots
	if _next < n and eyes.close():             # you are in: it breaks off, and the gust comes next
		enemy.play_anim("float", 1.0)
		finish()
		return
	if _next < n:
		var i := order[_next]
		var left := _fires_at(_next) - _t
		if not _wound and left <= _wind(_next):
			_wound = true
			var kind: int = SentryEyes.KIND[i]
			enemy.play_attack_anim(CLIP[kind], maxf(left, 0.1))
			play_cue(CUES[kind], -3.0, CUE_LEN - maxf(left, 0.1))
		if _wound:
			enemy.winding = maxf(left, 0.0)
			enemy.strike_in = minf(maxf(left, 0.0) + _travel(), eyes.next_shot())
			var u := clampf(1.0 - left / _wind(_next), 0.0, 1.0)
			eyes.flare[i] = u * u
		if left <= 0.0:
			if _wound and enemy.player_alive():
				_fire(i)
			_wound = false
			_next += 1
	else:
		enemy.strike_in = eyes.next_shot()
		if _t > _fires_at(maxi(n - 1, 0)) + 0.35:
			enemy.play_anim("float", 1.0)
	# a counter primed by an early dodge waits for the rest of the volley, so the whole of it can chain into one
	if enemy.player_alive() and _t < _fires_at(maxi(n - 1, 0)) + minf(_travel(), 1.5):
		enemy.player.melee.keep_counter()
	if _next >= n and _t >= _fires_at(maxi(n - 1, 0)) + minf(_travel(), 1.2) + REST:
		finish()


func _reach() -> float:
	return ARC_REACH


## How long a shot takes to reach you.
func _travel() -> float:
	return maxf(enemy.distance_to_player() - ARC.START, 0.0) / float(SPEED[eyes.stage])


func _fire(i: int) -> void:
	enemy.winding = 0.0
	enemy.lunge(0.15)
	shoot(eyes, i, _reach(), damage_mult)


## Extra s before a shot of kind `next` that follows one of kind `was`: after a jump you must land before you can slide,
## and a dash carries you toward the next shot. (Found with the bot, Dec 22 2026: it could not dodge these.)
static func leeway(was: int, next: int) -> float:
	if was == SentryEyes.Kind.LOW and next == SentryEyes.Kind.HIGH:
		return 0.3
	return 0.18 if was == SentryEyes.Kind.MID else 0.0


## Eye `i` lets go of its shot at the player (AbEyeSweep's too).
static func shoot(of: SentryEyes, i: int, how_far: float, mult: float) -> void:
	var e := of.enemy
	var kind: int = SentryEyes.KIND[i]
	if kind == SentryEyes.Kind.MID:
		var from := of.point(i) + e.direction_to_player() * 0.35
		Sfx.play_at("sentry_spit", from)
		var b = BALL.instantiate()
		e.get_parent().add_child(b)
		b.global_position = from
		b.dodged_by = []
		b.eye = "Eye%d" % i
		b.judged.connect(of.on_judged)
		of.track(b)
		DashVeil.spare_dash(e.player)
		b.launch((e.player.global_position - from).normalized() * float(SPEED[of.stage]), e.attack_damage * mult, e)
		return
	Sfx.play_at("sentry_gaze", of.point(i), 0.0, 1.0 if kind == SentryEyes.Kind.HIGH else 0.72)
	var arc := ARC.new()
	arc.reach = how_far
	arc.speed = SPEED[of.stage]
	arc.eye = "Eye%d" % i
	if kind == SentryEyes.Kind.LOW:
		arc.height = LOW_Y
	e.get_parent().add_child(arc)
	var moves: Array[String] = []
	moves.append("jump" if kind == SentryEyes.Kind.LOW else "slide")
	arc.launch(e, mult, moves)
	arc.judged.connect(of.on_judged)
	of.track(arc)


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	if eyes:
		eyes.staring = false
		eyes.flare.fill(0.0)
