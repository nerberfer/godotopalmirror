extends RefCounted
## What the skill tree's notables and keystones do in a fight (SkillTree's texts say it to the player;
## notes/items.md "Skill tree"). Player.skill_fx holds one; MeleeCombo, Spells, EnemyStatus and Enemy call in here.
## Ones that are a single condition sit where they act instead (grep Game.perk). Skill effects never add a link,
## never hold, never spend poise, and extra hits only count toward the string's score.
## No class_name on purpose (see skill_tree.gd).

const Moments := preload("res://scripts/Visual/skill_moments.gd")
const KINDLING := 0.2
const KINDLE_TIME := 3.0
const TOXIC_TEMPO := 0.02
const HEMORRHAGE := 1.1
const CAPACITOR := 0.1
const CAPACITOR_R := 4.0
const GAP_R := 6.0
const GAP_TIME := 2.0
const HERALD := 0.4
const HERALD_R := 6.0
const PIERCE_R := 3.0
const AFTERIMAGE := 0.4
const AFTERIMAGE_T := 0.3
const SHEAR := 0.5
const SHEAR_R := 2.0
const SKYFALL := 0.6
const SKYFALL_R := 4.0
const SWEEP_DEG := 60.0          # each side of where you look
const TUG_TIME := 0.07           # Undertow: about a metre at Enemy.YANK_SPEED
const MILE_R := 4.0            # Searing and Sanguine Crescendo
const REPRISAL_R := 3.0
const UPDRAFT := 6.5           # m/s up from a hit in the air: about a jump and a half's hang
const CURTAIN_MOST := 5        # (combos last a floor with the combo timer)
const CURTAIN_KILL := 0.04      # ...or for each killing blow, up to CURTAIN_KILLS (Game.kill_blows)
const CURTAIN_KILLS := 10
const CURTAIN := 0.1           # Curtain Call: more for each finisher already landed in the combo
const HEARTH_R := 6.0
const RIME_REACH := 1.4
const RIME_CD := 1.0
const PASS_R := 6.0              # Spreading Flame, Contagion
const HEMORRHAGE_SHIELD := 1.3   # Hemorrhage while the blood shield is up
const COLD := 1.2                # Cold Blooded: dealt to chilled enemies...
const COLD_TAKEN := 0.8          # ...and taken from them
const ZERO_HIT := 2.0            # Absolute Zero: the hit that breaks the ice
const FAULT := 1.5               # Faultline: crits on frozen enemies
const INSTINCT := 0.15
const FRENZY := 1.4
const FRENZY_T := 5.0
const BLADE_T := 3.0             # Spellblade after a spell
const BLADE := 1.3
const LIVE_T := 3.0              # Live Current
const LIVE := 1.5
const HEART := 3.0
const HEART_R := 5.0
const DASH_REACH := 1.4          # what a dash passes: this from its body
const BLITZ := 0.6
const EDGE := 2.0
const RUSH := 0.2
const RUSH_MOST := 5
const RUNNING := 1.4
const GHOST := 0.5
const AIR_STEP := 0.15
const AIR_STEPS := 4
const QUAKE := 0.5
const QUAKE_R := 3.0
const STOMP := 0.6
const STOMP_GAP := 0.45          # how far under your feet an enemy's head can be
const LIGHT_T := 1.0
const GRIT := 0.7
const LOW_BLOW := 1.3
const OPENING := 2.0
const REVENGE := 5.0
const FINALE := 2.0
const WEAVE := 0.4
const COLLECTOR := 0.1
const TROPHY := 0.03
const OVERKILL_R := 6.0
const VARIETY := 0.12
const FULL := 1.25
const LUCKY := 7

var p: Player
var riptide := false             # a slide strike landed: the next timed plain step is a dash strike
var marked: Enemy                # Marked Prey: exposed until it dies or another is
var free_spell := false          # Open Channel: the next spell costs nothing
var finale := false              # Grand Finale: the next spell is twice as strong
var aegis := false               # Aegis Strike blocked something: the next finisher hits double
var _frenzy_t := 0.0
var _blade_t := 0.0
var _live_t := 0.0
var _beat_dash := false          # this dash was on the beat (Blitz, Live Current)
var _passed := {}                # enemies this dash has passed
var _air_hits := 0               # steps landed since you left the ground (Sky Dancer)
var _air_strike_ago := 99.0
var _jumped := false             # in the air from a jump (Earthshaker)
var _stomp_cd := 0.0
var _timed := 0                  # timed steps in a row (Lucky Seven)
var _steady_in := 0              # the string whose one slip is spent (Steady Hands)
var _crits := [0, 0]             # [string, crits in it] (Killer Instinct)
## What belongs to the combo, for the next floor (MeleeCombo.keep).
func keep() -> Dictionary:
	return {"steady": _steady_in, "rushes": _rushes, "kills": [p.melee.kills.count, p.melee.kills.last_move]}


