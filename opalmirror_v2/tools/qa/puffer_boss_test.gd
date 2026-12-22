extends SceneTree
## (No class names in here: a -s script that names one compiles it before the autoloads exist.)
## The Sporemother (puffer_boss.tscn: PufferBoss, AbPuffer*, SporeLoad), played by a bot in the sandbox's boss pit with real input: it dashes
## through the webs (the hung one too), dashes out from under the drop, jumps its ring, slides under the pods, and throws what stuck
## to its weapon back with every finisher.
##   godot --headless --path . --fixed-fps 60 -s tools/qa/puffer_boss_test.gd          three pops, and not one hit taken in all of it
##   QA_BOT=still    stands there and does nothing: every attack must land
##   QA_BOT=kill     fights to the death with the starting weapon's own damage, and prints how long that took
##   QA_BOT=plain    the same without a counter
##   QA_BOT=hoard    dodges everything and never strikes: the spores must burst on it
##   QA_HEAD=maul  QA_CLASS=guardian  QA_LOG=1  QA_SEED=n  QA_STAGE=2 (starts there)  QA_STATE=Drop (starts with that attack)  QA_CARRY=6
##   QA_SHOTS=dir    (under xvfb-run, without --headless) a frame every QA_EVERY frames into dir (QA_FROM, QA_TO: seconds;
##                   QA_NAMES=1 puts the state in the file name)
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _b = null
var _bot := ""
var _fails := 0
var _hold := {}                   # input action -> frames left
var _was := ""
var _t := 0.0
var _hp := 0.0
var _seen := {}
var _hurts := []
var _carried := 0
var _most := 0
var _bursts := 0
var _pop_at := []
var _acted := ""                  # the attack the bot has already answered
var _strafe := 1.0
var _pressed := false
var _last_step := -1
var _counter_hits := 0
var _best := 0
var _ring = null
var _web = null
var _last_st := ""
var _turned := 0.0                # rad she turned while spent or downed
var _was_hang := false
var _open := 0.0                  # s she could be hit
var _shot_i := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _tap(action: String, frames: int = 3) -> void:
	Input.action_press(action)
	_hold[action] = frames


func _env(n: String) -> String:
	return OS.get_environment(n)


func _look(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	(_p.get_node("Head") as Node3D).global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.2, 1.2)


## Swing on the beat for as long as this is called.
func _swing() -> void:
	if _m.combo_step != _last_step or _m.phase == "wind":
		if _m.phase == "wind" and _m._t < 0.05:
			_pressed = false
		_last_step = _m.combo_step
	if _m.phase == "":
		_m.press()
		_pressed = false
	elif _m.phase in ["active", "follow", "hold"] and _m._contact_known and not _pressed and _m.beat_in() <= -0.05:
		_m.press()
		_pressed = true


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		Engine.max_physics_steps_per_frame = 2       # (in step with drawing, also at --fixed-fps 30)
		if _env("QA_SEED") != "":
			seed(int(_env("QA_SEED")))
		_bot = _env("QA_BOT")
		_game.player_class = _env("QA_CLASS") if _env("QA_CLASS") != "" else "guardian"
		_game.sandbox_ruin = true
		_game.start_sandbox()
		return false
	if _f == 90:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("puffer_boss")
		if _env("QA_CARRY") != "":
			_give.call_deferred()
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = false
		if _env("QA_HEAD") != "":
			_game.equip_item(load("res://scripts/Items/item_db.gd").make_item("head", _env("QA_HEAD"), 0, 1))
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_hp = 1.0e6
		return false
	if _f < 96:
		return false
	if _e == null:
		for n in get_nodes_in_group("Enemy"):
			if n.get("boss") == true:
				_e = n
		if _e == null:
			_check(false, "the boss spawned")
			return _end()
		_b = _e.get_node("Boss")
		_b.stage = int(_env("QA_STAGE"))
		if not _bot in ["kill", "plain"]:
			_e.health_component.set_max(1.0e5, 1.0e5)
		_e.countered.connect(func() -> void: _counter_hits += 1)
	for a in _hold.keys():
		_hold[a] -= 1
		if _hold[a] <= 0:
			Input.action_release(a)
			_hold.erase(a)
	_t += delta
	if not is_instance_valid(_e) or _e.is_dead:
		return _finish()
	if _state() == "EnemyWander" and _t > 0.5:
		_e.state_machine.transition_to("BossHover")
	if _env("QA_STATE") != "" and not _seen.has("jumped") and _t > 0.6:
		_seen["jumped"] = true
		_e.state_machine.transition_to(_env("QA_STATE"))
	_watch(delta)
	if _bot == "plain" and _m.armed:
		_m.armed = false
		_m._counter_pending = false
	if _bot == "still":
		_look(_e.center())
	else:
		_play()
	_shots()
	if _env("QA_TO") != "" and _t > float(_env("QA_TO")):
		return _end()
	if not _bot in ["kill", "plain"] and (_b.pops >= 3 and _state() != "Pop" or _t > 150.0 or _bot == "still" and _t > 32.0 or _bot == "hoard" and _bursts > 0):
		return _finish()
	if _t > 400.0:
		return _finish()
	return false


