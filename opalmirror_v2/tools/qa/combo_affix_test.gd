extends SceneTree
## Combo affixes (ItemDB.COMBO_AFFIXES): what rolls where, stacking, and what they change.
## Usage: godot --headless --path . -s tools/qa/combo_affix_test.gd
##   rolls:    over many items, combo affixes only roll from their floor, rarity and part kinds,
##             never twice on one item, at about the planned share of rolls
##   tooltip:  a move affix shows that move's how-to under it
##   stacking: the same affix from two items adds up, capped at twice the top roll
##   effects:  finisher, timing, move, Flawless and counter damage, dodge window, primed time,
##             spell countdown and milestone damage follow the gear
##   gems:     gems roll only the gem triggers (and nothing else rolls them); no poise affix;
##             ignite, chill, shock, counter heal, milestone heal and weak-spot crits do what they say
## Prints one PASS/FAIL line per check.
var _f := 0
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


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
	var items = load("res://scripts/Items/item_db.gd")
	_rolls(items)
	_tooltip(items)
	_stacking(items, game)
	_effects(items, game, get_first_node_in_group("Player").melee)
	_gems(items, game, get_first_node_in_group("Player"))
	var failed := false
	for r in _results:
		print("AFFIX ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
	return true


func _rolls(items) -> void:
	var bad: Array = []
	var dup := 0
	var counts := {1: [0, 0], 5: [0, 0]}             # floor -> [combo rolls, all rolls]
	for kind in ["head", "haft", "gem", "armor", "boots", "face", "rim", "emblem", "hook", "chain", "glove", "staff", "scroll", "flask"]:
		for floor_n in [1, 3, 5]:
			for rarity in range(1, 5):
				for i in 40:
					var it: Dictionary = {"kind": kind, "type": "x", "rarity": rarity, "affixes": [], "ilvl": floor_n}
					items.reroll_affixes(it)
					var seen := {}
					for a in it.affixes:
						if seen.has(a.id):
							dup += 1
						seen[a.id] = true
						if counts.has(floor_n) and kind in items.WEAPON_PARTS:
							counts[floor_n][1] += 1
						if items.COMBO_AFFIXES.has(a.id):
							var c: Dictionary = items.COMBO_AFFIXES[a.id]
							if counts.has(floor_n) and kind in items.WEAPON_PARTS:
								counts[floor_n][0] += 1
							if floor_n < int(c.tier) or rarity < int(c.rarity) or not (kind in c.slots):
								bad.append("%s on %s f%d r%d" % [a.id, kind, floor_n, rarity])
	_check("combo affixes roll only from their floor, rarity and parts", bad.is_empty(), str(bad.slice(0, 3)))
	_check("no affix rolls twice on one item", dup == 0, "duplicates %d" % dup)
	var s1: float = float(counts[1][0]) / maxf(counts[1][1], 1.0)
	var s5: float = float(counts[5][0]) / maxf(counts[5][1], 1.0)
	_check("about 30% of weapon rolls on floor 1 and 60% on floor 5", absf(s1 - 0.3) < 0.08 and absf(s5 - 0.6) < 0.08,
			"floor 1 %.2f, floor 5 %.2f" % [s1, s5])


func _tooltip(items) -> void:
	var it: Dictionary = {"kind": "head", "type": "hatchet", "rarity": 1, "ilvl": 1, "affixes": [{"id": "c_dash", "v": 20.0}]}
	var bb: String = items.tooltip_bb(it, {}, {}, false)
	_check("a move affix shows the move's how-to", bb.contains("Dash strikes +20% damage") and bb.contains("In a combo, dash as the ring closes"),
			bb.substr(0, 300))


func _stacking(items, game) -> void:
	var eq: Dictionary = game.equipped.duplicate()
	var head: Dictionary = eq.head.duplicate(true)
	var haft: Dictionary = eq.haft.duplicate(true)
	head.affixes = [{"id": "c_finisher", "v": 60.0}]
	haft.affixes = [{"id": "c_finisher", "v": 60.0}]
	head.ilvl = 1
	haft.ilvl = 1
	eq.head = head
	eq.haft = haft
	var s: Dictionary = items.compute_stats(eq, game.boons)
	_check("two 60% Finisher affixes add to 120%", is_equal_approx(float(s.combo.get("c_finisher", 0.0)), 120.0), str(s.combo))
	eq.armor = {"kind": "armor", "type": "leather", "rarity": 1, "ilvl": 1, "affixes": [{"id": "c_finisher", "v": 60.0}]}
	s = items.compute_stats(eq, game.boons)
	_check("a third one is capped at twice the top roll", is_equal_approx(float(s.combo.get("c_finisher", 0.0)), 120.0), str(s.combo))


func _effects(items, game, m) -> void:
	game.stats.combo = {}
	var base_dodge: float = m._dodge_time()
	var base_arm: float = m._arm_time()
	var base_spell: float = m._spell_arm()
	m.streak = 1
	m._quality = 0.0
	m._milestones = 2
	var base_enc: float = m._climb()
	game.stats.combo = {"c_finisher": 40.0, "c_beat": 10.0, "c_dash": 30.0, "c_flawless": 1.0, "c_counter": 20.0,
		"c_shield": 10.0, "c_variety": 5.0 / 6.0, "c_dodge": 0.05, "c_prime": 0.2, "c_link": 0.15, "c_encore": 4.0}
	m._perfect = true
	m._finisher = true
	m._ctx = "dash"
	m._step_grade = 2
	m._step_counter = true
	m._step_counter_kind = "block"
	m._specials.clear()
	m._specials["dash"] = true
	m._specials["slide"] = true
	var want := 1.10 * (1.0 + (20.0 + 5.0 * 2) / 100.0) * 1.30 * 1.30
	_check("damage affixes multiply the hit", is_equal_approx(m._affix_mult(), want), "%.4f vs %.4f" % [m._affix_mult(), want])
	m._step_counter_kind = "dash"
	m._finisher = false
	m._ctx = ""
	m._step_grade = 1
	_check("a dodge counter doesn't get the block bonus", is_equal_approx(m._affix_mult(), 1.10 * 1.20), "%.4f" % m._affix_mult())
	_check("windows and countdowns follow the gear",
			is_equal_approx(m._dodge_time(), base_dodge + 0.05) and is_equal_approx(m._arm_time(), base_arm + 0.2)
			and is_equal_approx(m._spell_arm(), base_spell + 0.15) and is_equal_approx(m._climb(), base_enc * 1.08))
	m._counter_pending = true
	_check("a primed counter gets the whole bonus too", is_equal_approx(m._arm_time(), m.COUNTER_ARM + 0.2), "%.2f" % m._arm_time())
	m._counter_pending = false
	game.stats.combo = {"c_prime": 5.0}
	_check("the bonus is capped", is_equal_approx(m._arm_time(), m.ARM_TIME + m.ARM_BONUS_MAX), "%.2f" % m._arm_time())
	var hub: Array = game.tree.clusters["combo"].filter(func(id): return game.tree.nodes[id].kind == "small")
	var gear: Dictionary = items.compute_stats(game.equipped, {})
	var tree: Dictionary = items.compute_stats(game.equipped, {"tree": game.tree.stat_sums(hub, 1.0)})
	_check("the three small Combo nodes add 0.3 s", hub.size() == 3 and is_equal_approx(
			float(tree.combo.get("c_prime", 0.0)) - float(gear.combo.get("c_prime", 0.0)), 0.3), str(tree.combo))
	game.stats.combo = {}
	m._perfect = false
	m._step_counter = false
	m._specials.clear()
	_check("no affixes, no change", is_equal_approx(m._affix_mult(), 1.0))


func _gems(items, game, p) -> void:
	var bad: Array = []
	var seen := {1: {}, 5: {}}
	for floor_n in [1, 3, 5]:
		for rarity in range(1, 5):
			for i in 60:
				var it: Dictionary = {"kind": "gem", "type": "ruby", "rarity": rarity, "affixes": [], "ilvl": floor_n}
				items.reroll_affixes(it)
				for a in it.affixes:
					if not items.COMBO_AFFIXES.has(a.id) or not ("gem" in items.COMBO_AFFIXES[a.id].slots):
						bad.append(a.id)
					if seen.has(floor_n):
						seen[floor_n][a.id] = true
	_check("gems roll only gem triggers", bad.is_empty(), str(bad.slice(0, 3)))
	_check("floor 1 gems: ignite and shock; floor 5: all six", seen[1].size() == 2 and seen[5].size() == 6,
			"%s / %s" % [seen[1].keys(), seen[5].keys()])
	_check("no poise or hold affix", not items.COMBO_AFFIXES.has("c_hold"))
	var m = p.melee
	var near = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	var side = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	var far = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	for e in [near, side, far]:
		p.get_parent().add_child(e)
		e.health_component.set_max(10000.0, 10000.0)
	near.global_position = p.global_position + Vector3(0, 0, -20)
	side.global_position = near.global_position + Vector3(2, 0, 0)
	far.global_position = near.global_position + Vector3(10, 0, 0)
	game.stats.combo = {"c_ignite": 50.0, "c_chill": 30.0, "c_shock": 40.0, "c_mend": 5.0, "c_weak": 50.0, "c_encore_mend": 3.0}
	m._finisher = true
	m._step_counter = true
	m._step_counter_kind = "dash"
	m._gem_on_hit(near, 90.0)
	_check("a finisher ignites", is_equal_approx(near.status.burn_dps, 45.0 / m.IGNITE_TIME), "%.2f dps" % near.status.burn_dps)
	_check("a dodge counter chills", is_equal_approx(near._slow_f, 0.3), "%.2f" % near._slow_f)
	m._step_grade = 2
	p.health_component.health = 50.0
	var side_hp: float = side.health_component.health
	var far_hp: float = far.health_component.health
	m._gem_on_step([near], 100.0)
	_check("a Flawless hit shocks the enemy beside it for 40%", is_equal_approx(side_hp - side.health_component.health, 40.0)
			and is_equal_approx(far.health_component.health, far_hp), "side -%.1f, far -%.1f" % [side_hp - side.health_component.health, far_hp - far.health_component.health])
	_check("a counter heals", is_equal_approx(p.health_component.health, 55.0), "%.1f" % p.health_component.health)
	m._step_counter = false
	m._finisher = false
	m._step_grade = 1
	game.stats.crit = 0.0
	near.health_component.clear_invuln()
	var plain: Dictionary = p.deal_melee_hit(near, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "", 0.0, true, false)
	near.health_component.clear_invuln()
	var weak: Dictionary = p.deal_melee_hit(near, 1.0, 0.0, Vector3.ZERO, Vector3.INF, 0.0, "", 0.0, true, true)
	_check("a weak-spot crit hits 50% harder", is_equal_approx(float(weak.damage), float(plain.damage) * 1.5),
			"%.1f vs %.1f" % [weak.damage, plain.damage])
	game.stats.combo = {}
