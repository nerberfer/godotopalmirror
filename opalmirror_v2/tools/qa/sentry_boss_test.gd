extends SceneTree
## The Unblinking Sentry (sentry_boss.tscn: SentryEyes, AbEyeVolley, AbEyeSweep, AbEyeGust, AbBlinded, EyeBeam), played with real
## key presses by sentry_bot.gd: a hit from close up shuts one open eye and brings the gust, which throws you to the wall
## unhurt; dodging your way in against the wind gets you to the next eye; an attack that hits throws you back; a hit from
## far off shuts nothing; the wind blows until the hit that shuts an eye; shut eyes still attack; all four shut leaves it Exposed and unguarded; it wakes a stage angrier; it dies clean.
## Also its place at the end of floor 2, from the floor's seed.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/sentry_boss_test.gd   (seed=N: another roll)
var _f := 0
var _game = null
var _p = null
var _e = null
var _eyes = null
var _bot = null
var _fails := 0
var _step := "play"
var _t0 := 0
var _state_was := ""
var _shut_was := 0
var _gust_from := 0.0
var _gust_hp := 0.0
var _farthest := 0.0
var _far_after := 99.0          # the least far a gust ever threw it
var _blinds := 0
var _hits := 0
var _hit_t := -1
var _thrown := 0                # hits that threw it back, of...
var _of := 0
var _wrong_hits := 0
var _hp := 0.0
var _ways := []                 # s from each gust to the next eye
var _dodged := []               # and the dodges it took
var _dodged_was := 0
var _blowing := false
var _lulls := 0                 # times the wind stopped with nothing having hit it
var _forced := 0                # attacks from shut eyes
var _seen := {}
var _clashes := 0               # two moves asked for at once
var _mixed := 0                 # shots during a sweep
var _early := 0                 # sweeps before it was ever blind
var _near := 0                  # shots let go from too close
var _spent := false
var _due := {0: 0, 3: 0}        # shots let go (sweeps aside) while the top or bottom eye was shut, by eye: which eyes shut is chance
var _own := {0: 0, 3: 0}        # ... and that eye's own among them
var _kinds := {}                # what each way in threw at it


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_check(LevelTheme.boss_for("sandstone", 2, 5) in LevelTheme.BOSSES.sandstone and LevelTheme.boss_for("sandstone", 1) == "",
		"a sandstone boss comes at the end of the second floor")
	_check(LevelTheme.boss_for("sandstone", 2, 77) == LevelTheme.boss_for("sandstone", 2, 77), "and a seed keeps its boss")


func _shut() -> int:
	return _eyes.state.count(1)


