extends SceneTree
## Gulping Mossback (toad_boss.tscn, ToadBoss): plain hits do full damage at any time. Lash: slid under, not stood or jumped; it can whip
## back. Claw: jumped. Leaping bite: walking aside doesn't clear it, a dash does. Gulp: hops back, stares, grabs you through a
## dash without hurting you, yanks you in and is Exposed, with the same time to click whatever the weapon; three hits
## stun it, fewer and it spits you out, a swing before that gets you bitten there and then, none gets you chewed and spat out; a perfect block counts as the hit; below half health it comes twice. A pillar takes the
## tongue. The runs before a gulp grow. It dies in the middle of a gulp and lets you go.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/toad_boss_test.gd
var _f := 0
var _fails := 0
var p = null
var e = null
var m = null
var boss = null
const DT := 1.0 / 60.0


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
	p.get_node("Head").global_rotation.y = PI        # facing it
	p._set_low(false)
	p._dash_ago = 99.0
	p.health_component.health = 1.0e6
	p.health_component.clear_invuln()
	m.cancel()
	m._last_move = ""
	m.deaf = 0.0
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


func _spawn() -> void:
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	get_first_node_in_group("Dungeon").sandbox_spawn("toad_boss", [])


func _found() -> void:
	e = get_first_node_in_group("Enemy")
	boss = e.get_node("Boss")
	e.health_component.MaxHealth = 1.0e5
	e.health_component.health = 1.0e5
	_reset()
	_force("EnemyChase")


## One attack stepped by hand at a player who makes `move` just before each blow. Returns [damage taken, dodges counted].
func _attack(n: String, move: String, z := -4.0) -> Array:
	_reset(z)
	var ab = _node(n)
	_force(n)
	var hurt := 0.0
	var dodges := 0
	var down := 0.0
	for i in 400:
		if e.state_machine.current_state != ab:
			break
		if m._last_move != "":
			m._last_move_ago += DT
		if move == "walk":
			p.global_position.x += 6.2 * DT * float(e.strike_in < 0.8)
		elif down <= 0.0 and e.strike_in < 0.14 and move != "":
			down = 0.5
			m.movement(move)
			if move == "slide":
				p._set_low(true)
			elif move == "jump":
				p.global_position.y = 101.9
			elif move == "dash":
				p.global_position.x += 2.6
		down -= DT
		if down <= 0.0:
			p._set_low(false)
			p.global_position.y = 101.0
		var hp: float = p.health_component.health
		ab.process(DT)
		ab.physics_process(DT)
		if n == "Lunge":
			e._physics_process(DT)
		if p.health_component.health < hp:
			hurt += hp - p.health_component.health
			p.health_component.clear_invuln()
		if m._counter_kind != "" and m._counter_kind != "carry":
			dodges += 1
			m._counter_kind = ""
	p._set_low(false)
	return [hurt, dodges]


func _attacks_test() -> void:
	_check(e.boss and is_equal_approx(_hit(100.0), 100.0), "a plain blow does its full damage")
	var ab = _node("Lash")
	ab.again = false
	var r := _attack("Lash", "")
	_check(r[0] > 0.0, "standing in the lash hurts")
	r = _attack("Lash", "slide")
	_check(r[0] == 0.0 and r[1] == 1, "sliding under it counts as a dodge %s" % str(r))
	r = _attack("Lash", "dash")
	_check(r[0] > 0.0, "a dash doesn't clear it")
	r = _attack("Lash", "slide", -12.0)
	_check(r[0] == 0.0, "nor does distance matter: slid under at 12 m")
	r = _attack("Lash", "", -12.0)
	_check(r[0] > 0.0, "it reaches 12 m")
	ab.again = true
	r = _attack("Lash", "slide")
	_check(r[0] == 0.0 and r[1] == 2, "whipping back, it is slid under twice %s" % str(r))
	ab.again = false
	r = _attack("Claw", "")
	_check(r[0] > 0.0, "standing in the claw hurts")
	r = _attack("Claw", "jump", -3.0)
	_check(r[0] == 0.0 and r[1] == 1, "a jump clears it and counts %s" % str(r))
	r = _attack("Claw", "slide", -3.0)
	_check(r[0] > 0.0, "a slide doesn't")
	r = _attack("Lunge", "", -7.0)
	_check(r[0] > 0.0, "standing in the leaping bite's path hurts")
	r = _attack("Lunge", "walk", -7.0)
	_check(r[0] > 0.0, "walking aside doesn't get you out of it")
	r = _attack("Lunge", "", -14.0)
	_check(r[0] > 0.0, "it reaches 14 m")
	r = _attack("Lunge", "dash", -7.0)
	_check(r[0] == 0.0 and r[1] == 1, "a dash out of it counts %s" % str(r))
	_check(e.distance_to_player() < 7.0, "it lands near you, not across the pit (%.1f m)" % e.distance_to_player())
	_check(not p.get_collision_exceptions().has(e), "and you can bump into it again")