## QA_CARRY=6: starts with that many on the weapon.
func _give() -> void:
	await create_timer(0.8).timeout
	_b.carried.catch_from(_p.global_position + Vector3.UP, int(_env("QA_CARRY")))


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _watch(delta: float) -> void:
	var ab = _e.state_machine.current_state
	var now := _state() + (":%d" % ab.phase if _state() in ["Drop", "Line", "Pop"] else "")
	var c = _b.carried
	var n: int = c.count if is_instance_valid(c) else 0
	if n != _carried and _env("QA_LOG") != "":
		print("%6.2f    carrying %d  fed %d of %d" % [_t, n, _b.fed, _b.need()])
	if is_instance_valid(c) and not _seen.has("wired"):
		_seen["wired"] = true
		c.burst.connect(func() -> void: _bursts += 1)
	_carried = n
	_most = maxi(_most, n)
	if now != _was:
		if _env("QA_LOG") != "":
			print("%6.2f  %-12s d=%.1f y=%.2f hp=%.0f stam=%.1f armed=%s links=%d" % [_t, now, _e.distance_to_player(), _e.global_position.y - _e.floor_point().y,
					_e.health_component.health, _p.stamina, _m.armed, _m._chain_dodges])
		if now == "Pop:0":
			_pop_at.append(snappedf(_t, 0.1))
		if now == "Pop:2":
			_seen["exposed"] = _e.exposed()
		_was = now
	if _state() == "Sag" or _state() == "Pop" and ab.phase <= 2:
		var yaw: float = _e.model._model.rotation.y
		if not _seen.has("yaw"):
			_seen["yaw"] = yaw
		_turned = maxf(_turned, absf(angle_difference(_seen["yaw"], yaw)))
	else:
		_seen.erase("yaw")
	if _state() in ["Sag", "Pop"]:
		_open += delta
		var sw := "%s %d" % [_m.phase, _m.step_i]
		if _env("QA_LOG") == "2" and sw != _seen.get("sw", ""):
			_seen["sw"] = sw
			print("%6.2f      swing '%s' t=%.2f d=%.1f whiffed %s armed %s hp %.0f  you %s she %s" % [_t, sw, _m._t, _e.distance_to_player(), _m._whiffed, _m.armed, _e.health_component.health, _p.global_position.snappedf(0.1), _e.global_position.snappedf(0.1)])
	if _state() == "Hang":
		_seen["hangs"] = int(_seen.get("hangs", 0)) + (0 if _was_hang else 1)
	_was_hang = _state() == "Hang"
	if is_instance_valid(_b.hung) and not _seen.has(_b.hung):
		_seen[_b.hung] = true
		_b.hung.cut_through.connect(func(_at: Vector3) -> void: _seen["cut"] = int(_seen.get("cut", 0)) + 1)
	if _env("QA_LOG") == "2" and _f % 12 == 0:
		if is_instance_valid(_b.hung):
			print("%6.2f      web at %s, %.1f m off, eta %.2f, loose in %.2f, done %s; you %s she %s" % [_t, _b.hung.global_position.snappedf(0.1), _b.hung.global_position.distance_to(_p.global_position),
					_b.hung.eta(_p), _b._loose_in, _b.hung._done, _p.global_position.snappedf(0.1), _e.global_position.snappedf(0.1)])
		if _state() == "Line":
			var q := PhysicsRayQueryParameters3D.create(ab._from + Vector3.UP * 1.6, ab._from + Vector3.UP * 1.6 + ab._dir * 12.0, 1)
			var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
			print("%6.2f      canopy %.1f m long, you %.1f m off, from %s, floor %.1f, yours %.1f, first in the way %s" % [_t, ab._len, _e.distance_to_player(), ab._from.snappedf(0.1), ab._floor,
					_p.global_position.y - 1.0, [hit.collider.get_path(), hit.position.snappedf(0.1)] if hit else "nothing"])
	_seen[_state()] = true
	_best = maxi(_best, _m.streak)
	var hp: float = _p.health_component.health
	if hp < _hp - 0.01:
		_hurts.append("Burst" if _bursts > _seen.get("bursts", 0) else now + ("+hung" if _b.web_coming() else ""))
		_seen["bursts"] = _bursts
		if _env("QA_LOG") != "":
			print("%6.2f    HURT %.0f by %s (at %.1f m, stamina %.1f, last move '%s' %.2f ago)" % [_t, _hp - hp, now, _e.distance_to_player(), _p.stamina, _m._last_move, _m._last_move_ago])
	_hp = hp


