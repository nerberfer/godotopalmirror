extends SceneTree
## The Thorn Hydra (HydraBoss, AbHydra, AbBloom, AbThicket), dodged with real key presses by hydra_bot.gd: the right move gets by each blow unhurt and
## leaves its head stuck; doing nothing is hit by each, and that head isn't stuck; a jump doesn't clear the wall; a hit on a head counts in full on
## the boss and on the head; a cut head's blow is gone; all three cut opens it, Exposed, and they grow back with the next stage; nearly dead it raises
## its hedge, and the bot rides the taut neck over it to the open heart; a staff bolt meets a head; it dies.
## godot --headless --path . --fixed-fps 60 -s tools/qa/hydra_boss_test.gd
var _f := 0
var _p = null
var _e = null
var _boss = null
var _bot = null
var _heads = null
var _step := 0
var _t := 0.0
var _fails := 0
var _kinds := ["L", "H", "B", "X"]
var _k := 0
var _hp := 0.0
var _rode := false
var _started := false
var _wait := 0
var _eye := 99.0                    # the nearest any neck's line came to the camera (the thickest is 0.25 m in radius)


func _ok(what: String, good: bool) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	_fails += int(not good)


func _next() -> void:
	_step += 1
	_t = 0.0
	_started = false


func _hit(h: int, dmg: float) -> void:
	_e.struck_at = _boss.necks.at[h] + _boss.necks.aim[h] * 0.45
	_e.take_hit(load("res://scripts/Components/attack.gd").new(dmg, _p, 0.0))
	_e.struck_at = Vector3.INF


## The Plough is stuck: struck on the neck behind the head.
func _vine() -> void:
	var on := -1
	for i in _e.parts.size():
		if _boss._part_head[i] == 0 and _boss._part_at[i] == 11:
			on = i
	_ok("the vine behind the head can be struck, further back it can't", on >= 0 and _boss._part_at.min() >= -1 and not _boss._part_at.has(9))
	if on < 0:
		return
	var was: float = _e.health_component.health
	_e.struck_at = _e.parts[on]
	_ok("a stuck neck is Exposed and lit red, the rest of it isn't", _e.exposed_here() and not _e.exposed() and _boss._gold[0].alpha() > 0.9
			and _boss._gold[1].alpha() == 0.0)
	_e.take_hit(load("res://scripts/Components/attack.gd").new(20.0, _p, 0.0))
	_e.struck_at = Vector3.INF
	_ok("a hit on the vine wears its head down, at Exposed damage", is_equal_approx(was - _e.health_component.health, 26.0)
			and is_equal_approx(_boss.hurt_by[0], 26.0) and _boss._cut_at[0] == 11)
	_boss.hurt_by[0] = 0.0
	var body: int = _boss._part_head.find(-1)
	was = _e.health_component.health
	_e.struck_at = _e.parts[body]
	var in_vain: bool = not _e.take_hit(load("res://scripts/Components/attack.gd").new(50.0, _p, 0.0))
	_e.apply_burn(50.0, 2.0)
	_e.struck_at = Vector3.INF
	_ok("the shut body takes no damage and no burn", in_vain and _e.health_component.health == was and not _e.status.burning())


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _phrase(list: Array) -> void:
	_heads.force = list
	_e.state_machine.transition_to("Heads")
	_hp = _p.health_component.health
	_started = true


