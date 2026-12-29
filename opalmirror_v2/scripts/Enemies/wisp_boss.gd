extends Node
class_name WispBoss
## THE UNBROKEN WISP, a floor 6 boss, on the island (BossIsland). Drayton, Dec 28 2026, after "this basically just feels like a reskinned
## sentry fight really. how can we spruce it up": picked "Ride its rings into the sky" of three ideas.
##
##   RINGS    it wears three crystal rings, one for each of your moves: a low one (jump), a high one (slide), an upright one (dash).
##            It throws them at you one after another, or bursts them out when you are close (AbWispRing, RingShot).
##   CLIMB    at the end of a chain it flies up out of reach and its rings hang as the way there: the same three moves now throw you from
##            one ring to the next and up to it (AbWispClimb, RingPath). The three marks under its health fill as you take them.
##   CRASH    strike it up there and it falls to the floor with you, Exposed (AbWispCrash).
## It takes your damage in full all the time. (Until then its rings kept most of it out, and strikes with their moves stopped them.)
##
## Stages (one more after each crash): longer, quicker chains, and a way up that bends and lasts less long. Drayton, Dec 29 2026 ("the fight is
## still quite easy"), agreed to two new things from the second on: two rings at once, the upright one always last (TWIN),
## and rings thrown at you on the way up.
## A child node of the enemy, named "Boss". Its attacks are never picked by weight: this hands them out (`next`).

enum { LOW, HIGH, GATE }
const STATES := ["LowRing", "HighRing", "GateRing"]
const FIRST_CHAIN := [LOW, HIGH, GATE]        # each once, slowly, so you see what each asks for
const LENGTH := [4, 6, 8]         # rings in a chain, by stage
const WIND := [1.4, 1.2, 1.05]    # s from one ring leaving to the next, by stage...
const QUICK := [0.0, 0.4, 0.6]    # ...or, this often, only as long as your last dodge takes (GAP)
const GAP := [[1.1, 1.15, 0.85],  # from a jump to: another, a slide, a dash
		[0.85, 0.9, 0.85],        # from a slide
		[0.85, 0.85, 0.95]]       # from a dash
const ALOFT := 2.4                # m over its floor that your feet count as up there with it
const TWIN := 0.6                 # from the second stage: how often a low or high ring brings the upright one after it along (the first always)
const REST := 0.3                 # s it hovers before a chain
const BLIND_WAIT := 2.5           # s out of its sight before it comes anyway
const SPIN := [2.4, -2.0, 1.7]    # rad/s they turn
const MARK := Color(1.0, 0.55, 0.86)

var enemy: Enemy
var stage := 0                    # times it has crashed
var crashes := 0
var chain: Array = []
var last := -1                    # the ring thrown last
var opening := false              # the ring now being thrown is the chain's first
var hot := [0.0, 0.0, 0.0]        # how brightly each glows as it is wound up (AbWispRing)
var away := [null, null, null]    # its RingShot while it is off the body
var hover := 0.0                  # its usual height
var twin := false                 # the ring being wound up brings the upright one
var _twins := 0                   # in this chain
var hurt := false                 # you were just hit: the next ring gives you time (AbWispRing)
var _hp := -1.0
var _chains := 0
var _rest := REST
var _blind := 0.0
var _turn: Array[Node3D] = [null, null, null]
var _grow := [1.0, 1.0, 1.0]
var _mats: Array = [[], [], []]   # each ring's entries in EnemyModel._mats, and what they were
var _lit := [-1.0, -1.0, -1.0]


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.hit_with.connect(_on_struck)
	enemy.killed.connect(func(_e: Enemy) -> void: _clear())
	hover = enemy.hover_height
	enemy.boss_marks.assign([0.0, 0.0, 0.0])


func _exit_tree() -> void:
	_clear()


func _clear() -> void:
	for a in away:
		if is_instance_valid(a):
			a.fade()


func down() -> bool:
	return enemy.is_node_ready() and enemy.state_machine.current_state is AbWispCrash


# ---------------------------------------------------------------- its rings

func _on_struck(_move: String) -> void:
	if not enemy.is_dead and climbing() and is_instance_valid(away[0]) and away[0] is RingPath and aloft():
		_crash.call_deferred()                   # (once the blow that did it has landed)


func _crash() -> void:
	if enemy.is_dead or not climbing():
		return
	chain.clear()
	enemy.player.add_shake(0.4)
	enemy.state_machine.transition_to("Crash")


func climbing() -> bool:
	return enemy.state_machine.current_state is AbWispClimb


## You are up in the air with it.
func aloft() -> bool:
	return enemy.player_alive() and not enemy.player.is_on_floor() \
			and enemy.player.global_position.y - Player.FEET - (enemy.global_position.y - enemy.hover_height) > ALOFT


## Its rings are off its body, hung as a way up.
func hang(path: RingPath) -> void:
	for i in 3:
		away[i] = path             # (a ring that has just gone by you fades by itself)
		_grow[i] = 0.0
	enemy.boss_marks.assign([0.0, 0.0, 0.0])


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


func next_stage() -> void:
	stage += 1


## How far up you are, under its health: a mark for each ring you took, the lit one flaring.
func _marks() -> void:
	var path := away[0] as RingPath if is_instance_valid(away[0]) and away[0] is RingPath else null
	enemy.boss_mark_hot = path.next if path and path.ready_now() else -1
	for n in 3:
		enemy.boss_marks[n] = 1.0 if path and n < path.next else 0.0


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
		_turn[i].rotate_object_local(Vector3.UP, SPIN[i] * (0.0 if down() else 1.0 + 4.0 * hot[i]) * delta)
		# off the body until its shot is gone, then it forms again
		var out: bool = is_instance_valid(away[i]) and not away[i].gone
		_grow[i] = 0.0 if out else minf(_grow[i] + delta / 0.35, 1.0)
		_turn[i].visible = _grow[i] > 0.01
		_turn[i].scale = Vector3.ONE * maxf(_grow[i], 0.01)
		var lit := maxf(0.0 if down() else 1.0, hot[i] * 2.4)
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
	var to := "Climb"
	if not chain.is_empty() and enemy.player_alive():
		var i: int = chain.pop_front()
		to = STATES[i]
		twin = stage >= 1 and i != GATE and not chain.is_empty() and chain[0] == GATE and (_twins == 0 or randf() < TWIN)
		if twin:
			chain.pop_front()
			_twins += 1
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
	_twins = 0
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
	_marks()
	_watch(delta)
	var st := enemy.state_machine.current_state
	if st is BossHover and enemy.player_alive() and not enemy.out_of_pit():
		_rest -= delta
		_blind = 0.0 if enemy.can_see_player() else _blind + delta
		if _rest <= 0.0 and (_blind <= 0.0 or _blind > BLIND_WAIT):
			_begin()
	elif not (st is BossHover):
		_rest = REST


## A hit taken.
func _watch(_delta: float) -> void:
	var p := enemy.player
	if p == null or not p.alive:
		return
	var hp := p.health_component.health
	if _hp >= 0.0 and hp < _hp - 0.01:
		hurt = true
		for a in away:                           # (one mistake, one hit)
			if is_instance_valid(a) and a is RingShot and a.twin and not a._past:
				a.fade()
	_hp = hp


## Its ring in the air holds back for you to land (RingShot.held).
func holding() -> bool:
	return away.any(func(a) -> bool: return is_instance_valid(a) and a.held)


## A ring it threw has yet to pass you.
func coming() -> bool:
	return away.any(func(a) -> bool: return is_instance_valid(a) and a is RingShot and not a.gone and not a._past)
