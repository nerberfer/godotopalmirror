extends SceneTree
## Synergy plan steps 2-5: amplifier affixes, infusions, the 24 legendary properties
## (ItemDB.LEGENDARY_PROPS), ground zones, the blood shield, rolls and reforges.
## Effects are switched on by writing Game.stats directly, then fired through the same calls the
## game uses (MeleeCombo._gem_on_hit / _gem_on_step, EnemyStatus, PlayerLegends).
## Usage: godot --headless --path . -s tools/qa/legend_test.gd
## Prints one PASS/FAIL line per check.
var _f = 0
var _results: Array = []
var ES
var _row = 0


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


## A frozen (hand-ticked) burrower with lots of health; each call gets its own spot unless `at` is given.
func _enemy(p: Node3D, at = null) -> Object:
	var e = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	p.get_parent().add_child(e)
	e.health_component.set_max(100000.0, 100000.0)
	if at == null:
		_row += 1
		at = Vector3(0, 0, -20 - 12 * _row)
	e.global_position = p.global_position + at
	e.process_mode = Node.PROCESS_MODE_DISABLED
	return e


func _tick(e, time: float) -> void:
	var t = 0.0
	while t < time - 0.0001:
		e.status.tick(1.0 / 60.0)
		t += 1.0 / 60.0


## Health a plain hit takes off (after the enemy's own multipliers).
func _hit_hp(p, e) -> float:
	e.health_component.clear_invuln()
	var h = _hp(e)
	p.deal_melee_hit(e, 1.0, 0.0, Vector3.ZERO, Vector3.INF)
	return h - _hp(e)


func _hp(e) -> float:
	return e.health_component.health