func _count() -> int:
	return _bot.dodges.slide + _bot.dodges.dash + _bot.dodges.jump


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		var sd := 4
		for a in OS.get_cmdline_user_args():
			if a.begins_with("seed="):
				sd = int(a.trim_prefix("seed="))
		seed(sd)
		_game.start_sandbox()
	if _f == 50:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("sentry_boss")
	if _f < 200:
		return false
	if _f == 200:
		_p = get_first_node_in_group("Player")
		var scenes: Dictionary = get_first_node_in_group("Dungeon").BOSS_SCENES
		_check(LevelTheme.BOSSES.sandstone.all(func(k): return scenes.has(k)), "every sandstone boss has a scene")
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
		_check(_e != null, "the boss stands in the pit")
		if _e == null:
			return _end()
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_hp = 1.0e6
		_eyes = _e.get_node("Eyes")
		_bot = load("res://tools/qa/sentry_bot.gd").new(_p, _e)
		_t0 = _f
		# a hit from far off
		var home: Vector3 = _p.global_position
		_p.global_position = _e.global_position + (home - _e.global_position).normalized() * 9.0 + Vector3.UP
		_e.take_hit(Attack.new(40.0, _p, 0.0))
		_check(_shut() == 0 and _e.health_component.health > _e.health_component.MaxHealth - 11.0, "a hit from far off shuts no eye, and its hide turns most of it")
		return false
	if _step == "end":
		return _f > _t0 and _end()
	var dist: float = _e.distance_to_player()
	var st := String(_e.state_machine.current_state.name)
	var h: float = _p.health_component.health
	# hits thrown back
	if h < _hp:
		if _step == "wrong":
			_wrong_hits += 1
		else:
			_hits += 1
		if st != "Blinded":
			_hit_t = _f + 1
		_p.health_component.health = 1.0e6
		_p.health_component.clear_invuln()
	_hp = 1.0e6
	if _f == _hit_t:
		_of += 1
		_thrown += int(_p.is_blown() or dist > 10.0)          # (at the wall there is no further back)
	if _blowing and _eyes.wind <= 0.0 and _shut() == _shut_was:
		_lulls += 1
	_blowing = _eyes.wind > 0.0
	var due := {}
	for s in _eyes.shots:
		if is_instance_valid(s) and s.eta(_p) < 0.2:
			due[_bot.move_for(s)] = true
	_clashes += int(due.size() > 1)
	_early += int(st == "Sweep" and _blinds == 0)
	for s in _eyes.shots:
		if not is_instance_valid(s) or _seen.has(s.get_instance_id()):
			continue
		_seen[s.get_instance_id()] = true
		_near += int("eye" in s and dist < _eyes.CLOSE - 0.4)     # (you ran on for a frame or two)
		_mixed += int(st == "Sweep" and "eye" in s)
		for i in _due:
			if "eye" in s and st != "Sweep" and _eyes.state[i] == 1:
				_due[i] += 1
				_own[i] += int(s.eye == "Eye%d" % i)
		if "eye" in s and _eyes.state[int(String(s.eye).trim_prefix("Eye"))] == 1:
			_forced += 1
			_kinds[_bot.move_for(s)] = true
	if _shut() != _shut_was:
		if _shut() > _shut_was:
			if _shut() - _shut_was > 1:
				_check(false, "two eyes shut at once")
			if _shut_was > 0:
				_far_after = minf(_far_after, _farthest)
				_ways.append(snappedf((_f - _gust_from) / 60.0, 0.1))
				_dodged.append(_count() - _dodged_was)
			_gust_from = _f
			_dodged_was = _count()
		_shut_was = _shut()
	# a gust
	if st == "Gust" and _state_was != "Gust" and _eyes.wind <= 0.0:      # (not the sweep handing back to it)
		_farthest = 0.0
		_gust_from = _f
		_dodged_was = _count()
	if st in ["Gust", "Sweep"]:
		_farthest = maxf(_farthest, dist)
	if st == "Gust" and _e.state_machine.current_state.phase == 1:
		_gust_hp = h
		if h < 1.0e6:
			_check(false, "the gust hurt")
	if st == "Blinded" and _state_was != "Blinded":
		_blinds += 1
		_check(_shut() == 4 and is_equal_approx(_e.hide_mult, 1.0) and _e.exposed(), "blind %d after %.1f s: Exposed, no hide (stage %d, hit %d times so far)" % [_blinds, (_f - _t0) / 60.0, _eyes.stage, _hits])
	if _state_was == "Blinded" and st != "Blinded":
		_check(_shut() == 0 and _eyes.stage == mini(_blinds, 2) and is_equal_approx(_e.hide_mult, _eyes.HIDE), "awake, every eye open, stage %d (health left %.0f of %.0f)" % [_eyes.stage, _e.health_component.health, _e.health_component.MaxHealth])
	_state_was = st
	_bot.tick()
	if _step == "play":
		if _e.health_component.health < _e.health_component.MaxHealth * 0.4:
			_e.health_component.health = _e.health_component.MaxHealth * 0.4      # (keep it alive for the rest of the test)
		if _blinds == 2 and st != "Blinded":
			print("        s from a gust to the next eye: %s, dodging %s; in all %s" % [str(_ways), str(_dodged), str(_bot.dodges)])
			_check(_far_after > 11.0, "every gust threw it to the wall (at least %.1f m away)" % _far_after)
			_check(_hits <= 7, "the right moves get you in nearly unhurt (%d hits)" % _hits)
			_check(_bot.dodges.values().min() > 0, "it needed every move")
			_check(_near == 0, "no shot from too close to dodge (%d)" % _near)
			_check(_early == 0 and _mixed > 0, "no sweep before the first blind, then sweeps with shots in between (%d)" % _mixed)
			_check(_clashes == 0, "never two moves at once (%d frames)" % _clashes)
			_check(_lulls == 0, "the wind never stopped before it was hit (%d times)" % _lulls)
			_step = "wrong"
			_t0 = _f
			_bot.wrong = true
			_shut_was = 0
		elif _f - _t0 > 60 * 150:
			_check(false, "stuck: state %s, eyes %s, %.1f m away" % [st, str(_eyes.state), dist])
			return _end()
	elif _step == "wrong" and _f - _t0 > 60 * 25:
		_check(_wrong_hits >= 3, "the wrong moves get you hit (%d times in %.0f s)" % [_wrong_hits, (_f - _t0) / 60.0])
		_check(_thrown == _of, "and every hit throws you back (%d of %d)" % [_thrown, _of])
		_check(_forced > 2 and _due.keys().all(func(i): return _own[i] > 0 or _due[i] < 9), "shut eyes still attack (%d shots, %s; top and bottom %s of %s let go while shut)" % [_forced, str(_kinds.keys()), str(_own), str(_due)])
		_step = "idle"
		_t0 = _f
		_bot.wrong = false
		_bot.swing = false
	elif _step == "idle":
		var ph: int = _e.state_machine.current_state.phase if st == "Gust" else -1
		_spent = _spent or ph == 3
		if not (_spent and ph == 1) and _f - _t0 < 60 * 40:
			return false
		_check(_spent and ph == 1, "standing at its foot without hitting it gets you blown out again (%.0f s)" % ((_f - _t0) / 60.0))
		_e.hide_mult = 1.0
		_e.health_component.health = 1.0
		_e.take_hit(Attack.new(500.0, _p, 0.0))
		_check(_e.is_dead and _p.headwind == Vector3.ZERO, "it dies, and the wind with it")
		_bot.let_go()
		_step = "end"
		_t0 = _f + 30
	return false


func _end() -> bool:
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