func _play() -> void:
	var st := _state()
	var ab = _e.state_machine.current_state
	# the hung web, from behind: turn and dash through it
	if _b.web_coming() and not _b.hung.parked():
		var eta: float = _b.hung.eta(_p)
		if eta < 0.5:
			_look(_b.hung.global_position)
		if eta < 0.17 and _acted != "hung":
			_acted = "hung"
			_tap("forward", 8)
			_tap("sprint", 2)
			return
		if eta < 0.5:
			return
	elif _acted == "hung":
		_acted = ""
	if st != _last_st:
		_last_st = st
		if _acted != "hung":
			_acted = ""
	if st == "Web":
		_web = ab._web if ab._fired else null
	elif is_instance_valid(_web) and not _web._done and _web != _b.hung:
		_look(_web.global_position)
		if _web.eta(_p) < 0.17:
			_web = null
			_tap("forward", 8)
			_tap("sprint", 2)
		return
	# a ring from further off, still on its way when the next attack has begun
	if st == "Drop":
		_ring = ab._ring
	elif is_instance_valid(_ring) and _ring.time_to_contact(_p) < 0.24:
		_ring = null
		_tap("jump", 6)
		return
	var key := st
	if st == "Drop":
		key = "Drop%d" % (0 if ab.phase <= 1 else 1)
	elif st == "Line":
		key = "Line%d" % ab.to_go
	if st == "Web":
		_look(_e.center())
		if ab._fired and is_instance_valid(ab._web) and _acted != key and ab._web.eta(_p) < 0.17:
			_acted = key
			_web = null
			_tap("forward", 8)
			_tap("sprint", 2)
	elif st == "Drop":
		_look(_e.floor_point() + Vector3.UP * 1.6 if ab.phase >= 2 else _p.camera.global_position + _away() * 4.0)
		if key == "Drop0" and _acted != key and _e.strike_in < 0.2:
			_acted = key
			_tap("forward", 10)
			_tap("sprint", 2)
		elif ab.phase >= 2 and _acted != key and _e.strike_in < 0.26:
			_acted = key
			_tap("jump", 6)
	elif st == "Line":
		_look(_e.center())
		if _acted != key and _e.strike_in < 0.5:
			_tap("right", 3)                              # a few steps' run, to slide from
			if _e.strike_in < 0.2:
				_acted = key
				_tap("slide", 24)
	elif st in ["Sag", "Pop"]:
		_acted = ""
		if _bot != "hoard" and not _b.web_coming():
			_go_hit()
	else:
		if st != _acted:
			_acted = ""
		_look(_e.center())


