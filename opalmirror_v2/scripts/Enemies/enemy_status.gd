class_name EnemyStatus
extends RefCounted
## Statuses on one enemy (legendary synergy plan, step 1; Drayton, Dec 14 2026): Burn, Poison,
## Chill and Charge, and the skill tree's Fusions of any two of them. Rules: status damage is never a
## link, never holds, never saves a whiff, and counts toward the string score of the string that
## applied it. Nothing here spends poise, holds, staggers or cuts a wind-up; Chill's freeze only
## pauses the enemy (movement, wind-up, attack timer) and skips committed attacks.

const Moments := preload("res://scripts/Visual/skill_moments.gd")
const TICK := 0.5                  # damage-over-time tick (s)
const POISON_TIME := 6.0           # each new stack refreshes this
const POISON_CAP := 10
const CHARGE_TIME := 4.0
const ARC_RANGE := 4.0             # a charged enemy passes an arc on to another charged one this close
const ARC_JUMPS := 6               # at most this many jumps in one arc chain
const CHILL_FREEZE_AT := 5         # chill applications that freeze (they reset when the chill wears off)
const FREEZE_TIME := 0.8
const FREEZE_IMMUNE := 6.0         # after a freeze it can't freeze again (or build up) for this long
const SAY_LONG := 30.0
const SAY_CD := 4.0                # a Fusion's name shows at most once every 4 s per enemy (Plague Heart bursts as often)
const WILDFIRE_CAP := 3.0          # Wildfire: stacked burns up to this x the strongest single one
const STORM_CHARGE := 8.0          # Storm: Charge lasts this long
const STORM_PASSES := 2            # Storm: an arc can pass through the same enemy this many times