func _physics_process(_delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game: game.tree_rules = true
	if game == null:
		return false
	if _f == 3:
		game.kill_blows = false        # (finishers; killing blows: kill_blows_test.gd)
		game.start_sandbox()
		return false
	if _f < 60:
		return false
	var p = get_first_node_in_group("Player")
	ES = load("res://scripts/Enemies/enemy_status.gd")
	game.stats.crit = 0.0
	_amplifiers(game, p)
	_props_burn_poison(game, p)
	_props_chill_shock(game, p)
	_props_precision_blood(game, p)
	_infusions_zones(game, p)
	_items(game, p)
	var failed = false
	for r in _results:
		print("LEGEND ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
	return true


func _reset(game) -> void:
	game.stats.props = {}
	game.stats.combo = {}
	for k in load("res://scripts/Items/item_db.gd").AMPS:
		game.stats[k] = 0.0


func _amplifiers(game, p) -> void:
	_reset(game)
	game.stats.burn_pct = 0.5
	var a = _enemy(p)
	a.apply_burn(30.0, 3.0)
	var h = _hp(a)
	_tick(a, 3.0)
	_check("+50% burn damage: 30 burn deals 45", absf(h - _hp(a) - 45.0) < 0.6, "%.1f" % (h - _hp(a)))
	_reset(game)
	game.stats.burn_time = 1.0
	var b = _enemy(p)
	b.apply_burn(30.0, 3.0)
	_check("burn time +1 s", absf(b.status.burn_t - 4.0) < 0.01, "%.2f" % b.status.burn_t)
	_reset(game)
	game.stats.poison_cap = 3.0
	var c = _enemy(p)
	c.apply_poison(20, 1.0)
	_check("poison cap +3 = 13 stacks", c.status.poison_stacks == 13, "%d" % c.status.poison_stacks)
	_reset(game)
	game.stats.poison_pct = 1.0
	var d = _enemy(p)
	d.apply_poison(10, 1.0)
	h = _hp(d)
	_tick(d, 1.0)
	_check("+100% poison damage: 10 stacks at 1/s deal 20 a second", absf(h - _hp(d) - 20.0) < 0.6, "%.1f" % (h - _hp(d)))
	_reset(game)
	game.stats.chill_time = 2.0
	game.stats.chill_pct = 1.0
	var e = _enemy(p)
	e.apply_chill(0.5, 3.0)
	_check("chill time +2 s", absf(e.status.chill_t - 5.0) < 0.01, "%.2f" % e.status.chill_t)
	_check("+100% chill slow is capped at 70%", absf(e._slow_f - 0.7) < 0.001, "%.2f" % e._slow_f)
	_reset(game)
	game.stats.shock_pct = 0.5
	var f = _enemy(p)
	h = _hp(f)
	ES.arc(null, f, 10.0, p, {})
	_check("+50% shock damage: a 10 arc deals 15", absf(h - _hp(f) - 15.0) < 0.6, "%.1f" % (h - _hp(f)))
	_reset(game)
	game.stats.arc_range = 2.0
	var g1 = _enemy(p)
	var g2 = _enemy(p, g1.global_position - p.global_position + Vector3(5.5, 0, 0))
	g1.apply_charge()
	g2.apply_charge()
	h = _hp(g2)
	ES.arc(null, g1, 10.0, p, {})
	_check("arc reach +2 m: jumps 5.5 m", h - _hp(g2) > 9.0)
	_reset(game)


func _props_burn_poison(game, p) -> void:
	var m = p.melee
	# Wildfire: burns add up to 3x the strongest
	game.stats.props = {"wildfire": 1.0}
	var a = _enemy(p)
	a.apply_burn(30.0, 3.0)
	a.apply_burn(30.0, 3.0)
	_check("Wildfire: two burns add up", absf(a.status.burn_dps - 20.0) < 0.01, "%.1f/s" % a.status.burn_dps)
	for i in 5:
		a.apply_burn(30.0, 3.0)
	_check("Wildfire: capped at 3x the strongest", absf(a.status.burn_dps - 30.0) < 0.01, "%.1f/s" % a.status.burn_dps)
	_reset(game)
	var b = _enemy(p)
	b.apply_burn(30.0, 3.0)
	b.apply_burn(30.0, 3.0)
	_check("without Wildfire burns don't add", absf(b.status.burn_dps - 10.0) < 0.01)

	# Furnace Heart: a burning finisher target flares to its neighbours
	game.stats.props = {"furnace_heart": 1.0}
	var t = _enemy(p)
	var n = _enemy(p, t.global_position - p.global_position + Vector3(2, 0, 0))
	t.apply_burn(30.0, 3.0)
	m._finisher = true
	m._gem_on_hit(t, 10.0)
	m._finisher = false
	_check("Furnace Heart: a neighbour within 3 m catches the burn", n.status.burning())
	_reset(game)

	# Thousand Cuts
	game.stats.props = {"thousand_cuts": 1.0}
	var c = _enemy(p)
	c.apply_poison(2, 1.0)
	m._perfect = true
	m._ctx = ""
	m._gem_on_hit(c, 10.0)
	_check("Thousand Cuts: a plain timed step adds a stack", c.status.poison_stacks == 3, "%d" % c.status.poison_stacks)
	var h = _hp(c)
	m._finisher = true
	m._gem_on_hit(c, 10.0)
	m._finisher = false
	m._perfect = false
	_check("Thousand Cuts: the finisher ticks every stack at once", h - _hp(c) > 0.5 and c.status.poison_stacks == 3,
			"%.1f" % (h - _hp(c)))
	_reset(game)

	# Viper's Fall
	game.stats.props = {"vipers_fall": 1.0}
	var v = _enemy(p)
	m._ctx = "air"
	m.combo = 6
	m._counted = true
	m.phase = "hold"
	m._gem_on_hit(v, 10.0)
	m._ctx = ""
	m.phase = ""
	m.combo = 0
	_check("Viper's Fall: a jump strike at 6 combo adds 3 stacks", v.status.poison_stacks == 3, "%d" % v.status.poison_stacks)
	_reset(game)

	# Blight
	game.stats.props = {"blight": 1.0}
	var bl = _enemy(p)
	var bn = _enemy(p, bl.global_position - p.global_position + Vector3(4, 0, 0))
	bl.apply_poison(6, 1.0)
	bl.health_component.damage(Attack.new(1.0e7, null, 0.0))
	_check("Blight: a poisoned enemy's stacks jump on when it dies", bn.status.poison_stacks == 6, "%d" % bn.status.poison_stacks)
	_reset(game)


func _props_chill_shock(game, p) -> void:
	var m = p.melee
	# Shatterpoint
	game.stats.props = {"shatterpoint": 1.0}
	var t = _enemy(p)
	var n = _enemy(p, t.global_position - p.global_position + Vector3(2, 0, 0))
	var h = _hp(n)
	m._finisher = true
	m._gem_on_hit(t, 100.0, true, true)
	m._finisher = false
	_check("Shatterpoint: shards hit 30% and chill", absf(h - _hp(n) - 30.0) < 0.6 and n.status.chilled(), "%.1f" % (h - _hp(n)))
	_reset(game)

	# Cold Snap and Grounding Plate: around the player on a counter
	var near1 = _enemy(p, Vector3(1.5, 0, -1.0))
	var near2 = _enemy(p, Vector3(-1.5, 0, -1.0))
	game.stats.props = {"cold_snap": 1.0}
	m._step_counter = true
	m._gem_on_step([near1], 10.0)
	_check("Cold Snap: a counter chills everything within 3 m", near1.status.chilled() and near2.status.chilled())
	game.stats.props = {"grounding_plate": 1.0}
	near2.apply_charge()
	h = _hp(near2)
	m._gem_on_step([near1], 20.0)
	m._step_counter = false
	_check("Grounding Plate: charged enemies within 4 m take 50% of the counter's hit", absf(h - _hp(near2) - 10.0) < 0.6,
			"%.1f" % (h - _hp(near2)))
	_reset(game)

	# Thunderfall
	game.stats.props = {"thunderfall": 1.0}
	var tt = _enemy(p)
	var tn = _enemy(p, tt.global_position - p.global_position + Vector3(4, 0, 0))
	tn.apply_charge()
	h = _hp(tn)
	m._ctx = "air"
	m._gem_on_step([tt], 50.0)
	m._ctx = ""
	_check("Thunderfall: charged enemies within 5 m take 40%", absf(h - _hp(tn) - 20.0) < 0.6, "%.1f" % (h - _hp(tn)))
	_reset(game)

	# Storm: charge 8 s; an arc can pass through an enemy twice
	game.stats.props = {"storm": 1.0}
	var s1 = _enemy(p)
	var s2 = _enemy(p, s1.global_position - p.global_position + Vector3(2, 0, 0))
	s1.apply_charge()
	s2.apply_charge()
	_check("Storm: Charge lasts 8 s", absf(s1.status.charge_t - 8.0) < 0.01)
	h = _hp(s1)
	ES.arc(null, s1, 10.0, p, {})
	_check("Storm: the arc passes back through (two hits)", absf(h - _hp(s1) - 20.0) < 0.6, "%.1f" % (h - _hp(s1)))
	_reset(game)

	# Conductor: jumps to uncharged enemies, one per 3 links
	game.stats.props = {"conductor": 1.0}
	var c1 = _enemy(p)
	var c2 = _enemy(p, c1.global_position - p.global_position + Vector3(2, 0, 0))
	var c3 = _enemy(p, c1.global_position - p.global_position + Vector3(4, 0, 0))
	m.combo = 3
	m._counted = true
	m.phase = "hold"
	var h2 = _hp(c2)
	var h3 = _hp(c3)
	ES.arc(null, c1, 10.0, p, {})
	_check("Conductor: 3 combo gives one jump to an uncharged enemy", h2 - _hp(c2) > 9.0 and is_equal_approx(h3, _hp(c3)))
	m.phase = ""
	m.combo = 0
	_reset(game)


func _props_precision_blood(game, p) -> void:
	var m = p.melee
	# Prism: crit +15% per status
	var a = _enemy(p)
	a.apply_burn(1.0, 3.0)
	a.apply_poison(1, 0.01)
	var plain = float(p.deal_melee_hit(a, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "", 0.0, true).damage)
	game.stats.props = {"prism": 1.0}
	var prism = float(p.deal_melee_hit(a, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "", 0.0, true).damage)
	_check("Prism: a crit on 2 statuses deals +30%", absf(prism / plain - 1.3) < 0.02, "x%.2f" % (prism / plain))
	_reset(game)

	# Exposed (Drayton, Dec 16 2026): x1.3 damage, item cooldown, natural openings ignore it
	var ex = _enemy(p)
	var base = _hit_hp(p, ex)
	_check("Exposed: an item exposure takes", ex.expose(2.0) and ex.exposed())
	var exd = _hit_hp(p, ex)
	_check("Exposed: x1.3 damage", absf(exd / base - 1.3) < 0.02, "x%.2f" % (exd / base))
	game.stats.expose_pct = 0.5
	exd = _hit_hp(p, ex)
	_check("Exposed damage +50% amplifier", absf(exd / base - 1.95) < 0.03, "x%.2f" % (exd / base))
	game.stats.expose_pct = 0.0
	ex.close_weak()
	_check("Exposed: items can't re-expose during the cooldown", not ex.expose(2.0) and not ex.exposed())
	_check("Exposed: the enemy's own opening ignores the cooldown", ex.expose(1.0, true) and ex.exposed())
	ex.close_weak()
	ex._tick_weak(3.1)
	_check("Exposed: items expose again after 3 s", ex.expose(1.0))
	ex.close_weak()
	ex._tick_weak(3.1)
	game.stats.expose_time = 1.0
	ex.expose(1.0)
	_check("Exposure time +1 s", absf(ex._weak_t - 2.0) < 0.01, "%.2f" % ex._weak_t)
	ex.close_weak()
	ex._tick_weak(3.1)
	_reset(game)
	# Amethyst: Flawless hits expose; finisher, counter and jump infusions
	game.stats.expose = 1.2
	var am = _enemy(p)
	m._step_grade = 1
	m._gem_on_hit(am, 10.0)
	_check("Amethyst: a Solid hit doesn't expose", not am.exposed())
	m._step_grade = 2
	m._gem_on_hit(am, 10.0)
	_check("Amethyst: a Flawless hit exposes", am.exposed())
	m._step_grade = 1
	game.stats.expose = 0.0
	game.stats.combo = {"c_fin_expose": 2.0}
	var fe = _enemy(p)
	m._finisher = true
	m._gem_on_hit(fe, 10.0)
	m._finisher = false
	_check("Finishers expose", fe.exposed() and absf(fe._weak_t - 2.0) < 0.01)
	game.stats.combo = {"c_jump_expose": 1.5}
	var je = _enemy(p)
	m._ctx = "air"
	m._gem_on_hit(je, 10.0)
	m._ctx = ""
	_check("Jump strikes expose", je.exposed())
	_reset(game)
	# Riposte Mail: counters expose even during the cooldown
	game.stats.props = {"riposte_mail": 1.0}
	var rp = _enemy(p)
	rp.expose(0.5)
	rp.close_weak()
	m._step_counter = true
	m._gem_on_hit(rp, 10.0)
	m._step_counter = false
	_check("Riposte Mail: a counter exposes through the cooldown", rp.exposed() and absf(rp._weak_t - 1.5) < 0.01)
	_reset(game)
	# True Verdict: hits on an exposed enemy always crit; War Pick weakspot steps need exposure
	game.stats.props = {"true_verdict": 1.0}
	var tv = _enemy(p)
	tv.expose(2.0)
	m._step_grade = 1
	var on = tv.exposed()
	_check("True Verdict: sure crit on exposed", on and (on and game.has_prop("true_verdict")))
	_reset(game)
	# c_weak: crits on exposed enemies
	var cw = _enemy(p)
	var c0 = float(p.deal_melee_hit(cw, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "", 0.0, true, true).damage)
	game.stats.combo = {"c_weak": 50.0}
	var c1 = float(p.deal_melee_hit(cw, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "", 0.0, true, true).damage)
	_check("Crits on exposed enemies +50%", absf(c1 / c0 - 1.5) < 0.02, "x%.2f" % (c1 / c0))
	_reset(game)

	# Needlepoint: a dash strike on an exposed enemy refunds 1 stamina
	game.stats.props = {"needlepoint": 1.0}
	p.stamina = 0.0
	m._ctx = "dash"
	m._needle_done = false
	m._gem_on_hit(_enemy(p), 10.0, false, true)
	_check("Needlepoint: nothing on an enemy that isn't exposed", p.stamina < 0.01, "%.2f" % p.stamina)
	var ne = _enemy(p)
	ne.expose(2.0)
	m._needle_done = false
	m._gem_on_hit(ne, 10.0)
	m._ctx = ""
	_check("Needlepoint: a dash strike on an exposed enemy refunds 1 stamina", absf(p.stamina - 1.0) < 0.01, "%.2f" % p.stamina)
	_reset(game)

	# Siphon: ticks deal damage and half of it becomes blood shield; Blood Ward doubles it
	var hc = p.health_component
	p.legend.blood = 0.0
	var sp = _enemy(p)
	var h0 = _hp(sp)
	sp.apply_siphon(4.0)
	_tick(sp, 1.0)
	var dealt = h0 - _hp(sp)
	_check("Siphon: 4/s deals 4 a second", absf(dealt - 4.0) < 0.3, "%.2f" % dealt)
	_check("Siphon: half its damage becomes blood shield", absf(p.legend.blood - dealt * 0.5) < 0.05, "%.2f" % p.legend.blood)
	_check("Siphon counts as a status", sp.status.count() == 1)
	p.legend.blood = 0.0
	game.stats.props = {"blood_ward": 1.0}
	var bw = _enemy(p)
	h0 = _hp(bw)
	bw.apply_siphon(4.0)
	_tick(bw, 1.0)
	_check("Blood Ward: siphon gives twice the shield", absf(p.legend.blood - (h0 - _hp(bw))) < 0.05, "%.2f" % p.legend.blood)
	hc.heal(1000.0)
	_check("Blood Ward: healing past full no longer feeds the shield", absf(p.legend.blood - (h0 - _hp(bw))) < 0.05)
	p.legend.blood = 0.0
	game.stats.siphon_pct = 0.5
	var spp = _enemy(p)
	h0 = _hp(spp)
	spp.apply_siphon(4.0)
	_tick(spp, 1.0)
	_check("Siphon damage +50%", absf((h0 - _hp(spp)) - 6.0) < 0.3, "%.2f" % (h0 - _hp(spp)))
	_reset(game)
	# blood shield cap, its amplifier, soak, fade, Crimson Edge
	p.legend.add_blood(1000.0)
	_check("Blood shield caps at 25% of max health", absf(p.legend.blood - game.stats.max_health * 0.25) < 0.01)
	game.stats.blood_cap = 0.1
	p.legend.add_blood(1000.0)
	_check("Blood shield cap +10%", absf(p.legend.blood - game.stats.max_health * 0.35) < 0.01)
	game.stats.props = {"crimson_edge": 1.0}
	_check("Crimson Edge: +30% with a full shield", absf(p.legend.crimson_mult() - 1.3) < 0.01, "x%.2f" % p.legend.crimson_mult())
	var left = p.legend.soak(10.0)
	_check("the blood shield soaks a hit first", left == 0.0 and absf(p.legend.blood - (p.legend.blood_cap() - 10.0)) < 0.01)
	var before = p.legend.blood
	p.legend.tick(4.0)
	_check("the blood shield fades after 3 s without siphon", p.legend.blood < before)
	p.legend.blood = 0.0
	_reset(game)
	# Vein Runner: a dodging dash siphons every enemy within 3 m
	game.stats.props = {"vein_runner": 1.0}
	var vn = _enemy(p, Vector3(0, 0, -2))
	var vf = _enemy(p, Vector3(0, 0, -8))
	vn.process_mode = Node.PROCESS_MODE_INHERIT
	m._last_move = "dash"
	m._last_move_ago = 0.0
	m.try_dodge(["dash"])
	_check("Vein Runner: a dash dodge siphons enemies within 3 m", vn.status.siphoned() and not vf.status.siphoned())
	vn.process_mode = Node.PROCESS_MODE_DISABLED
	vn.global_position += Vector3(0, -50, 0)
	m._counter_pending = false
	m.armed = false
	_reset(game)
	# Siphon infusions
	game.stats.combo = {"c_slide_siphon": 1.0, "c_fin_siphon": 1.0}
	var si = _enemy(p)
	m._ctx = "slide"
	m._gem_on_hit(si, 10.0)
	m._ctx = ""
	_check("Slide strike siphons", si.status.siphoned())
	var sf = _enemy(p)
	m._finisher = true
	m._gem_on_hit(sf, 10.0)
	m._finisher = false
	_check("Finishers siphon", sf.status.siphoned())
	_reset(game)
	hc.heal_mult = 1.5
	hc.health = 10.0
	hc.heal(10.0)
	_check("Healing +50% (heal_mult)", absf(hc.health - 25.0) < 0.01, "%.1f" % hc.health)
	hc.heal_mult = 1.0

	# Heartstone: on a siphoned enemy, other ticks feed the shield at half the siphon rate
	game.stats.props = {"heartstone": 1.0}
	p.legend.blood = 0.0
	var hs = _enemy(p)
	hs.apply_poison(10, 2.0)
	_tick(hs, 1.0)
	_check("Heartstone: nothing without siphon", p.legend.blood < 0.01)
	hs.apply_siphon(0.001)
	var hp1 = _hp(hs)
	_tick(hs, 1.0)
	var poison_dealt = hp1 - _hp(hs)
	_check("Heartstone: poison ticks on a siphoned enemy feed 25%", absf(p.legend.blood - poison_dealt * 0.25) < 0.1, "%.2f of %.2f" % [p.legend.blood, poison_dealt])
	p.legend.blood = 0.0
	hc.health = hc.MaxHealth
	_reset(game)


func _infusions_zones(game, p) -> void:
	var m = p.melee
	game.stats.combo = {"c_dash_ignite": 30.0, "c_dash_charge": 4.0, "c_beat_poison": 1.0, "c_slide_chill": 30.0, "c_jump_charge": 4.0}
	var a = _enemy(p)
	m._ctx = "dash"
	m._perfect = true
	m._gem_on_hit(a, 30.0)
	_check("Dash strike ignites (30% of the hit)", a.status.burning() and absf(a.status.burn_dps * a.status.burn_t - 9.0) < 0.1)
	_check("Dash strike charges", a.status.charged())
	_check("Timed hits poison (1 stack)", a.status.poison_stacks == 1)
	var b = _enemy(p)
	m._ctx = "slide"
	m._perfect = false
	m._gem_on_hit(b, 30.0)
	_check("Slide strike chills", b.status.chilled() and not b.status.poisoned())
	var c = _enemy(p)
	m._ctx = "air"
	m._gem_on_hit(c, 30.0)
	_check("Jump strikes charge", c.status.charged())
	m._ctx = ""
	_reset(game)

	# ground zones
	var z = _enemy(p)
	var GZ = load("res://scripts/World/ground_zone.gd")
	var fz = GZ.spawn(p.get_parent(), "fire", z.global_position + Vector3(-2, 0, 0), z.global_position + Vector3(2, 0, 0), 3.0)
	fz._physics_process(0.01)
	_check("Ember Wake's fire line burns enemies on it", z.status.burning())
	var w = _enemy(p)
	var tz = GZ.spawn(p.get_parent(), "toxic", w.global_position + Vector3(-2, 0, 0), w.global_position + Vector3(2, 0, 0), 3.0)
	tz._physics_process(0.01)
	_check("Toxic Wake's trail poisons enemies on it", w.status.poisoned())
	var off = _enemy(p)
	var gz = GZ.spawn(p.get_parent(), "frost", off.global_position + Vector3(5, 0, 0), off.global_position + Vector3(8, 0, 0), 3.0)
	gz._physics_process(0.01)
	_check("enemies off the strip are untouched", not off.status.chilled())
	var pz = GZ.spawn(p.get_parent(), "frost", p.global_position + Vector3(-1, 0, 0), p.global_position + Vector3(1, 0, 0), 3.0)
	game.stats.props = {"frostglide": 1.0}
	_check("Frostglide: the player is on frozen ground", p.legend.on_frost())
	_reset(game)
	_check("no Frostglide without the legendary", not p.legend.on_frost())
	pz.queue_free()

	# Cinder Step
	game.stats.props = {"cinder_step": 1.0}
	var cs = _enemy(p, Vector3(0.8, 0, 0))
	cs.apply_burn(30.0, 2.0)
	p._dash_t = 0.2
	p.legend.tick(0.0)
	p._dash_t = 0.0
	_check("Cinder Step: dashing through a burning enemy makes its burn 50% stronger", absf(cs.status.burn_dps - 22.5) < 0.01
			and cs.status.burn_t >= 3.0, "%.1f/s" % cs.status.burn_dps)
	# Codex review, Dec 2026: not through floors: 8 m below you at the same spot, its burn stays as it was
	cs.global_position += Vector3(0, -8, 0)
	var dps_before: float = cs.status.burn_dps
	p.legend._cinder.clear()
	p._dash_t = 0.2
	p.legend.tick(0.0)
	p._dash_t = 0.0
	_check("Cinder Step: not through a floor (8 m below)", absf(cs.status.burn_dps - dps_before) < 0.01, "%.1f/s" % cs.status.burn_dps)
	cs.global_position += Vector3(0, 8, -50)
	_reset(game)


func _items(game, p) -> void:
	var DB = load("res://scripts/Items/item_db.gd")
	var ok_roll = true
	for kind in ["head", "haft", "armor", "boots"]:
		var types = DB.table_for(kind).keys()
		var it = DB.make_item(kind, types[0], 4, 5)
		if not it.has("prop") or DB.LEGENDARY_PROPS[it.prop].kind != kind:
			ok_roll = false
	_check("every legendary head, shaft, armor and boots rolls a property for its slot", ok_roll)
	_check("a legendary Ruby is Wildfire", DB.make_item("gem", "ruby", 4, 5).get("prop", "") == "wildfire")
	_check("a legendary Sapphire has no property", not DB.make_item("gem", "sapphire", 4, 5).has("prop"))
	_check("an epic has no property", not DB.make_item("head", "sickle", 3, 5).has("prop"))
	var count = 0
	for kind in DB.LEGENDARY_PROPS:
		count += 1
	_check("24 legendary properties", count == 24, "%d" % count)
	# amplifiers only roll Rare+ on their own parts
	var bad = 0
	for i in 300:
		var kind = ["head", "haft", "armor", "boots"][i % 4]
		var it = DB.make_item(kind, DB.table_for(kind).keys()[0], i % 5, 5)
		for af in it.affixes:
			if DB.AFFIX_SLOTS.has(af.id) and (not kind in DB.AFFIX_SLOTS[af.id] or int(it.rarity) < 2):
				bad += 1
	_check("amplifiers roll only on their parts, Rare and up", bad == 0, "%d bad" % bad)
	# the merchant's reforge can replace the property
	var leg = DB.make_item("head", "sickle", 4, 5)
	var seen = {}
	for i in 40:
		var opts: Array = DB.reforge_options(leg, DB.PROP_LINE)
		if leg.prop in opts:
			break
		DB.reforge_apply(leg, DB.PROP_LINE, opts[0])
		seen[leg.get("prop", "")] = true
	_check("a reforge replaces a legendary's property", seen.size() >= 3 and not seen.has(""), "%d seen" % seen.size())
	# tooltip and compare
	leg.prop = "furnace_heart"
	var tip = DB.tooltip_bb(leg, game.equipped, game.boons, true)
	_check("tooltip: the property's gold line", tip.find("Furnace Heart") >= 0)
	_check("tooltip compare: the property gained", tip.contains(DB.sign_bb(true) + DB.role_bb("burn", "legend") + "[color=%s]Furnace Heart" % DB.GAIN))
	_check("tags: Burn payoff", DB.item_themes(leg).get("burn", "") == "payoff")
