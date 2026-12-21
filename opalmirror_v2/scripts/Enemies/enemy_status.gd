class_name EnemyStatus
extends RefCounted
## Statuses on one enemy (legendary synergy plan, step 1; Drayton, Dec 14 2026): Burn, Poison,
## Chill and Charge, and the reactions between any two of them. Rules: status damage is never a
## link, never holds, never saves a whiff, and counts toward the string score of the string that
## applied it. Nothing here spends poise, holds, staggers or cuts a wind-up; Chill's freeze only
## pauses the enemy (movement, wind-up, attack timer) and skips committed attacks.

const TICK := 0.5                  # damage-over-time tick (s)
const POISON_TIME := 6.0           # each new stack refreshes this
const POISON_CAP := 10
const CHARGE_TIME := 4.0
const ARC_RANGE := 4.0             # a charged enemy passes an arc on to another charged one this close
const ARC_JUMPS := 6               # at most this many jumps in one arc chain
const CHILL_FREEZE_AT := 5         # chill applications that freeze (they reset when the chill wears off)
const FREEZE_TIME := 0.8
const FREEZE_IMMUNE := 6.0         # after a freeze it can't freeze again (or build up) for this long
const REACT_CD := 4.0              # each reaction at most once every 4 s per enemy
const THERMAL_SHOCK := 0.5         # Burn + Chill: this much of the remaining burn at once
const OVERLOAD := 0.5              # Burn + Charge: arcs carry this much of the source's remaining burn
const WILDFIRE_CAP := 3.0          # Wildfire: stacked burns up to this x the strongest single one
const STORM_CHARGE := 8.0          # Storm: Charge lasts this long
const STORM_PASSES := 2            # Storm: an arc can pass through the same enemy this many times

const C_POISON := Color(0.45, 0.85, 0.3)
const C_CHILL := Color(0.55, 0.78, 1.0)
const C_FREEZE := Color(0.7, 0.9, 1.25)
const C_CHARGE := Color(1.0, 0.9, 0.35)
const C_SIPHON := Color(0.95, 0.32, 0.42)
const SIPHON_TIME := 4.0
## Siphon (Blood's status, Drayton Dec 16 2026): a steady drain, never a build-up and burst. This
## much of each tick's damage goes into the player's blood shield (Blood Ward doubles it).
const SIPHON_SHIELD := 0.5
const HEARTSTONE_SHIELD := 0.25    # Heartstone: other statuses' ticks on a siphoned enemy feed it too
const REACTIONS := {
	"toxic_flare": {"name": "Toxic Flare", "color": Color(0.85, 0.75, 0.2)},
	"thermal_shock": {"name": "Thermal Shock", "color": Color(1.0, 0.6, 0.75)},
	"overload": {"name": "Overload", "color": Color(1.0, 0.7, 0.25)},
	"numbing_venom": {"name": "Numbing Venom", "color": Color(0.45, 0.85, 0.8)},
	"galvanic": {"name": "Galvanic", "color": Color(0.75, 0.95, 0.3)},
	"brittle": {"name": "Brittle", "color": Color(0.85, 0.9, 1.0)},
}

var e: Enemy
var burn_t := 0.0
var burn_dps := 0.0
var _burn_tick := 0.0
var poison_stacks := 0
var poison_t := 0.0
var poison_dps := 0.0              # per stack
var _poison_tick := 0.0
var chill_t := 0.0
var chill_build := 0
var freeze_t := 0.0
var freeze_cd := 0.0
var charge_t := 0.0
var _react_cd := {}
var _serial := 0                   # the string that last applied a status (its ticks score for it)
var _fx_t := 0.0
var burn_peak := 0.0               # the strongest single burn while burning (Wildfire's cap)
var siphon_t := 0.0
var siphon_dps := 0.0
var _siphon_tick := 0.0
var _burns: Array = []             # Pyre: each burn on it, [damage a second, time left]
var stored := 0.0                  # Capacitor: what your hits have stored while it was shocked

const PYRE_BURNS := 3
const PLAGUE_STACKS := 3
const PLAGUE_R := 3.0


func _init(owner: Enemy) -> void:
	e = owner


func burning() -> bool: return burn_t > 0.0
func poisoned() -> bool: return poison_stacks > 0 and poison_t > 0.0
func chilled() -> bool: return chill_t > 0.0
func charged() -> bool: return charge_t > 0.0
func frozen() -> bool: return freeze_t > 0.0
func siphoned() -> bool: return siphon_t > 0.0
func exposed() -> bool: return e.exposed()

