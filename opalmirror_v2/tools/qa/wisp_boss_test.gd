extends SceneTree
## (No class names in here: a -s script that names one compiles it before the autoloads exist.)
## The Unbroken Wisp (wisp_boss.tscn: WispBoss, AbWisp*, RingShot, RingPath), played by a bot on the last floor's island with real input: it jumps the low
## rings, slides under the high ones, dashes through the upright ones, then rides the hung rings up to it and strikes it down.
##   godot --headless --path . --fixed-fps 60 -s tools/qa/wisp_boss_test.gd          three crashes, and not one hit taken in all of it
##   QA_BOT=still    stands there and does nothing: every ring must land, near and far
##   QA_BOT=miss     rides up but never takes the upright ring: it lands, the low one lights again, and the wisp comes down unhurt
##   QA_BOT=late     (from the second stage, QA_STAGE=1) hangs there and never dashes through the ring it throws up there: hit, down, and up again
##   QA_BOT=kill     fights to the death with what a run has by then (F1, "With average gear"), and prints how long that took
##   QA_BOT=human    stays on it and swings between rings, and answers each a little early or late, as a person would: prints the hits taken
##   QA_CLASS=guardian  QA_SEED=n  QA_STAGE=2 (starts there)  QA_LOG=1  QA_TO=seconds
##   QA_SHOTS=dir    (under xvfb-run, without --headless) a frame every QA_EVERY frames into dir (QA_FROM, QA_TO: seconds;
##                   QA_NAMES=1 puts the state in the file name)
const MOVE_OF := ["jump", "slide", "dash"]
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _b = null
var _bot := ""
var _fails := 0
var _hold := {}
var _t := 0.0
var _hp := 0.0
var _hurts := []
var _answered := {}               # RingShot id -> true
var _was := ""
var _seen := {}
var _pressed := false
var _cooling := 0.0
var _wish := -1
var _wish_t := 0.0
var _crash_at := []
var _her := -1.0
var _chip := 0.0
var _max := 1.0
var _behind := 0
var _shots_met := 0
var _gaps := []
var _last_met := -9.0
var _turned := 0.0
var _took := []                   # when each hung ring threw us, and how long after the climb began
var _path = null
var _climb_t := 0.0
var _climbs := 0
var _again := 0
var _upthere := 0                 # rings dashed through in the air on the way up
var _twins := 0
var _low := 99.0                  # nearest the rim that any of a path came
var _missed := false
var _open := 0.0
var _early := {}                  # RingShot id -> s earlier than the bot's best that it answers (human)
var _shot_i := 0
var _near := false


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
	_p.camera.rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 1.2)


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		Engine.max_physics_steps_per_frame = 2
		if _env("QA_SEED") != "":
			seed(int(_env("QA_SEED")))
		_bot = _env("QA_BOT")
		_game.player_class = _env("QA_CLASS") if _env("QA_CLASS") != "" else "guardian"
		_game.sandbox_ruin = true
		_game.start_sandbox()
		return false
	if _f == 30:
		if _bot == "kill":
			_game.fight_boss("wisp_boss", maxi(int(_env("QA_SEED")), 1))
			seed(maxi(int(_env("QA_SEED")), 1))
		else:
			get_first_node_in_group("Dungeon").sandbox_boss_pit("wisp_boss")
		return false
	if _f < 110:
		return false
	if _f == 110:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = false
		for n in get_nodes_in_group("Enemy"):
			if n.get("boss") == true:
				_e = n
		if _e == null:
			_check(false, "the boss spawned")
			return _end()
		_b = _e.get_node("Boss")
		_b.stage = int(_env("QA_STAGE"))
		_max = _e.health_component.MaxHealth
		if _bot == "kill":
			print("boss health %.0f, yours %.0f" % [_max, _p.health_component.health])
		else:
			_e.health_component.set_max(1.0e5, 1.0e5)
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_hp = 1.0e6
	for a in _hold.keys():
		_hold[a] -= 1
		if _hold[a] <= 0:
			Input.action_release(a)
			_hold.erase(a)
	_t += delta
	if _bot == "kill" and _f % 60 == 0 and is_instance_valid(_e) and not _e.is_dead and _env("QA_LOG") != "":
		print("%6.2f    %.0f%% left" % [_t, 100.0 * _e.health_component.health / _max])
	if not is_instance_valid(_e) or _e.is_dead:
		if _env("QA_SHOTS") != "" and _was != "dead":
			_was = "dead"
			_wish_t = _t
		if _env("QA_SHOTS") != "" and _t < _wish_t + 5.0:
			_shots()
			return false
		return _finish()
	if _state() == "EnemyWander" and _t > 0.5:
		_e.state_machine.transition_to("BossHover")
	_watch(delta)
	if _bot == "still":
		_look(_e.center())
		if _t > 14.0 and not _near:               # the second half close up: they burst out
			_near = true
		if _near and _e.distance_to_player() > 2.6:
			_tap("forward", 2)
	else:
		_play()
	_shots()
	if _env("QA_TO") != "" and _t > float(_env("QA_TO")):
		return _finish()
	if _bot == "" and _b.crashes >= 3 and _state() != "Crash" or _bot in ["miss", "late"] and _climbs >= 1 and _state().ends_with("Ring") \
			or _t > (400.0 if _bot == "kill" else 170.0) or _bot == "still" and _t > 30.0:
		return _finish()
	return false


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _watch(delta: float) -> void:
	var ab = _e.state_machine.current_state
	var now := _state() + (":%d" % ab.phase if _state() == "Crash" else "")
	if now != _was:
		if _env("QA_LOG") != "":
			print("%6.2f  %-10s at %s d=%.1f hp=%.0f stam=%.1f armed=%s" % [_t, now, _p.global_position.snapped(Vector3.ONE * 0.1), _e.distance_to_player(), _e.health_component.health, _p.stamina, _m.armed])
		if now == "Crash:0":
			_crash_at.append(snappedf(_t, 0.1))
		if now == "Crash:1":
			_seen["exposed"] = _e.fallen() and is_equal_approx(_e.hide_mult, 1.0)
		if _was == "Blink":
			var to: Vector3 = _e.global_position - _p.global_position
			var look: Vector3 = -_p.camera.global_basis.z
			if Vector2(to.x, to.z).normalized().dot(Vector2(look.x, look.z).normalized()) < 0.4:
				_behind += 1
		_was = now
	if _state() == "Climb" and ab.path != null and ab.path != _path:
		_path = ab.path
		_climbs += 1
		_climb_t = _t
		_path.took.connect(_on_took)
		for i in 3:
			_low = minf(_low, 17.0 - Vector2(_path.at[i].x, _path.at[i].z).length())
		_low = minf(_low, 17.0 - Vector2(ab._to.x, ab._to.z).length())
	if is_instance_valid(_path):
		_again = maxi(_again, _path.tries)
	if _env("QA_LOG") == "2" and "%s %d" % [_m.phase, _m.step_i] != _seen.get("sw", ""):
		_seen["sw"] = "%s %d" % [_m.phase, _m.step_i]
		print("%6.2f      swing '%s' ctx '%s' armed %s stam %.1f d %.1f feet %.1f" % [_t, _seen["sw"], _m._ctx, _m.armed, _p.stamina, _e.distance_to_player(), _p.global_position.y - 1.0])
	_seen[_state()] = true
	if _state() == "Crash" and ab.phase <= 1:
		_open += delta
		var yaw: float = _e.model._model.rotation.y
		if not _seen.has("yaw"):
			_seen["yaw"] = yaw
		_turned = maxf(_turned, absf(angle_difference(_seen["yaw"], yaw)))
	else:
		_seen.erase("yaw")
	var her: float = _e.health_component.health
	if _her > her and _state() != "Crash":
		_chip += _her - her
	_her = her
	var hp: float = _p.health_component.health
	if hp < _hp - 0.01:
		var by := "?"
		for s in get_nodes_in_group("EnemyShot"):
			if s._past and s._after < 1.5:
				by = MOVE_OF[s.kind] + (" wide" if s.wide else "")
		_hurts.append(by)
		if _env("QA_LOG") != "":
			print("%6.2f    HURT %.0f at %s by the %s ring (%.1f m, stamina %.1f, last move '%s' %.2f ago, feet %.2f)" % [_t, _hp - hp, _p.global_position.snapped(Vector3.ONE * 0.1), by, _e.distance_to_player(), _p.stamina, _m._last_move,
					_m._last_move_ago, _p.global_position.y - 1.0])
	_hp = hp

