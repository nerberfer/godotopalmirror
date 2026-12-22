extends SceneTree
## The Scarab Sunroller (scarab_boss.tscn: AbSunPass, AbSunBall, SunBall), played by a bot in the sandbox's boss pit with real input: it
## dashes out of the rams, slides under the high passes, jumps the rings, chains it all into one counter, hits the ball back on
## its beat and bursts the boss while it lies on its back.
##   godot --headless --path . --fixed-fps 60 -s tools/qa/scarab_boss_test.gd            (about 30 s)
##   QA_BOT=still    stands there and does nothing: every attack must land
##   QA_BOT=kill     fights to the death with the starting weapon's own damage, and prints how long that took
##   QA_BOT=plain    kills it without a single counter or link: a new player who only dodges and hits (Drayton, Dec 22 2026, on the
##                   Burrower boss: "expecting dodge counters for a first boss is too much")
##   QA_BOT=encore   starts at 45% of its health (runs of 4, rallies of 4) and jumps on the beat out of a finisher, so one string lasts the rally
##   QA_HEAD=maul    another weapon head      QA_CLASS=guardian   another class     QA_LOG=1  every change of phase
##   QA_SHOTS=dir    (under xvfb-run, without --headless) a frame every QA_EVERY frames into dir, from the bot's eyes (QA_FROM, QA_TO: seconds;
##                   QA_NAMES=1 puts the phase in the file name; QA_SEED=n the same floor and passes again; QA_STATE=SunBall starts with that
##                   attack; QA_CAM=8 from the side, 8 m off)
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _bot := ""
var _fails := 0
var _hold := {}                   # input action -> frames left
var _was := ""
var _t := 0.0
var _hp := 0.0
var _seen := {}                   # what happened
var _cleared := []                # clean passes per run
var _runs := []                   # passes per run
var _need := []
var _down := []
var _pressed := false
var _last_step := -1
var _boss_hp := 0.0
var _hurts := []
var _acted := -1.0
var _counter_hits := 0
var _best := 0
var _links := []                  # dodges chained onto the first, per run
var _gaps := []                   # s between the bot's strikes on the ball
var _last_hit_t := -1.0
var _shot_i := 0
var _err0 := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _tap(action: String, frames: int = 3) -> void:
	Input.action_press(action)
	_hold[action] = frames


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
	elif _bot == "encore" and _m._finisher and _state() == "SunBall":
		if _m._contact_known and not _pressed and _m.phase in ["follow", "hold"]:
			_pressed = true
			_tap("jump", 6)                               # on the beat: the next click is an Encore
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
		if OS.get_environment("QA_SEED") != "":
			seed(int(OS.get_environment("QA_SEED")))
		_bot = OS.get_environment("QA_BOT")
		_game.player_class = OS.get_environment("QA_CLASS") if OS.get_environment("QA_CLASS") != "" else "guardian"
		_game.sandbox_ruin = true
		_game.start_sandbox()
		return false
	if _f == 90:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("scarab_boss")
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = false
		if OS.get_environment("QA_HEAD") != "":
			_game.equip_item(load("res://scripts/Items/item_db.gd").make_item("head", OS.get_environment("QA_HEAD"), 0, 1))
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
		if not _bot in ["kill", "plain"]:
			_e.health_component.set_max(1.0e5, 1.0e5)
		if _bot == "encore":
			_e.health_component.health = 0.45e5
		_boss_hp = _e.health_component.health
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
		_e.state_machine.transition_to("BossHover")      # (a broken pillar between you: it hasn't seen you yet)
	_watch(delta)
	if _bot == "plain" and _m.armed:
		_m.armed = false
		_m._counter_pending = false
	if _bot == "still":
		_look(_e.center())
	else:
		_play()
	if OS.get_environment("QA_STATE") != "" and not _seen.has("jumped") and _t > 0.3:
		_seen["jumped"] = true
		_e.state_machine.transition_to(OS.get_environment("QA_STATE"))
	_side_cam()
	_shots()
	if OS.get_environment("QA_TO") != "" and _t > float(OS.get_environment("QA_TO")):
		return _end()
	if not _bot in ["kill", "plain"] and (_down.size() >= 2 or (_bot == "still" and _runs.size() >= 3) or _t > 100.0):
		return _finish()
	if _t > 400.0:
		return _finish()
	return false


func _state() -> String:
	return String(_e.state_machine.current_state.name)