const C_POISON := Color(0.45, 0.85, 0.3)
const C_CHILL := Color(0.55, 0.78, 1.0)
const C_FREEZE := Color(0.7, 0.9, 1.25)
const C_CHARGE := Color(1.0, 0.9, 0.35)
const C_SIPHON := Color("ff5fc4")     # (as in the menus, ItemDB.THEMES)
const SIPHON_TIME := 4.0
## Siphon (Blood's status, Drayton Dec 16 2026): a steady drain, never a build-up and burst. This
## much of each tick's damage goes into the player's blood shield (Blood Ward doubles it).
const SIPHON_SHIELD := 0.5
const HEARTSTONE_SHIELD := 0.25    # Heartstone: other statuses' ticks on a siphoned enemy feed it too
## Fusions (skill tree; Drayton, Dec 21 2026: they replaced the reactions every two statuses used to set off): what two
## statuses do together once their Fusion is learned. The name shows over an enemy when one happens.
const FUSIONS := {
	"toxic_flare": {"name": "Toxic Flare", "color": Color(0.85, 0.75, 0.2)},
	"steam_burst": {"name": "Steam Burst", "color": Color(1.0, 0.8, 0.85)},
	"firestorm": {"name": "Firestorm", "color": Color(1.0, 0.7, 0.25)},
	"melting_point": {"name": "Melting Point", "color": Color(1.0, 0.65, 0.4)},
	"boiling_blood": {"name": "Boiling Blood", "color": Color(1.0, 0.4, 0.3)},
	"numbing_venom": {"name": "Numbing Venom", "color": Color(0.45, 0.85, 0.8)},
	"galvanic": {"name": "Galvanic", "color": Color(0.75, 0.95, 0.3)},
	"weak_point": {"name": "Weak Point", "color": Color(0.75, 0.8, 0.5)},
	"leech": {"name": "Leech", "color": Color(0.75, 0.5, 0.35)},
	"superconductor": {"name": "Superconductor", "color": Color(0.85, 0.9, 1.0)},
	"faultline": {"name": "Faultline", "color": Color(0.8, 0.7, 1.0)},
	"winter_heart": {"name": "Winter Heart", "color": Color(0.8, 0.6, 0.85)},
	"lightning_rod": {"name": "Lightning Rod", "color": Color(1.0, 0.85, 0.6)},
	"blood_circuit": {"name": "Blood Circuit", "color": Color(1.0, 0.6, 0.4)},
	"open_vein": {"name": "Open Vein", "color": Color(0.9, 0.45, 0.65)},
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
var _said := {}                    # Fusion (or "plague_heart") -> time until it can show (burst) again
var _burn_age := 0.0               # s it has been burning without a break (Melting Point)
var _spread_t := 0.0               # Conflagration: time to the next spread
var _serial := 0                   # the string that last applied a status (its ticks score for it)
var burn_peak := 0.0               # the strongest single burn while burning (Wildfire's cap)
var siphon_t := 0.0
var siphon_dps := 0.0
var _siphon_tick := 0.0
var _burns: Array = []             # Pyre: each burn on it, [damage a second, time left]
var stored := 0.0                  # Capacitor: what your hits have stored while it was shocked

const PYRE_BURNS := 3
const PLAGUE_STACKS := 3
const PLAGUE_R := 3.0
const NO_CAP := 9999               # Bottomless
const WHITE_HEAT := 2.0
const SPREAD_EVERY := 1.0          # Conflagration
const SPREAD_R := 3.0
const STREAK_HOT := 5              # White Heat, Unmasked: the streak they need
const SHATTER := 0.2
const SHATTER_R := 4.0
const ZERO_TIME := 2.0             # Absolute Zero's freeze
const OVERCHARGE := 1.2
const RECIRCUIT := 0.6             # Closed Circuit
# Fusions
const FLARE_RATE := 3.0
const STEAM_R := 4.0
const MELT_AT := 3.0
const BOILING := 1.5
const VENOM_STACKS := 2
const GALVANIC_STACKS := 3
const WEAK_POINT_TIME := 3.0
const LEECH := 0.2
const FROZEN_ARC := 2.0
const ROD := 2.0
const CIRCUIT_SHARE := 0.5
const VEIN_RATE := 3.0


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


## Each status it takes counts once toward mastering it (Game.practise).
var _counted := {}

func practise() -> void:
	for st: Array in [["burn", burning()], ["poison", poisoned()], ["chill", chilled() or frozen()], ["charge", charged()], ["crit", exposed()], ["blood", siphoned()]]:
		if st[1] and not _counted.has(st[0]):
			_counted[st[0]] = true
			Game.practise(st[0])


## Siphon: damage a second for `time` s (the stronger kept, the time refreshed).
func add_siphon(dps: float, time: float = SIPHON_TIME) -> void:
	if e.is_dead or dps <= 0.0:
		return
	if not siphoned():
		FX.burst(e.get_parent(), e.center() + Vector3.UP * 0.3, C_SIPHON, 8, 2.0, 0.08, -1.0, 0.4)
		siphon_dps = 0.0
	time = (time + amp("siphon_time")) * linger()
	siphon_dps = maxf(siphon_dps, dps)
	siphon_t = maxf(siphon_t, time)
	_mark_string()


## Enemy.expose calls this when an exposure starts.
func on_exposed() -> void:
	_mark_string()
	if Game.perk("lightning_rod"):
		say("lightning_rod")
		Moments.strike(e.get_parent(), e.center())
		add_charge()
	if poisoned() and Game.perk("weak_point"):
		say("weak_point")
		_dot(poison_over(WEAK_POINT_TIME), C_POISON)
		Moments.splatter(e.get_parent(), e.center() + Vector3.UP * 0.2)
	FX.burst(e.get_parent(), e.center() + Vector3.UP * 0.4, Enemy.EXPOSURE_COLOR, 10, 2.5, 0.08, 0.5, 0.35)


# ---------------- applying ----------------

## Amplifier stats (ItemDB amplifier affixes) and legendary properties, from the player's gear.
static func amp(key: String) -> float:
	return float(Game.stats.get(key, 0.0))

## Lingering (Curses): statuses last twice as long.
static func linger() -> float:
	return 2.0 if Game.curse("lingering") else 1.0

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
		time = (time + amp("burn_time")) * (2.0 if Game.perk("smoulder") else 1.0) * linger()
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
		_burn_age = 0.0
		_spread_t = SPREAD_EVERY
		if poisoned() and Game.perk("toxic_flare"):
			say("toxic_flare")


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
	poison_t = maxf(poison_t, (time + amp("poison_time")) * linger())
	_mark_string()
	if poison_stacks >= full() and float(_said.get("plague_heart", 0.0)) <= 0.0 and Game.perk("plague_heart"):
		_said["plague_heart"] = SAY_CD
		FX.puffs(e.get_parent(), e.center(), C_POISON, 26, 4.0, 0.2, 0.0, 0.7)
		Sfx.play_at("hit_flesh", e.center(), -4.0, 0.6)
		for o: Enemy in _others(PLAGUE_R):
			o.apply_poison(PLAGUE_STACKS, poison_dps)
	if not was and burning() and Game.perk("toxic_flare"):
		say("toxic_flare")


## Full stacks: the poison stack cap, with the stack-cap amplifier.
func full() -> int:
	return POISON_CAP + int(amp("poison_cap"))


## How many stacks it can hold: Bottomless goes past full.
func cap() -> int:
	return NO_CAP if Game.perk("bottomless") else full()


## How fast poison ticks (Toxic Flare on a burning enemy, Festering at full stacks).
func poison_rate() -> float:
	return (FLARE_RATE if burning() and Game.perk("toxic_flare") else 1.0) \
			* (1.2 if poison_stacks >= full() and Game.perk("festering") else 1.0)


## What its poison deals over the next `time` s as things stand (Rupture, Weak Point).
func poison_over(time: float) -> float:
	return poison_tick() * poison_rate() * time / TICK


## Rupture: all the poison it has left at once; the poison stays.
func rupture() -> void:
	if not poisoned():
		return
	_dot(poison_over(poison_t), C_POISON)
	FX.puffs(e.get_parent(), e.center(), C_POISON, 26, 4.0, 0.2, 0.0, 0.7)
	Sfx.play_at("hit_flesh", e.center(), -3.0, 0.6)


## Chill: the movement slow (Enemy.apply_slow) plus one step of build-up toward a freeze.
## Amplifiers: stronger (capped at ItemDB.CHILL_MAX) and longer.
func add_chill(fraction: float, time: float) -> void:
	if e.is_dead:
		return
	fraction = minf(fraction * (1.0 + amp("chill_pct")), ItemDB.CHILL_MAX)
	time = (time + amp("chill_time")) * linger()
	e.apply_slow(fraction, time)
	chill_t = maxf(chill_t, time)
	_mark_string()
	if poisoned() and Game.perk("numbing_venom"):
		say("numbing_venom")
		add_poison(VENOM_STACKS, poison_dps)
	if freeze_cd > 0.0 or frozen():
		return
	chill_build += 1
	if chill_build >= freeze_at():
		_try_freeze()


## How many chills freeze it.
func freeze_at() -> int:
	return CHILL_FREEZE_AT - (2 if Game.perk("permafrost") else 0)


## Burns side by side on it (Pyre), else 1 while it burns.
func burn_count() -> int:
	return _burns.size() if not _burns.is_empty() else int(burning())


func add_charge(time: float = CHARGE_TIME) -> void:
	if e.is_dead:
		return
	time += amp("shock_time")
	if prop("storm"):
		time = maxf(time, STORM_CHARGE)
	time *= linger()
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
	freeze_t = ZERO_TIME if Game.perk("absolute_zero") else FREEZE_TIME + (0.4 if Game.perk("permafrost") else 0.0)
	freeze_cd = FREEZE_IMMUNE + freeze_t
	if sm and not e.dummy:
		sm.process_mode = Node.PROCESS_MODE_DISABLED
	e.velocity = Vector3.ZERO
	FX.burst(e.get_parent(), e.center(), C_FREEZE, 18, 3.0, 0.12, 1.0, 0.5)
	DamageNumber.spawn(e.get_parent(), e.center() + Vector3.UP * (0.7 + e.body_radius), "Frozen", C_FREEZE)
	Sfx.play_at("hit_crystal", e.center(), -3.0, 1.35)
	if burning() and Game.perk("steam_burst"):
		_steam()
	if Game.perk("faultline"):
		say("faultline")
		FX.burst(e.get_parent(), e.center(), Color(0.80, 0.45, 1.3), 18, 5.0, 0.12, 0.0, 0.4)
		e.expose(freeze_t, true)
	var p := e.player
	if Game.perk("winter_heart") and p != null and is_instance_valid(p) and p.legend != null:
		say("winter_heart")
		p.legend.add_blood(p.legend.blood_cap())
		EnemyLooks.drain(e.get_parent(), e.center(), p.global_position + Vector3.UP * 0.6, Color(1.0, 0.80, 0.95), 26, true)


## Steam Burst: the fire goes out, and everything near takes what it had left.
func _steam() -> void:
	say("steam_burst")
	var left := burn_over(burn_t)
	burn_t = 0.0
	_burns.clear()
	FX.puffs(e.get_parent(), e.center(), Color(0.92, 0.95, 1.0), 34, 5.0, 0.3, 0.6, 0.8)
	Sfx.play_at("hit_heavy", e.center(), -5.0, 1.3)
	for o: Enemy in _others(STEAM_R):
		o.status._dot(left, DamageNumber.BURN_COLOR)
	_dot(left, DamageNumber.BURN_COLOR)


## Glacier Heart: freeze it now if it's chilled, by the same rules as the build-up.
func freeze_chilled() -> void:
	if chilled() and not frozen() and freeze_cd <= 0.0:
		_try_freeze()


func _thaw() -> void:
	freeze_t = 0.0
	var sm := e.state_machine
	if sm and not e.dummy and not e.is_dead:
		sm.process_mode = Node.PROCESS_MODE_INHERIT
	if e.looks and not e.is_dead:
		e.looks.thaw()


# ---------------- ticking ----------------

## Called every physics frame (also while frozen).
func tick(delta: float) -> void:
	practise()
	for k in _said.keys():
		_said[k] = maxf(float(_said[k]) - delta, 0.0)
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
		_burn_age += delta
		if _burn_age >= MELT_AT and e._weak_t < 0.4 and burning() and Game.perk("melting_point"):
			say("melting_point", SAY_LONG)
			e.expose(0.5, true)                      # topped up for as long as it burns
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = TICK
			_dot(burn_over(TICK), DamageNumber.BURN_COLOR, siphoned() and Game.perk("boiling_blood"))
		if Game.perk("conflagration"):
			_spread_t -= delta
			if _spread_t <= 0.0:
				_spread_t = SPREAD_EVERY
				_spread()
	if siphon_t > 0.0:
		siphon_t -= delta
		_siphon_tick -= delta
		if _siphon_tick <= 0.0:
			_siphon_tick = TICK / siphon_rate()
			var d := siphon_dps * TICK * (1.0 + amp("siphon_pct")) * e.exposure_damage_multiplier()
			_dot(d, C_SIPHON, true)
			if e.player_alive():
				_thread()
	if poisoned():
		if not (chilled() and Game.perk("numbing_venom")):
			poison_t -= delta
		_poison_tick -= delta
		if _poison_tick <= 0.0:
			_poison_tick = TICK / poison_rate()
			var crit: bool = Game.perk("patient_killer") and randf() < float(Game.stats.crit)
			_dot(poison_tick() * (float(Game.stats.crit_mult) if crit else 1.0), C_POISON, false, crit)
		if poison_t <= 0.0:
			poison_stacks = 0


## The thread to you as siphon ticks. Leech: green, thicker with each stack of poison. Open Vein: a stream.
func _thread() -> void:
	var col := C_SIPHON
	var n := 8
	if poisoned() and Game.perk("leech"):
		var k := clampf(float(poison_stacks) / full(), 0.0, 1.0)
		col = Color(0.42, 0.95, 0.20)
		n += roundi(14.0 * k)
	if exposed() and Game.perk("open_vein"):
		n += 18
	EnemyLooks.drain(e.get_parent(), e.center(), e.player.global_position + Vector3.UP * (0.8 if n <= 8 else 0.3), col, n, n > 8)


## White Heat: your streak is up, so its fire deals double and burns white.
func white_hot() -> bool:
	var p := e.player
	return Game.perk("white_heat") and p != null and is_instance_valid(p) and p.melee.live_count() >= STREAK_HOT


## What its burn deals over `time` s: the burn amplifier, White Heat while your streak is up, Boiling Blood.
func burn_over(time: float) -> float:
	var d := burn_dps * time * (1.0 + amp("burn_pct")) * e.exposure_damage_multiplier()
	if white_hot():
		d *= WHITE_HEAT
	if siphoned() and Game.perk("boiling_blood"):
		say("boiling_blood", SAY_LONG)
		d *= BOILING
	return d


## Conflagration: its fire to everything near that isn't burning, ending when its own does.
func _spread() -> void:
	for o: Enemy in _others(SPREAD_R):
		if not o.status.burning():
			o.status.add_burn(burn_dps * burn_t, burn_t, true)
			Moments.crawl(e.get_parent(), e.floor_point(), o.floor_point())


## How fast siphon drains (Bloodletting, Leech by its poison, Open Vein while exposed).
func siphon_rate() -> float:
	var k := 1.25 if Game.perk("bloodletting") else 1.0
	if poisoned() and Game.perk("leech"):
		say("leech", SAY_LONG)
		k *= 1.0 + LEECH * poison_stacks
	if exposed() and Game.perk("open_vein"):
		say("open_vein", SAY_LONG)
		k *= VEIN_RATE
	return k


## One poison tick's damage (every stack, the poison amplifier).
func poison_tick() -> float:
	return poison_dps * poison_stacks * TICK * (1.0 + amp("poison_pct")) * e.exposure_damage_multiplier()


## A damage-over-time tick: no link, no hold; scores for the string that applied it. A Siphon
## tick (`siphon`; Boiling Blood's burns too) fills the player's blood shield; with Heartstone, other ticks on a siphoned enemy do too.
func _dot(d: float, col: Color, siphon: bool = false, crit: bool = false) -> void:
	if d <= 0.0 or e.is_dead:
		return
	d *= e.hide_mult
	var hp_was: float = e.health_component.health
	DamageNumber.spawn(e.get_parent(), e.center() + Vector3.UP * 0.3, d, col, crit)
	var tick_hit := Attack.new(d, null, 0.0)
	tick_hit.status_tick = true
	e.health_component.damage(tick_hit)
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
			Moments.crawl(e.get_parent(), e.floor_point(), o.floor_point())
	if poisoned() and Game.perk("contagion") and not prop("blight"):     # (Blight passes them all)
		for o: Enemy in _others(6.0).slice(0, 1):
			o.apply_poison(ceili(poison_stacks * 0.5), poison_dps)
			Moments.glob(e.get_parent(), e.center(), o.center())
	if chilled() and Game.perk("avalanche"):
		FX.burst(e.get_parent(), e.center(), C_FREEZE, 24, 5.0, 0.1, 0.0, 0.5)
		Moments.ring(e.get_parent(), e.floor_point(), 4.0, Moments.ICE)
		Sfx.play_at("hit_crystal", e.center(), -4.0, 1.2)
		for o: Enemy in _others(4.0):
			o.apply_chill(0.3, 3.0)
	var p := e.player
	if p != null and is_instance_valid(p) and siphoned() and Game.perk("blood_frenzy"):
		p.skill_fx.frenzy()
	if frozen() and Game.perk("shatter") and p != null and is_instance_valid(p):
		FX.debris(e.get_parent(), e.center(), C_FREEZE, 26, 6.0)
		if not (chilled() and Game.perk("avalanche")):          # (one ring is enough)
			Moments.ring(e.get_parent(), e.floor_point(), SHATTER_R, Moments.ICE)
		Sfx.play_at("hit_crystal", e.center(), 0.0, 0.8)
		for o: Enemy in _others(SHATTER_R):
			p.melee._side_hit(o, e.health_component.MaxHealth * SHATTER)
	if stored > 0.0 and charged():
		var hit := {}
		for o: Enemy in _others(4.0):
			if not hit.has(o):
				arc(e, o, stored, e.player, hit)
		if not hit.is_empty():
			Sfx.play_at("chain_spark", e.center(), -2.0, 0.8)


# ---------------- Fusions and arcs ----------------

## Shows a Fusion's name over the enemy, at most once every `again` s (a long wait for the ones that just go on).
func say(id: String, again: float = SAY_CD) -> void:
	if float(_said.get(id, 0.0)) > 0.0:
		return
	_said[id] = again
	DamageNumber.spawn(e.get_parent(), e.center() + Vector3.UP * (0.9 + e.body_radius), FUSIONS[id].name, FUSIONS[id].color)


## One arc of shock from `src` (an enemy, or null) to `dst` for `dmg`. Fusions on the way:
## Superconductor (a chilled target crits, a frozen one takes double), Galvanic (a poisoned target gains stacks),
## Firestorm (a burning source passes its burn), Lightning Rod and Blood Circuit. Then, if `dst` is charged, the arc jumps on to the nearest
## other charged enemy within ARC_RANGE (+ the arc-reach amplifier) that this chain hasn't hit.
## `hit` counts the chain's hits per enemy (Storm: twice). Conductor: the root arc may also jump to
## uncharged enemies, 1 jump for every 3 combo. Shock damage % applies to each hit.
static var _extra_jumps := 0
static func arc(src: Enemy, dst: Enemy, dmg: float, p: Player, hit: Dictionary, col: Color = C_CHARGE, depth: int = 0) -> void:
	var passes := STORM_PASSES if prop("storm") else 1
	if dst == null or dst.is_dead or int(hit.get(dst, 0)) >= passes or (depth >= ARC_JUMPS and not Game.perk("overcharge")):
		return
	if depth == 0:
		_extra_jumps = 0
		if prop("conductor") and p != null and is_instance_valid(p) and p.melee != null:
			_extra_jumps = p.melee.live_count() / 3
		if Game.perk("spark_gap"):
			_extra_jumps += 1
	hit[dst] = int(hit.get(dst, 0)) + 1
	var ds := dst.status
	var crit := false
	var dealt := dmg * (1.0 + amp("shock_pct"))
	if p != null and is_instance_valid(p):
		dealt *= p.skill_fx.arc_mult()
	var fused: Array = []                            # the Fusions this arc sets off, for its look
	if ds.chilled() and Game.perk("superconductor"):
		fused.append("superconductor")
		ds.say("superconductor")
		crit = true
		dealt *= float(Game.stats.get("crit_mult", 1.5)) * (FROZEN_ARC if ds.frozen() else 1.0)
	if ds.exposed() and Game.perk("lightning_rod"):
		dealt *= ROD
	if src != null and is_instance_valid(src) and src.status.burning() and Game.perk("firestorm"):
		ds.say("firestorm")
		fused.push_front("firestorm")
		ds.add_burn(src.status.burn_dps * src.status.burn_t, src.status.burn_t, true)
	if ds.poisoned() and Game.perk("galvanic"):
		ds.say("galvanic")
		fused.append("galvanic")
		ds.add_poison(GALVANIC_STACKS, ds.poison_dps)
	var from: Vector3 = src.center() if src != null and is_instance_valid(src) else dst.center() + Vector3.UP
	# Overcharge: thicker and whiter with every jump
	var over := minf(depth, 6.0) if Game.perk("overcharge") else 0.0
	if dealt > 0.0 and Game.perk("blood_circuit") and p != null and is_instance_valid(p):
		fused.append("blood_circuit")
		EnemyLooks.drain(dst.get_parent(), dst.center(), p.global_position + Vector3.UP * 0.6, C_SIPHON, 16, true)
	if not fused.is_empty():
		Moments.fused_arc(dst.get_parent(), from, dst.center(), fused, 1.0 + 0.25 * minf(over, 5))
	elif over > 0:
		Moments.bolt(dst.get_parent(), from, dst.center(), col.lerp(Color(1.2, 1.2, 1.3), minf(over / 7.0, 1.0)), 1.0 + 0.25 * minf(over, 5))
	else:
		Spells._beam(dst.get_parent(), from, dst.center(), col)
	if dealt > 0.0:
		var hp_was: float = dst.health_component.health
		var atk := Attack.new(dealt, p, 0.0)
		atk.crit = crit
		dst.take_hit(atk)
		if p != null and is_instance_valid(p) and p.melee != null:
			p.melee._add_score(hp_was - dst.health_component.health)
			if Game.perk("blood_circuit") and p.legend != null:
				ds.say("blood_circuit")
				p.legend.add_blood((hp_was - dst.health_component.health) * CIRCUIT_SHARE)
	var free := false
	if not ds.charged():
		if _extra_jumps <= 0:
			recircuit(dst, dmg, p)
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
		arc(dst, best, dmg * (OVERCHARGE if Game.perk("overcharge") else 1.0), p, hit, col, depth + 1)
	else:
		recircuit(dst, dmg, p)


## Closed Circuit: nowhere left to jump, so the arc strikes the same enemy again.
static func recircuit(dst: Enemy, dmg: float, p: Player) -> void:
	if dst.is_dead or p == null or not is_instance_valid(p) or not Game.perk("closed_circuit"):
		return
	FX.burst(dst.get_parent(), dst.center(), C_CHARGE, 10, 4.0, 0.08, 0.0, 0.25)
	p.melee._side_hit(dst, dmg * RECIRCUIT * (1.0 + amp("shock_pct")))