func _on_took(i: int) -> void:
	_took.append(snappedf(_t - _climb_t, 0.01))
	if _env("QA_LOG") != "":
		print("%6.2f    the %s ring throws us, %.2f into the climb, at %s feet %.2f" % [_t, MOVE_OF[i], _t - _climb_t, _p.global_position.snapped(Vector3.ONE * 0.1), _p.global_position.y - 1.0])


## Up the hung rings: slide, jump, dash, and the strike.
func _ride() -> void:
	if not is_instance_valid(_path) or not _path.ready_now():
		return
	for s in get_nodes_in_group("EnemyShot"):
		if s.has_method("fade") and s.kind == 2 and not s._past:          # up there: through the ring it throws
			_look(_e.center())
			if _bot == "late":
				return
			if s.eta(_p) < 0.17 and not _answered.has(s.get_instance_id()):
				_answered[s.get_instance_id()] = true
				_shots_met += 1
				_upthere += 1
				if _env("QA_LOG") != "":
					print("%6.2f    dashes through the ring up there, feet %.2f, %.1f m" % [_t, _p.global_position.y - 1.0, _e.distance_to_player()])
				_tap("forward", 8)
				_tap("sprint", 2)
			return
	var i: int = _path.lit()
	if i < 0:
		_look(_e.center())
		_cooling -= 1.0 / 60.0
		if not _p.is_on_floor() and not _p.is_blown() and _cooling <= 0.0:
			_m.press()
			_cooling = 0.25
		return
	var at: Vector3 = _path.at[i]
	var far: float = Vector2(at.x - _p.global_position.x, at.z - _p.global_position.z).length()
	_look(at if i != 1 else _path.at[0])         # (the first one is round us)
	if _p.is_blown():
		if i == 2 and _p.global_position.distance_to(at) < 2.4 and _bot != "miss":
			_tap("forward", 8)
			_tap("sprint", 2)
		return
	match i:
		1:
			_tap("forward", 2)
			if not _p._sliding and not _p._low:
				_tap("slide", 20)
		0:
			if far > 1.2:
				_tap("forward", 2)
			if far < 1.9 and _p.is_on_floor() and not _hold.has("jump"):
				_tap("jump", 6)


