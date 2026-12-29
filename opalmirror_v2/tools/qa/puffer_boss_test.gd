extends SceneTree
## (No class names in here: a -s script that names one compiles it before the autoloads exist.)
## The Sporemother (puffer_boss.tscn: PufferBoss, AbPuffer*, SporeLoad), played by a bot in the sandbox's boss pit with real input: it dashes
## through the webs, dashes out from under the drop, jumps its ring and the floor thorns, slides under the caps, and sends what stuck
## to its weapon back with any hit.
##   godot --headless --path . --fixed-fps 60 -s tools/qa/puffer_boss_test.gd          three pops, and not one hit taken in all of it
##   QA_BOT=still    stands there and does nothing: every attack must land
##   QA_BOT=kill     fights to the death with the starting weapon's own damage, and prints how long that took
##   QA_BOT=plain    the same without a counter
##   QA_BOT=hoard    dodges everything and never strikes: the spores must burst on it
##   QA_HEAD=maul  QA_CLASS=guardian  QA_LOG=1  QA_SEED=n  QA_STAGE=2 (starts there)  QA_STATE=Drop (starts with that attack)  QA_NOW=Volley (as this turn of a chain: Mix, Volley, Double)  QA_CARRY=6
##   QA_SHOTS=dir    (under xvfb-run, without --headless) a frame every QA_EVERY frames into dir (QA_FROM, QA_TO: seconds;
##                   QA_NAMES=1 puts the state in the file name)
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _b = null
const Setup := preload("res://tools/qa/bot_setup.gd")     # BOT_GEAR, BOT_COMBO (with QA_BOT=kill)
var _typical := false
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
var _dashing := 0
var _pressed := false
var _last_step := -1
var _counter_hits := 0
var _best := 0
var _answered := {}               # caps, thorns and rings it has already moved for
var _web = null
var _last_st := ""
var _chip := 0.0                  # damage done to her while she wasn't downed
var _her := -1.0
var _max := 1.0
var _turned := 0.0                # rad she turned while spent or downed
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
		_typical = Setup.begin(_game, "puffer_boss", int(OS.get_environment("QA_SEED")))
		if not _typical:
			_game.start_sandbox()
		return false
	if _f == 90:
		if not _typical:
			get_first_node_in_group("Dungeon").sandbox_boss_pit("puffer_boss")
		if _env("QA_CARRY") != "":
			_give.call_deferred()
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = false
		Setup.arrive(_p)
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
		_max = _e.health_component.MaxHealth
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
		_b.now = _env("QA_NOW")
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
	var now: String = _state() + (":%d" % ab.phase if _state() in ["Drop", "Pop"] else (":" + ab.kind if _state() == "Throw" else ""))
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
			_seen["exposed"] = _e.fallen()
		_was = now
	if _state() == "Sag" or _state() == "Pop" and ab.phase <= 2:
		var yaw: float = _e.model._model.rotation.y
		if not _seen.has("yaw"):
			_seen["yaw"] = yaw
		_turned = maxf(_turned, absf(angle_difference(_seen["yaw"], yaw)))
	else:
		_seen.erase("yaw")
	var her: float = _e.health_component.health
	if _her > her and not (_state() == "Pop" and ab.phase in [1, 2]):
		_chip += _her - her
	_her = her
	if _state() in ["Sag", "Pop"]:
		_open += delta
		var sw := "%s %d" % [_m.phase, _m.step_i]
		if _env("QA_LOG") == "2" and sw != _seen.get("sw", ""):
			_seen["sw"] = sw
			print("%6.2f      swing '%s' t=%.2f d=%.1f whiffed %s armed %s hp %.0f  you %s she %s" % [_t, sw, _m._t, _e.distance_to_player(), _m._whiffed, _m.armed, _e.health_component.health, _p.global_position.snappedf(0.1), _e.global_position.snappedf(0.1)])
	_seen[_state()] = true
	if _state() == "Throw" and ab.kind != "":
		_seen[ab.kind] = true
	_best = maxi(_best, _m.streak)
	var hp: float = _p.health_component.health
	if hp < _hp - 0.01:
		_hurts.append("Burst" if _bursts > _seen.get("bursts", 0) else now)
		_seen["bursts"] = _bursts
		if _env("QA_LOG") != "":
			print("%6.2f    HURT %.0f by %s (at %.1f m, stamina %.1f, last move '%s' %.2f ago)" % [_t, _hp - hp, now, _e.distance_to_player(), _p.stamina, _m._last_move, _m._last_move_ago])
	_hp = hp


