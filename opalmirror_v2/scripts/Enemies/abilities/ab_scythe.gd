extends EnemyAbility
class_name AbScythe
## ELDER BURROWER - the Scythe: it coils its neck right round to one side, then swings the whole length of it past you.
##   "high"  at head height: slide or crouch under it (a slide counters)
##   "low"   along the floor, ploughing the sand: jump it
##   "both"  high, then TURN later back the other way, low;  "triple"  and high once more
## What it will do shows in how it coils: reared up over that side for a high one, flat on the sand for a low one.
## The blow is the neck itself, where the clip draws it (`swing`, the same curve as tools/models/burrower_boss.py), so it
## reaches you when the body you see does. Dash or slide out of its reach at the last moment for an exit counter.
const PASS := 0.9                # s one swing takes
const TURN := 0.55               # s from the end of one swing to the start of the next
const SWING := 150.0             # degrees each side of the way it faces
const REACH := 5.2               # m from its middle to the tips of its hooks, stretched right out
const HALF_THICK := 0.5          # half the neck's thickness and half yours
const HIGH_Y := 1.6              # the line of the high one, as the Elder Geodeback's shards
const CLEAR := 0.55              # feet this high clear the low one
const LOCK := 0.1                # s before it swings its aim is fixed
const RECOVER := 0.7
const CUES := {"high": preload("res://audio/sfx/enemy/elder_scythe_high.wav"),
		"low": preload("res://audio/sfx/enemy/elder_scythe_low.wav")}

var _pool: Array = ["high"]
var _bag: Array = []
var _passes: Array = ["high"]    # this attack's swings
var _t := 0.0
var _judged := 0                 # swings that have gone by you
var _swung := 0                  # swings begun
var _plough := 0.0


func _init() -> void:
	windup = WIND_STD
	committed = true
	max_range = 5.4


func set_kinds(kinds: Array) -> void:
	_pool = kinds
	_bag = []


func enter():
	if _bag.is_empty():
		_bag = _pool.duplicate()
		_bag.shuffle()
	var kind: String = _bag.pop_back()
	_passes = {"both": ["high", "low"], "triple": ["high", "low", "high"]}.get(kind, [kind])
	_t = 0.0
	_judged = 0
	_swung = 0
	enemy.stop()
	enemy.telegraph(windup)
	enemy.play_anim("scythe_" + kind, 1.0, true)
	play_cue(CUES[_passes[0]], -4.0)
	enemy.strike_in = _until()


## How far through a swing (0..1) at x of its time.
static func swing(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _start_of(i: int) -> float:
	return windup + i * (PASS + TURN)


## The neck's angle from the way it faces during swing i (radians, + toward its left), out to `dist` metres: the outer
## part trails a little.
func _angle(i: int, t: float, dist: float) -> float:
	var side := 1.0 if i % 2 == 0 else -1.0
	return deg_to_rad(side * SWING * (1.0 - 2.0 * swing((t - 0.05 * clampf(dist / REACH, 0.0, 1.0) - _start_of(i)) / PASS)))


func _facing() -> Vector3:
	return enemy.face_lock if enemy.face_lock != Vector3.ZERO else enemy.direction_to_player()


func _bearing(pos: Vector3) -> float:
	var to := pos - enemy.global_position
	to.y = 0.0
	return _facing().signed_angle_to(to, Vector3.UP) if to.length() > 0.05 else 0.0


func _gone_by(i: int, t: float, pos: Vector3) -> bool:
	var d := maxf(_flat(pos), 0.6)
	var side := 1.0 if i % 2 == 0 else -1.0
	return side * (_angle(i, t, d) - _bearing(pos)) <= HALF_THICK / d


func _flat(pos: Vector3) -> float:
	return Vector2(pos.x - enemy.global_position.x, pos.z - enemy.global_position.z).length()


## s until the next swing gets to you (99: none will).
func _until() -> float:
	if _judged >= _passes.size() or not enemy.player_alive():
		return 99.0
	var pos := enemy.player.global_position
	if _flat(pos) > REACH + 0.6:
		return 99.0
	var a := maxf(_t, _start_of(_judged))
	var b := _start_of(_judged) + PASS + 0.05
	if not _gone_by(_judged, b, pos):
		return 99.0
	for i in 8:
		var m := (a + b) * 0.5
		if _gone_by(_judged, m, pos):
			b = m
		else:
			a = m
	return b - _t


func process(delta: float):
	_t += delta
	if not enemy.player_alive():
		finish()
		return
	enemy.strike_in = _until()
	for i in _passes.size():
		var t0 := _start_of(i)
		# it turns to you between swings, and holds its aim through each
		if _t >= t0 - LOCK and _t < t0 + PASS and _swung <= i:
			enemy.face_lock = enemy.direction_to_player()
		elif i > 0 and _t < t0 - LOCK and _t >= _start_of(i - 1) + PASS:
			enemy.face_lock = Vector3.ZERO
		if _swung == i and _t >= t0:
			_swung += 1
			Sfx.play_at("elder_swing", enemy.center(), 1.0, 1.0 if _passes[i] == "high" else 0.85)
			if i + 1 < _passes.size():
				play_cue(CUES[_passes[i + 1]], -4.0, maxf(CUES[_passes[i + 1]].get_length() - PASS - TURN, 0.0))
		if _judged == i and _t >= t0:
			_judge(i)
		if _passes[i] == "low" and _t >= t0 and _t < t0 + PASS:
			_spray(i, delta)
	if _t >= _start_of(_passes.size() - 1) + PASS + RECOVER:
		finish()


func _judge(i: int) -> void:
	var p := enemy.player
	# (just out of its reach by a dash or slide: judged where that began)
	var out := _flat(p.global_position) > REACH
	var fled: bool = out and p.melee.can_evade() and _flat(p.melee.move_origin) <= REACH
	var pos: Vector3 = p.melee.move_origin if fled else p.global_position
	if _t < _start_of(i) + PASS and not _gone_by(i, _t, pos):
		return
	_judged = i + 1
	if not _gone_by(i, _t, pos):
		return                                        # you were behind it the whole way
	if fled:
		p.melee.try_evade()
		return
	var feet := (p.global_position.y - 1.0) - enemy.floor_point().y
	if out or feet < -1.2 or feet > 2.5:
		return
	if _passes[i] == "low":
		if feet >= CLEAR:
			p.melee.try_dodge(["jump"], SandWave.JUMP_WINDOW)
			return
	else:
		var body := p.get_node("CollisionShape3D") as CollisionShape3D
		var half := (body.shape as CapsuleShape3D).height * 0.5
		if body.global_position.y + half < enemy.floor_point().y + HIGH_Y - 0.05:
			p.melee.try_dodge(["slide"])
			return
	Enemy.strike_player(p, enemy.attack_damage * damage_mult, enemy, 6.0, [])


## More of it to come: swings still to go by.
func pending() -> bool:
	return _judged < _passes.size()


## The low swing throws the sand up along the neck.
func _spray(i: int, delta: float) -> void:
	_plough -= delta
	if _plough > 0.0:
		return
	_plough = 0.035
	var r := randf_range(1.6, REACH - 0.4)
	var dir := _facing().rotated(Vector3.UP, _angle(i, _t, r))
	FX.debris(enemy.get_parent(), enemy.floor_point() + dir * r + Vector3.UP * 0.15, SandWave.DUST, 5, 3.0, 0.15, -9.0, 0.5)


func physics_process(_delta: float):
	enemy.stop()
