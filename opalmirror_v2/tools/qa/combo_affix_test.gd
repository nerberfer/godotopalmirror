extends SceneTree
## Combo affixes (ItemDB.COMBO_AFFIXES): what rolls where, stacking, and what they change.
## Usage: godot --headless --path . -s tools/qa/combo_affix_test.gd
##   rolls:    over many items, combo affixes only roll from their floor, rarity and part kinds,
##             never twice on one item, at about the planned share of rolls
##   tooltip:  a move affix shows that move's how-to under it
##   stacking: the same affix from two items adds up, capped at twice the top roll
##   effects:  finisher, timing, move, Flawless and counter damage, dodge window, primed time,
##             spell countdown and Encore damage follow the gear
## Prints one PASS/FAIL line per check.
var _f := 0
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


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
	var items = load("res://scripts/Items/item_db.gd")
	_rolls(items)
	_tooltip(items)
	_stacking(items, game)
	_effects(game, get_first_node_in_group("Player").melee)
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
	_check("a move affix shows the move's how-to", bb.contains("Dash strike +20% damage") and bb.contains("In a combo, dash as the ring closes"),
			bb.substr(0, 300))


func _stacking(items, game) -> void:
	var eq: Dictionary = game.equipped.duplicate()
	var head: Dictionary = eq.head.duplicate(true)
	var haft: Dictionary = eq.haft.duplicate(true)
	head.affixes = [{"id": "c_finisher", "v": 30.0}]
	haft.affixes = [{"id": "c_finisher", "v": 30.0}]
	head.ilvl = 1
	haft.ilvl = 1
	eq.head = head
	eq.haft = haft
	var s: Dictionary = items.compute_stats(eq, game.boons)
	_check("two +30% Finisher affixes add to +60%", is_equal_approx(float(s.combo.get("c_finisher", 0.0)), 60.0), str(s.combo))
	var gem: Dictionary = {"kind": "gem", "type": eq.gem.type if eq.get("gem") != null else "ruby", "rarity": 1, "ilvl": 1, "affixes": [{"id": "c_finisher", "v": 30.0}]}
	eq.gem = gem
	s = items.compute_stats(eq, game.boons)
	_check("a third one is capped at twice the top roll", is_equal_approx(float(s.combo.get("c_finisher", 0.0)), 60.0), str(s.combo))


func _effects(game, m) -> void:
	game.stats.combo = {}
	var base_dodge: float = m._dodge_time()
	var base_arm: float = m._arm_time()
	var base_spell: float = m._spell_arm()
	var base_enc: float = m._encore_dmg()
	game.stats.combo = {"c_finisher": 20.0, "c_beat": 10.0, "c_dash": 30.0, "c_flawless": 20.0, "c_counter": 20.0,
		"c_shield": 10.0, "c_variety": 5.0, "c_dodge": 0.05, "c_prime": 0.2, "c_link": 0.15, "c_encore": 4.0}
	m._perfect = true
	m._finisher = true
	m._ctx = "dash"
	m._step_grade = 2
	m._step_counter = true
	m._step_counter_kind = "block"
	m._specials.clear()
	m._specials["dash"] = true
	m._specials["slide"] = true
	var want := 1.10 * (1.0 + (20.0 + 5.0 * 2) / 100.0) * 1.30 * 1.20 * 1.30
	_check("damage affixes multiply the hit", is_equal_approx(m._affix_mult(), want), "%.4f vs %.4f" % [m._affix_mult(), want])
	m._step_counter_kind = "dash"
	m._finisher = false
	m._ctx = ""
	m._step_grade = 1
	_check("a dodge counter doesn't get the block bonus", is_equal_approx(m._affix_mult(), 1.10 * 1.20), "%.4f" % m._affix_mult())
	_check("windows and countdowns follow the gear",
			is_equal_approx(m._dodge_time(), base_dodge + 0.05) and is_equal_approx(m._arm_time(), base_arm + 0.2)
			and is_equal_approx(m._spell_arm(), base_spell + 0.15) and is_equal_approx(m._encore_dmg(), base_enc + 0.04))
	game.stats.combo = {}
	m._perfect = false
	m._step_counter = false
	m._specials.clear()
	_check("no affixes, no change", is_equal_approx(m._affix_mult(), 1.0))