func _watch(_delta: float) -> void:
	var st := _state()
	var ab = _e.state_machine.current_state
	var now := st + (":%d" % ab.phase if st in ["SunPass", "SunBall"] else "")
	if st == "SunPass" and ab.phase <= 1:
		now += " " + ["ram", "shear", "slam"][ab.kind]
	if OS.get_environment("QA_LOG") != "" and _m._last_move != _seen.get("mv", ""):
		_seen["mv"] = _m._last_move
		print("%6.2f    move '%s' ago %.2f  dodges %s" % [_t, _m._last_move, _m._last_move_ago, _m._dodge_moves.keys()])
	if now != _was:
		if OS.get_environment("QA_LOG") != "":
			print("%6.2f  %-18s d=%.1f y=%.2f hp=%.0f streak=%d armed=%s" % [_t, now, _e.distance_to_player(), _e.global_position.y - _e.floor_point().y,
					_e.health_component.health, _m.streak, _m.armed])
		if st == "SunPass" and not _was.begins_with("SunPass"):
			_runs.append(ab.run.size())
		if st == "SunPass" and ab.phase == 0:
			_seen[["ram", "shear", "slam"][ab.kind]] = _seen.get(["ram", "shear", "slam"][ab.kind], 0) + 1
		if st == "SunPass" and ab.phase == 5 and not _was.ends_with(":5"):
			_cleared.append(ab.cleared)
			_seen["primed"] = _m.counter_ready()
			_links.append(_m._chain_dodges)
		if st == "SunBall" and ab.phase == 2:
			_need.append(ab.need)
		if st == "SunBall" and ab.phase == 5:
			_down.append(ab.down)
			_seen["exposed"] = _e.exposed()
			_seen["carry"] = _m.counter_ready() or _m.phase != ""
		if st == "SunBall" and ab.phase == 8:
			_seen["lost"] = _seen.get("lost", 0) + 1
		if not (now.begins_with("SunPass:1") and _was.begins_with("SunPass:0")):
			_acted = -1.0
		_was = now
	_best = maxi(_best, _m.streak)
	if st == "SunBall" and ab.hits != _seen.get("hits_was", 0):
		if ab.hits > 1 and _last_hit_t >= 0.0:
			_gaps.append(_t - _last_hit_t)
		_last_hit_t = _t
		_seen["hits_was"] = ab.hits
		if OS.get_environment("QA_LOG") != "" and ab.hits > 0:
			print("%6.2f    strike %d  streak %d  grade %d" % [_t, ab.hits, _m.streak, _m._step_grade])
	var hp: float = _p.health_component.health
	if hp < _hp - 0.01:
		_hurts.append(now)
		if OS.get_environment("QA_LOG") != "":
			print("%6.2f    HURT %.0f by %s (swing '%s' %.2f, whiffed %s, armed %s, at %.1f m)" % [_t, _hp - hp, now, _m.phase, _m._t, _m._whiffed, _m.armed, _e.distance_to_player()])
	_hp = hp


func _play() -> void:
	var st := _state()
	var ab = _e.state_machine.current_state
	if st == "SunPass":
		if ab.phase == 5 and ab._t > 0.15:
			_go_hit()
			return
		_look(_e.center())
		_hold_back()
		if ab.phase == 1 and ab.kind == 0 and _acted < 0.0 and _e.strike_in < 0.25:
			_acted = _t
			_tap("right", 12)
			_tap("sprint", 2)
		elif ab.kind == 1 and ab.phase <= 1 and _acted < 0.0 and _e.strike_in < 0.55 and not _hold.has("back"):
			_tap("right", 3)                              # a few steps' run, to slide from
			if _e.strike_in < 0.22:
				_acted = _t
				_tap("slide", 24)
		elif ab.phase in [1, 3, 4] and ab._ring and is_instance_valid(ab._ring) and _acted < 0.0 and ab._ring.time_to_contact(_p) < 0.26:
			_acted = _t
			_tap("jump", 6)
	elif st == "SunBall":
		var b = ab._ball
		if ab.phase in [5, 6]:
			_go_hit()
		elif b and is_instance_valid(b) and b.mode == 2:
			_look(b.center())
			if _m.phase == "" and not _m.armed:
				# the first swing, timed so that it meets the ball
				var step: Dictionary = _m._chain()[0]
				if b._left < (float(step.wind) + 0.6 * float(step.active)) / _m._current_speed() + 0.03:
					_swing()
			else:
				_swing()
		elif ab.phase in [3, 4]:
			_look(_e.center())
			if _m.phase != "" and ab.hits < ab.need:
				_swing()
		else:
			_look(_e.center())
	else:
		_look(_e.center())


