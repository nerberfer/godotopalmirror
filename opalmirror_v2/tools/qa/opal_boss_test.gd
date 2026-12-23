extends SceneTree
## Pass/fail for the Opalbuster boss (scripts/Enemies/opal_boss.gd) on his island, about 40 s:
##   - blows: standing still each one hits; its own answer (aside, up, low) clears it, and a slam leaves a crystal
##   - floor: two crystals to kick between always stand near you; standing on it hurts again and again, being off it doesn't
##   - dive: a blow from up off a crystal ends it and lays him out, one from the floor doesn't
##   - crystals: two kicks break one; they fire only when he claps, once each, with a warning
##   - charge: a crystal stuns him, the edge never does
##   - stages: he breaks a ring off, one at a time; nothing is left behind when he dies
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_boss_test.gd
var _f := 0
var _step := 0
var _since := 0
var _game = null
var _p = null
var _e = null
var _boss = null
var _bad := 0
var _hits := 0
var _hp := 0.0
var _seen := {}
var _least := 99.0
var _plan := []
var _pillar = null               # opal_pillar.gd, loaded once the game is up


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_bad += 1


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _force(what: String) -> void:
	_e._seq.clear()
	_e.state_machine.current_state.emit_signal("Transitioned", _e.state_machine.current_state, what)


func _next() -> void:
	_step += 1
	_since = _f
	_hits = 0
	_seen.clear()