func _play() -> void:
	var st := _state()
	var ab = _e.state_machine.current_state
	_dashing -= 1
	if _dashing > 0:
		return                                            # (looks the way it dashes until it is through the web)
	if st != _last_st:
		_last_st = st
		_acted = ""
	if st == "Web":
		_web = ab._web if ab._fired else null
	elif is_instance_valid(_web) and not _web._done:
		_look(_web.global_position)
		if _web.eta(_p) < 0.17:
			_web = null
			_dashing = 8
			_tap("forward", 8)
			_tap("sprint", 2)
		return
	# whatever is on its way along the floor or at head height, also with the next attack begun
	for n in _e.get_parent().get_children():
		var id: int = n.get_instance_id()
		if n.is_queued_for_deletion() or _answered.has(id):
			continue
		if n.has_method("throw") and n._flying and n.eta() < 0.5:
			_look(_e.center())
			if _p.is_on_floor():
				_tap("right", 3)                          # a few steps' run, to slide from
			if n.eta() < 0.2:
				_answered[id] = true
				if _early("cap"):
					return
				_tap("slide", 24)
			return
		if n.has_method("time_to_contact") and n.get("cleared") != null and n.time_to_contact(_p) < 0.27:
			_answered[id] = true
			if _early("ring") or _early("wave"):
				return
			_tap("jump", 6)
			return
	var key := st + (str(ab.bounces) if st == "Drop" else "")
	if st == "Web":
		_look(_e.center())
		if ab._fired and is_instance_valid(ab._web) and _acted != key and ab._web.eta(_p) < 0.17:
			_acted = key
			_web = null
			_tap("forward", 8)
			_tap("sprint", 2)
	elif st == "Drop":
		_look(_e.floor_point() + Vector3.UP * 1.6 if ab.phase >= 2 else _p.camera.global_position + _away() * 4.0)
		if ab.phase <= 1 and _acted != key and (ab.windup if ab.phase == 0 else ab.FALL) - ab._t < 0.2:
			_acted = key
			_tap("forward", 10)
			_tap("sprint", 2)
		elif ab.phase == 2 and _acted != key + "ring" and ab.RING_WAIT - ab._t + ab._ring_eta() < 0.27:      # (close in, before it has left)
			_acted = key + "ring"
			_answered["ring"] = _t
			_tap("jump", 6)
	elif st == "Throw":
		_look(_e.center())
		var close: float = ab._wind - ab._t + ab._travel(ab.kind) if ab.kind != "" else 99.0
		if close < (0.22 if ab.kind == "cap" else 0.27) and _acted != str(ab.shots.size()) and ab._out.all(func(x) -> bool: return ab._eta(x) > 50.0):      # (so close it is on you as it leaves)
			_acted = str(ab.shots.size())
			_answered[ab.kind] = _t
			_tap("slide" if ab.kind == "cap" else "jump", 24 if ab.kind == "cap" else 6)
	elif st in ["Sag", "Pop"]:
		_acted = ""
		if _bot != "hoard":
			_go_hit()
	else:
		if st != _acted:
			_acted = ""
		_look(_e.center())


## It moved for this one just now, before it had left her. (Longer ago, that one broke on a pillar and this is another.)
func _early(what: String) -> bool:
	var at: float = _answered.get(what, -9.0)
	_answered.erase(what)
	return _t - at < 0.5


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
	if _bot == "still":
		for a in ["Web", "Throw", "Drop"]:
			_check(_hurts.any(func(h: String) -> bool: return h.begins_with(a)), "%s hits you if you stand there" % a)
		_check(_most == 0, "and leaves no spores on you")
	elif _bot == "hoard":
		_check(_most >= 4, "the dodges stick spores to you (%d)" % _most)
		_check(_bursts >= 1 and _hurts.size() >= 1, "kept too long, they burst on you")
	elif _bot in ["kill", "plain"]:
		_check(_bot == "kill" or _counter_hits == 0, "no counter was used")
		_check(not is_instance_valid(_e) or _e.is_dead, "she can be killed (%.0f s)" % _t)
		_check(_chip < 0.2 * _max, "and nearly all of it is done while she is Exposed (%.0f%% isn't)" % (100.0 * _chip / _max))
	else:
		_check(_seen.has("Web") and _seen.has("Drop") and _seen.has("cap") and _seen.has("wave"), "she uses everything she has")
		_check(_pop_at.size() >= 3, "three pops")
		_check(_seen.get("exposed", false), "popped, she is Exposed")
		_check(_turned < 0.1, "spent or downed she doesn't turn after you (%.2f rad)" % _turned)
		_check(_hurts.all(func(h: String) -> bool: return h == "Burst"), "and all of it can be dodged: no attack of hers hit")
		_check(_bursts == 0, "and no spores burst on you (%d)" % _bursts)
		_check(_counter_hits >= 1, "a chain of dodges leaves a counter for her")
	return _end()


func _end() -> bool:
	for a in _hold:
		Input.action_release(a)
	RenderingServer.render_loop_enabled = true
	print("PUFFER BOSS %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