## The next ring to reach us.
func _coming() -> Array:
	var best = null
	var soon := 99.0
	for s in get_nodes_in_group("EnemyShot"):
		if s.has_method("fade") and not _answered.has(s.get_instance_id()):
			var eta: float = s.eta(_p)
			if eta < soon:
				soon = eta
				best = s
	return [best, soon]


## The way along the edge that leads back to the middle of the island.
func _inward() -> String:
	var right: Vector3 = _p.camera.global_basis.x
	return "right" if right.dot(-_p.global_position) > 0.0 else "left"


func _play() -> void:
	if _state() == "Climb" and _e.state_machine.current_state.path != null:
		_wish = -1
		_ride()
		return
	var c := _coming()
	var st := _state()
	var open: bool = st == "Crash" and _e.state_machine.current_state.phase == 1
	if c[0] != null:
		_look(_e.center())
		_wish = -1
		var s = c[0]
		if s.kind == 1 and c[1] < 0.55:
			_tap(_inward(), 3)            # a few steps' run, to slide from
		var early := 0.0
		if _bot == "human":
			if not _early.has(s.get_instance_id()):
				_early[s.get_instance_id()] = randf_range(-0.08, 0.25)
			early = _early[s.get_instance_id()]
			if c[1] > 0.55 + early and _p.stamina >= 1.5:
				_go_hit(false)
				return
		if c[1] < [0.26, 0.2, 0.17][s.kind] + early:
			_answered[s.get_instance_id()] = true
			if _env("QA_LOG") != "":
				print("%6.2f    answers the %s ring%s, eta %.2f, feet %.2f sliding %s at %s" % [_t, MOVE_OF[s.kind], " (wide)" if s.wide else "", c[1], _p.global_position.y - 1.0, _p._sliding, _p.global_position.snapped(Vector3.ONE * 0.1)])
			_shots_met += 1
			_gaps.append(snappedf(_t - _last_met, 0.01))
			_last_met = _t
			match int(s.kind):
				0: _tap("jump", 6)
				1: _tap("slide", 24)
				2:
					_twins += int(s.twin)
					var r: Vector3 = _p.global_position.slide(Vector3.UP)
					_tap(_inward() if r.length() > 12.0 and r.dot(-_p.camera.global_basis.z) > 0.0 else "forward", 8)
					_tap("sprint", 2)
		return
	_look(_e.center())
	if get_nodes_in_group("EnemyShot").any(func(s) -> bool: return not s._past):
		return                                   # (answered, but not by yet: no swinging)
	if open or _bot == "human" and st.ends_with("Ring") and _e.distance_to_player() < 5.0:
		_go_hit(st == "Crash")
	else:
		_wish = -1