## A gulp stepped by hand. `when`: s after the pull (Exposed) that the blow lands (99: never). `early`: click while it still holds you.
## `block`: raise the shield just before the jaws shut. Returns what happened.
func _gulp(when: float, twice := false, block := false, z := -5.0, streak := 0, early := false, fighting := false, mash := false, close := false, pries := 2) -> Dictionary:
	_reset(z)
	m.streak = streak
	var ab = _node("Gulp")
	ab.twice = twice
	_force("Gulp")
	var out := {"hurt": 0.0, "reels": 0, "speeds": [], "full": -1.0, "bite": -1.0, "won": null, "missed": null, "caught_hurt": 0.0, "blown": false, "yanked": true, "shut": false, "wedges": 0, "far": 0.0, "held": 0.0, "coils": [], "lean": 0.0}
	var done := func(won: bool, missed: bool) -> void:
		out.won = won
		out.missed = missed
	ab.over.connect(done, CONNECT_ONE_SHOT)
	var t := 0.0
	var full := -1.0
	var was = null
	var hit := false
	var pried := 0.0
	for i in 2400:
		if e.state_machine.current_state != ab:
			break
		if m._last_move != "":
			m._last_move_ago += DT
		if ab.phase == ab.Phase.HOP:
			e.global_position += e._move_dir * e._move_speed * DT      # (all of this runs in one frame: its velocity is never set)
		if ab.phase == ab.Phase.STARE:
			if was != ab.phase:
				out.far = e.distance_to_player()
			out.held = ab._t
			if early and ab._t > ab._wait - 0.1 and m.phase == "":
				m.press()
			if close:
				p.global_position += e.direction_to_player() * -6.2 * DT
		if fighting and ab.phase in [ab.Phase.HOP, ab.Phase.STARE]:      # a slow swing begun before it leapt, still falling
			m.phase = "active"
		if is_instance_valid(ab._coils) and not out.coils.has(ab._coils.left):
			out.coils.append(ab._coils.left)
		if ab.phase == ab.Phase.PRY:
			out.lean = maxf(out.lean, ab._strain_at_it(DT).length())
			if was != ab.phase or ab._t < DT * 1.5:
				pried = 0.0
			pried += DT
			if when < 90.0 or block:
				if out.wedges < pries and pried > 0.4:
					out.wedges += 1
					pried = 0.0
					_hit(10.0)
			p.global_position += p._reel_v * DT
		if ab.phase == ab.Phase.DART and was != ab.phase:
			m.movement("dash")
			p.health_component.grant_dash_invuln(0.4)
		if ab.phase == ab.Phase.REEL:
			if was != ab.phase:
				out.reels += 1
				t = 0.0
				full = -1.0
				hit = false
				out.wedges = 0
				out.caught_hurt = out.hurt
				out.yanked = out.yanked and p._reel_t > 0.0
				if fighting or early:
					m.phase = "wind" if early else ""
			t += DT
			if full < 0.0 and e.exposed():
				full = t
				out.full = t
			var go: bool = (full >= 0.0 and t >= full + when) if when >= 0.0 else false
			if go and not hit and when < 90.0:
				hit = true
				_hit(10.0)
			if ab._t > 0.05 and p._reel_v.length() > 0.0:
				var v: float = snappedf(p._reel_v.length(), 0.01)
				if not out.speeds.has(v):
					out.speeds.append(v)
			p.global_position += p._reel_v * DT
		if ab.phase == ab.Phase.CHOMP and out.bite < 0.0:
			out.bite = t
			out.shut = not e.exposed()
			if block:
				p.blocking = true
				p._block_t = 0.0
		was = ab.phase
		var hp: float = p.health_component.health
		m.deaf = maxf(m.deaf - DT, 0.0)
		if mash and ab.phase != ab.Phase.HOP:
			m.press()
		ab.process(DT)
		ab.physics_process(DT)
		if p.health_component.health < hp:
			out.hurt += hp - p.health_component.health
		out.blown = out.blown or p._blown_t > 0.0
		if ab.phase == ab.Phase.GAGGED:
			out.open = e.exposed()
	p.blocking = false
	p._blown_t = 0.0
	if ab.over.is_connected(done):
		ab.over.disconnect(done)
	out.fresh = m.fresh_hit_in()
	out.loose = ab._coils == null
	return out