func take_up(kept: Dictionary) -> void:
	_steady_in = kept.steady
	_rushes = kept.rushes
	p.melee.kills.count = kept.kills[0]
	p.melee.kills.last_move = kept.kills[1]


var _rushes := [0, 0]            # [string, dash strikes landed in it] (Blade Rush)
var _wreck := {}                 # Wrecking Ball: {"ball": the pulled enemy, or null for you, "t", "hit"}
var _rime := {}                  # enemy id -> cooldown left
var _was_sliding := false
var _ghost_t := 0.0              # Ghost Step: s left
var blade_color := Color.WHITE   # Spellblade: the last spell's
var _warm := false               # Hearthside: a fire is near


func _init(owner: Player) -> void:
	p = owner


## What SkillLooks shows on your hands and what they hold: skill -> strength 0..1 (or a count).
func showing() -> Dictionary:
	var out := {}
	if _live_t > 0.0:
		out.current = clampf(_live_t * 2.0, 0.3, 1.0)
	if _frenzy_t > 0.0:
		out.frenzy = clampf(_frenzy_t, 0.0, 1.0)              # it draws back down your arm over the last second
	if _warm:
		out.hearth = 1.0
	if _ghost_t > 0.0:
		out.ghost = 1.0
	if riptide:
		out.riptide = 1.0
	if _blade_t > 0.0 and Game.perk("spellblade"):
		out.spellblade = clampf(_blade_t * 2.0, 0.3, 1.0)
	if free_spell or finale:
		out.charge = 1.0
	if aegis:
		out.aegis = 1.0
	if Game.perk("grit") and p._sliding:
		out.grit = 1.0
	if Game.perk("bastion") and p._bastion_t > 0.0:
		out.bastion = minf(p._bastion_t / 1.0, 1.0)
	if Game.perk("iron_colossus") and not Weapon3D.PartModel.has("iron_colossus"):      # (its own shield, once there is one)
		out.iron = 1.0
	if Game.perk("full_strength") and p.health_component.health >= p.health_component.MaxHealth - 0.5:
		out.polish = 1.0
	if Game.perk("white_heat") and p.melee.live_count() >= EnemyStatus.STREAK_HOT:
		out.white = 1.0
	var string: int = p.melee.status_string()
	if Game.perk("killer_instinct") and string != 0 and _crits[0] == string:
		out.edge = minf(_crits[1] / 5.0, 1.0)
	if Game.perk("lucky_seven"):
		out.studs = _timed % LUCKY if _timed == 0 or _timed % LUCKY != 0 else LUCKY
	if Game.perk("trophy_hunter") and Game.trophies > 0:
		out.trophies = Game.trophies
	if Game.perk("sky_dancer") and not p.is_on_floor() and _air_hits > 0:
		out.air = 1.0
		out.winds = mini(_air_hits, AIR_STEPS)
	if Game.perk("blade_rush") and p.melee._ctx == "dash" and _rushes[0] == string and string != 0:
		out.rushes = mini(_rushes[1], 4)
	if p._phantom and p._dash_t > 0.0:
		out.smear = 1.0
	var fast := (p._momentum_mult() - 1.0) / Player.MOMENTUM_MAX
	if Game.perk("swing_weight") and (p._hook_state in ["zip", "swing"] or p._swing_free or p.melee._ctx == "grapple" and p.melee.phase != ""):
		fast = maxf(fast, clampf(maxf(p.velocity.length(), p.melee.grapple_speed) / 25.0, 0.0, 1.0))
	if fast > 0.15:
		out.lines = fast
	return out


# ---------------- every frame ----------------

func tick(delta: float) -> void:
	var sliding: bool = p._sliding
	if sliding and not _was_sliding and Game.perk("ash_walker"):
		p.legend.start_trail("fire", 4.0, 2.0, 2.0, float(Game.stats.tree_power), true)
	_was_sliding = sliding
	_heels(sliding and (Game.perk("ground_skimmer") or Game.perk("perpetual_motion")))
	_frenzy_t -= delta
	_blade_t -= delta
	_live_t -= delta
	_ghost_t -= delta
	_stomp_cd -= delta
	_air_strike_ago += delta
	if marked != null and (not is_instance_valid(marked) or marked.is_dead or not Game.perk("marked_prey")):
		marked = null
	if p._dash_t > 0.0 and _beat_dash:
		_pass_by()
	_phase()
	if not _wreck.is_empty():
		_wreck_tick(delta)
	if p.velocity.y < -0.5 and _stomp_cd <= 0.0 and not p._meteor and Game.perk("stomp"):
		_stomp()
	for k in _rime.keys():
		_rime[k] = float(_rime[k]) - delta
		if _rime[k] <= 0.0:
			_rime.erase(k)
	if p._dash_t > 0.0 and Game.perk("rime_step"):
		for e: Enemy in near(p.global_position, RIME_REACH):
			if e.status.chilled() and not _rime.has(e.get_instance_id()):
				_rime[e.get_instance_id()] = RIME_CD
				e.apply_chill(0.3, 2.0)


