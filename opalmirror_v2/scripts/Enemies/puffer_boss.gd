extends Node
class_name PufferBoss
## THE SPOREMOTHER, a Grotto boss (floor 4). Drayton, Dec 22 2026: floor 4 bosses should be "mechanically more difficult than
## those on floor 2 but also still possible to no-hit for a very seasoned player. they should also teach more complicated
## mechanics"; of three ideas, "i like carry the spores and your suggestions".
##
##   CARRY    every attack is full of live spores: dodge it cleanly and some stick to your weapon (SporeLoad).
##   THROW    the last strike of a combo on her throws all you carry back into her. Hold too many or too long and they burst on you.
##   POP      `need` of her own spores and she swells, bursts and drops to the floor, Exposed (AbPufferPop).
##   HIDE     until she bursts hardly anything gets through to her (Drayton, Dec 22 2026: "the only way to do material damage to it
##            should be to build the spores up and make it exposed"); while she lies Exposed all of it does. A dodge counter
##            is only a bonus, never needed.
##
## She fights in chains: attacks one after another with no rest between, then she sags, spent, within reach (AbPufferSag). After each
## pop the chains get longer and overlap: the next attack begins with the last one still on its way.
## A child node of the enemy, named "Boss". Her attacks are never picked by weight: this hands them out (`next`).

const FIRST_CHAIN := ["Web", "Line", "Drop"]     # each once, the web first: it shows where spores go
const LENGTH := [4, 5, 6]         # attacks in a chain, by stage; which ones is rolled each time (_roll_chain)
const WEBS := [1, 1, 2]           # webs in one, at most
const LINES := [2, 2, 2]          # canopies in a Line that opens a chain...
const LINES_LATER := 1            # ...and in one further on
const NEED := [10, 15, 20]         # spores to pop her
const WEB_SPORES := 3             # one for each of its pods
const HIDE := 0.05                # what gets through her hide until she bursts (AbPufferPop opens her)
const BURST := 0.06               # of her health, her own burst
const SHARE := 0.007              # of her health, a spore
const SHARE_MORE := 0.0006        # and this much more for each other one with it
const SWELL := 0.3                # how much bigger she is just before she pops
const REST := 0.3                 # s she hovers before a chain
const BLIND_WAIT := 2.5           # s out of her sight before she comes anyway
const MARK := Color(0.62, 0.95, 0.4)

var enemy: Enemy
var stage := 0                    # times she has popped
var fed := 0
var chain: Array = []
var opening := false               # the attack now on is the chain's first
var carried: SporeLoad
var pops := 0
var thrown: Array[int] = []       # how many each time (tests)
var _chains := 0                  # begun
var _rest := REST
var _blind := 0.0
var _finished := false
var _swell := 0.0
var _started := false


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.hide_mult = HIDE
	enemy.finished.connect(func() -> void: _finished = true)     # (thrown in _process, not in the middle of the blow)
	enemy.killed.connect(func(_e: Enemy) -> void: _over())
	_marks()


func _exit_tree() -> void:
	_over()


func _over() -> void:
	if is_instance_valid(carried):
		carried.drop()
		carried.queue_free()
	carried = null


func need() -> int:
	return NEED[mini(stage, NEED.size() - 1)]


## An attack was dodged cleanly at `at`: n spores stick, and the dash that did it is paid back (you must always have one for the
## next: three bars refilling one in 4 s couldn't pay for a chain; the Elder Burrower's leaps do the same).
func dodged(at: Vector3, n: int, dash: bool = false) -> void:
	if dash and enemy.player_alive():
		enemy.player.stamina = minf(enemy.player.stamina + 1.0, enemy.player._stamina_max())
	if is_instance_valid(carried) and not enemy.is_dead:
		carried.catch_from(at, n)


## The next attack of the chain, straight from the last one, or the sag at its end.
func next(from: State) -> void:
	opening = from is BossHover
	var to := "Sag"
	if not chain.is_empty() and enemy.player_alive():
		to = String(chain.pop_front())
	from.emit_signal("Transitioned", from, to)


func last_of_chain() -> bool:
	return chain.is_empty()


func own(web: SporeWeb) -> void:
	web.cut_through.connect(func(at: Vector3) -> void: dodged(at, WEB_SPORES, true))