func _physics_process(delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		seed(5)
		game.set_meta("ruin_seed", 7)
		game.sandbox_theme = 2
		game.start_sandbox()
	if _f == 20:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("hydra_boss")
	if _f < 90:
		return false
	if _f == 90:
		_p = get_first_node_in_group("Player")
		game.god = false
		_p.health_component.MaxHealth = 1.0e5
		_p.health_component.health = 1.0e5
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		_boss = _e.get_node("Boss")
		_heads = _e.state_machine.get_node("Heads")
		_bot = load("res://tools/qa/hydra_bot.gd").new(_p, _e)
		_bot.idle = true
		_ok("starts whole", _boss.heads_left() == 3 and _boss.stage == 0)
	_t += delta
	if _t > 40.0:
		_ok("step %d finished in time" % _step, false)
		return _done()
	if _step < 11:
		_bot.tick(delta)
	var cam: Camera3D = _p.get_viewport().get_camera_3d()
	if cam and is_instance_valid(_boss) and _step < 11:
		for h in 3:
			var pts: PackedVector3Array = _boss.necks.points(h)
			for k in pts.size() - 1:
				_eye = minf(_eye, cam.global_position.distance_to(Geometry3D.get_closest_point_to_segment(cam.global_position, pts[k], pts[k + 1])))
	match _step:
		0, 1:                                                # each blow alone: answered, then not
			if not _started:
				_bot.miss = float(_step)
				_phrase([[_kinds[_k], 0.0]])
			elif _heads.blows.is_empty() or _heads.blows[0].state == 3:
				var hurt: bool = _p.health_component.health < _hp - 1.0
				var stuck: Array = _boss.stuck_heads()
				var want: Array = {"L": [0], "H": [1], "B": [2], "X": [0, 1]}[_kinds[_k]]
				if _step == 0 and _k == 0 and _wait < 15:       # (its gold comes up)
					_wait += 1
					return false
				if _step == 0 and _k == 0:
					_vine()
				if _step == 0:
					_ok("%s answered: unhurt, and stuck" % _kinds[_k], not hurt and stuck == want)
				else:
					_ok("%s let through: hurt, and not stuck" % _kinds[_k], hurt and stuck.is_empty())
				_k += 1
				_started = false
				_e.state_machine.transition_to("EnemyChase")
				_e.attack_timer = 99.0
				if _k == 4:
					_k = 0
					_bot.miss = 0.0
					_next()
		2:                                                   # jumping the wall
			if not _started:
				_bot.miss = 1.0
				_phrase([["X", 0.0]])
			elif not _heads.blows.is_empty():
				var b = _heads.blows[0]
				if b.state < 3 and b.eta < 0.42 and _p.is_on_floor() and not b.judged:
					_bot.press("jump", 0.3)
				if b.state == 3:
					_ok("a jump doesn't clear the wall", _p.health_component.health < _hp - 1.0)
					_e.state_machine.transition_to("EnemyChase")
					_e.attack_timer = 99.0
					_next()
		3:
			if _t < 1.5:
				return false
			var was: float = _e.health_component.health
			_hit(1, 40.0)
			_ok("a hit on a head counts in full on the boss and wears the head", is_equal_approx(was - _e.health_component.health, 40.0)
					and is_equal_approx(_boss.hurt_by[1], 40.0) and _boss.hurt_by[0] == 0.0)
			_hit(1, 400.0)
			_next()
		4:
			if _t < 0.3:
				return false
			if not _started:
				_ok("worn out, it is cut off", _boss.mode[1] == 4 and _boss.necks.head[1] == 0.0)
				_bot.miss = 0.0
				_phrase([["H", 0.0], ["X", 1.2]])
				_ok("its own blow is gone, the wall is only the low sweep", _heads.blows.size() == 1 and _heads.blows[0].kind == "L")
				_e.state_machine.transition_to("EnemyChase")
				_e.attack_timer = 99.0
				_hit(0, 400.0)
				_hit(2, 400.0)
			if _t > 1.6:
				_ok("all three cut: open and Exposed", _state() == "Bloom" and _e.fallen() and _boss.necks.petals > 0.9)
				_next()
		5:
			if _state() != "Bloom":
				_ok("they grow back, a stage on", _boss.heads_left() == 3 and _boss.stage == 1 and not _e.exposed())
				_e.health_component.health = _e.health_component.MaxHealth * 0.2
				_e.attack_timer = 0.0
				_bot.idle = true
				_next()
		6:
			if _boss.hedge != null and _t > 3.0 and _boss.necks.petals > 0.4:      # (once its phrase is over)
				_ok("nearly dead: the hedge, its petals half open", true)
				_e.attack_timer = 99.0
				_next()
		7:
			if not _started and _state() == "EnemyChase":
				_phrase([["B", 0.0], ["L", 0.9], ["H", 1.1]])
			if _started and _wait < 100 and 2 in _boss.stuck_heads():
				_wait = 100
				_ok("the vine is ready: the other heads hold off", _heads.blows[1].state == 3 and _heads.blows[2].state == 3
						and not 0 in _boss.stuck_heads() and _boss.mode[0] != 1)
				_e.health_component.health += 520.0          # (so the blow doesn't kill it)
				_hit(2, 400.0)
			if _wait == 100 and _boss.necks.taut[2] > 0.9:
				_wait = 101
				_ok("hitting its head doesn't cost you the way over", _boss.alive(2) and _boss.way_open() and _boss._blue.on)
				_boss.hurt_by[2] = 0.0
			_rode = _rode or _boss.riding > 0.0
			if _rode and _boss.riding <= 0.0:
				_ok("over the hedge, at the open heart", _boss.hedge.inside(_p.global_position) and _e.exposed() and _p.health_component.health >= _hp - 1.0)
				_bot.idle = false
				_next()
		8:
			_e.health_component.health = maxf(_e.health_component.health, _e.health_component.MaxHealth * 0.2)      # (it must outlive the bot's combo)
			if _state() != "Bloom":
				_ok("the way back in is shut again after", not _boss.hedge.inside(_p.global_position) or _t < 1.0)
				_e.attack_timer = 99.0
				_bot.idle = true
				_next()
		9:
			if _t > 1.5:
				var was: float = _e.health_component.health
				var at: Vector3 = _boss.necks.at[2] + _boss.necks.aim[2] * 0.45
				var b = load("res://scripts/Player/player_bolt.gd").fire(_p.get_parent(), at + Vector3(0.0, 3.0, 0.0), Vector3(0, -30, 0), 12.0, "arcane", Color.WHITE)
				b.caster = _p
				_hp = was
				_next()
		10:
			if _t > 0.6:
				_ok("a bolt meets a head", _e.health_component.health < _hp and _boss.hurt_by[2] > 0.0)
				_bot.let_go()
				_hit(0, 1.0e5)
				_next()
		11:
			if _t > 0.2 and not _started:
				_started = true
				_ok("it dies", not is_instance_valid(_e) or _e.is_dead)
			if _t > 7.0:
				_ok("and nothing of it is left", get_nodes_in_group("Enemy").filter(func(n): return n.boss).is_empty()
						and _p.get_parent().find_children("*", "HydraHedge", true, false).is_empty())
				return _done()
	return false


func _done() -> bool:
	_ok("no neck ever lay across your eyes (%.2f m)" % _eye, _eye > 0.4)
	print("HYDRA: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
	return true