## Ground Skimmer, Perpetual Motion: sparks off your heels while you slide.
var _spray: CPUParticles3D
func _heels(on: bool) -> void:
	if _spray == null:
		if not on:
			return
		_spray = CPUParticles3D.new()
		FX.shape(_spray, FX.STREAK, 0.09)
		_spray.local_coords = false
		_spray.amount = 34
		_spray.lifetime = 0.35
		_spray.color = Color(1.3, 0.92, 0.45)
		_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_spray.emission_box_extents = Vector3(0.35, 0.02, 0.12)
		_spray.spread = 28.0
		_spray.initial_velocity_min = 3.0
		_spray.initial_velocity_max = 6.5
		_spray.gravity = Vector3(0, -9, 0)
		p.add_child(_spray)
	_spray.emitting = on
	var v := Vector3(p.velocity.x, 0.0, p.velocity.z)
	if on and v.length() > 0.5:
		var dir := v.normalized()
		_spray.global_position = p.global_position + Vector3.DOWN * (Player.FEET - 0.06) + dir * 1.1
		_spray.global_basis = Basis.IDENTITY
		_spray.direction = dir * 0.9 + Vector3.UP * 0.55          # thrown ahead of your feet, where you can see them


## A dash on the beat, by what it passes: Blitz cuts it, Live Current shocks it.
func _pass_by() -> void:
	for e: Enemy in near(p.global_position, DASH_REACH):
		if _passed.has(e.get_instance_id()) or walled(p.global_position, e.center()):
			continue
		_passed[e.get_instance_id()] = true
		if Game.perk("live_current"):
			e.apply_charge()
		if Game.perk("blitz"):
			p.melee._side_hit(e, float(Game.stats.damage) * BLITZ)
			HitSlash.spawn(p, e, e.center(), p._dash_dir)
			Sfx.play_at("hit_flesh", e.center(), -5.0, 1.2)


## Phantom: enemies' bodies don't stop you for the dash, and until you're out of any you ended up in.
func _phase() -> void:
	if p._phantom and p._dash_t > 0.0:
		p.collision_mask &= ~Player.ENEMY_BODIES
		for e: Enemy in near(p.global_position, 0.9):
			if e.looks:
				e.looks.phase(p._dash_dir)
	elif p.collision_mask & Player.ENEMY_BODIES == 0 and near(p.global_position, 0.5).is_empty():
		p.collision_mask |= Player.ENEMY_BODIES


## Stomp: feet coming down on an enemy's head.
func _stomp() -> void:
	var feet := p.global_position + Vector3.DOWN * Player.FEET
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var head := e.floor_point() + Vector3.UP * e.body_height
		if Vector2(head.x - feet.x, head.z - feet.z).length() > e.body_radius + 0.4 or absf(feet.y - head.y) > STOMP_GAP:
			continue
		_stomp_cd = 0.4
		p.melee._side_hit(e, float(Game.stats.damage) * STOMP)
		p.velocity.y = p._jump_v(Game.stats)
		FX.dust_ring(p.get_parent(), head, 1.0)
		Sfx.play_at("land_heavy", head, -4.0, 1.3)
		return


## Wrecking Ball: `ball` is being pulled for `time` s, or (`to`: the enemy you zip to, or null) you're the ball.
func wreck(ball: Enemy, time: float, to: Enemy = null) -> void:
	if not Game.perk("wrecking_ball"):
		return
	_wreck = {"ball": ball, "t": time, "hit": [ball if ball != null else to], "you": ball == null}


func _wreck_tick(delta: float) -> void:
	_wreck.t -= delta
	var over: bool = p._hook_state != "zip" if _wreck.you else (_wreck.t <= 0.0 or not is_instance_valid(_wreck.ball) or _wreck.ball.is_dead)
	if over:
		_wreck = {}
		return
	var at: Vector3 = p.global_position if _wreck.you else _wreck.ball.center()
	var r: float = 0.9 if _wreck.you else _wreck.ball.body_radius + 0.4
	for e: Enemy in near(at, r, _wreck.hit):
		_wreck.hit.append(e)
		p.melee._side_hit(e, float(Game.stats.damage))
		FX.burst(p.get_parent(), e.center(), Color(0.9, 0.92, 1.0), 12, 4.5, 0.12, 0.0, 0.3)
		Sfx.play_at("hit_heavy", e.center(), -3.0)
		p.add_shake(0.2)


# ---------------- moving ----------------

func on_dash() -> void:
	_beat_dash = false
	_passed.clear()