## How far something can fly from `from` (on the floor) at chest to head height: over the rubble, but not through walls and pillars.
static func head_way(e: Enemy, from: Vector3, dir: Vector3, want: float) -> float:
	var ball := SphereShape3D.new()
	ball.radius = 0.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = from + Vector3.UP * 1.6
	q.motion = dir * want
	q.collision_mask = 1
	return want * e.get_world_3d().direct_space_state.cast_motion(q)[0]


func _process(delta: float) -> void:
	if enemy == null or enemy.is_dead:
		return
	var st := enemy.state_machine.current_state
	if not _started and not (st is EnemyWander) and enemy.player_alive():
		_started = true
		carried = SporeLoad.new()
		carried.name = "SporeLoad"
		carried.boss = enemy
		carried.damage = enemy.attack_damage * 1.3
		enemy.player.add_child(carried)
	if _finished:
		_finished = false
		_throw()
	# she swells with what she has swallowed
	var want := 0.0 if st is AbPufferPop else SWELL * float(fed) / need()
	_swell = lerpf(_swell, want, 1.0 - exp(-delta * 7.0))
	enemy.size = 1.0 + _swell
	if st is BossHover and enemy.player_alive() and absf(enemy.height_gap()) < EnemyWander.BOSS_WAKE_GAP + 1.0:
		_rest -= delta
		_blind = 0.0 if enemy.can_see_player() else _blind + delta
		if _rest <= 0.0 and (_blind <= 0.0 or _blind > BLIND_WAIT):
			_begin()
	elif not (st is BossHover):
		_rest = REST


func _begin() -> void:
	chain = FIRST_CHAIN.duplicate() if _chains == 0 and stage == 0 else _roll_chain()
	_chains += 1
	next(enemy.state_machine.current_state)


## A chain in any order (Drayton, Dec 22 2026: her attacks should "be more mixed"): never the same attack twice running, and
## few webs (WEBS), or it is all dashes.
func _roll_chain() -> Array:
	var s := mini(stage, LENGTH.size() - 1)
	var out: Array = []
	var webs := 0
	while out.size() < LENGTH[s]:
		var pick: Array = ["Web", "Line", "Line", "Drop", "Drop"]
		if webs >= WEBS[s]:
			pick.erase("Web")
		if not out.is_empty():
			pick = pick.filter(func(a: String) -> bool: return a != out.back())
		out.append(pick.pick_random())
		webs += int(out.back() == "Web")
	return out


# ---------------------------------------------------------------- what she swallows

func _throw() -> void:
	if not is_instance_valid(carried) or carried.count == 0 or not enemy.player_alive():
		return
	var from := carried.hand()
	var n := carried.take()
	thrown.append(n)
	Sfx.play("spore_throw", 0.0, 1.0)
	for i in n:
		FlyingSpore.send(enemy.get_parent(), from, _belly, 0.22, 0.035 * i, _swallow.bind(i, n))


func _belly() -> Vector3:
	return enemy.center() + Vector3.UP * 0.3 if is_instance_valid(enemy) else Vector3.ZERO


func _swallow(i: int, n: int) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead:
		return
	FX.puffs(enemy.get_parent(), _belly(), SporeWeb.COLOR, 5, 2.4, 0.16, 0.0, 0.4)
	Sfx.play_at("spore_swallow", enemy.center(), 0.0, 0.85 + 0.05 * i)
	if not (enemy.state_machine.current_state is AbPufferPop):
		fed += 1
		_marks()
	if i < n - 1:
		return
	# the last one in: they go off inside her together
	var atk := Attack.new(enemy.health_component.MaxHealth * n * (SHARE + SHARE_MORE * (n - 1)), enemy.player, 0.0)
	enemy.take_hit(atk)
	if enemy.is_dead:
		return
	if enemy.player_alive():
		enemy.player.add_shake(0.1 + 0.05 * n)
	enemy.react_hit(enemy.direction_to_player() * -1.0, 0.8 + 0.2 * n, n >= 5)
	if fed >= need() and not (enemy.state_machine.current_state is AbPufferPop):
		chain.clear()
		enemy.state_machine.transition_to("Pop")


## AbPufferPop, as she fills herself again.
func next_stage() -> void:
	stage += 1
	fed = 0
	_marks()


## Six marks under her bar, filling up.
func _marks() -> void:
	var out: Array[float] = []
	for i in 6:
		out.append(clampf(6.0 * fed / need() - i, 0.0, 1.0))
	enemy.boss_marks.assign(out)
