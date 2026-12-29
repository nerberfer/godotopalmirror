extends RefCounted
class_name KillBlows
## Killing blows: a weapon hit that kills (Drayton, Dec 28 2026; they replaced finishers: Game.kill_blows). What hangs on them:
## combo affixes and gem triggers (ItemDB.COMBO_AFFIXES), legendaries and skills. All of it happens at once, nothing is
## stored for later. Bosses give none ("the tradeoff is you need something else for bosses"); what a kill does to others
## (side hits, bolts, the bash) is no killing blow, so one can't set off the next.
const PlayerSkills := preload("res://scripts/Player/player_skills.gd")
const Moments := preload("res://scripts/Visual/skill_moments.gd")
const NEAR_R := 3.0              # cut through, gem fire, Furnace Heart, Shatterpoint, Aegis Strike
const EXPOSE_R := 6.0
const FIRE_LIFE := 3.0
const FIRE_W := 2.4
const SHARDS := 0.5              # Shatterpoint: share of the hit
const CUTS_S := 3.0              # Thousand Cuts: this many seconds of poison at once
const BOLTS := 3                 # Grand Finale
const BOLT_R := 12.0
const BOLT_K := 0.4
const BASH := 0.4                # Aegis Strike, of weapon damage
const BASH_SHOVE := 11.0
# "Kill sooner" skills and the Reaper curse: at or below this share of its health, your next hit kills
const SOONER := {"flashpoint": 0.10, "brittle_bones": 0.20, "executioner": 0.15, "reaper": 0.20}

var m: MeleeCombo
var p: Player
var count := 0                   # killing blows this combo (Curtain Call, Lucky Seven)
var last_move := "none"          # the move of the last one


func _init(melee: MeleeCombo) -> void:
	m = melee
	p = melee.player


func clear() -> void:
	count = 0
	last_move = "none"


## The skill that lets your next weapon hit kill this enemy whatever it deals, "" for none.
static func sooner(e: Enemy) -> String:
	if not Game.kill_blows or e.boss or e.dummy or e.is_dead:
		return ""
	var hp: float = e.health_component.health
	var share := hp / maxf(e.health_component.MaxHealth, 1.0)
	if share <= SOONER.flashpoint and e.status.burning() and Game.perk("flashpoint"):
		return "flashpoint"
	if share <= SOONER.brittle_bones and e.status.frozen() and Game.perk("brittle_bones"):
		return "brittle_bones"
	if share <= SOONER.executioner and e.exposed_here() and Game.perk("executioner"):
		return "executioner"
	if share <= SOONER.reaper and Game.curse("reaper"):
		return "reaper"
	if e.status.poisoned() and Game.perk("rupture") and e.status.poison_over(e.status.poison_t) >= hp:
		return "rupture"
	return ""


## What was on an enemy just before the hit (its statuses go when it dies).
func before(e: Enemy) -> Dictionary:
	var st := e.status
	return {"e": e, "burn": st.burn_dps * st.burn_t if st.burning() else 0.0, "burn_t": st.burn_t, "chilled": st.chilled(),
			"poisoned": st.poisoned(), "exposed": e.exposed_here(), "sooner": sooner(e)}