## A move on the combo's beat (MeleeCombo.movement).
func on_beat_move(kind: String) -> void:
	if kind != "dash":
		return
	_beat_dash = Game.perk("blitz") or Game.perk("live_current")
	if Game.perk("live_current"):
		_live_t = LIVE_T


func on_jump() -> void:
	_jumped = true


## Your feet touched the ground.
func on_land() -> void:
	if _air_strike_ago <= LIGHT_T and Game.perk("light_landing"):
		give_stamina(0.5)
	_air_strike_ago = 99.0
	_air_hits = 0
	if _jumped and not p._meteor and Game.perk("earthshaker"):
		var feet := p.global_position + Vector3.DOWN * (Player.FEET - 0.05)
		FX.dust_ring(p.get_parent(), feet, QUAKE_R)
		Moments.crack(p.get_parent(), feet, QUAKE_R)
		Sfx.play_at("land_heavy", feet, -4.0)
		p.add_shake(0.25)
		for e: Enemy in near(p.global_position, QUAKE_R):
			p.melee._side_hit(e, float(Game.stats.damage) * QUAKE)
	_jumped = false


## Blood Pact (Curses): a dodge or perfect block fills the blood shield, once each PACT_CD (one dodge can be told twice).
const PACT := 0.10               # of max health
const PACT_CD := 0.4
var _pact_at := -10.0

func blood_pact() -> void:
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	if Game.curse("blood_pact") and now - _pact_at >= PACT_CD:
		_pact_at = now
		p.legend.add_blood(float(Game.stats.max_health) * PACT)


## A move got you out of an attack.
func on_dodge(kind: String) -> void:
	blood_pact()
	if kind == "dash" and Game.perk("ghost_step"):
		p.health_component.grant_invuln(GHOST)
		_ghost_t = GHOST


## What you take of an attack: Grit, Cold Blooded.
func taken_mult(attack: Attack) -> float:
	var from = attack.attacker
	if from == null or not is_instance_valid(from):
		return 1.0                                   # a fall
	var k := 1.0
	if p._sliding and Game.perk("grit"):
		k *= GRIT
	var who = from if from is Enemy else from.get("shooter")
	var e: Enemy = who as Enemy if is_instance_valid(who) else null     # a shot can outlive its shooter
	if e != null and e.status.chilled() and Game.perk("cold_blooded"):
		k *= COLD_TAKEN
	return k


## Hearthside: stamina comes back faster near a fire.
func stamina_mult() -> float:
	_warm = false
	if Game.perk("hearthside"):
		for e: Enemy in near(p.global_position, HEARTH_R):
			if e.status.burning():
				_warm = true
				_embers(e)
				return 1.2
	return 1.0


## Hearthside: embers drift from the fire to your hands.
var _ember_at := 0
func _embers(e: Enemy) -> void:
	if Time.get_ticks_msec() < _ember_at:
		return
	_ember_at = Time.get_ticks_msec() + 350
	EnemyLooks.drain(p.get_parent(), e.center(), p.global_position + p.fwd_point(0.5) + Vector3.DOWN * 0.2, Color(1.3, 0.62, 0.2), 4)


## Living enemies within `r` of a point, body to body, except those in `skip`.
func near(at: Vector3, r: float, skip: Array = []) -> Array:
	var out: Array = []
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e != null and not e.is_dead and not e in skip and e.center().distance_to(at) <= r + e.body_radius:
			out.append(e)
	return out


# ---------------- any hit of yours ----------------

## Damage against this enemy for what's on it (weapon hits and spells).
func hit_mult(e: Enemy) -> float:
	var m := 1.0
	if Game.perk("toxic_tempo") and e.status.poisoned():
		m += TOXIC_TEMPO * e.status.poison_stacks
	if Game.perk("hemorrhage") and e.status.siphoned():
		m *= HEMORRHAGE_SHIELD if p.legend.blood > 0.0 else HEMORRHAGE
	if Game.perk("cold_blooded") and e.status.chilled():
		m *= COLD
	if Game.perk("absolute_zero") and e.status.frozen():
		m *= ZERO_HIT
	if Game.perk("collector"):
		m *= 1.0 + COLLECTOR * e.status.count()
	if Game.perk("trophy_hunter"):
		m *= 1.0 + TROPHY * Game.trophies
	if Game.perk("full_strength") and p.health_component.health >= p.health_component.MaxHealth - 0.5:
		m *= FULL
	return m


## Weapon hits only: Blood Frenzy, Spellblade.
func weapon_mult() -> float:
	return (FRENZY if _frenzy_t > 0.0 else 1.0) * (BLADE if _blade_t > 0.0 and Game.perk("spellblade") else 1.0)