func _hold_back() -> void:
	pass


## Walk up to it and hit it on the beat.
func _go_hit() -> void:
	_look(_e.center())
	var d: float = _e.distance_to_player() - _e.body_radius
	var reach := float(_game.stats.reach)
	if d > reach * 0.75:
		_tap("forward", 2)
	if d < reach * 0.95:
		_swing()


var _cam: Camera3D = null
func _side_cam() -> void:
	if OS.get_environment("QA_CAM") == "":
		return
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_p.get_parent().add_child(_cam)
	_cam.make_current()
	var far := float(OS.get_environment("QA_CAM"))
	var mid: Vector3 = (_p.global_position + _e.global_position) * 0.5
	var side: Vector3 = (_e.global_position - _p.global_position).cross(Vector3.UP)
	_cam.global_position = _cam.global_position.lerp(mid + side.normalized() * far + Vector3.UP * far * 0.35, 1.0 if _t < 0.1 else 0.06)
	_cam.look_at(mid + Vector3.UP * 0.6)


func _shots() -> void:
	var dir := OS.get_environment("QA_SHOTS")
	if dir == "":
		return
	var every := maxi(int(OS.get_environment("QA_EVERY")), 1)
	# (only the frames that are kept are drawn: a software renderer is slow)
	RenderingServer.render_loop_enabled = every <= 3 or _f % every in [0, 1, every - 1]
	if _f % every == 0 and _t >= float(OS.get_environment("QA_FROM")):
		_shot_i += 1
		DirAccess.make_dir_recursive_absolute(dir)
		var n := "%s/%05d_%s.jpg" % [dir, _shot_i, _was.replace(":", "-").replace(" ", "-")] if OS.get_environment("QA_NAMES") != "" else "%s/%05d.jpg" % [dir, _shot_i]
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_jpg(n, 0.9)


func _finish() -> bool:
	print("runs %s  clean %s  rallies %s  down %s  strike gaps %s  hurt by %s  best streak %d  counters %d  %.0f s" % [_runs, _cleared, _need, _down,
			_gaps.map(func(g: float) -> float: return snappedf(g, 0.01)), _hurts, _best, _counter_hits, _t])
	if _bot == "still":
		_check(_hurts.any(func(h: String) -> bool: return h.contains("ram")), "the ram hits you if you stand there")
		_check(_hurts.any(func(h: String) -> bool: return h.contains("shear")), "so does the high pass")
		_check(_hurts.any(func(h: String) -> bool: return h.begins_with("SunPass:3") or h.begins_with("SunPass:4") or h.begins_with("SunPass:0") or h.contains("slam")),
				"and the slam's ring")
		_check(_hurts.any(func(h: String) -> bool: return h.begins_with("SunBall")), "and the ball")
		_check(int(_seen.get("lost", 0)) >= 2 and _need.size() >= 2 and _need[1] == _need[0] - 1, "a lost rally asks for one strike fewer next time")
	elif _bot == "encore":
		_check(_need.size() >= 1 and _need[0] == 4 and _runs[0] == 4, "at 45% it flies runs of 4 and asks for 4 strikes")
		_check(_down.size() >= 1 and _down.max() > 4.5, "an Encore carries one string through the rally, and it stays down longer (%s)" % [_down])
	elif _bot in ["kill", "plain"]:
		_check(_bot == "kill" or _counter_hits == 0, "no counter was used")
		_check(_e == null or not is_instance_valid(_e) or _e.is_dead, "it can be killed (%.0f s)" % _t)
	else:
		_check(_seen.has("ram") and _seen.has("shear") and _seen.has("slam"), "a run has all three passes")
		_check(not _runs.is_empty() and _runs[0] == 3, "the first run is three passes")
		# (a swing can glance off the pit's wall and miss the ball, so only the passes count here)
		_check(not _cleared.is_empty() and not _hurts.any(func(h: String) -> bool: return h.begins_with("SunPass")), "the right moves clear every attack")
		_check(_seen.get("primed", false), "the dodges leave a counter primed when it skids down")
		_check(_links.max() == 2, "three dodges chain into one counter (links %s)" % [_links])
		_check(_counter_hits >= 1, "the counter lands on it")
		_check(_down.size() >= 1, "a rally on the beat knocks it over")
		_check(_seen.get("exposed", false), "on its back it is Exposed")
		_check(_seen.get("carry", false), "and your string carries over to it")
	return _end()


func _end() -> bool:
	for a in _hold:
		Input.action_release(a)
	RenderingServer.render_loop_enabled = true
	print("SCARAB BOSS %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