## The way with the most room to dash.
func _away() -> Vector3:
	var best := Vector3.FORWARD
	var most := -1.0
	for i in 12:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		var free: float = load("res://scripts/Enemies/abilities/ab_sun_pass.gd").clear_way(_e, _p.global_position, d, 9.0)
		if free > most + 0.2:
			most = free
			best = d
	return best


func _go_hit() -> void:
	_look(_e.center())
	var d: float = _e.distance_to_player() - _e.body_radius
	var reach := float(_game.stats.reach)
	if _m.phase == "glance":
		_tap("right" if _f % 240 < 120 else "left", 20)   # the swing caught on a wall or a step: hit from somewhere else
	if d > reach * (0.75 if _m.phase != "glance" else 0.5):
		_tap("forward", 2)
		if _hold.has("forward") and _f % 6 == 0 and Vector2(_p.velocity.x, _p.velocity.z).length() < 1.0:
			_tap("right", 40)                             # round the pillar
	if d < reach * 0.95:
		_swing()


func _shots() -> void:
	var dir := _env("QA_SHOTS")
	if dir == "":
		return
	var every := maxi(int(_env("QA_EVERY")), 1)
	var on := _t >= float(_env("QA_FROM"))
	# (only the frames that are kept are drawn: a software renderer is slow)
	RenderingServer.render_loop_enabled = on and (every <= 3 or _f % every in [0, 1, every - 1])
	if on and _f % every == 0:
		_shot_i += 1
		DirAccess.make_dir_recursive_absolute(dir)
		var n := "%s/%05d_%s.jpg" % [dir, _shot_i, _was.replace(":", "-")] if _env("QA_NAMES") != "" else "%s/%05d.jpg" % [dir, _shot_i]
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_jpg(n, 0.9)


func _finish() -> bool:
	print("pops at %s  thrown %s  most carried %d  bursts %d  hurt by %s  best streak %d  counters %d  open %.0f of %.0f s" % [_pop_at, _b.thrown if is_instance_valid(_b) else [],
			_most, _bursts, _hurts, _best, _counter_hits, _open, _t])
	print("webs hung %d, dashed through %d" % [_seen.get("hangs", 0), _seen.get("cut", 0)])
	if _bot == "still":
		for a in ["Web", "Line", "Drop"]:
			_check(_hurts.any(func(h: String) -> bool: return h.begins_with(a)), "%s hits you if you stand there" % a)
		_check(_most == 0, "and leaves no spores on you")
	elif _bot == "hoard":
		_check(_most >= 4, "the dodges stick spores to you (%d)" % _most)
		_check(_bursts >= 1 and _hurts.size() >= 1, "kept too long, they burst on you")
	elif _bot in ["kill", "plain"]:
		_check(_bot == "kill" or _counter_hits == 0, "no counter was used")
		_check(not is_instance_valid(_e) or _e.is_dead, "she can be killed (%.0f s)" % _t)
	else:
		_check(_seen.has("Web") and _seen.has("Drop") and _seen.has("Line") and _seen.has("Hang"), "she uses everything she has")
		_check(_pop_at.size() >= 3, "three pops")
		_check(_seen.get("exposed", false), "popped, she is Exposed")
		_check(_turned < 0.1, "spent or downed she doesn't turn after you (%.2f rad)" % _turned)
		_check(_hurts.all(func(h: String) -> bool: return h == "Burst"), "and all of it can be dodged: no attack of hers hit")
		_check(_bursts == 0, "and no spores burst on you (%d; the bot carries on when a swing glances off a step, so it can lose its finisher)" % _bursts)
		_check(_counter_hits >= 1, "a chain of dodges leaves a counter for her")
	return _end()


func _end() -> bool:
	for a in _hold:
		Input.action_release(a)
	RenderingServer.render_loop_enabled = true
	print("PUFFER BOSS %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
