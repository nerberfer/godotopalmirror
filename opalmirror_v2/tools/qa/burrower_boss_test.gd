extends SceneTree
## Elder Burrower (burrower_boss.tscn, BurrowerBoss): every blow does its full damage. The hunt: that many leaps, GAP
## apart, each got off by a dash only, which costs no stamina, a pit of quicksand left by each but the last; a pit holds you and the
## Burrower comes for you with time to get away. After the last leap it lies on its back, Exposed, whether or not that one hit you;
## the Scythe is slid under when high and jumped when low, and hurts anyone standing in it; each dodge and the counter after it mark it for a second on its back, and a hit on you takes none away; a slam sends
## the round's number of waves. Keep out of its reach and it comes after you. It dies in either state.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/burrower_boss_test.gd
var _f := 0
var _fails := 0
var p = null
var e = null
var m = null
var boss = null


func _dash_test() -> void:
	p.stamina = 1.0
	_hunt(["dash", "dash", "dash", "dash", "dash"])
	_check(p.stamina >= 1.0, "dashes that dodge give their stamina back (%.1f)" % p.stamina)
	_force("EnemyChase")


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


func _damage_test() -> void:
	_check(e.boss and boss.round_n == 0, "it starts above ground, round one")
	_check(is_equal_approx(_hit(100.0), 100.0), "a plain blow does its full damage")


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


## A timed dodge of something that lands now.
func _dodge() -> void:
	m.movement("dash")
	m.try_dodge(["dash"])


func _notch_test() -> void:
	_reset()
	_force("EnemyChase")
	boss._process(0.02)
	boss.next_round()
	_check(is_equal_approx(boss.lie_time(), 0.0), "with no dodges it wouldn't lie there at all")
	_dodge()
	_dodge()
	_check(boss.notch == 2 and is_equal_approx(boss.lie_time(), 2.0) and _state() == "EnemyChase", "a dodge marks it and doesn't stagger it (%d)" % boss.notch)
	p.health_component.health -= 20.0
	boss._process(1.1)
	_check(boss.notch == 2, "a hit on you takes no mark away")
	for i in 3:
		e.beat_hold(0.1, 1.0, true)                      # what a counter's hit calls, once a pass
	_check(boss.notch == 3, "the counter after them marks it once more, however many passes it has (%d)" % boss.notch)
	_check(not m.try_dodge(["dash"]) and boss.notch == 3, "a move that dodges nothing doesn't")
	for i in 10:
		_dodge()
	_check(boss.notch == 10 and is_equal_approx(boss.lie_time(), 10.0), "ten at most: 10 s")
	_check(is_equal_approx(_hit(100.0), 100.0), "plain blows do their full damage")
	boss.next_round()
	_check(boss.notch == 0 and boss.round_n == 0, "the marks start again")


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


## A whole hunt, stepped by hand: `moves` is the answer to each leap ("" stands still). `mire`: walk into the first
## leap's pit instead of answering the second. Returns what each leap did and where it ended.
func _hunt(moves: Array, chase := false, mire := false, dash_at := 0.1) -> Dictionary:
	_reset(-4.0)
	for c in _pits():
		c.free()
	var ab = _node("Hunt")
	if chase:
		ab.chase(false)
	_force("Hunt")
	var dt := 1.0 / 60.0
	var out := {"hurt": [], "counter": [], "at": [], "pits": 0, "held": -1.0, "bite": -1.0, "early": false}
	var t := 0.0
	var answered := -1
	for i in 1500:
		t += dt
		if e.state_machine.current_state != ab:
			break
		var n: int = ab._n
		if m._last_move != "":
			m._last_move_ago += dt
		if ab._sink <= 0.0 and not ab._done and ab._t < (dash_at if n < moves.size() and moves[n] == "dash" else 0.1) and answered < n:
			answered = n
			p.health_component.clear_invuln()
			m._counter_kind = ""
			var mv: String = moves[n]
			if mv != "":
				if mv == "dash":                       # (as a real one: it costs a bar, once dodged it pays)
					p.stamina -= 1.0
					p._dash_paid = 1.0
					p._dodged = false
				m.movement(mv)
			if mv == "dash":
				p.global_position += Vector3(2.6, 0, 0)
			elif mv == "jump":
				p.global_position.y = 102.2
		var hp: float = p.health_component.health
		ab.process(dt)
		if ab._n > n:
			out.hurt.append(hp - p.health_component.health > 0.0)
			out.counter.append(m._counter_kind)
			out.at.append(t)
			p.global_position.y = 101.0
			p.velocity = Vector3.ZERO
			if moves[n] != "dash" and not mire:
				p.global_position += Vector3(2.6, 0, 0)        # (out of the pit it left before that forms)
			if out.held >= 0.0 and out.bite < 0.0:
				out.bite = t - out.held
		for q in _pits():
			if mire and ab._n == 1 and out.held < 0.0:
				p.global_position = q.global_position + Vector3.UP
				out.early = out.early or (p._mire_t > 0.0 and q._t < 1.0)
			p.move_and_slide()                             # (so it knows it is on the floor)
			q._physics_process(dt)
			if p._mire_t > 0.0 and out.held < 0.0:
				out.held = t
				out.hold_time = p._mire_t
				_check(is_equal_approx(ab._t, ab.CAUGHT_BITE), "and the Burrower comes for you, %.1f s later" % ab._t)
		out.pits = maxi(out.pits, _pits().filter(func(q) -> bool: return not q._closing).size())
	out.end = _state()
	return out


