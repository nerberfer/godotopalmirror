extends SceneTree
## Elder Burrower (burrower_boss.tscn, BurrowerBoss): its hide lets a quarter of a blow through, a counter strike lands
## in full and hauls it a notch out, a hit on you digs it back in, and the fourth notch beaches it: Exposed, every blow
## in full. Then the hunt: that many leaps, GAP apart, each dodged by a dash or a jump, and it is dug in for the next
## round. The Scythe is slid under when high and jumped when low, and hurts anyone standing in it; a slam sends the
## round's number of waves. It dies in either state.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/burrower_boss_test.gd
var _f := 0
var _fails := 0
var p = null
var e = null
var m = null
var boss = null


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _state() -> String:
	return String(e.state_machine.current_state.name)


func _node(n: String):
	return e.state_machine.get_node(n)


func _force(n: String) -> void:
	e.state_machine.transition_to(n)


func _hp() -> float:
	return e.health_component.health


func _reset(z := -3.0) -> void:
	p.global_position = Vector3(0, 101, z)
	p.velocity = Vector3.ZERO
	p._set_low(false)
	p._dash_ago = 99.0
	p.health_component.health = 1.0e6
	p.health_component.clear_invuln()
	m.cancel()
	m._last_move = ""
	m._counter_kind = ""
	e.global_position = Vector3(0, 100, 0)
	e.attack_timer = 1.0e6
	boss._hp_was = -1.0


## A blow, a counter strike or not. Returns the damage it did.
func _hit(dmg: float, counter := false) -> float:
	var was := _hp()
	var a = load("res://scripts/Components/attack.gd").new(dmg, p, 0.0)
	a.slashed = counter
	m._step_counter = counter
	e.health_component.clear_invuln()
	e.take_hit(a)
	m._step_counter = false
	return was - _hp()


func _spawn():
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	get_first_node_in_group("Dungeon").sandbox_spawn("burrower_boss", [])


func _found() -> void:
	e = get_first_node_in_group("Enemy")
	boss = e.get_node("Boss")
	e.health_component.MaxHealth = 1.0e5
	e.health_component.health = 1.0e5
	_reset()
	_force("EnemyChase")


func _hide_test() -> void:
	_check(e.boss and boss.rooted and boss.notch == 0, "it starts rooted")
	_check(is_equal_approx(_hit(100.0), 25.0), "its hide lets a quarter of a blow through")
	_check(is_equal_approx(_hit(100.0, true), 100.0), "a counter strike lands in full")
	boss._process(0.01)
	_check(boss.notch == 1 and _state() == "Hauled", "and hauls it a notch out (%s)" % _state())
	_hit(1.0, true)
	boss._process(0.01)
	_check(boss.notch == 1, "the other passes of the same strike don't count again")
	boss._process(0.6)
	_hit(1.0, true)
	boss._process(0.01)
	_check(boss.notch == 2 and e.boss_marks == [1.0, 1.0, 0.0, 0.0], "the next counter does, and the bar shows it")
	p.health_component.health -= 10.0
	boss._process(0.01)
	_check(boss.notch == 1, "a hit on you digs it back in a notch")
	p.health_component.health -= 10.0
	boss._process(0.01)
	_check(boss.notch == 1, "one notch an attack")
	# mid wind-up a counter counts, but doesn't stop the attack
	_force("Scythe")
	boss._process(0.6)
	_hit(1.0, true)
	boss._process(0.01)
	_check(boss.notch == 2 and _state() == "Scythe", "a counter during a wind-up doesn't stop the attack")
	_force("EnemyChase")