func _put(at: Vector3) -> void:
	_p.global_position = at
	_p.velocity = Vector3.ZERO


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		seed(4)
		_game.set_meta("ruin_seed", 7)
		for i in load("res://scripts/World/level_theme.gd").THEMES.size():
			if load("res://scripts/World/level_theme.gd").THEMES[i].id == "amethyst":
				_game.sandbox_theme = i
		_game.start_sandbox()
		return false
	if _f == 20:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("opalbuster_boss")
		return false
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_game.god = false
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		_boss = _e.get_node("Boss")
		_pillar = load("res://scripts/Enemies/opal_pillar.gd")
		_e.sequences = []
		_hp = _p.health_component.MaxHealth
		_pairs()
		_next()
		return false
	if _f - _since > 60 * 20:
		_check(false, "step %d finished in 20 s (he is in %s)" % [_step, _state() if is_instance_valid(_e) else "none"])
		return _end()
	if _p.health_component.health < _hp - 0.5:
		_hits += 1
	_p.health_component.health = _p.health_component.MaxHealth
	_hp = _p.health_component.health
	match _step:
		1:                                                       # every blow, met and answered
			if _plan.is_empty():
				_plan = [["slam", false], ["slam", true], ["plough", false], ["plough", true], ["lunge", false], ["lunge", true]]
				_blow()
			_answer()
			if _state() != "Duel":                              # (nothing else of his in between)
				_e.attack_timer = 1.0
			if _f - _since > 60 * (4 if _plan[0][0] == "slam" else 3):
				var what: Array = _plan.pop_front()
				if what[1]:
					_check(_hits == 0, "%s: its answer clears it (%d hits)" % [what[0], _hits])
				else:
					_check(_hits > 0, "%s: standing still, it hits" % what[0])
				if what[0] == "slam":
					_check(_boss.pillars().size() == 1, "a slam leaves a crystal (%d)" % _boss.pillars().size())
				if _plan.is_empty():
					_next()
					_clear()
					_place(Vector3(-3, 0, 0), Vector3(4, 0, 0))
					_force("Floor")
				else:
					_blow()
		2:                                                       # standing on it
			if _state() == "Floor":
				if int(_e.state_machine.current_state.phase) == 1 and not _seen.has("live"):
					_seen["live"] = true
					_seen["pair"] = _boss.pillars()
				_put(_clear_spot())
			else:
				var w: Array = _seen.get("pair", [])
				_check(w.size() == 2 and w[0].faces(w[1]) and w[1].faces(w[0]), "two crystals face each other when it goes live (%d)" % w.size())
				_check(_hits >= 5, "standing on it hurts again and again (%d hits)" % _hits)
				_next()
				_force("Floor")
		3:                                                       # off it
			_put(_clear_spot() + Vector3.UP * (1.2 if _e.strike_in < 0.2 or _live() else 0.0))
			if _state() != "Floor":
				_check(_hits == 0, "being off the ground is safe (%d hits)" % _hits)
				_check(absf(float(_e.state_machine.get_node("Floor").LIVE) - 3.3) < 0.01, "it lasts just longer than a jump, two wall jumps and a dash (3.0 to 3.2 s in the air)")
				_next()
				_force("Floor")
		4:                                                       # struck: from the floor, then from off a crystal
			_put(_clear_spot() + Vector3.UP * (1.0 if _e.strike_in < 0.2 or _live() else 0.0))
			if _live() and not _seen.has("low"):
				_seen["low"] = true
				_p._walljumps = 0
				_p.deal_melee_hit(_e, 0.01)
				_check(_live(), "a blow without a crystal under you doesn't break it")
				_p._walljumps = 1
				_p.deal_melee_hit(_e, 0.01)
				_check(int(_e.state_machine.current_state.phase) == 3 and _e.exposed(), "one from off a crystal lays him out, Exposed")
			if _state() != "Floor":
				_check(_hits == 0 and _seen.has("low"), "and the floor sinks (%d hits)" % _hits)
				_next()
				_clear()
				_place(Vector3(-4, 0, 0), Vector3(6, 0, 0))
				for z in [-5.0, 5.0]:
					_pillar.plant(_e.get_parent(), _boss.middle + Vector3(0, 0, z), 0.0, _e)
				var w: Array = _boss.pillars()
				w[0].kicked(w[0].global_position)
				_seen["kicked"] = w[0]
				_force("Ring")
		5:                                                       # the clap, one of them kicked once
			_put(_boss.middle + Vector3(6, 1, 0))
			for b in _boss.beams():
				if b._fired >= 0.0 and not _seen.has(b.get_instance_id()):
					_seen[b.get_instance_id()] = true
					_least = minf(_least, b._t)
			if _state() != "Ring":
				_check(_seen.size() == 3 and _boss.beams().is_empty(), "each crystal answers the clap, once (%d of 2)" % (_seen.size() - 1))
				_check(_least >= 1.4, "each warns first (%.1f s at least)" % _least)
				_check(_boss.pillars().size() == 2, "one kick leaves a crystal standing")
				_seen["kicked"].kicked(_seen["kicked"].global_position)
				_next()
		6:                                                       # no shots without a clap
			_put(_boss.middle + Vector3(6, 1, 0))
			_e.attack_timer = 9.0
			if _f - _since == 5:
				_check(_boss.pillars().size() == 1, "the second breaks it")
			if not _boss.beams().is_empty():
				_seen["beam"] = true
			if _f - _since > 60 * 5:
				_check(not _seen.has("beam"), "none fires without a clap")
				_check(_e.distance_to_player() < 6.5, "he comes to you, and stands off (%.1f m)" % _e.distance_to_player())
				_next()
				_boss.stage = 1
				_boss.reset_marks()
				_for_charge(true)
		7:                                                       # one crystal, two needed
			_behind()
			if _state() != "Charge":
				_check(_boss.smashed == 1 and not _seen.has("down"), "one crystal of two: a mark kept, no stun")
				_next()
				_for_charge(false)
			elif _down():
				_seen["down"] = true
		8:                                                       # none: the edge
			_put(_boss.middle + Vector3(_boss.room() - 1.2, 1.0, 0))
			if _down():
				_seen["down"] = true
			_least = maxf(_least if _seen.has("far") else 0.0, (_e.global_position - _boss.middle).slide(Vector3.UP).length())
			_seen["far"] = true
			if _state() != "Charge":
				_check(_boss.smashed == 1 and not _seen.has("down"), "the edge gives nothing, and the mark stays (%d)" % _boss.smashed)
				_check(_least < _boss.room() - 1.0, "he stops at it (%.1f m out of %.0f)" % [_least, _boss.room()])
				_next()
				_for_charge(true)
		9:                                                       # the second crystal
			_behind()
			if _down() and not _seen.has("down"):
				_seen["down"] = true
				_check(_e.exposed(), "the last crystal stuns him and leaves him Exposed")
			if _state() != "Charge":
				_check(_seen.has("down") and _boss.smashed == 0, "he went down, and the marks start again (%d)" % _boss.smashed)
				_next()
				_clear()
				_boss.stage = 0
				_pillar.plant(_e.get_parent(), _boss.middle + Vector3(0, 0, 14), 0.0, _e)
				_pillar.plant(_e.get_parent(), _boss.middle + Vector3(0, 0, -5), 0.0, _e)
				_e.health_component.health = _e.health_component.MaxHealth * 0.1
		10:                                                      # the rings, one at a time
			_put(_boss.middle + Vector3(6.0, 1.0, 0))
			var isl = get_first_node_in_group("BossIsland")
			if isl.ring == 1 and not _seen.has("one"):
				_seen["one"] = _f
				_check(_boss.stage == 1, "one stage at a time, though he has taken enough for two")
			if _seen.has("one") and _f == int(_seen["one"]) + 5:
				_check(_boss.pillars().size() == 1, "the crystal on the ring goes with it")
				_check(not _floor_at(Vector3(0, 0, 14)) and _floor_at(Vector3(0, 0, 11)), "no floor where it was")
			if isl.ring == 2:
				_check(_boss.need() == 2 and _e.boss_marks.size() == 2 and is_equal_approx(_boss.room(), 9.5), "last stage: the core, two crystals to stun him")
				_next()
				_e.health_component.damage(load("res://scripts/Components/attack.gd").new(1.0e9, null, 0.0))
		11:
			if _f - _since > 90:
				_check(get_nodes_in_group("OpalPillar").is_empty(), "his crystals fall with him")
				return _end()
	return false


