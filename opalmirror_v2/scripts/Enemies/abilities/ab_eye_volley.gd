extends EnemyAbility
class_name AbEyeVolley
## THE UNBLINKING SENTRY - a volley of its eyes' attacks, one after another on a steady beat, for a chain of dodges.
##   CALL  the eyes blaze up one by one, each with its own note (low, middle, high), in the order they will strike:
##         read it, then dance it.
##   FIRE  each eye winds up with the floor Sentry's own tells and lets go as the last one's shot has passed:
##           top     the arc at head height      slide under it
##           middle  the burning bolt            dash through it (or dash / slide out of its lane)
##           bottom  an arc along the floor      jump it
##         An eye you shut in the meantime misses its turn: a gap opens in the volley.
##   REST  it draws breath: the time to get in and hit it (SentryEyes: that shuts an eye).

const ARC := preload("res://scripts/World/sand_arc.gd")
const BOLT := preload("res://scenes/enemies/projectiles/sand_bolt.tscn")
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
const SPEED := 7.0                             # arcs and bolts alike, so the beat reaches you as it was sent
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
	var n := randi_range(span[0], span[1])
	if eyes.open_eyes().size() == 1:
		n = mini(n, 3)                        # one eye left: the same move over and over, and only three dashes in you
	_deal(n)


## `n` open eyes from a shuffled bag, never the same move twice running if it can be helped.
func _deal(n: int) -> void:
	order.clear()
	var bag: Array[int] = []
	while order.size() < n:
		if bag.is_empty():
			bag = eyes.open_eyes()
			bag.shuffle()
			if bag.is_empty():
				return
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


func _wind(k: int) -> float:
	return WIND_STD if k == 0 else minf(_beat(), WIND_STD)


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
	if _next < n:
		var i := order[_next]
		var left := _fires_at(_next) - _t
		if not _wound and left <= _wind(_next) and eyes.is_open(i):
			_wound = true
			var kind: int = SentryEyes.KIND[i]
			enemy.play_attack_anim(CLIP[kind], maxf(left, 0.1))
			play_cue(CUES[kind], -3.0, CUE_LEN - maxf(left, 0.1))
		if _wound and not eyes.is_open(i):
			stop_cue()                       # shut as it was about to strike
			enemy.play_anim("float", 1.0)
			_wound = false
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
	return maxf(enemy.distance_to_player() - ARC.START, 0.0) / SPEED


func _fire(i: int) -> void:
	var kind: int = SentryEyes.KIND[i]
	enemy.winding = 0.0
	enemy.lunge(0.15)
	var from := eyes.point(i)
	if kind == SentryEyes.Kind.MID:
		Sfx.play_at("sentry_spit", from)
		from += enemy.direction_to_player() * 0.35
		var b = BOLT.instantiate()
		enemy.get_parent().add_child(b)
		b.global_position = from
		b.dodged_by = ["dash"]
		b.judged.connect(eyes.on_judged)
		eyes.track(b)
		b.launch((enemy.player.global_position - from).normalized() * SPEED, enemy.attack_damage * damage_mult, enemy)
		return
	Sfx.play_at("sentry_gaze", from, 0.0, 1.0 if kind == SentryEyes.Kind.HIGH else 0.72)
	var arc := ARC.new()
	arc.reach = _reach()
	arc.eye = "Eye%d" % i
	if kind == SentryEyes.Kind.LOW:
		arc.height = LOW_Y
	enemy.get_parent().add_child(arc)
	var moves: Array[String] = []
	moves.append("jump" if kind == SentryEyes.Kind.LOW else "slide")
	arc.launch(enemy, damage_mult, moves)
	arc.judged.connect(eyes.on_judged)
	eyes.track(arc)


func physics_process(_delta: float):
	enemy.stop()


func exit():
	super.exit()
	if eyes:
		eyes.staring = false
		eyes.flare.fill(0.0)