## A weapon crit: Killer Instinct by the crits before it in this string, Faultline on a frozen enemy.
func crit_mult(e: Enemy, count: bool = true) -> float:
	var k := FAULT if e.status.frozen() and Game.perk("faultline") else 1.0
	if Game.perk("killer_instinct"):
		var serial: int = p.melee.status_string()
		var before: int = _crits[1] if _crits[0] == serial else 0
		k *= 1.0 + INSTINCT * before
		if count:
			_crits = [serial, before + 1]
	return k


## Every arc's damage: Live Current.
func arc_mult() -> float:
	return LIVE if _live_t > 0.0 else 1.0


func frenzy() -> void:
	_frenzy_t = FRENZY_T


## Overkill: `extra` damage past what killed this enemy.
func overkill(e: Enemy, extra: float) -> void:
	if extra <= 0.5 or not e.is_dead or not Game.perk("overkill"):
		return
	var others := near(e.center(), OVERKILL_R, [e])
	if others.is_empty():
		return
	others.sort_custom(func(x, y): return x.center().distance_squared_to(e.center()) < y.center().distance_squared_to(e.center()))
	Spells._beam(p.get_parent(), e.center(), others[0].center(), Color(1.0, 0.85, 0.6))
	p.melee._side_hit(others[0], extra)


## Bursting Heart: the blood shield broke.
func bursting_heart() -> void:
	var at := p.global_position
	FX.puffs(p.get_parent(), at + Vector3.UP * 0.4, Color(0.85, 0.12, 0.22), 40, 7.0, 0.22, 0.0, 0.6)
	FX.dust_ring(p.get_parent(), at + Vector3.DOWN * 0.95, HEART_R)
	Sfx.play("hit_heavy", 0.0, 0.7)
	for e: Enemy in near(at, HEART_R):
		if not walled(at, e.center()):
			p.melee._side_hit(e, p.legend.blood_cap() * HEART)


## Retribution: a perfect block hands `raw` damage back.
func retribution(e: Enemy, raw: float) -> void:
	Moments.shockwave(p.get_parent(), p.global_position + p.fwd_point(0.8), e.center())
	p.melee._side_hit(e, raw * REVENGE)


## After a weapon hit or spell for `dmg`.
func on_hit(e: Enemy, dmg: float) -> void:
	if dmg <= 0.0 or e.is_dead:
		return
	if Game.perk("absolute_zero") and e.status.frozen():
		e.status._thaw()
	if Game.perk("winter_heart") and p.legend.blood > 0.0:
		e.apply_chill(0.3, 2.0)
	if Game.perk("capacitor") and e.status.charged():
		e.status.stored += dmg * CAPACITOR
	if Game.perk("kindling") and not e.has_meta("kindled"):
		e.set_meta("kindled", true)
		e.apply_burn(dmg * KINDLING, KINDLE_TIME)


# ---------------- combo steps (MeleeCombo) ----------------

## A grapple strike hits this much harder per m/s you come in with over a run, up to SPEED_MOST.
const SPEED_DMG := 0.02
const SPEED_MOST := 0.4


## Damage for this step whoever it hits.
func step_mult(m: MeleeCombo) -> float:
	var k := 1.0
	if m._finisher and Game.perk("curtain_call"):
		k *= 1.0 + CURTAIN * mini(m._finishers, CURTAIN_MOST)
	if Game.kill_blows and Game.perk("curtain_call"):
		k *= 1.0 + CURTAIN_KILL * mini(m.kills.count, CURTAIN_KILLS)
	if m._ctx == "dash" and p.dashed_back and Game.perk("backstep"):
		k *= 1.25
	if m._ctx == "grapple":                            # speed is damage (Drayton, Dec 31 2026)
		k *= 1.0 + minf(SPEED_DMG * maxf(m.grapple_speed - Player.RUN_SPEED, 0.0), SPEED_MOST)
	if m._ctx == "grapple" and Game.perk("swing_weight"):
		k *= 1.0 + 0.02 * m.grapple_speed
	if m._ctx == "dash":
		if Game.perk("blade_rush") and _rushes[0] == m._string_serial:
			k *= 1.0 + RUSH * mini(_rushes[1], RUSH_MOST)
		if m.step_i == 0 and not m._looped and Game.perk("running_start"):
			k *= RUNNING
	if m._step_counter and m._step_counter_kind in ["dash", "jump", "slide"] and Game.perk("razors_edge"):
		k *= EDGE
	if m._finisher and aegis and Game.perk("aegis_strike"):
		k *= 2.0
	if Game.perk("sky_dancer") and not p.is_on_floor():
		k *= 1.0 + AIR_STEP * mini(_air_hits, AIR_STEPS)
	if Game.perk("variety_show"):
		k *= 1.0 + VARIETY * (int(m._specials.has("dash")) + int(m._specials.has("air") or m._specials.has("down")) + int(m._specials.has("slide")) + int(m._specials.has("grapple")))
	return k