## How many statuses are on it (Prism).
func count() -> int:
	return int(burning()) + int(poisoned()) + int(chilled()) + int(charged()) + int(siphoned()) + int(exposed())


## Siphon: damage a second for `time` s (the stronger kept, the time refreshed).
func add_siphon(dps: float, time: float = SIPHON_TIME) -> void:
	if e.is_dead or dps <= 0.0:
		return
	if not siphoned():
		FX.burst(e.get_parent(), e.center() + Vector3.UP * 0.3, C_SIPHON, 8, 2.0, 0.08, -1.0, 0.4)
		siphon_dps = 0.0
	time += amp("siphon_time")
	siphon_dps = maxf(siphon_dps, dps)
	siphon_t = maxf(siphon_t, time)
	_mark_string()


## Enemy.expose calls this when an exposure starts.
func on_exposed() -> void:
	_mark_string()
	FX.burst(e.get_parent(), e.center() + Vector3.UP * 0.4, Enemy.EXPOSURE_GOLD, 10, 2.5, 0.08, 0.5, 0.35)


# ---------------- applying ----------------

## Amplifier stats (ItemDB amplifier affixes) and legendary properties, from the player's gear.
static func amp(key: String) -> float:
	return float(Game.stats.get(key, 0.0))

static func prop(id: String) -> bool:
	return Game.has_prop(id)

func _mark_string() -> void:
	var p := e.player
	if p != null and is_instance_valid(p) and p.melee != null:
		var s: int = p.melee.status_string()
		if s != 0:
			_serial = s


## Burn: one burn at a time, the stronger one kept. Wildfire: burns add up, to 3x the strongest.
## `time` gets the burn-time amplifier; burn damage % applies as it ticks. `passed`: a burn handed on by
## another enemy (Spreading Flame), its time stretched already.
func add_burn(total_damage: float, time: float, passed: bool = false) -> void:
	if e.is_dead or time <= 0.0:
		return
	var was := burning()
	var dps := total_damage / time
	if not passed:
		time = (time + amp("burn_time")) * (2.0 if Game.perk("smoulder") else 1.0)
	burn_peak = maxf(burn_peak if was else 0.0, dps)
	if was and prop("wildfire"):
		burn_dps = minf(burn_dps + dps, burn_peak * WILDFIRE_CAP)
	elif Game.perk("pyre"):
		_burns.append([dps, time])
		if _burns.size() > PYRE_BURNS:               # the weakest gives way
			_burns.sort_custom(func(a, b): return a[0] * a[1] > b[0] * b[1])
			_burns.resize(PYRE_BURNS)
		_sum_burns()
	else:
		burn_dps = maxf(burn_dps if was else 0.0, dps)
	burn_t = maxf(burn_t, time)
	_mark_string()
	if not was:
		if chilled():
			_thermal_shock()
		if poisoned():
			_react_pop("toxic_flare")


## Pyre: the burns on it side by side; burn_dps and burn_t are their sum and the longest.
func _sum_burns() -> void:
	burn_dps = 0.0
	burn_t = 0.0
	for b in _burns:
		burn_dps += b[0]
		burn_t = maxf(burn_t, b[1])


## Cinder Step: the flames `mult` stronger, lasting at least `time`.
func fan_burn(mult: float, time: float) -> void:
	burn_dps *= mult
	burn_t = maxf(burn_t, time)
	for b in _burns:
		b[0] *= mult
		b[1] = maxf(b[1], time)


## Poison: up to POISON_CAP stacks, each `dps` a second; a new stack refreshes the timer.
func add_poison(stacks: int, dps: float, time: float = POISON_TIME) -> void:
	if e.is_dead or stacks <= 0:
		return
	var was := poisoned()
	poison_stacks = mini((poison_stacks if was else 0) + stacks, cap())
	poison_dps = maxf(poison_dps if was else 0.0, dps)
	poison_t = maxf(poison_t, time + amp("poison_time"))
	_mark_string()
	if poison_stacks >= cap() and react_ready("plague_heart") and Game.perk("plague_heart"):
		_react_cd["plague_heart"] = REACT_CD
		FX.puffs(e.get_parent(), e.center(), C_POISON, 26, 4.0, 0.2, 0.0, 0.7)
		Sfx.play_at("hit_flesh", e.center(), -4.0, 0.6)
		for o: Enemy in _others(PLAGUE_R):
			o.apply_poison(PLAGUE_STACKS, poison_dps)
	if not was:
		if burning():
			_react_pop("toxic_flare")
		if chilled():
			_react_pop("numbing_venom")


## The poison stack cap, with the stack-cap amplifier.
func cap() -> int:
	return POISON_CAP + int(amp("poison_cap"))


