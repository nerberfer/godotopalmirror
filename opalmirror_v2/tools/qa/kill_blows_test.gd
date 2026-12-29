extends "res://tools/qa/skill_tree_test.gd"
## Killing blows (KillBlows, Game.kill_blows; Drayton, Dec 28 2026): what sets one off, every effect on it, the skills that let an
## enemy die sooner (and the glow that says so), bosses left alone, and the switch back to finishers.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/kill_blows_test.gd


## The nearest enemy, about to die to any hit, and one more `side` m beside it (out of the blade's way: behind it).
func _victims(gap: float) -> Array:
	_clear()
	await _frames(2)
	var e = _enemy(Vector3(0, 0, 2.0), 1000.0)
	e.health_component.health = 1.0
	var o = _enemy(Vector3(0, 0, 2.0 + gap))
	await _frames(1)
	return [e, o]


func _gear(d: Dictionary) -> void:
	game.stats.combo = d


func _run() -> void:
	Atk = load("res://scripts/Components/attack.gd")
	ES = load("res://scripts/Enemies/enemy_status.gd")
	await _load("guardian")
	game.force_equip("head", "hatchet", 0)
	game.stats.crit = 0.0
	p.camera.rotation.x = 0.0
	_perks([])
	_gear({})
	var props = game.stats.props
	game.stats.props = {}

	# ---- finishers are gone ----
	var e = _enemy(Vector3(0, 0, 2.0))
	await _frames(1)
	m._end_now()
	m.step_i = 1
	m._perfect_next = true
	_check("no swing is a finisher, and no double ring", not m.finisher_next())
	game.kill_blows = false
	_check("(switched back, the ring doubles)", m.finisher_next())
	game.kill_blows = true
	var c: Array = m._chain()
	var now := 0.0
	var then := 0.0
	for s in c:
		now += s.dmg * m._finish_share()
		then += s.dmg * (m.FINISHER_DMG if s == c[-1] else 1.0)
	_check("a loop of timed hits deals what it did", is_equal_approx(now, then), "%.3f %.3f" % [now, then])
	_strike(e, "")
	_check("a hit that doesn't kill is no killing blow", m.kills.count == 0)

	# ---- each effect ----
	var a = await _victims(2.5)
	_gear({"c_finisher": 50.0})
	var h := _hp(a[1])
	_strike(a[0], "")
	_check("cuts through to the nearest", a[0].is_dead and m.kills.count == 1 and _hp(a[1]) < h, "%s %s" % [a[0].is_dead, h - _hp(a[1])])
	a = await _victims(4.5)
	h = _hp(a[1])
	_strike(a[0], "")
	_check("...but not 4.5 m away", _hp(a[1]) == h)
	a = await _victims(2.5)
	_gear({"c_ignite": 50.0})
	_strike(a[0], "")
	_check("gem: burns enemies near it", a[1].status.burning())
	a = await _victims(4.5)
	_gear({"c_fin_ignite": 40.0})
	_strike(a[0], "")
	var fires := get_nodes_in_group("GroundZone")
	_check("fire on the ground where it died", fires.size() == 1 and fires[0].on(a[0].floor_point()), str(fires.size()))
	for z in fires:
		z.queue_free()
	a = await _victims(4.5)
	_gear({"c_fin_expose": 2.0})
	_strike(a[0], "")
	_check("exposes the next one", a[1].exposed())
	a = await _victims(4.5)
	_gear({"c_fin_siphon": 8.0})
	p.legend.blood = 0.0
	_strike(a[0], "")
	_check("fills the blood shield", is_equal_approx(p.legend.blood, game.stats.max_health * 0.08), str(p.legend.blood))
	_gear({"c_variety": 1.0})
	m._clear_count()
	for k: Array in [["", 0], ["", 0], ["slide", 1], ["", 1]]:
		m._ctx = k[0]
		var was_n: int = m.combo
		m.kills.strike({"e": a[1], "burn": 0.0, "burn_t": 0.0, "chilled": false, "poisoned": false, "exposed": false, "sooner": ""}, 1.0, false)
		_check("variety: %s adds %d" % [k[0] if k[0] != "" else "plain", k[1]], m.combo - was_n == k[1])
	_gear({})

	# ---- legendaries ----
	a = await _victims(2.5)
	game.stats.props = {"furnace_heart": 1.0}
	a[0].apply_burn(60.0, 3.0)
	_strike(a[0], "")
	_check("Furnace Heart", a[1].status.burning())
	a = await _victims(2.5)
	game.stats.props = {"shatterpoint": 1.0}
	h = _hp(a[1])
	a[0].apply_chill(0.3, 3.0)
	_strike(a[0], "")
	_check("Shatterpoint", a[1].status.chilled() and _hp(a[1]) < h)
	a = await _victims(4.5)
	game.stats.props = {"thousand_cuts": 1.0}
	a[0].apply_poison(3, 0.01)
	a[1].apply_poison(3, 2.0)
	h = _hp(a[1])
	_strike(a[0], "")
	_check("Thousand Cuts", _hp(a[1]) < h)
	game.stats.props = {}

	# ---- skills ----
	a = await _victims(3.5)
	_perks(["skyfall"])
	h = _hp(a[1])
	_strike(a[0], "air")
	_check("Skyfall", _hp(a[1]) < h)
	a = await _victims(4.5)
	_perks(["pressure"])
	a[0].expose(5.0)
	p.stamina = 0.5
	_strike(a[0], "")
	_check("Pressure", is_equal_approx(p.stamina, 1.5), str(p.stamina))
	a = await _victims(4.5)
	_perks(["curtain_call"])
	_strike(a[0], "")
	_check("Curtain Call: +4% each", is_equal_approx(p.skill_fx.step_mult(m), 1.04), str(p.skill_fx.step_mult(m)))
	m.kills.count = 30
	_check("...up to +40%", is_equal_approx(p.skill_fx.step_mult(m), 1.4))
	_perks(["lucky_seven"])
	var n := _drops()
	m.kills.count = 5
	var none := {"e": a[1], "burn": 0.0, "burn_t": 0.0, "chilled": false, "poisoned": false, "exposed": false, "sooner": ""}
	m.kills.strike(none, 1.0, false)
	var sixth := _drops()
	m.kills.strike(none, 1.0, false)
	_check("Lucky Seven: the 7th drops an item", sixth == n and _drops() == n + 1)
	a = await _victims(1.0)
	_perks(["aegis_strike"])
	var fwd: Vector3 = p._look_flat()
	a[1].global_position = p.global_position - fwd * 2.0 + Vector3.DOWN * 0.95     # behind you
	await _frames(1)
	h = _hp(a[1])
	_strike(a[0], "")
	_check("Aegis Strike bashes all round you", _hp(a[1]) < h)

	# ---- kill sooner ----
	for k: Array in [["flashpoint", 0.10, func(x): x.apply_burn(0.3, 3.0)], ["brittle_bones", 0.20, func(x): x.status.freeze_t = 1.0],
			["executioner", 0.15, func(x): x.expose(9.0)]]:
		for over in [false, true]:
			_clear()
			await _frames(2)
			e = _enemy(Vector3(0, 0, 2.0), 100000.0)
			e.health_component.health = 100000.0 * (k[1] + (0.02 if over else -0.01))
			await _frames(1)
			_perks([k[0]])
			var plain: bool = e.looks.doomed()
			k[2].call(e)
			m._end_now()
			var glows: bool = e.looks.doomed()
			_strike(e, "")
			_check("%s %s" % [k[0], "above the line: nothing" if over else "glows and dies"], not plain and glows != over and e.is_dead != over, "%s %s %s" % [plain, glows, e.is_dead])
	_clear()
	await _frames(2)
	e = _enemy(Vector3(0, 0, 2.0), 1000.0)
	_perks(["rupture"])
	e.apply_poison(5, 20.0)
	e.health_component.health = e.status.poison_over(e.status.poison_t) + 100.0
	await _frames(1)
	_check("Rupture waits for enough poison", KB().sooner(e) == "")
	e.health_component.health -= 150.0
	_check("Rupture: then the next hit kills", KB().sooner(e) == "rupture")
	_perks(["rupture", "flashpoint", "executioner"])
	e.boss = true
	_check("never a boss", KB().sooner(e) == "")
	m.kills.count = 0
	m.kills.strike({"e": e, "burn": 0.0, "burn_t": 0.0, "chilled": false, "poisoned": false, "exposed": false, "sooner": ""}, 1.0, false)
	_check("a boss gives no killing blow", m.kills.count == 0)
	m.kills.count = 4
	m.lose_combo()
	_check("a lost combo starts the count over", m.kills.count == 0)
	game.stats.props = props

	# ---- the Arcanist ----
	await _load("arcanist")
	a = await _victims(4.5)
	_perks(["grand_finale"])
	n = _bolts().size()
	_strike(a[0], "")
	_check("Grand Finale: 3 bolts", _bolts().size() == n + 3, str(_bolts().size() - n))
	quit(1 if _failed else 0)


func KB():
	return load("res://scripts/Player/kill_blows.gd")


func _drops() -> int:
	return p.get_parent().get_children().filter(func(x): return x.scene_file_path.ends_with("part_drop.tscn")).size()
