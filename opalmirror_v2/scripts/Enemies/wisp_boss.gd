extends Node
class_name WispBoss
## THE UNBROKEN WISP, a floor 6 boss, on the island (BossIsland). Drayton, Dec 23 2026, of three ideas: "i like 1 with your suggestion".
##
##   RINGS    it wears three crystal rings, one for each of your moves: a low one (jump), a high one (slide), an upright one (dash).
##            It throws them at you one after another, or bursts them out when you are close (AbWispRing, RingShot).
##   STOP     a strike made with a ring's own move stops it: an air strike the low one, a slide strike the high one, a dash strike
##            the upright one (Enemy.hit_with). A stopped ring hangs dark round it, but it can still be thrown.
##   HIDE     each ring still turning keeps a quarter of your damage out (SHARE). Three turning: 25 % gets through.
##   CRASH    all three stopped and it falls to the floor, Exposed (AbWispCrash).
##   SLIP     being hit or dropping your combo sets ONE ring turning again, not all of them.
##
## Stages (one more after each crash): 0 a stopped ring stays stopped; 1 it starts again HOLD s after the last one you stopped;
## 2 all three in one loop of your combo, or they start again (Full Circle: what it teaches).
## A child node of the enemy, named "Boss". Its attacks are never picked by weight: this hands them out (`next`).

enum { LOW, HIGH, GATE }
const KEYS := {"jump": LOW, "slide": HIGH, "dash": GATE}
const STATES := ["LowRing", "HighRing", "GateRing"]
const FIRST_CHAIN := [LOW, HIGH, GATE]        # each once, slowly, so you see what each asks for
const LENGTH := [4, 6, 8]         # rings in a chain, by stage
const WIND := [1.4, 1.2, 1.05]    # s from one ring leaving to the next, by stage...
const QUICK := [0.0, 0.4, 0.6]    # ...or, this often, only as long as your last dodge takes (GAP)
const GAP := [[1.1, 1.15, 0.85],  # from a jump to: another, a slide, a dash
		[0.85, 0.9, 0.85],        # from a slide
		[0.85, 0.85, 0.95]]       # from a dash
const SHARE := 0.25               # of your damage each ring keeps out
const HOLD := 7.0                 # s (stage 1)
const FLICKER := 2.0              # s before it starts again that a stopped ring flickers
const REST := 0.3                 # s it hovers before a chain
const BLIND_WAIT := 2.5           # s out of its sight before it comes anyway
const SPIN := [2.4, -2.0, 1.7]    # rad/s they turn
const MARK := Color(1.0, 0.55, 0.86)

var enemy: Enemy
var stage := 0                    # times it has crashed
var crashes := 0
var stopped := [false, false, false]
var chain: Array = []
var last := -1                    # the ring thrown last
var opening := false              # the ring now being thrown is the chain's first
var hot := [0.0, 0.0, 0.0]        # how brightly each glows as it is wound up (AbWispRing)
var away := [null, null, null]    # its RingShot while it is off the body
var stops: Array[int] = []        # every ring stopped, in order (tests)
var slips := 0
var _order: Array[int] = []       # the stopped ones, oldest first
var _since := 0.0                 # s since you last stopped one
var _loop := Vector2i(-1, -1)     # the loop of your combo they were stopped in
var _combo := 0                   # the combo going now (MeleeCombo's serial)
var _finished := false
var _hp := -1.0
var _chains := 0
var _rest := REST
var _blind := 0.0
var _turn: Array[Node3D] = [null, null, null]
var _speed := [1.0, 1.0, 1.0]
var _grow := [1.0, 1.0, 1.0]
var _mats: Array = [[], [], []]   # each ring's entries in EnemyModel._mats, and what they were
var _lit := [-1.0, -1.0, -1.0]


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.hit_with.connect(_on_struck)
	enemy.finished.connect(func() -> void: _finished = true)
	enemy.killed.connect(func(_e: Enemy) -> void: _clear())
	_share()


func _exit_tree() -> void:
	_clear()


func _clear() -> void:
	for a in away:
		if is_instance_valid(a):
			a.fade()