## Chill: the movement slow (Enemy.apply_slow) plus one step of build-up toward a freeze.
## Amplifiers: stronger (capped at ItemDB.CHILL_MAX) and longer.
func add_chill(fraction: float, time: float) -> void:
	if e.is_dead:
		return
	fraction = minf(fraction * (1.0 + amp("chill_pct")), ItemDB.CHILL_MAX)
	time += amp("chill_time")
	var was := chilled()
	e.apply_slow(fraction, time)
	chill_t = maxf(chill_t, time)
	_mark_string()
	if not was:
		if burning():
			_thermal_shock()
		if poisoned():
			_react_pop("numbing_venom")
	if freeze_cd > 0.0 or frozen():
		return
	chill_build += 1
	if chill_build >= CHILL_FREEZE_AT - (1 if Game.perk("permafrost") else 0):
		_try_freeze()


func add_charge(time: float = CHARGE_TIME) -> void:
	if e.is_dead:
		return
	time += amp("shock_time")
	if prop("storm"):
		time = maxf(time, STORM_CHARGE)
	if not charged():
		FX.burst(e.get_parent(), e.center() + Vector3.UP * 0.3, C_CHARGE, 8, 2.5, 0.08, 1.0, 0.3)
	charge_t = maxf(charge_t, time)
	_mark_string()


# ---------------- freeze ----------------

## Freezes it in place for FREEZE_TIME: no movement, its wind-up and attack timer pause.
## Not during a committed attack (Grotto design: those must be dodged); the build-up stays full
## and the next chill tries again. Not on unstoppable enemies.
func _try_freeze() -> void:
	if e.unstoppable:
		chill_build = 0
		return
	var sm := e.state_machine
	var cur = sm.current_state if sm else null
	if cur is EnemyAbility and (cur as EnemyAbility).committed and (e.winding > 0.0 or e.strike_in < 50.0):
		return
	chill_build = 0
	freeze_t = FREEZE_TIME + (0.4 if Game.perk("permafrost") else 0.0)
	freeze_cd = FREEZE_IMMUNE + freeze_t
	if sm and not e.dummy:
		sm.process_mode = Node.PROCESS_MODE_DISABLED
	e.velocity = Vector3.ZERO
	FX.burst(e.get_parent(), e.center(), C_FREEZE, 18, 3.0, 0.12, 1.0, 0.5)
	DamageNumber.spawn(e.get_parent(), e.center() + Vector3.UP * (0.7 + e.body_radius), "Frozen", C_FREEZE)
	Sfx.play_at("hit_crystal", e.center(), -3.0, 1.35)


## Glacier Heart: freeze it now if it's chilled, by the same rules as the build-up.
func freeze_chilled() -> void:
	if chilled() and not frozen() and freeze_cd <= 0.0:
		_try_freeze()


func _thaw() -> void:
	freeze_t = 0.0
	var sm := e.state_machine
	if sm and not e.dummy and not e.is_dead:
		sm.process_mode = Node.PROCESS_MODE_INHERIT
	e.sprite.modulate = e.base_modulate


# ---------------- ticking ----------------