## One killing blow: `was` from before(), `dmg` what the hit dealt.
func strike(was: Dictionary, dmg: float, crit: bool) -> void:
	var e: Enemy = was.e
	if not Game.kill_blows or e.boss:
		return
	var at := e.center()
	var ground := e.floor_point()
	var parent := p.get_parent()
	count += 1
	_looks(was, at, e.body_height)

	# ---- the combo ----
	var move := "jump" if m._ctx in ["air", "down"] else m._ctx
	var more := int(m._aff("c_variety"))
	if more > 0 and last_move != "none" and move != last_move:
		m._add_count(more)
		p.get_tree().call_group("HUD", "combo_more", m.combo)
	last_move = move
	if was.exposed and Game.perk("pressure"):
		p.skill_fx.give_stamina(1.0)
	if count % PlayerSkills.LUCKY == 0 and not e.is_minion and Game.perk("lucky_seven"):
		e.drop_part()

	# ---- where it died ----
	if m._aff("c_ignite") > 0.0:
		for o: Enemy in m._near(at, NEAR_R, e):
			o.apply_burn(dmg * m._aff("c_ignite") / 100.0, m.IGNITE_TIME)
		FX.burst(parent, at, Color(1.0, 0.5, 0.15), 20, 4.5, 0.14, 2.0, 0.5)
	if m._aff("c_fin_ignite") > 0.0:
		var side := Vector3.RIGHT * 0.5
		GroundZone.spawn(parent, "fire", ground - side, ground + side, FIRE_LIFE, FIRE_W,
				dmg * m._aff("c_fin_ignite") / 100.0 / ItemDB.STATUS_BASE.burn)
	if was.burn > 0.0 and Game.has_prop("furnace_heart"):
		for o: Enemy in m._near(at, NEAR_R, e):
			o.apply_burn(was.burn, maxf(was.burn_t, 1.0))
			Spells._beam(parent, at, o.center(), Color(1.0, 0.5, 0.15))
		FX.burst(parent, at, Color(1.0, 0.5, 0.15), 20, 4.5, 0.14, 2.0, 0.5)
		Sfx.play_at("hit_heavy", at, -6.0, 0.75)
	if was.chilled and Game.has_prop("shatterpoint"):
		for o: Enemy in m._near(at, NEAR_R, e):
			m._side_hit(o, dmg * SHARDS, crit)
			o.apply_chill(0.3, m.CHILL_TIME)
		FX.burst(parent, at, EnemyStatus.C_FREEZE, 22, 5.0, 0.1, 0.0, 0.5)
		Sfx.play_at("hit_crystal", at, -2.0, 1.2)
	if was.poisoned and Game.has_prop("thousand_cuts"):
		for n in p.get_tree().get_nodes_in_group("Enemy"):
			var o := n as Enemy
			if o != null and not o.is_dead and o.status.poisoned():
				o.status._dot(o.status.poison_over(CUTS_S), EnemyStatus.C_POISON)
	if (move == "jump" or not p.is_on_floor()) and Game.perk("skyfall"):
		FX.dust_ring(parent, ground + Vector3.UP * 0.05, PlayerSkills.SKYFALL_R)
		Moments.crack(parent, ground, PlayerSkills.SKYFALL_R)
		Sfx.play_at("land_heavy", at, 0.0)
		p.add_shake(0.4)
		for o: Enemy in p.skill_fx.near(at, PlayerSkills.SKYFALL_R, [e]):
			m._side_hit(o, dmg * PlayerSkills.SKYFALL)

	# ---- the next one along ----
	if m._aff("c_finisher") > 0.0:
		var o := _nearest(at, NEAR_R)
		if o:
			HitSlash.spawn(p, o, o.center(), (o.center() - at).normalized())
			m._side_hit(o, dmg * m._aff("c_finisher") / 100.0)
	if m._aff("c_fin_expose") > 0.0:
		var o := _nearest(at, EXPOSE_R)
		if o:
			o.expose(m._aff("c_fin_expose"))

	# ---- you ----
	if m._aff("c_fin_siphon") > 0.0:
		p.legend.add_blood(float(Game.stats.max_health) * m._aff("c_fin_siphon") / 100.0)
	if Game.perk("grand_finale") and Game.stats.staff:
		_bolts()
	if Game.perk("aegis_strike") and Game.stats.shield:
		_bash()


## The living enemy nearest to `at` within `r`, with no wall between.
func _nearest(at: Vector3, r: float) -> Enemy:
	var best: Enemy = null
	for o: Enemy in p.skill_fx.near(at, r):
		if (best == null or o.center().distance_squared_to(at) < best.center().distance_squared_to(at)) and not p.skill_fx.walled(at, o.center()):
			best = o
	return best


## Grand Finale: free Arcane Bolts at the nearest enemies in sight.
func _bolts() -> void:
	var from: Vector3 = p.camera.global_position
	var foes: Array = p.skill_fx.near(from, BOLT_R).filter(func(o): return not p.skill_fx.walled(from, o.center()))
	foes.sort_custom(func(x, y): return x.center().distance_squared_to(from) < y.center().distance_squared_to(from))
	if foes.is_empty():
		return
	for i in BOLTS:
		Spells.weave(p, BOLT_K, m.status_string(), m._run_mult(), (foes[i % foes.size()].center() - from).normalized())


## Aegis Strike: a shield bash all round you.
func _bash() -> void:
	var st: Dictionary = Game.stats
	Sfx.play("shield_bash")
	FX.dust_ring(p.get_parent(), p.global_position + Vector3.DOWN * 0.9, NEAR_R)
	p.viewmodel.shield_hit(true)
	for o: Enemy in p.skill_fx.near(p.global_position, NEAR_R):
		if p.skill_fx.walled(p.global_position, o.center()):
			continue
		var was: float = o.health_component.health
		o.take_hit(Attack.new(float(st.damage) * BASH * (1.0 + float(st.get("bash_pct", 0.0))), p, BASH_SHOVE))
		m._add_score(was - o.health_component.health)
		if not o.is_dead:
			o.stagger(1.0, true)


## What let it die sooner shows on the cut.
func _looks(was: Dictionary, at: Vector3, tall: float) -> void:
	match was.sooner:
		"flashpoint": Moments.burst_cut(p.get_parent(), at, Moments.FIRE)
		"brittle_bones": Moments.burst_cut(p.get_parent(), at, Moments.ICE)
		"executioner", "reaper": Moments.execute(p.get_parent(), at, clampf(tall, 1.0, 3.0))
		"rupture": FX.puffs(p.get_parent(), at, EnemyStatus.C_POISON, 26, 4.0, 0.2, 0.0, 0.7)