## Where a blow meets this enemy: its near side, about chest height.
func _cut_at(e: Enemy) -> Vector3:
	var to: Vector3 = p.camera.global_position - e.center()
	to.y = 0.0
	return e.center() + to.normalized() * e.body_radius * 0.8


## Damage for this step against this enemy (asked once for each it lands on; the finisher skills show here).
## show: with the looks of what applies (off when only asking, MeleeCombo.next_blow).
func target_mult(m: MeleeCombo, e: Enemy, show: bool = true) -> float:
	var k := 1.0
	if m._finisher:
		if e.status.burning() and Game.perk("flashpoint"):
			k *= 1.2
			if show:
				Moments.burst_cut(p.get_parent(), _cut_at(e), Moments.FIRE)
		if e.status.frozen() and Game.perk("brittle_bones"):
			k *= 1.3
			if show:
				Moments.burst_cut(p.get_parent(), _cut_at(e), Moments.ICE)
		if e.exposed_here() and Game.perk("executioner"):
			k *= 1.5
			if show:
				Moments.execute(p.get_parent(), _cut_at(e), clampf(e.body_height, 1.0, 3.0))
	if m._step_counter and m._step_counter_kind != "block" and e.status.chilled() and Game.perk("frostbite"):
		k *= 1.1
	if m._ctx == "slide":
		var hp: float = e.health_component.health
		var most: float = e.health_component.MaxHealth
		if hp >= most - 0.5 and Game.perk("opening_act"):
			k *= OPENING
		if hp < most / 3.0 and Game.perk("low_blow"):
			k *= LOW_BLOW
	return k


## Statuses a step puts on each enemy it hits.
func on_step_hit(m: MeleeCombo, e: Enemy) -> void:
	if e.is_dead:
		return
	if m._perfect and Game.perk("venom_edge"):
		e.apply_poison(1, m._poison_dps())
	if m._ctx == "dash" and Game.perk("live_wire"):
		e.apply_charge()
	if m._ctx == "slide" and Game.perk("red_tide"):
		e.apply_siphon(m._siphon_dps())
	if m._step_counter and m._step_counter_kind != "block" and Game.perk("seam_finder"):
		e.expose(1.0)
	if m._finisher and m._step_grade == 2 and Game.perk("rupture"):
		e.status.rupture()
	if m._ctx == "slide" and Game.perk("undertow"):
		e.yank(p, TUG_TIME)
		Moments.drag(p.get_parent(), e.floor_point(), p.global_position + Vector3.DOWN * Player.FEET)


## Once per step that landed: `landed` the enemies the blade hit, `dmg` the first one's hit, `exposed` if one of them was.
func on_step(m: MeleeCombo, landed: Array, dmg: float, exposed: bool) -> void:
	if m._finisher and exposed and Game.perk("pressure"):
		give_stamina(1.0)
	if m._ctx == "slide" and Game.perk("riptide"):
		riptide = true
	if m._ctx == "dash":
		_rushes = [m._string_serial, _rushes[1] + 1 if _rushes[0] == m._string_serial else 1]
	if m._ctx in ["air", "down"]:
		_air_strike_ago = 0.0
		if m._perfect and Game.perk("never_land"):
			give_stamina(p._stamina_max())
	if not p.is_on_floor():
		_air_hits += 1
		if Game.perk("updraft") and not landed.is_empty() and m._ctx != "down":
			p.velocity.y = maxf(p.velocity.y, UPDRAFT)
	if m._step_counter and Game.perk("reprisal"):
		spread(REPRISAL_R)
	if m._finisher:
		aegis = false
		if Game.perk("grand_finale"):
			finale = true
	if m._step_grade == 2:
		if Game.perk("open_channel") and not free_spell and Game.stats.staff:
			free_spell = true
			DamageNumber.spawn(p.get_parent(), p.global_position + p.fwd_point(1.6), "FREE SPELL", Color(0.75, 0.7, 1.0))
		if Game.perk("arcane_weave") and Game.stats.staff:
			Spells.weave(p, WEAVE, m.status_string(), m._run_mult())
	if m._ctx == "grapple" and Game.perk("chain_reaction") and landed.any(func(e): return e.is_dead):
		p.hook_charges = int(Game.stats.hook_charges)
	if landed.is_empty() or dmg <= 0.0:
		return
	var tgt: Enemy = landed[0]
	var at := tgt.center()
	var parent := p.get_parent()
	if m._step_grade == 2 and exposed and Game.perk("read_the_gap"):
		_read_the_gap(tgt, landed)
	if m._step_grade == 2 and Game.perk("storm_herald"):
		var hit := {tgt: 1}
		for o: Enemy in near(at, HERALD_R, landed):
			if o.status.charged() and not hit.has(o):
				EnemyStatus.arc(tgt, o, dmg * HERALD, p, hit)
		if hit.size() > 1:
			Sfx.play_at("chain_spark", at, -5.0)
	match m._ctx:
		"dash":
			if Game.perk("piercing_dash"):
				_pierce(m, landed, dmg)
			if m._perfect and Game.perk("afterimage"):
				_afterimage(m, landed, dmg)
		"air", "down":
			if Game.perk("wind_shear"):
				FX.slash_ring(parent, at, SHEAR_R, Color(0.75, 0.95, 1.0))
				for o: Enemy in near(at, SHEAR_R, landed):
					m._side_hit(o, dmg * SHEAR)
			if m._finisher and Game.perk("skyfall"):
				FX.dust_ring(parent, tgt.floor_point() + Vector3.UP * 0.05, SKYFALL_R)
				Moments.crack(parent, tgt.floor_point(), SKYFALL_R)
				Sfx.play_at("land_heavy", at, 0.0)
				p.add_shake(0.4)
				for o: Enemy in near(at, SKYFALL_R, landed):
					m._side_hit(o, dmg * SKYFALL)
		"slide":
			if Game.perk("sweeping_slide"):
				_sweep(m, landed, dmg)


