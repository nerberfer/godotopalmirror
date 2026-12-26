extends Node
class_name PufferBoss
## THE SPOREMOTHER, a Grotto boss (floor 4). Drayton, Dec 22 2026: floor 4 bosses should be "mechanically more difficult than
## those on floor 2 but also still possible to no-hit for a very seasoned player. they should also teach more complicated
## mechanics"; of three ideas, "i like carry the spores and your suggestions".
##
##   CARRY    every attack is full of live spores: dodge it cleanly and some stick to your weapon (SporeLoad).
##   THROW    any hit on her, any time, sends all you carry across into her, where they stick, glowing (StuckSpores). (It took the last strike of
##            a combo until Drayton, Dec 23 2026: "it isn't clear how to release them to her"; of the ways to change it, "let's do A".)
##            Hold too many or too long and they burst on you.
##   POP      `need` of her own spores and she swells, bursts and drops to the floor, Exposed (AbPufferPop).
##   HIDE     until she bursts hardly anything gets through to her (Drayton, Dec 22 2026: "the only way to do material damage to it
##            should be to build the spores up and make it exposed"); while she lies Exposed all of it does. A dodge counter
##            is only a bonus, never needed.
##
## She fights in chains: attacks one after another with no rest between, then she sags, spent, within reach (AbPufferSag), until just after
## your hit. Each burst brings something new (`stage`; Drayton, Dec 23 2026: "it feels very repetitive now so maybe as it goes on it ramps up and
## introduces more?", and harder to make up for the easier throw):
##   0   her web, the drop and the cap you slide under, one at a time
##   1   thorns along the floor to jump, mixed at random with the cap, two to a turn; the next attack begins with the last still coming
##   2   the drop can bounce into a second; some chains end in a fast volley, high and low
##   3   longer volleys, and all of it faster
## A child node of the enemy, named "Boss". Her attacks are never picked by weight: this hands them out (`next`).

const FIRST_CHAIN := ["Web", "Cap", "Drop"]      # each once, the web first: it shows where spores go
const LENGTH := [4, 4, 5, 5]      # attacks in a chain, by stage; which ones is rolled each time (_roll_chain)
const WEBS := [1, 1, 1, 2]        # webs in one, at most
const VOLLEY := [0, 0, 4, 6]      # throws in a volley
const VOLLEYS := [0.0, 0.0, 0.6, 0.75]           # how often one ends a chain
const NEED := [10, 14, 20, 22]    # spores to pop her: about two chains' worth
const LEAVES := {"Web": 3, "Cap": 1, "Mix": 2, "Drop": 2, "Double": 4}      # spores each leaves on you
const STATE := {"Cap": "Throw", "Mix": "Throw", "Volley": "Throw", "Double": "Drop"}      # which state does it, where the name differs
const WEB_SPORES := 3             # one for each of its pods
const HIDE := 0.1                 # what gets through her hide until she bursts (AbPufferPop opens her)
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
var now := ""                     # which attack of the chain she is on
var stuck: StuckSpores
var _struck := false
var _feeding := false              # her own spores are hurting her: not a hit of yours
var _swell := 0.0
var _started := false


func _ready() -> void:
	enemy = get_parent() as Enemy
	enemy.boss_mark_color = MARK
	enemy.hide_mult = HIDE
	enemy.hurt.connect(_on_hurt)
	enemy.killed.connect(func(_e: Enemy) -> void:
		stuck.burst(enemy.get_parent())
		_over())
	stuck = StuckSpores.new()
	add_child(stuck)
	_dress.call_deferred()
	_marks()


func _dress() -> void:
	if enemy.model:
		stuck.setup(enemy.model)


## Any blow, bolt or spell of yours, not a status burning on.
func _on_hurt(attack: Attack) -> void:
	if not _feeding and not attack.status_tick and attack.attacker == enemy.player:
		_struck = true                                       # (thrown in _process, not in the middle of the blow)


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
		now = String(chain.pop_front())
		to = STATE.get(now, now)
	from.emit_signal("Transitioned", from, to)


func last_of_chain() -> bool:
	return chain.is_empty()


## What AbPufferThrow throws in this turn of the chain, high or low.
func take_shots() -> Array:
	var s := mini(stage, 3)
	match now:
		"Volley":
			return _mix(VOLLEY[s])
		"Mix":
			return _mix(2)
	return ["cap"]


## n of them at random, never three the same running, and never all the same.
func _mix(n: int) -> Array:
	var out: Array = []
	for i in n:
		var k: String = ["cap", "wave"].pick_random()
		if i >= 2 and out[i - 1] == k and out[i - 2] == k or i == n - 1 and n > 2 and out.count(k) == i:
			k = "wave" if k == "cap" else "cap"
		out.append(k)
	return out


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
	if _struck:
		_struck = false
		if not (st is AbPufferPop and (st as AbPufferPop).phase < AbPufferPop.Phase.OPEN):
			_throw()
	stuck.full = clampf(float(fed) / need(), 0.0, 1.0)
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


## A chain in any order (Drayton, Dec 22 2026: her attacks should "be more mixed"): never the same attack twice running, few webs (WEBS), or
## it is all dashes, and never more spores than you can carry.
func _roll_chain() -> Array:
	var s := mini(stage, 3)
	var out: Array = []
	var last: Array = ["Volley"] if randf() < VOLLEYS[s] else []
	var room: int = SporeLoad.MOST - (VOLLEY[s] if last else 0)
	var webs := 0
	while out.size() < LENGTH[s] - last.size():
		var pick: Array = [["Web", "Cap", "Cap", "Drop", "Drop"], ["Web", "Mix", "Mix", "Mix", "Drop", "Drop"],
				["Web", "Mix", "Mix", "Drop", "Double"], ["Web", "Mix", "Mix", "Double", "Double"]][s]
		var before := "" if out.is_empty() else String(STATE.get(out.back(), out.back()))
		if webs >= WEBS[s]:
			pick.erase("Web")
		pick = pick.filter(func(a: String) -> bool: return LEAVES[a] <= room and STATE.get(a, a) != before)
		if pick.is_empty():
			break
		out.append(pick.pick_random())
		room -= LEAVES[out.back()]
		webs += int(out.back() == "Web")
	if last and not out.is_empty() and out.back() == "Mix":
		out.pop_back()                                       # (straight on into the volley it would be one long one)
	return out + last


# ---------------------------------------------------------------- what she swallows

func _throw() -> void:
	if not is_instance_valid(carried) or carried.count == 0 or not enemy.player_alive():
		return
	var from := carried.hand()
	var n := carried.take()
	thrown.append(n)
	Sfx.play("spore_throw", 0.0, 1.0)
	for i in n:
		var slot := stuck.take(from)
		FlyingSpore.send(enemy.get_parent(), from, stuck.at.bind(slot), 0.24, 0.035 * i, _land_in.bind(i, n, slot))


func _land_in(i: int, n: int, slot: Vector3) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead:
		return
	FX.puffs(enemy.get_parent(), stuck.at(slot), SporeWeb.COLOR, 5, 2.4, 0.16, 0.0, 0.4)
	Sfx.play_at("spore_swallow", enemy.center(), 0.0, 0.85 + 0.05 * i)
	if not (enemy.state_machine.current_state is AbPufferPop):
		fed += 1
		stuck.stick(slot)
		_marks()
	if i < n - 1:
		return
	# the last one in: she feels them all together
	var atk := Attack.new(enemy.health_component.MaxHealth * n * (SHARE + SHARE_MORE * (n - 1)), enemy.player, 0.0)
	_feeding = true
	enemy.take_hit(atk)
	_feeding = false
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