func down() -> bool:
	return enemy.is_node_ready() and enemy.state_machine.current_state is AbWispCrash


# ---------------------------------------------------------------- its rings

func _on_struck(move: String) -> void:
	_finished = false                            # (Enemy.finished comes after this, for the same blow)
	if enemy.is_dead or down() or not KEYS.has(move):
		return
	var i: int = KEYS[move]
	var m := enemy.player.melee
	var now := Vector2i(m._string_serial, m._encores)
	if stage >= 2 and now != _loop:
		_start_all()                             # the loop before this one didn't get them all
	_loop = now
	if stopped[i]:
		return
	stopped[i] = true
	_order.append(i)
	stops.append(i)
	_since = 0.0
	var at := ring_at(i)
	FX.burst(enemy.get_parent(), at, MARK, 26, 5.0, 0.12, -4.0, 0.5)
	FX.debris(enemy.get_parent(), at, Color(0.55, 0.42, 0.8), 12, 3.5, 0.1, -9.0, 0.6)
	Sfx.play_at("ring_stop", at, 0.0, [0.84, 1.12, 1.0][i])
	enemy.react_hit(enemy.direction_to_player() * -1.0, 1.2, true)
	enemy.player.add_shake(0.25)
	_share()
	if _order.size() == 3:
		_crash.call_deferred()                   # (once the blow that did it has landed)


func _crash() -> void:
	if enemy.is_dead or down() or _order.size() < 3:
		return
	chain.clear()
	enemy.state_machine.transition_to("Crash")


## One starts turning again: the one stopped first.
func slip() -> void:
	if _order.is_empty() or down():
		return
	slips += 1
	_start(_order[0])


func _start(i: int) -> void:
	stopped[i] = false
	_order.erase(i)
	Sfx.play_at("ring_start", ring_at(i), 0.0, [0.84, 1.12, 1.0][i])
	FX.burst(enemy.get_parent(), ring_at(i), MARK, 10, 2.5, 0.09)
	_share()


func _start_all() -> void:
	for i in _order.duplicate():
		_start(i)


## How much gets through to it, and the three marks under its health.
func _share() -> void:
	if not down():
		enemy.hide_mult = 1.0 - SHARE * (3 - _order.size())
	_marks()


func _marks() -> void:
	var out: Array[float] = []
	for i in 3:
		var left := 1.0
		if stage == 1 and not down():
			left = clampf(1.0 - _since / HOLD, 0.0, 1.0)
		out.append(left if i < _order.size() else 0.0)
	enemy.boss_marks.assign(out)


func ring_at(i: int) -> Vector3:
	return _turn[i].global_position if is_instance_valid(_turn[i]) else enemy.center()


func ring_basis(i: int) -> Basis:
	return _turn[i].global_basis if is_instance_valid(_turn[i]) else Basis.IDENTITY


## A copy of ring i with its shards, to fly on its own (RingShot).
func ring_copy(i: int) -> Node3D:
	var look := Node3D.new()
	if is_instance_valid(_turn[i]):
		for c in _turn[i].get_children():
			var d := (c as Node3D).duplicate() as Node3D
			look.add_child(d)
			d.visible = true
	EnemyModel.detach_copy(look)
	return look


func send(i: int, shot: RingShot) -> void:
	if is_instance_valid(away[i]):
		away[i].fade()
	away[i] = shot
	_grow[i] = 0.0


## AbWispCrash, as it rises: they start one after another.
func wake(i: int) -> void:
	if stopped[i]:
		_start(i)


func next_stage() -> void:
	stage += 1
	_start_all()
	_share()


