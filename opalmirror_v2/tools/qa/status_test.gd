extends SceneTree
## Enemy statuses (EnemyStatus; legendary synergy plan step 1): Burn, Poison, Chill and its
## freeze, Charge and arcs, the six reactions, Topaz (Charge) and Malachite (Poison) gems, and
## status damage scoring for the string that applied it. Never poise or holds.
## Usage: godot --headless --path . -s tools/qa/status_test.gd
## Prints one PASS/FAIL line per check.
var _f = 0
var _results: Array = []
var ES
var _live
var _live_pos = Vector3.ZERO
var _live_timer = 0.0


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _enemy(p: Node3D, at: Vector3, live: bool = false) -> Object:
	var e = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	p.get_parent().add_child(e)
	e.health_component.set_max(100000.0, 100000.0)
	e.global_position = p.global_position + at
	if not live:
		e.process_mode = Node.PROCESS_MODE_DISABLED   # ticked by hand below, so timings are exact
	return e


func _tick(e, time: float) -> void:
	var t = 0.0
	while t < time - 0.0001:
		e.status.tick(1.0 / 60.0)
		t += 1.0 / 60.0


func _hp(e) -> float:
	return e.health_component.health


func _physics_process(_delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.start_sandbox()
		return false
	if _f < 60:
		return false
	var p = get_first_node_in_group("Player")
	if _f == 60:
		ES = load("res://scripts/Enemies/enemy_status.gd")
		_static_checks(game, p)
		# a live enemy for the freeze: AI running, frozen by five chills
		_live = _enemy(p, Vector3(0, 0, -30), true)
		return false
	if _f == 90:
		_live.attack_timer = 5.0
		for i in 4:
			_live.apply_chill(0.4, 3.0)
		_check("four chills don't freeze", not _live.status.frozen(), "build %d" % _live.status.chill_build)
		_live.apply_chill(0.4, 3.0)
		_check("the fifth chill freezes", _live.status.frozen())
		_check("frozen: its AI is paused", _live.state_machine.process_mode == Node.PROCESS_MODE_DISABLED)
		_check("a freeze is not a hold", not _live.is_held())
		_live_pos = _live.global_position
		_live_timer = _live.attack_timer
		return false
	if _f == 120:                                    # 0.5 s later: still frozen
		_check("frozen: doesn't move", _live.global_position.distance_to(_live_pos) < 0.01,
				"%.3f m" % _live.global_position.distance_to(_live_pos))
		_check("frozen: attack timer paused", is_equal_approx(_live.attack_timer, _live_timer), "%.2f" % _live.attack_timer)
		return false
	if _f == 150:                                    # 1.0 s: thawed
		_check("thaws after 0.8 s", not _live.status.frozen()
				and _live.state_machine.process_mode == Node.PROCESS_MODE_INHERIT)
		for i in 6:
			_live.apply_chill(0.4, 3.0)
		_check("no second freeze within 6 s", not _live.status.frozen())
	if _f < 150:
		return false
	var failed = false
	for r in _results:
		print("STATUS ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
	return true


func _static_checks(game, p) -> void:
	var m = p.melee
	game.stats.crit = 0.0

	# --- poison: stacks, cap, damage, refresh
	var a = _enemy(p, Vector3(0, 0, -20))
	a.apply_poison(3, 2.0)
	_check("poison stacks add", a.status.poison_stacks == 3)
	a.apply_poison(20, 2.0)
	_check("poison caps at 10 stacks", a.status.poison_stacks == ES.POISON_CAP)
	var hp0 = _hp(a)
	_tick(a, 1.0)
	_check("10 stacks at 2/s deal 20 a second", absf(hp0 - _hp(a) - 20.0) < 0.5, "%.1f" % (hp0 - _hp(a)))
	_tick(a, 4.0)
	a.apply_poison(1, 2.0)
	_tick(a, 4.0)
	_check("a new stack refreshes the timer", a.status.poisoned(), "%.1f s left" % a.status.poison_t)
	_tick(a, 3.0)
	_check("poison wears off after 6 s", not a.status.poisoned())

	# --- burn unchanged
	var b = _enemy(p, Vector3(3, 0, -20))
	b.apply_burn(30.0, 3.0)
	b.apply_burn(9.0, 3.0)
	hp0 = _hp(b)
	_tick(b, 3.0)
	_check("burn keeps the stronger one (30 over 3 s)", absf(hp0 - _hp(b) - 30.0) < 0.5, "%.1f" % (hp0 - _hp(b)))

	# --- Toxic Flare: poison ticks twice as fast while burning
	var c = _enemy(p, Vector3(6, 0, -20))
	c.apply_poison(5, 2.0)
	hp0 = _hp(c)
	_tick(c, 1.0)
	var plain = hp0 - _hp(c)
	c.apply_burn(0.003, 3.0)                         # a tiny burn, so only the poison counts
	hp0 = _hp(c)
	_tick(c, 1.0)
	var flare = hp0 - _hp(c)
	_check("Toxic Flare: poison ticks twice as fast while burning", absf(flare - plain * 2.0) < 1.0,
			"%.1f vs %.1f" % [flare, plain])

	# --- Numbing Venom: poison lasts twice as long while chilled
	var d = _enemy(p, Vector3(9, 0, -20))
	d.apply_poison(1, 1.0)
	d.apply_chill(0.3, 10.0)
	_tick(d, 2.0)
	_check("Numbing Venom: poison runs down at half speed when chilled", absf(d.status.poison_t - 5.0) < 0.1,
			"%.2f s left" % d.status.poison_t)

	# --- Thermal Shock: chill landing on a burning enemy: half the remaining burn at once
	var e = _enemy(p, Vector3(12, 0, -20))
	e.apply_burn(40.0, 4.0)                          # 10/s, 40 left
	hp0 = _hp(e)
	e.apply_chill(0.3, 3.0)
	_check("Thermal Shock: half the remaining burn at once", absf(hp0 - _hp(e) - 20.0) < 0.5, "%.1f" % (hp0 - _hp(e)))
	e.status.chill_t = 0.0
	hp0 = _hp(e)
	e.apply_chill(0.3, 3.0)
	_check("Thermal Shock waits 4 s before it can happen again", absf(hp0 - _hp(e)) < 0.01)

	# --- statuses never touch poise or holds
	var poise_before = e._poise
	_check("statuses don't hold or spend poise", not e.is_held() and is_equal_approx(e._poise, poise_before))

	# --- Charge and arcs: an arc passes along charged enemies within 4 m
	var x1 = _enemy(p, Vector3(0, 0, -40))
	var x2 = _enemy(p, Vector3(3, 0, -40))
	var x3 = _enemy(p, Vector3(6, 0, -40))
	var x4 = _enemy(p, Vector3(14, 0, -40))
	for x in [x2, x3, x4]:
		x.apply_charge()
	var h2 = _hp(x2)
	var h3 = _hp(x3)
	var h4 = _hp(x4)
	ES.arc(x1, x2, 10.0, p, {x1: true})
	_check("an arc jumps on to the next charged enemy", h2 - _hp(x2) > 9.0 and h3 - _hp(x3) > 9.0,
			"%.1f / %.1f" % [h2 - _hp(x2), h3 - _hp(x3)])
	_check("but not past 4 m", is_equal_approx(_hp(x4), h4))
	_tick(x2, 4.1)
	_check("charge wears off after 4 s", not x2.status.charged())

	# Galvanic, Brittle, Overload
	var g = _enemy(p, Vector3(0, 0, -50))
	g.apply_poison(2, 1.0)
	ES.arc(null, g, 1.0, p, {})
	_check("Galvanic: an arc adds a poison stack", g.status.poison_stacks == 3)
	var br = _enemy(p, Vector3(3, 0, -50))
	br.apply_chill(0.3, 3.0)
	game.stats.crit = 1.0
	var hb = _hp(br)
	ES.arc(null, br, 10.0, p, {})
	game.stats.crit = 0.0
	_check("Brittle: an arc on a chilled enemy can crit", hb - _hp(br) > 10.5, "%.1f" % (hb - _hp(br)))
	var src = _enemy(p, Vector3(6, 0, -50))
	var dst = _enemy(p, Vector3(8, 0, -50))
	src.apply_burn(30.0, 3.0)
	ES.arc(src, dst, 1.0, p, {})
	_check("Overload: an arc from a burning enemy carries half its burn", dst.status.burning()
			and absf(dst.status.burn_dps * dst.status.burn_t - 15.0) < 0.5,
			"%.1f total" % (dst.status.burn_dps * dst.status.burn_t))

	# --- committed attacks aren't frozen
	var cm = _enemy(p, Vector3(0, 0, -60))
	var ab = load("res://scripts/Enemies/abilities/enemy_ability.gd").new()
	ab.committed = true
	cm.state_machine.add_child(ab)
	cm.state_machine.current_state = ab
	cm.winding = 1.0
	for i in 5:
		cm.apply_chill(0.3, 3.0)
	_check("a committed attack's wind-up is never frozen", not cm.status.frozen())
	cm.winding = 0.0
	cm.strike_in = 99.0
	cm.apply_chill(0.3, 3.0)
	_check("...the next chill after it freezes", cm.status.frozen())

	# --- gems: Topaz charges and arcs, Malachite poisons
	var items = load("res://scripts/Items/item_db.gd")
	_check("Topaz no longer staggers", items.GEMS.topaz.effect == "charge")
	# poison and spells scale with their own item, never with the weapon (Drayton: not the Mace's)
	var eq: Dictionary = game.equipped.duplicate()
	eq["gem"] = {"kind": "gem", "type": "malachite", "rarity": 0, "affixes": [], "ilvl": 1}
	eq["staff"] = {"kind": "staff", "type": "ash", "rarity": 0, "affixes": [], "ilvl": 1}
	eq["head"] = {"kind": "head", "type": "maul", "rarity": 4, "affixes": [], "ilvl": 1}
	var st_maul: Dictionary = items.compute_stats(eq, {})
	eq["head"] = {"kind": "head", "type": "sickle", "rarity": 0, "affixes": [], "ilvl": 1}
	var st_sickle: Dictionary = items.compute_stats(eq, {})
	_check("Malachite: about 1 damage a second a stack, whatever the weapon (gear damage % aside)", absf(float(st_maul.poison) - float(st_sickle.poison)) < 0.001
			and absf(float(st_maul.poison) - 1.0) < 0.1, "%.2f / %.2f" % [st_maul.poison, st_sickle.poison])
	_check("spell damage doesn't follow the weapon", is_equal_approx(float(st_maul.spell_base), float(st_sickle.spell_base))
			and absf(float(st_maul.spell_base) - 25.0) < 2.5, "%.1f / %.1f" % [st_maul.spell_base, st_sickle.spell_base])
	eq["gem"] = {"kind": "gem", "type": "malachite", "rarity": 4, "affixes": [], "ilvl": 12}
	var st_late: Dictionary = items.compute_stats(eq, {})
	_check("...it grows with the gem's rarity and item level", absf(float(st_late.poison) / float(st_sickle.poison) - 1.55 * 1.88) < 0.01, "%.2f" % st_late.poison)
	var mg = _enemy(p, Vector3(0, 0, -70))
	game.stats.poison = 1.5
	p.deal_melee_hit(mg, 1.0, 0.0)
	_check("a Malachite hit adds a stack", mg.status.poison_stacks == 1
			and is_equal_approx(mg.status.poison_dps, 1.5), "%d, %.2f/s" % [mg.status.poison_stacks, mg.status.poison_dps])
	game.stats.poison = 0.0
	game.stats.charge = 0.25
	var t1 = _enemy(p, Vector3(0, 0, -80))
	var t2 = _enemy(p, Vector3(3, 0, -80))
	t2.apply_charge()
	p.deal_melee_hit(t1, 1.0, 0.0)
	_check("a Topaz hit charges", t1.status.charged())
	var ht2 = _hp(t2)
	t1.health_component.clear_invuln()
	var res: Dictionary = p.deal_melee_hit(t1, 1.0, 0.0)
	_check("a Topaz hit on a charged enemy arcs 25% to the next", absf(ht2 - _hp(t2) - float(res.damage) * 0.25) < 0.5,
			"%.1f of %.1f" % [ht2 - _hp(t2), float(res.damage)])
	game.stats.charge = 0.0

	# --- status damage scores for the string that applied it
	var sc = _enemy(p, Vector3(0, 0, -90))
	m.armed = true
	sc.apply_poison(10, 2.0)
	m.armed = false
	var before = m.string_damage
	_tick(sc, 1.0)
	_check("status damage counts toward the string score", m.string_damage - before > 19.0, "+%.1f" % (m.string_damage - before))
	m._string_serial += 1                            # a new string: the old poison no longer scores
	before = m.string_damage
	_tick(sc, 1.0)
	_check("...only while that string is the current one", is_equal_approx(m.string_damage, before))