func _gulp_test(game) -> void:
	p.health_component.MaxHealth = 1.0e6
	var DB = load("res://scripts/Items/item_db.gd")
	for w: String in ["sickle", "maul", "hatchet", "spear"]:
		game.equipped["head"] = DB.make_item("head", w, 1, 1)
		game.recalc()
		p.health_component.MaxHealth = 1.0e6
		var r := _gulp(99.0)
		_check(r.yanked and r.caught_hurt == 0.0, "%s: it grabs you through a dash, and that doesn't hurt" % w)
		_check(r.speeds.size() < 20, "%s: up to speed at once, then one speed all the way (%.1f m/s)" % [w, r.speeds.max()])
		var spare: float = r.bite - r.full - r.fresh
		_check(r.far > 6.5 and r.far < 8.5, "%s: it hops back to %.1f m, and stares for %.1f s" % [w, r.far, r.held])
		_check(r.full >= 0.15 and r.full < 0.25 and spare > 0.36 and spare < 0.5 and r.shut, "%s: Exposed %.2f s after the grab, then %.2f s to click in (a swing lands after %.2f)" % [w, r.full, spare, r.fresh])
		_check(r.hurt > 0.0 and r.blown and r.won == false, "%s: do nothing and it chews you and spits you out" % w)
	game.equipped["head"] = DB.make_item("head", "sickle", 1, 1)
	game.recalc()
	p.health_component.MaxHealth = 1.0e6
	var r := _gulp(0.3)
	_check(r.hurt == 0.0 and r.won == true and r.get("open", false), "three hits: jaws torn open, and it lies Exposed")
	_check(r.coils == [3, 2, 1] and r.loose, "a coil of tongue round you for every hit still to go, one gone with each, none left after %s" % str(r.coils))
	_check(r.lean == 0.0, "stand still in its jaws and nothing drags you about")
	Input.action_press("back")
	r = _gulp(0.3)
	Input.action_release("back")
	_check(r.lean > 0.1 and r.lean < 0.5 and r.won == true and r.hurt == 0.0, "try to walk out: you drag yourself %.2f m, no further, and can still win it" % r.lean)
	r = _gulp(0.3, false, false, -5.0, 0, false, false, false, false, 1)
	_check(r.hurt == 0.0 and r.won == false and r.blown and r.missed == false, "two and then none: it spits you out, unhurt and not stunned")
	_check(r.coils == [3, 2, 1] and r.loose, "...and lets go of you %s" % str(r.coils))
	r = _gulp(99.0, false, false, -5.0, 0, true)
	_check(r.hurt > 0.0 and r.won == false and r.full < 0.0, "a swing at the stare: it pulls you straight in, never Exposed, and bites")
	_check(r.loose, "...with no coil left round you after the bite")
	r = _gulp(0.3, false, false, -5.0, 0, false, true)
	_check(r.won and r.hurt == 0.0, "a swing already falling as it grabs you isn't too early")
	var runs := []
	for k in 8:
		r = _gulp(0.3)
		runs.append(snappedf(r.held, 0.01))
	_check(runs.max() - runs.min() > 0.3 and runs.max() < 1.3, "no two stares alike: %s s" % str(runs))
	r = _gulp(0.3, false, false, -5.0, 0, false, false, false, true)
	_check(r.won and r.held < 0.7, "walk up to it and it strikes at once (%.2f s)" % r.held)
	r = _gulp(99.0, false, false, -5.0, 9)
	_check(r.hurt > 0.0 and m.streak == 0 and not m.armed, "bitten: a combo of 9 is over (%d)" % m.streak)
	r = _gulp(99.0, false, false, -5.0, 9, true)
	_check(r.hurt > 0.0 and m.streak == 0, "...bitten for a swing too early as well (%d)" % m.streak)
	# grabbed right after the last strike of a loop: the hit in time goes on with that combo, it doesn't start a new one
	_reset(-3.0)
	m.streak = 5
	m._string_hits = 5
	m.step_i = m._chain().size() - 1
	m._step = m._chain()[m.step_i]
	m.phase = "hold"
	m.carry_counter()
	m.press()
	_check(m.streak > 5 and m._string_hits == 5, "grabbed after a loop's last strike: your swing still carries it on (%d links, %d hits before it lands)" % [m.streak, m._string_hits])
	m.cancel()
	r = _gulp(99.0, false, true, -5.0, 9)
	_check(r.won == true and m.streak == 9 and m.armed, "a perfect block keeps it (%d)" % m.streak)
	r = _gulp(99.0, false, false, -5.0, 9, false, false, true)
	_check(r.hurt > 0.0 and m.streak == 0, "...mashing all the way through too (%d)" % m.streak)
	r = _gulp(0.3, true)
	_check(r.reels == 2 and r.hurt == 0.0 and r.won == true, "twice: it grabs you again, and both hit wins (%d)" % r.reels)
	r = _gulp(99.0, false, true)
	_check(r.hurt == 0.0 and r.won == true, "a perfect block holds the jaws open and wins it too")
	r = _gulp(99.0, false, true, -5.0, 3)
	_check(r.hurt == 0.0 and r.won == true, "...with a combo carried into it as well")
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 6, 0.5)
	col.shape = box
	wall.add_child(col)
	root.add_child(wall)
	wall.global_position = Vector3(0, 102, -3.4)
	_wall = wall


