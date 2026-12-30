extends "res://tools/qa/skill_tree_test.gd"
## Reflections (notes/reflections.md): each one alone, then every set there is (all pairs included) against a pack while a bot
## strikes, dashes and kills: nothing breaks, nothing runs away (cuts at once, damage), and more never deals less than its parts forbid.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/reflections_test.gd     (REFL_PART=each|sets)
const PLAIN := {"burn": 0.0, "poison": 0.0, "slow": 0.0, "charge": 0.0, "siphon": 0.0}
var R


func _on(ids: Array) -> void:
	game.dev_reflections = {}
	for id in ids:
		game.dev_reflections[id] = true


## One whole strike as the game plays it, to its end.
func _swing(timed: bool = true) -> void:
	m._end_now()
	m._ctx = ""
	m._perfect_next = timed
	m._sloppy = false
	m.streak = 0
	m._quality = 0.0
	m._clear_count()
	m._start_step()
	p._surge_t = 0.0
	for i in 90:
		await physics_frame
		if m.phase in ["follow", ""]:
			break


func _cuts() -> int:
	return get_nodes_in_group("Cut").size()


func _reset() -> void:
	_on([])
	_clear()
	for n in get_nodes_in_group("Cut") + get_nodes_in_group("GroundZone"):
		n.queue_free()
	p.reflections._due.clear()
	p.reflections._trail.clear()
	p.global_position = Vector3(0, 201, 0)
	p.velocity = Vector3.ZERO
	p.camera.rotation.x = 0.0
	await _frames(3)


func _run() -> void:
	Atk = load("res://scripts/Components/attack.gd")
	ES = load("res://scripts/Enemies/enemy_status.gd")
	R = load("res://scripts/Player/reflections.gd")
	await _load("guardian")
	p.health_component.god = true                    # (Game.god only counts as you arrive)
	game.force_equip("head", "hatchet", 0)
	game.stats.crit = 0.0
	game.stats.merge(PLAIN, true)
	_perks([])
	var part := OS.get_environment("REFL_PART")
	if part in ["", "each"]:
		await _each()
	if part in ["", "sets"]:
		await _sets()
	quit(1 if _failed else 0)


func _each() -> void:
	# ---- off ----
	await _reset()
	var near = _enemy(Vector3(0, 0, 2.0))
	var far = _enemy(Vector3(0, 0, 8.0))
	var back = _enemy(Vector3(0, 0, -2.0))
	await _swing()
	await _frames(40)
	_check("(the bot's swing lands)", _hp(near) < 100000.0, m.phase)
	_check("none: only what the blade reaches", _hp(far) == 100000.0 and _hp(back) == 100000.0)
	var one := 100000.0 - _hp(near)

	# ---- Loosed Edge ----
	for timed in [true, false]:
		await _reset()
		_on(["loosed_edge"])
		near = _enemy(Vector3(0, 0, 2.0))
		far = _enemy(Vector3(0, 0, 8.0))
		back = _enemy(Vector3(0, 0, 15.5))
		await _swing(timed)
		var links: int = m.combo
		await _frames(50)
		_check("Loosed Edge, %s" % ["timed" if timed else "untimed"], (_hp(far) < 100000.0) == timed and _hp(back) == 100000.0, str(_hp(far)))
		_check("...adds nothing to the combo", m.combo <= links)
		_check("...and is gone", _cuts() == 0)

	# ---- Full Moon ----
	await _reset()
	_on(["full_moon"])
	near = _enemy(Vector3(0, 0, 2.0))
	back = _enemy(Vector3(0, 0, -2.0))
	far = _enemy(Vector3(0, 0, -7.0))
	await _swing(false)
	await _frames(30)
	_check("Full Moon hits behind you, within reach", _hp(back) < 100000.0 and _hp(far) == 100000.0, "%s %s" % [_hp(back), _hp(far)])
	_check("...and what the blade hit only once", absf(100000.0 - _hp(near) - one) < one * 0.9, "%s %s" % [100000.0 - _hp(near), one])

	# ---- Mirror Twin ----
	await _reset()
	_on(["mirror_twin"])
	near = _enemy(Vector3(0, 0, 2.0))
	await _swing()
	var h := _hp(near)
	await _frames(4)
	_check("Mirror Twin waits half a beat", _hp(near) == h)
	await _frames(70)
	_check("...then hits it too", _hp(near) < h)

	# ---- Quicksilver ----
	await _reset()
	var slow: float = m._current_speed()
	near = _enemy(Vector3(0, 0, 2.0))
	var blow: float = p.melee_worth(near, 1.0, false)
	_on(["quicksilver"])
	_check("Quicksilver: 40% faster, 70% of the damage", is_equal_approx(m._current_speed(), slow * 1.4) and is_equal_approx(p.melee_worth(near, 1.0, false), blow * 0.7))

	# ---- Wake ----
	for gem in ["", "poison"]:
		await _reset()
		game.stats.merge(PLAIN, true)
		if gem != "":
			game.stats[gem] = 2.0
		_on(["wake"])
		near = _enemy(Vector3(0, 0, 0.6))
		var fwd: Vector3 = p._look_flat()
		for i in 40:
			p.global_position += fwd * 0.12
			await physics_frame
		_check("Wake lays a trail", p.reflections._trail.size() >= 3, str(p.reflections._trail.size()))
		if gem == "":
			_check("...that cuts", _hp(near) < 100000.0)
		else:
			_check("...or poisons, with a Malachite", near.status.poisoned() and _hp(near) > 99990.0, str(_hp(near)))
		p.global_position += fwd * 30.0
		await _frames(200)
		_check("...and fades after 3 s", p.reflections._trail.is_empty(), str(p.reflections._trail.size()))
	game.stats.merge(PLAIN, true)

	# ---- Domino ----
	await _reset()
	_on(["domino"])
	near = _enemy(Vector3(0, 0, 2.0), 1000.0)
	near.health_component.health = 1.0
	far = _enemy(Vector3(0, 0, 5.5))
	await _swing()
	await _frames(20)
	_check("Domino: the body hits the next one along", (not is_instance_valid(near) or near.is_dead) and _hp(far) < 100000.0, str(_hp(far)))
	await _reset()
	_on(["domino"])
	var row: Array = []
	var last_dead := func(e): return not is_instance_valid(e) or e.is_dead
	for i in 4:
		row.append(_enemy(Vector3(0, 0, 2.0 + 3.4 * i), 1000.0))
		row[i].health_component.health = 1.0
	await _swing()
	await _frames(60)
	_check("...and a row goes down one after another", row.all(last_dead))
	_check("...which is still one killing blow", m.kills.count == 1, str(m.kills.count))