## Called every physics frame (also while frozen).
func tick(delta: float) -> void:
	for k in _react_cd.keys():
		_react_cd[k] = maxf(float(_react_cd[k]) - delta, 0.0)
	freeze_cd = maxf(freeze_cd - delta, 0.0)
	if freeze_t > 0.0:
		freeze_t -= delta
		if freeze_t <= 0.0:
			_thaw()
	if charge_t > 0.0:
		charge_t -= delta
	if chill_t > 0.0:
		chill_t -= delta
		if chill_t <= 0.0:
			chill_build = 0                  # the build-up wears off with the chill
	if burn_t > 0.0:
		if _burns.is_empty():
			burn_t -= delta
		else:
			for b in _burns:
				b[1] -= delta
			_burns = _burns.filter(func(b): return b[1] > 0.0)
			_sum_burns()
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = TICK / 0.7 if Game.perk("smoulder") else TICK
			var d := burn_dps * TICK * (1.0 + amp("burn_pct")) * e.exposure_damage_multiplier()
			_dot(d, DamageNumber.BURN_COLOR)
			FX.burst(e.get_parent(), e.center(), Color(1.0, 0.5, 0.15), 5, 1.5, 0.12, 2.0, 0.4)
	if siphon_t > 0.0:
		siphon_t -= delta
		_siphon_tick -= delta
		if _siphon_tick <= 0.0:
			_siphon_tick = TICK / 1.25 if Game.perk("bloodletting") else TICK
			var d := siphon_dps * TICK * (1.0 + amp("siphon_pct")) * e.exposure_damage_multiplier()
			_dot(d, C_SIPHON, true)
			FX.puffs(e.get_parent(), e.center(), C_SIPHON, 3, 1.0, 0.1, -1.0, 0.5)
	if poisoned():
		# Numbing Venom: poison lasts twice as long on a chilled enemy
		poison_t -= delta * (0.5 if chilled() else 1.0)
		# Toxic Flare: poison ticks twice as fast while it burns
		var every := TICK * (0.5 if burning() else 1.0)
		if poison_stacks >= cap() and Game.perk("festering"):
			every /= 1.2
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = every
			var d := poison_tick()   # full tick: Flare doubles the rate
			_dot(d, C_POISON)
			FX.puffs(e.get_parent(), e.center() + Vector3.UP * 0.2, C_POISON, 3, 0.7, 0.1, -0.5, 0.6)
		if poison_t <= 0.0:
			poison_stacks = 0
	_fx_t -= delta
	if _fx_t <= 0.0:
		_fx_t = 0.2
		if chilled():
			FX.puffs(e.get_parent(), e.center(), C_CHILL, 3, 0.8, 0.1, 1.0, 0.5)
		if charged():
			FX.burst(e.get_parent(), e.center() + Vector3.UP * randf_range(-0.2, 0.4), C_CHARGE, 2, 2.5, 0.05, 0.0, 0.18)
	if frozen():
		e.sprite.modulate = C_FREEZE


## One poison tick's damage (every stack, the poison amplifier).
func poison_tick() -> float:
	return poison_dps * poison_stacks * TICK * (1.0 + amp("poison_pct")) * e.exposure_damage_multiplier()


## A damage-over-time tick: no link, no hold; scores for the string that applied it. A Siphon
## tick fills the player's blood shield; with Heartstone, other ticks on a siphoned enemy do too.
func _dot(d: float, col: Color, siphon: bool = false) -> void:
	if d <= 0.0 or e.is_dead:
		return
	var hp_was: float = e.health_component.health
	DamageNumber.spawn(e.get_parent(), e.center() + Vector3.UP * 0.3, d, col)
	e.health_component.damage(Attack.new(d, null, 0.0))
	var dealt: float = hp_was - e.health_component.health
	_score(dealt)
	var share := 0.0
	if siphon:
		share = SIPHON_SHIELD
	elif siphoned() and prop("heartstone"):
		share = HEARTSTONE_SHIELD
	var p := e.player
	if share > 0.0 and dealt > 0.0 and p != null and is_instance_valid(p) and p.legend != null:
		p.legend.add_blood(dealt * share * (2.0 if prop("blood_ward") else 1.0))


func _score(dealt: float) -> void:
	var p := e.player
	if _serial != 0 and p != null and is_instance_valid(p) and p.melee != null:
		p.melee.status_landed(_serial, dealt)


# ---------------- its death (skill tree) ----------------

## Other living enemies within `r`, nearest first.
func _others(r: float) -> Array:
	var out: Array = []
	for n in e.get_tree().get_nodes_in_group("Enemy"):
		var o := n as Enemy
		if o != null and o != e and not o.is_dead and o.center().distance_to(e.center()) <= r + o.body_radius:
			out.append(o)
	out.sort_custom(func(a, b): return a.center().distance_squared_to(e.center()) < b.center().distance_squared_to(e.center()))
	return out


## Enemy.on_death: what its statuses do to the others (Spreading Flame, Contagion, Avalanche, Capacitor).
func on_death() -> void:
	if burning() and Game.perk("spreading_flame"):
		for o: Enemy in _others(6.0).slice(0, 1):
			o.status.add_burn(burn_dps * maxf(burn_t, 1.0), maxf(burn_t, 1.0), true)
			Spells._beam(e.get_parent(), e.center(), o.center(), Color(1.0, 0.5, 0.15))
	if poisoned() and Game.perk("contagion") and not prop("blight"):     # (Blight passes them all)
		for o: Enemy in _others(6.0).slice(0, 1):
			o.apply_poison(ceili(poison_stacks * 0.5), poison_dps)
			Spells._beam(e.get_parent(), e.center(), o.center(), C_POISON)
	if chilled() and Game.perk("avalanche"):
		FX.burst(e.get_parent(), e.center(), C_FREEZE, 24, 5.0, 0.1, 0.0, 0.5)
		Sfx.play_at("hit_crystal", e.center(), -4.0, 1.2)
		for o: Enemy in _others(4.0):
			o.apply_chill(0.3, 3.0)
	if stored > 0.0 and charged():
		var hit := {}
		for o: Enemy in _others(4.0):
			if not hit.has(o):
				arc(e, o, stored, e.player, hit)
		if not hit.is_empty():
			Sfx.play_at("chain_spark", e.center(), -2.0, 0.8)