## One scythe at a player standing `z` in front, who makes `move` shortly before each swing arrives. Returns the
## damage taken and the counters earned.
func _scythe(kind: String, move: String, z := -3.0) -> Array:
	_reset(z)
	var ab = _node("Scythe")
	ab.set_kinds([kind])
	_force("Scythe")
	var counters := 0
	var down := 0.0
	var dt := 1.0 / 60.0
	var hurt := 0.0
	var blows := []
	var at := 0.0
	for i in 400:
		at += dt
		if e.state_machine.current_state != ab:
			break
		if m._last_move != "":
			m._last_move_ago += dt
		if down <= 0.0 and ab.pending() and e.strike_in < 0.12:
			down = 0.4
			var mv: String = move
			if move == "right":
				mv = "slide" if ab._passes[ab._judged] == "high" else "jump"
			if mv == "slide":
				p._set_low(true)
			elif mv == "jump":
				p.global_position.y = 101.8
			elif mv == "back":
				mv = "dash"
			if mv != "":
				m.movement(mv)
			if move == "back":
				p.global_position.z = -6.2
		down -= dt
		if down <= 0.0 and move != "back":
			p._set_low(false)
			p.global_position.y = 101.0
		var judged: int = ab._judged
		var hp: float = p.health_component.health
		ab.process(dt)
		if ab._judged > judged:
			blows.append(snappedf(at, 0.01))
		if p.health_component.health < hp:
			hurt += hp - p.health_component.health
			p.health_component.clear_invuln()
		if m._counter_kind != "":
			counters += 1
			m._counter_kind = ""
	return [hurt, counters, blows]


func _scythe_test() -> void:
	var r := _scythe("high", "")
	_check(r[0] > 0.0, "standing in a high scythe hurts (blow at %s)" % str(r[2]))
	r = _scythe("high", "slide")
	_check(r[0] == 0.0 and r[1] == 1, "a slide goes under it and counters")
	r = _scythe("high", "jump")
	_check(r[0] > 0.0, "a jump doesn't clear it")
	r = _scythe("low", "")
	_check(r[0] > 0.0, "standing in a low scythe hurts")
	r = _scythe("low", "slide")
	_check(r[0] > 0.0, "a slide doesn't clear it")
	r = _scythe("low", "jump")
	_check(r[0] == 0.0 and r[1] == 1, "a jump does and counters")
	r = _scythe("both", "right")
	_check(r[0] == 0.0 and r[2].size() == 2, "slide, then jump, clears both (blows at %s)" % str(r[2]))
	r = _scythe("high", "back", -4.6)
	_check(r[0] == 0.0 and r[1] == 1, "a late dash out of reach counters")
	r = _scythe("high", "", -6.4)
	_check(r[0] == 0.0 and r[1] == 0, "out of its reach nothing happens")


func _wave_test() -> void:
	for n in [1, 2, 3]:
		_reset(-7.0)
		var ab = _node("SandWave")
		ab.waves = n
		_force("SandWave")
		var sent := 0
		for i in 400:
			if e.state_machine.current_state != ab:
				break
			ab.process(1.0 / 60.0)
			sent = maxi(sent, ab._sent)
		_check(sent == n and _state() == "EnemyChase", "a slam of %d sends %d" % [n, sent])
	for c in e.get_parent().get_children():
		if c.get_script() and String(c.get_script().resource_path).ends_with("sand_wave.gd"):
			c.queue_free()