## Piercing Dash: the nearest enemy behind the one you struck takes the hit as well.
func _pierce(m: MeleeCombo, landed: Array, dmg: float) -> void:
	var tgt: Enemy = landed[0]
	var dir := tgt.center() - p.global_position
	dir.y = 0.0
	dir = dir.normalized()
	var best: Enemy = null
	var best_d := INF
	for o: Enemy in near(tgt.center(), PIERCE_R, landed):
		var to := o.center() - tgt.center()
		if Vector3(to.x, 0.0, to.z).normalized().dot(dir) > 0.5 and to.length() < best_d:
			best = o
			best_d = to.length()
	if best == null:
		return
	m._side_hit(best, dmg)
	HitSlash.spawn(p, best, best.center() - dir * best.body_radius * 0.7, dir, p.melee_slash)


## Afterimage: the same strike once more, a moment later.
func _afterimage(m: MeleeCombo, landed: Array, dmg: float) -> void:
	var from := landed.duplicate()
	p.viewmodel.skills.echo(AFTERIMAGE_T)
	p.get_tree().create_timer(AFTERIMAGE_T, false).timeout.connect(func():
		if not is_instance_valid(p) or not p.alive:
			return
		for e in from:
			if is_instance_valid(e) and not e.is_dead:
				m._side_hit(e, dmg * AFTERIMAGE)
				FX.burst(p.get_parent(), e.center(), Color(0.62, 0.9, 1.0), 12, 4.0, 0.12, 0.0, 0.35)
				Sfx.play_at("hit_flesh", e.center(), -7.0, 1.25))


## Sweeping Slide: everything in reach within 60 degrees either side.
func _sweep(m: MeleeCombo, landed: Array, dmg: float) -> void:
	var fwd := p._look_flat()
	Moments.sweep(p.get_parent(), p.global_position + Vector3.DOWN * Player.FEET, fwd, float(Game.stats.reach), SWEEP_DEG)
	for o: Enemy in near(p.global_position, float(Game.stats.reach), landed):
		var to := o.center() - p.global_position
		to.y = 0.0
		if to.length() > 0.3 and rad_to_deg(fwd.angle_to(to.normalized())) > SWEEP_DEG:
			continue
		if walled(p.camera.global_position, o.center()):
			continue
		m._side_hit(o, dmg)
		FX.burst(p.get_parent(), o.center(), Color(0.85, 0.95, 1.0), 8, 3.5, 0.1, 0.0, 0.3)


## Your gems' statuses on every enemy within `r`, as a hit of yours leaves them (Crescendo, Reprisal: PartFX).
func spread(r: float) -> void:
	var cols: Array = ["gem", "sgem"].filter(func(s): return Game.equipped.get(s) != null).map(func(s): return ItemDB.GEMS[Game.equipped[s].type].color)
	if cols.is_empty():
		return
	Moments.ring(p.get_parent(), p.global_position + Vector3.DOWN * (Player.FEET - 0.05), r, Moments.ICE, cols[0])
	for e: Enemy in near(p.global_position, r):
		if not walled(p.global_position, e.center()):
			p.gear_statuses(e, float(Game.stats.damage), e.status.charged())