## The two crystals of the floor attack, for 60 places you and he could stand on each size of the island.
func _pairs() -> void:
	var me: Vector3 = _p.global_position
	var him: Vector3 = _e.global_position
	var isl = get_first_node_in_group("BossIsland")
	var none := 0
	var far := 0.0
	for size in 3:
		isl.ring = size
		for i in 60:
			var r: float = _boss.room() - 1.6
			_put(Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r * (i % 8) / 7.0 + Vector3.UP)
			_e.global_position = Vector3(cos(i * 1.7 + 1.0), 0, sin(i * 1.7 + 1.0)) * r * (i % 5) / 4.0
			if _e.distance_to_player() < 2.4:
				continue                                         # (you can't stand in him)
			var spots: Array = _boss.pair_spots()
			if spots.is_empty():
				none += 1
			else:
				far = maxf(far, ((spots[0] + spots[1]) * 0.5 - _p.global_position).slide(Vector3.UP).length()) if _e.distance_to_player() < 9.0 else far
	isl.ring = 0
	_put(me)
	_e.global_position = him
	_check(none == 0, "there is always room for two crystals to kick between (%d of 180 without)" % none)
	_check(far < 8.5, "and never far from you (%.1f m at most)" % far)


func _clear() -> void:
	for w in _boss.pillars():
		w.remove_from_group("OpalPillar")
		w.queue_free()


func _place(him: Vector3, me: Vector3) -> void:
	_e.global_position = _boss.middle + him + Vector3.UP * (_e.global_position.y - _e.floor_point().y)
	_put(_boss.middle + me + Vector3.UP)


func _blow() -> void:
	_clear()
	_since = _f
	_hits = 0
	_seen.clear()
	_place(Vector3(-3, 0, 0), Vector3(2.6, 0, 0))
	_force("EnemyChase")
	_force("Duel")
	var plan: Array[String] = [_plan[0][0]]
	_e.state_machine.current_state.plan = plan
	_e.state_machine.current_state._wind(1.2)


## Where the blow in hand finds you: rooted, or where its own answer would have taken you.
func _answer() -> void:
	var at: Vector3 = _boss.middle + Vector3(2.6, 1, 0)
	var t := (_f - _since) / 60.0
	if _plan[0][1] and t > 0.95:
		match _plan[0][0]:
			"slam":
				at += Vector3(0, 0, 2.4)
			"plough":
				at += Vector3.UP * (0.9 if t < 2.2 else 0.0)
			"lunge":
				if not _p.sliding if "sliding" in _p else true:
					Input.action_press("slide")
	else:
		Input.action_release("slide")
	if _state() == "Duel":
		if _plan[0][0] == "lunge" and _plan[0][1]:
			_p.global_position.x = at.x
			_p.global_position.z = at.z
		else:
			_put(at)


func _floor_at(at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(_boss.middle + at + Vector3.UP, _boss.middle + at + Vector3.DOWN, 1)
	return not _p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _live() -> bool:
	return _state() == "Floor" and int(_e.state_machine.current_state.phase) == 1


func _down() -> bool:
	return _state() == "Charge" and int(_e.state_machine.current_state._phase) == 2


## Ground that is off his pillars and himself.
func _clear_spot() -> Vector3:
	for a in 16:
		var at: Vector3 = _boss.middle + Vector3(cos(a * TAU / 16.0), 0, sin(a * TAU / 16.0)) * 6.0
		var ok: bool = at.distance_to(_e.floor_point()) > 4.0
		for w in _boss.pillars():
			ok = ok and at.distance_to(w.global_position) > 2.6
		if ok:
			return at + Vector3.UP
	return _boss.middle + Vector3(6, 1, 0)


func _for_charge(crystal: bool) -> void:
	_clear()
	_place(Vector3(-6, 0, 0), Vector3(4.5, 0, 0))
	if crystal:
		_pillar.plant(_e.get_parent(), _boss.middle + Vector3(1.5, 0, 0), PI * 0.5, _e)
	_force("Charge")


func _behind() -> void:
	_put(_boss.middle + Vector3(4.5, 1.0, 0))


func _end() -> bool:
	print("opal_boss_test: %s" % ("all good" if _bad == 0 else "%d failed" % _bad))
	quit(1 if _bad else 0)
	return true