# ---------------- reactions ----------------

func react_ready(id: String) -> bool:
	return float(_react_cd.get(id, 0.0)) <= 0.0


## Shows the reaction's name over the enemy; returns false while it is on cooldown.
func _react_pop(id: String) -> bool:
	if not react_ready(id):
		return false
	_react_cd[id] = REACT_CD
	var r: Dictionary = REACTIONS[id]
	DamageNumber.spawn(e.get_parent(), e.center() + Vector3.UP * (0.9 + e.body_radius), r.name, r.color)
	return true


## Burn + Chill: when the second one lands, half the remaining burn at once.
func _thermal_shock() -> void:
	if not _react_pop("thermal_shock"):
		return
	_dot(burn_dps * maxf(burn_t, 0.0) * THERMAL_SHOCK * (1.0 + amp("burn_pct")) * e.exposure_damage_multiplier(), REACTIONS.thermal_shock.color)
	FX.burst(e.get_parent(), e.center(), Color(1.0, 0.8, 0.85), 14, 3.0, 0.1, 1.0, 0.4)


## One arc of shock from `src` (an enemy, or null) to `dst` for `dmg`. Reactions on the way:
## Brittle (a chilled target can crit), Galvanic (a poisoned target gains a stack), Overload (a
## burning source passes half its burn). Then, if `dst` is charged, the arc jumps on to the nearest
## other charged enemy within ARC_RANGE (+ the arc-reach amplifier) that this chain hasn't hit.
## `hit` counts the chain's hits per enemy (Storm: twice). Conductor: the root arc may also jump to
## uncharged enemies, 1 jump for every 3 links of the streak. Shock damage % applies to each hit.
static var _extra_jumps := 0
static func arc(src: Enemy, dst: Enemy, dmg: float, p: Player, hit: Dictionary, col: Color = C_CHARGE, depth: int = 0) -> void:
	var passes := STORM_PASSES if prop("storm") else 1
	if dst == null or dst.is_dead or int(hit.get(dst, 0)) >= passes or depth >= ARC_JUMPS:
		return
	if depth == 0:
		_extra_jumps = 0
		if prop("conductor") and p != null and is_instance_valid(p) and p.melee != null:
			_extra_jumps = int(p.melee.streak / 3)
		if Game.perk("spark_gap"):
			_extra_jumps += 1
	hit[dst] = int(hit.get(dst, 0)) + 1
	var ds := dst.status
	var crit := false
	var dealt := dmg * (1.0 + amp("shock_pct"))
	if ds.chilled() and ds._react_pop("brittle"):
		var st: Dictionary = Game.stats
		if randf() < float(st.get("crit", 0.0)):
			crit = true
			dealt *= float(st.get("crit_mult", 1.5))
	if src != null and is_instance_valid(src) and src.status.burning() and ds._react_pop("overload"):
		ds.add_burn(src.status.burn_dps * src.status.burn_t * OVERLOAD, 3.0)
	if ds.poisoned() and ds._react_pop("galvanic"):
		ds.add_poison(1, ds.poison_dps)
	var from: Vector3 = src.center() if src != null and is_instance_valid(src) else dst.center() + Vector3.UP
	Spells._beam(dst.get_parent(), from, dst.center(), col)
	if dealt > 0.0:
		var hp_was: float = dst.health_component.health
		var atk := Attack.new(dealt, p, 0.0)
		atk.crit = crit
		dst.take_hit(atk)
		if p != null and is_instance_valid(p) and p.melee != null:
			p.melee._add_score(hp_was - dst.health_component.health)
	var free := false
	if not ds.charged():
		if _extra_jumps <= 0:
			return
		free = true                                  # Conductor: jump on anyway
	var best: Enemy = null
	var best_d := ARC_RANGE + amp("arc_range")
	for n in dst.get_tree().get_nodes_in_group("Enemy"):
		var o := n as Enemy
		if o == null or o == dst or o.is_dead or int(hit.get(o, 0)) >= passes:
			continue
		if not o.status.charged() and _extra_jumps <= 0:
			continue
		var d := o.center().distance_to(dst.center())
		if d <= best_d:
			best_d = d
			best = o
	if best != null:
		if free or not best.status.charged():
			_extra_jumps -= 1
		arc(dst, best, dmg, p, hit, col, depth + 1)