func _rings(delta: float) -> void:
	if enemy.model == null or enemy.model._model == null:
		return
	if _turn[0] == null:
		for i in 3:
			_turn[i] = enemy.model.part("Spin%d" % i)
			for mi in _turn[i].find_children("*", "MeshInstance3D", true, false):
				for e: Array in enemy.model._mats:
					if (mi as MeshInstance3D).mesh.get_surface_count() > 0 and (mi as MeshInstance3D).get_active_material(0) == e[0]:
						_mats[i].append([e, e[1], e[2]])
	var paint := false
	for i in 3:
		_speed[i] = move_toward(_speed[i], 0.0 if stopped[i] else 1.0, delta * (7.0 if stopped[i] else 1.2))
		_turn[i].rotate_object_local(Vector3.UP, SPIN[i] * (_speed[i] + 4.0 * hot[i]) * delta)
		# off the body until its shot is gone, then it forms again
		var out: bool = is_instance_valid(away[i]) and not away[i].gone
		_grow[i] = 0.0 if out else minf(_grow[i] + delta / 0.35, 1.0)
		_turn[i].visible = _grow[i] > 0.01
		_turn[i].scale = Vector3.ONE * maxf(_grow[i], 0.01)
		var lit := 0.0 if stopped[i] else 1.0
		if stopped[i] and stage == 1 and not down() and HOLD - _since < FLICKER:
			lit = 0.6 if fmod(_since, 0.25) < 0.1 else 0.0          # it is about to start again
		lit = maxf(lit, hot[i] * 2.4)
		if absf(lit - _lit[i]) > 0.02:
			_lit[i] = lit
			paint = true
			for e: Array in _mats[i]:
				e[0][1] = (e[1] as Color) * Color(1, 1, 1) * lerpf(0.3, 1.0, minf(lit, 1.0))
				e[0][1].a = 1.0
				e[0][2] = float(e[2]) * lerpf(0.03, 1.0, lit)
	if paint:
		enemy.model._paint(true)


# ---------------------------------------------------------------- its chains

## The next ring of the chain, straight from the last one, or the rest at its end.
func next(from: State) -> void:
	var to := "Spent"
	if not chain.is_empty() and enemy.player_alive():
		to = STATES[chain.pop_front()]
	from.emit_signal("Transitioned", from, to)


## Seconds ring i takes to wind up: long enough after the last one for your feet to be back under you.
func wind_for(i: int) -> float:
	var s := mini(stage, 2)
	if opening or last < 0:
		return maxf(WIND[s], 1.3)
	return GAP[last][i] if randf() < QUICK[s] else maxf(WIND[s], GAP[last][i])


## Never the same ring twice running, and each at least once in every chain.
func _roll_chain() -> Array:
	var out: Array = []
	var all := [LOW, HIGH, GATE]
	while out.size() < LENGTH[mini(stage, 2)]:
		var pick := all.duplicate()
		pick.shuffle()
		if not out.is_empty() and pick[0] == out.back():
			pick.reverse()
		out.append_array(pick)
	return out.slice(0, LENGTH[mini(stage, 2)])


func _begin() -> void:
	chain = FIRST_CHAIN.duplicate() if _chains == 0 and stage == 0 else _roll_chain()
	_chains += 1
	opening = true
	var st := enemy.state_machine.current_state
	if _chains > 1:
		st.emit_signal("Transitioned", st, "Blink")
	else:
		next(st)


func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	_rings(delta)
	_watch(delta)
	var st := enemy.state_machine.current_state
	if st is BossHover and enemy.player_alive() and absf(enemy.height_gap()) < EnemyWander.BOSS_WAKE_GAP + 1.0:
		_rest -= delta
		_blind = 0.0 if enemy.can_see_player() else _blind + delta
		if _rest <= 0.0 and (_blind <= 0.0 or _blind > BLIND_WAIT):
			_begin()
	elif not (st is BossHover):
		_rest = REST


## Your slips: a hit taken, a combo dropped (its last strike landing ends it: that is no drop), or in the later stages too much time.
func _watch(delta: float) -> void:
	var p := enemy.player
	if p == null or not p.alive:
		return
	var hp := p.health_component.health
	if _hp >= 0.0 and hp < _hp - 0.01:
		slip()
	_hp = hp
	var m := p.melee
	if m._string_serial != _combo:
		if stage >= 2 and not _order.is_empty() and _loop.x != m._string_serial and not down():
			_start_all()
		elif not _finished and _combo == _loop.x:
			slip()
		_combo = m._string_serial
		_finished = false
	if stage == 1 and not _order.is_empty() and not down():
		_since += delta
		if _since >= HOLD:
			_start_all()
		_marks()