## All 64 sets, every one with poison and shock on the gear: ten timed strikes and three dashes among nine enemies, five of them weak.
func _sets() -> void:
	var ids: Array = R.LIST.keys()
	var rows: Array = []
	for bits in 1 << ids.size():
		await _reset()
		game.stats.merge(PLAIN, true)
		game.stats.poison = 1.0
		game.stats.charge = 0.2
		var pick: Array = []
		for i in ids.size():
			if bits & (1 << i):
				pick.append(ids[i])
		_on(pick)
		var foes: Array = []
		for k: Array in [[0, 2, false], [1.5, 3, true], [-1.5, 3, true], [0, 5, false], [2, 7, true], [-3, 6, true], [0, -2.2, false], [1.5, -3, true], [0, 9, false]]:
			foes.append(_enemy(Vector3(k[0], 0, k[1])))
			if k[2]:
				foes[-1].health_component.health = 5.0
				foes[-1].set_meta("weak", true)
		var home: Vector3 = p.global_position
		var most := 0
		for i in 10:
			p.global_position = home
			await _swing()
			most = maxi(most, _cuts())
			if i % 3 == 2:
				p._dash_dir = p._look_flat().rotated(Vector3.UP, i)
				p.reflections.on_dash()
				for s in 10:
					p.global_position += p._dash_dir * 0.2
					await physics_frame
				most = maxi(most, _cuts())
				p.global_position = home
			await _frames(4)
		await _frames(110)
		var dealt := 0.0
		var dead := 0
		for e in foes:
			if not is_instance_valid(e) or e.is_dead:
				dead += 1
			elif not e.has_meta("weak"):
				dealt += 100000.0 - _hp(e)
		rows.append([dealt, dead, most, _cuts(), pick])
	var base: float = rows[0][0]
	var worst := 0.0
	for r: Array in rows:
		worst = maxf(worst, r[0] / base)
		print("SET x%.2f  dead %d  cuts %d  %s" % [r[0] / base, r[1], r[2], ", ".join(PackedStringArray(r[4]))])
		if r[3] != 0:
			_check("cuts end", false, str(r[4]))
	_check("all 64 sets ran", rows.size() == 64)
	_check("never more than 40 cuts at once", rows.all(func(r): return r[2] <= 40))
	_check("no set runs away (x%.1f at most)" % worst, worst < 25.0)