## In its reach: the move of a ring that still turns, then the strike, on the beat.
func _go_hit(down: bool) -> void:
	var d: float = _e.distance_to_player() - _e.body_radius
	var reach := float(_game.stats.reach)
	_look(_e.center() if not down else _e.floor_point() + Vector3.UP * 0.9)
	_cooling -= 1.0 / 60.0
	if d > reach * 0.7:
		_tap("forward", 2)
	if d > reach * 1.0 and _wish < 0:
		return
	if _m.armed:
		if _wish >= 0 and _cooling <= 0.0 and (_wish != 0 or _p.global_position.y > 1.2):
			_m.press()
			_wish = -1
			_cooling = 0.2
		elif _wish < 0 and _cooling <= 0.0:
			_m.press()                                       # (a counter from the dodges)
			_cooling = 0.2
		return
	if _wish >= 0:                                           # its strike didn't come: again
		_wish_t += 1.0 / 60.0
		if _wish_t > 0.5:
			_wish = -1
		return
	var ready: bool = _m.phase == "" or _m.phase in ["active", "follow", "hold"] and _m._contact_known and _m.beat_in() <= -0.03
	if not ready or _cooling > 0.0:
		return
	var want := -1
	if not down:
		for i in [2, 0, 1]:
			if randf() < 0.3 and (i != 2 or _p.stamina >= 2.0):
				want = i
				break
	if want < 0 or _m.phase != "" and not _m._can_chain():
		_m.press()
		_cooling = 0.25
		return
	_wish = want
	_wish_t = 0.0
	match want:
		0: _tap("jump", 6)
		1:
			_tap("forward", 14)
			_tap("slide", 14)
		2:
			_tap("forward", 8)
			_tap("sprint", 2)
	_cooling = 0.06


func _shots() -> void:
	var dir := _env("QA_SHOTS")
	if dir == "":
		return
	var every := maxi(int(_env("QA_EVERY")), 1)
	var on := _t >= float(_env("QA_FROM"))
	RenderingServer.render_loop_enabled = on and (every <= 3 or _f % every in [0, 1, every - 1])
	if on and _f % every == 0:
		_shot_i += 1
		DirAccess.make_dir_recursive_absolute(dir)
		var n := "%s/%05d_%s.jpg" % [dir, _shot_i, _was.replace(":", "-")] if _env("QA_NAMES") != "" else "%s/%05d.jpg" % [dir, _shot_i]
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_jpg(n, 0.9)


func _finish() -> bool:
	var tight := 99.0
	for g in _gaps:
		tight = minf(tight, g)
	print("crashes at %s  climbs %d  thrown at %s  again %d  rings met %d (closest %.2f s apart)  hurt by %s  open %.0f of %.0f s" % [_crash_at, _climbs, _took, _again,
			_shots_met, tight, _hurts, _open, _t])
	match _bot:
		"still":
			for a in MOVE_OF:
				_check(_hurts.has(a), "the %s ring hits you if you stand there" % a)
				_check(_hurts.has(a + " wide"), "and close up, where it bursts out")
		"miss":
			_check(_took.size() >= 4 and _again >= 2, "missed, the low ring lights again and throws you again (%d)" % _again)
			_check(_crash_at.is_empty(), "and out of time the wisp comes down unhurt and starts again")
			_check(_hurts.is_empty(), "nothing hit the bot")
		"late":
			_check(_hurts.count("dash") >= 1 and _again >= 1, "the ring it throws up there hits you if you hang and wait: down, and up again (%d hits, %d times)" % [_hurts.size(), _again])
			_check(_crash_at.is_empty(), "and it isn't struck")
		"human":
			pass                                        # (it errs on purpose: read its hits)
		"kill":
			_check(not is_instance_valid(_e) or _e.is_dead, "it can be killed (%.0f s)" % _t)
		_:
			_check(_crash_at.size() >= 3, "three crashes")
			_check(_climbs == 3, "each at the first climb (%d)" % _climbs)
			_check(_twins >= 1 and _upthere >= 1, "two rings at once (%d), and one to dash through in the air (%d)" % [_twins, _upthere])
			_check(_low > 1.0, "every path over the island (%.1f m from the rim)" % _low)
			_check(_seen.get("exposed", false), "down, it is Exposed and takes everything")
			_check(_seen.has("Blink") and _behind == 0, "it blinks between chains, and never to behind you (%d)" % _behind)
			_check(_turned < 0.1, "down it doesn't turn after you (%.2f rad)" % _turned)
			_check(_shots_met >= 12 and _hurts.is_empty(), "and every ring can be dodged: %d came, none hit" % _shots_met)
	return _end()


func _end() -> bool:
	for a in _hold:
		Input.action_release(a)
	RenderingServer.render_loop_enabled = true
	print("WISP BOSS %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