## The combo reached a milestone.
func on_milestone(m: MeleeCombo) -> void:
	if Game.perk("long_stride"):
		give_stamina(1.0)
	var fire := Game.perk("searing_crescendo")
	var blood := Game.perk("sanguine_crescendo")
	if Game.perk("crescendo"):
		spread(MILE_R)
	if not fire and not blood:
		return
	var feet := p.global_position + Vector3.DOWN * (Player.FEET - 0.05)
	Moments.ring(p.get_parent(), feet, MILE_R, Moments.FIRE if fire else Moments.BLOOD)
	if fire and blood:
		p.get_tree().create_timer(0.1, false).timeout.connect(func():
			if is_instance_valid(p):
				Moments.ring(p.get_parent(), feet, MILE_R, Moments.BLOOD))
	for e: Enemy in near(p.global_position, MILE_R):
		if walled(p.global_position, e.center()):
			continue
		if fire:
			e.apply_burn(ItemDB.STATUS_BASE.burn * float(Game.stats.tree_power), KINDLE_TIME)
		if blood:
			e.apply_siphon(m._siphon_dps())


func walled(a: Vector3, b: Vector3) -> bool:
	return not p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func give_stamina(n: float) -> void:
	p.stamina = minf(p.stamina + n, p._stamina_max())


## Unmasked: no exposure cooldown on a long streak.
func unmask() -> bool:
	return Game.perk("unmasked") and p.melee.live_count() >= EnemyStatus.STREAK_HOT


var _spreading := false           # Read the Gap is passing an exposure on (on_expose)


## Read the Gap: a Flawless hit on an exposed enemy exposes the nearest one that isn't. Marked Prey's mark stays where it is.
func _read_the_gap(from: Enemy, landed: Array) -> void:
	var best: Enemy = null
	for o: Enemy in near(from.center(), GAP_R, landed):
		if not o.exposed() and (best == null or o.center().distance_to(from.center()) < best.center().distance_to(from.center())):
			best = o
	if best == null:
		return
	_spreading = true
	var took := best.expose(GAP_TIME)
	_spreading = false
	if took:
		Spells._beam(p.get_parent(), from.center(), best.center(), Enemy.EXPOSURE_COLOR, 0.6)


## You (not its own opening) exposed this enemy: Marked Prey keeps the one a Flawless hit exposed.
func on_expose(e: Enemy) -> void:
	if _spreading:
		return
	if marked != e:
		marked = null
	if Game.perk("marked_prey") and p.melee.phase != "" and p.melee._step_hit and p.melee._step_grade == 2:
		marked = e


## Lucky Seven: is this step the 7th timed one in a row?
func lucky_step(timed: bool) -> bool:
	_timed = _timed + 1 if timed else 0
	return not Game.kill_blows and timed and _timed % LUCKY == 0 and Game.perk("lucky_seven")


## Steady Hands: does this mistimed click count as timed? Once a string, and only where a timed one would go on.
func steady(m: MeleeCombo) -> bool:
	if Game.combo_timer or not Game.perk("steady_hands") or _steady_in == m._string_serial or not m._can_chain():
		return false
	_steady_in = m._string_serial
	p.get_tree().call_group("HUD", "beat_held")
	return true


## Steady Hands with the combo timer, where a mistimed click costs nothing: once a combo, a hit halves it
## instead of ending it (MeleeCombo._halve).
func steady_hit(m: MeleeCombo) -> bool:
	if not Game.perk("steady_hands") or _steady_in == m._string_serial:
		return false
	_steady_in = m._string_serial
	p.get_tree().call_group("HUD", "beat_held")
	return true


# ---------------- spells ----------------

## A spell went off.
func on_cast(col: Color = Color.WHITE) -> void:
	finale = false
	blade_color = col
	_blade_t = BLADE_T


## Blink Edge: Blink cuts what it passes.
func blink_cut(from: Vector3, to: Vector3, dmg: float, string_id: int, beat: float) -> void:
	for n in p.get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead:
			continue
		var c := e.center()
		if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) <= 1.0 + e.body_radius:
			Spells._hurt(p, e, dmg, false, "blink", string_id, beat)
			HitSlash.spawn(p, e, c, (to - from).normalized())


## Echo Bolt: the bolt that killed this enemy goes on as two, at the nearest others if there are any in sight.
func echo_bolt(b: Dictionary, from: Vector3) -> void:
	var dirs: Array = []
	var others := near(from, 12.0)
	others.sort_custom(func(x, y): return x.center().distance_squared_to(from) < y.center().distance_squared_to(from))
	for o: Enemy in others:
		if dirs.size() < 2 and not walled(from, o.center()):
			dirs.append((o.center() - from).normalized())
	var flat := Vector3(b.velocity.x, 0.0, b.velocity.z).normalized()
	for a in [-0.5, 0.5]:
		if dirs.size() < 2 and flat != Vector3.ZERO:
			dirs.append(flat.rotated(Vector3.UP, a))
	for d: Vector3 in dirs:
		var n := PlayerBolt.fire(p.get_parent(), from + d * 0.3, d * b.velocity.length(), b.damage, b.kind, b.color, 0.14)
		n.spell_string = b.string
		n.beat = b.beat
		n.caster = p