var _wall = null
func _wall_test() -> void:
	var r := _gulp(99.0)
	_check(r.reels == 0 and r.missed == true and boss.next == "Gulp", "a pillar takes the tongue, and it means to try again (%s)" % boss.next)
	_wall.queue_free()


func _rounds_test() -> void:
	_reset()
	_force("EnemyChase")
	boss.won = 0
	boss.low = false
	var runs := []
	for g in 5:
		boss._on_gulp_over(true, false)
		var n := 0
		while boss.next != "Gulp" and n < 20:
			var was: String = boss.next
			_force(was)
			boss._process(DT)
			_force("EnemyChase")
			boss._process(DT)
			if boss.next == was:
				_check(false, "%s twice running" % was)
			n += 1
		runs.append(n)
	_check(runs == [3, 3, 4, 4, 4], "the runs grow with each gulp you win %s" % str(runs))
	boss._on_gulp_over(false, false)
	_check(boss.won == 5, "one you lose doesn't lengthen them")
	e.health_component.health = 4.0e4
	boss._process(DT)
	boss._on_gulp_over(true, false)
	_check(boss.low and boss.left == 5, "below half health they are longer (%d)" % boss.left)
	boss.left = 0
	boss._choose()
	_check(_node("Gulp").twice, "and the gulp comes twice")


func _physics_process(_delta: float) -> bool:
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
		_spawn()
		var ground := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(80, 1, 80)
		col.shape = box
		ground.add_child(col)
		root.add_child(ground)
		ground.global_position = Vector3(0, 99.5, 0)
	if _f == 60:
		_found()
	if _f == 63:
		p.health_component.MaxHealth = 1.0e6
		_attacks_test()
	if _f == 66:
		_gulp_test(game)
	if _f == 70:
		_wall_test()
	if _f == 74:
		_rounds_test()
		_reset(-5.0)
		_force("Gulp")
	if _f > 74 and _f < 400 and _state() == "Gulp" and _node("Gulp").phase == 3:
		_hit(1.0e7)
		_f = 400
	if _f == 405:
		_check((not is_instance_valid(e) or e.is_dead) and p._reel_t <= 0.0, "killed in the middle of a gulp, it lets you go")
		print("TOAD BOSS %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(0 if _fails == 0 else 1)
		return true
	return false