func _pits() -> Array:
	return e.get_parent().get_children().filter(func(c) -> bool:
		return c.get_script() != null and String(c.get_script().resource_path).ends_with("quicksand.gd") and not c.is_queued_for_deletion())


func _hunt_test() -> void:
	_node("Hunt").leaps = 5
	var r := _hunt(["", "dash", "jump", "slide", "dash"])
	_check(r.hurt == [true, false, true, true, false], "only a dash gets you off a leap, not standing, a jump or a slide (%s)" % str(r.hurt))
	_check(r.counter[1] == "dash" and r.counter[4] == "dash", "and it primes a counter")
	_check(absf(r.at[1] - r.at[0] - 1.25) < 0.05 and absf(r.at[2] - r.at[1] - 1.25) < 0.05, "on a steady beat")
	_check(r.pits == 4, "every leap but the last leaves a pit (%d)" % r.pits)
	_check(r.end == "Beach" and boss.clean, "after the last leap it goes over (%s)" % r.end)
	_force("EnemyChase")
	r = _hunt(["dash", "dash", "dash", "dash", ""])
	_check(r.hurt[4] and r.end == "Beach" and not boss.clean, "and when it hits you too, but the next round is no longer")
	_force("EnemyChase")
	boss.next_round()
	_force("EnemyChase")
	r = _hunt(["", "", "", "", ""])
	_check(r.end == "EnemyChase", "dodge nothing and it doesn't fall (%s)" % r.end)
	r = _hunt(["dash", "dash", "dash", "dash", "dash"], false, false, 0.7)
	_check(r.hurt.size() >= 4 and not r.hurt.has(true) and r.counter[1] == "", "a dash as the rumble starts gets you off it, without a counter (%s)" % str(r.hurt))
	_force("EnemyChase")
	r = _hunt(["dash", "dash", "dash", "dash", "dash"], false, false, 0.9)
	_check(r.hurt.size() >= 4 and not r.hurt.has(false), "one before the rumble is followed (%s)" % str(r.hurt))
	_force("EnemyChase")
	r = _hunt(["dash"], true)
	_check(r.at.size() == 1 and r.pits == 0 and r.end == "EnemyChase", "when it only comes after you: one leap, no opening")
	r = _hunt(["dash", "dash", "dash", "dash", "dash"], false, true)
	_check(r.held > 0.0 and not r.early and r.hold_time > 1.2, "a pit that has formed holds you")
	_check(absf(r.bite - 1.2) < 0.05 and r.hurt[1], "and the next eruption hits, dash or no dash (%.2f s)" % r.bite)
	_check(p._mire_t == 0.0 and r.pits == 1 and not r.hurt[2], "it throws you clear, leaves no pit under you, and the one after can be dodged")


var _pursued := -1
var _back := 0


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
		_damage_test()
		_scythe_test()
		_notch_test()
		_wave_test()
	if _f == 66:
		_hunt_test()
		_dash_test()
		_reset()
		boss.clean = false
		boss.next_round()
		boss.clean = true
		for i in 4:
			_dodge()
		_force("Beach")
		e.beat_hold(0.1, 1.0, true)                      # the last leap's counter, as it goes over
		_check(boss.notch == 5, "a counter as it goes over still counts")
	if _f == 66 + int(60 * (0.75 + 2.5)):
		_check(e.boss_marks[1] == 1.0 and e.boss_marks[2] > 0.3 and e.boss_marks[2] < 0.7 and e.boss_marks[3] == 0.0, "halfway its marks have run down to two and a half (%s)" % str(e.boss_marks))
	if _f == 66 + int(60 * (0.75 + 5.0 - 0.2)):
		_check(e.exposed(), "Exposed until the last mark is gone")
	if _f == 66 + 60:
		_check(e.exposed(), "on its back it is Exposed")
		_check(is_equal_approx(_hit(100.0), 130.0), "and takes 1.3 times the damage")
		_check(e.body_radius > 1.5, "the heap is what is hit")
	if _f == 66 + int(60 * (0.75 + 5.0 + 0.1)):
		_check(not e.exposed(), "it rights itself")
	if _f > 500 and _f < 2000 and _state() == "Hunt" and _back == 0:
		_back = _f
		_check(boss.round_n == 1 and _node("SandWave").waves == 2 and _node("Hunt").leaps == 5, "a round on, and longer")
	if _back > 0 and _f < 2000 and _state() == "EnemyChase":
		_check(_node("Hunt")._n == 1, "it comes back up with one leap")
		_check(e.collision_layer == 4 and e.collision_mask == 7 and not e.unstoppable and e.damage_taken_mult == 1.0 and e.body_radius < 1.0, "its body is as it was")
		_force("Beach")
		_f = 2000
	if _f == 2060:
		_hit(1.0e7)
	if _f == 2064:
		_check(not is_instance_valid(e) or e.is_dead, "it dies beached")
		_spawn()
	if _f == 2075:
		_found()
		_hit(1.0e7)
	if _f == 2080:
		_check(not is_instance_valid(e) or e.is_dead, "and above ground")
	if _f == 2085:
		_spawn()
	if _f == 2095:
		_found()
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
			_check(_node("Hunt")._n == 1 and boss.round_n == 0, "with one leap")
			_f = 2700
	if _f == 2690:
		_check(false, "it came after you")
	if _f >= 2700 or (_f < 2000 and _f > 1700):
		if _f < 2000:
			_check(false, "it came back up (%s)" % _state())
		print("BURROWER BOSS %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	return false