var _leaps := []
var _hunt := ""
var _pt := 0.0
var _pursued := -1


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.start_sandbox()
	if _f == 50:
		p = get_first_node_in_group("Player")
		m = p.melee
		game.god = false
		p.set_physics_process(false)
		p.health_component.MaxHealth = 1.0e6
		_spawn()
		var ground := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(60, 1, 60)
		col.shape = box
		ground.add_child(col)
		root.add_child(ground)
		ground.global_position = Vector3(0, 99.5, 0)
	if _f == 60:
		_found()
	if _f == 63:
		_hide_test()
		_scythe_test()
		_wave_test()
	if _f == 66:
		_reset()
		_force("EnemyChase")
		boss.notch = 3
		boss._process(1.0)
		_hit(1.0, true)
	if _f == 70:
		_check(_state() == "Beach" and not boss.rooted, "the fourth notch drags it out")
	if _f == 66 + 60:
		_check(e.exposed() and boss.open, "it lies Exposed")
		_check(is_equal_approx(_hit(100.0), 130.0), "every blow lands in full")
		_check(e.body_radius > 1.5, "the heap is what is hit")
	if _f == 66 + int(60 * (1.3 + 6.0 + 0.3)):
		_check(not e.exposed() and not boss.open, "it rights itself")
	if _f > 500 and _hunt == "" and _state() == "Hunt":
		_hunt = "on"
		print("  hunt begins at %.2f s after the haul" % ((_f - 66) / 60.0))
	if _hunt == "on":
		_pt += delta
		var ab = _node("Hunt")
		# first leap: stand still. second: dash off. third: jump
		if _state() == "Hunt":
			var due: float = ab._t
			if not ab._done and due < 0.1 and due > 0.0 and _leaps.size() == ab._n:
				_leaps.append({"t": _pt + due, "n": ab._n + 1})
				p.health_component.clear_invuln()
				m._counter_kind = ""
				_leaps.back().hp = p.health_component.health
				if ab._n == 1:
					m.movement("dash")
					p.global_position += Vector3(2.6, 0, 0)
				elif ab._n == 2:
					p.global_position.y = 102.2
					m.movement("jump")
			if not _leaps.is_empty() and ab._n == _leaps.size() and not _leaps.back().has("hurt"):
				_leaps.back().hurt = _leaps.back().hp - p.health_component.health
				_leaps.back().counter = m._counter_kind
				p.global_position.y = 101.0
				p.velocity = Vector3.ZERO
				if ab._n == 1:
					_check(_hit(100.0) > 20.0, "its body can be struck as it goes by")
		else:
			_hunt = "over"
			print("  ", _leaps)
			_check(_leaps.size() == 3, "three leaps in the first hunt (%d)" % _leaps.size())
			if _leaps.size() == 3:
				_check(absf(_leaps[1].t - _leaps[0].t - 1.25) < 0.1 and absf(_leaps[2].t - _leaps[1].t - 1.25) < 0.1, "on a steady beat")
				_check(_leaps[0].hurt > 0.0, "standing on the swell hurts")
				_check(_leaps[1].hurt == 0.0 and _leaps[1].counter == "dash", "a dash off it counters")
				_check(_leaps[2].hurt == 0.0 and _leaps[2].counter == "jump", "a jump over the eruption counters")
			_check(boss.rooted and boss.notch == 0 and boss.round_n == 1, "then it is dug in anew, a round on")
			_check(_node("SandWave").waves == 2 and _node("Hunt").leaps == 4, "and the round is longer")
			_check(e.collision_layer == 4 and e.collision_mask == 7 and not e.unstoppable and e.damage_taken_mult == 1.0 and e.body_radius < 1.0, "its body is back")
			_force("Beach")
			_f = 2000
	if _f == 2060:
		_hit(1.0e7)
	if _f == 2064:
		_check(not is_instance_valid(e) or e.is_dead, "it dies beached")
		_spawn()
	if _f == 2075:
		_found()
		_hit(1.0e7, true)
	if _f == 2080:
		_check(not is_instance_valid(e) or e.is_dead, "and to a counter while rooted")
	if _f == 2085:
		_spawn()
	if _f == 2095:
		_found()
		boss.notch = 2
		e.attack_timer = 0.0
		p.global_position = Vector3(0, 101, -15)             # out of reach of everything it has
		p.velocity = Vector3.ZERO
		e.run_speed = 0.0
	if _f > 2095 and _f < 2700:
		if _state() == "Hunt" and _pursued < 0:
			_pursued = _f
			_check(_f - 2095 >= 145, "keep out of its reach and it comes after you (%.1f s)" % ((_f - 2095) / 60.0))
			p.global_position = Vector3(0, 101, -4)
		elif _pursued > 0 and _state() != "Hunt":
			_check(_node("Hunt")._n == 1 and boss.rooted and boss.notch == 1 and boss.round_n == 0, "one leap, and it is as far out as before, less the hit you took (%d)" % boss.notch)
			_f = 2700
	if _f == 2690:
		_check(false, "it came after you")
	if _f >= 2700 or (_f < 2000 and _f > 1700):
		if _f < 2000:
			_check(false, "the hunt finished (%s)" % _state())
		print("BURROWER BOSS %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	return false
