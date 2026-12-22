extends SceneTree
## The Unblinking Sentry (sentry_boss.tscn: SentryEyes, AbEyeVolley, AbEyeSweep, AbBlinded, EyeBeam): it is placed at the
## end of floor 2 from the floor's seed; a scripted player in its pit dodges every shot with the move its eye's height
## asks for, which marks the eye; any hit shuts the marked ones; a hit loses the marks and opens one again; all four
## shut blind it (Exposed, full damage), longer the more were shut at once; it wakes with a ring, a stage angrier. Then the
## wrong move for each height gets hit, and it dies clean.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/sentry_boss_test.gd
var _f := 0
var _game = null
var _p = null
var _e = null
var _eyes = null
var _fails := 0
var _step := ""
var _at := Vector3.ZERO
var _judged := []                 # [result, eye]
var _seen := {}                   # state -> frames in it
var _wrong := false               # make the wrong move for every shot
var _mark_most := 0
var _t := 0
var _low_t := 0
var _up_t := 0
var _done_shots := {}
var _stage_t := 0
var _hits := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _state() -> String:
	return String(_e.state_machine.current_state.name)


## (Untyped: a -s script naming the game's classes compiles them before the autoloads exist.)
func _is_beam(s) -> bool:
	return s.get_script() != null and String(s.get_script().resource_path).ends_with("eye_beam.gd")


## 0 high, 1 middle, 2 low (SentryEyes.Kind).
func _eta(s) -> float:
	return s.eta(_p) - (0.15 if _kind_of(s) == 1 and not _is_beam(s) else 0.0)      # (a bolt's is to your middle)


func _kind_of(s) -> int:
	if _is_beam(s):
		return s.kind
	if "height" in s:
		return 2 if s.height < 0.8 else 0
	return 1


## Move as a player would, a moment before each shot arrives.
func _dance() -> void:
	_low_t -= 1
	_up_t -= 1
	if _low_t == 0:
		_p._set_low(false)
	_p.global_position = _at + Vector3.UP * (1.1 if _up_t > 0 else 0.0)
	var ring = _e.state_machine.get_node("Blinded")._wave
	if is_instance_valid(ring) and ring.time_to_contact(_p) < 0.1 and _up_t < 0:
		_up_t = 20                       # over the ring it wakes with
		_p.melee.movement("jump")
	for s in _eyes.shots:
		if not is_instance_valid(s) or (_is_beam(s) and not s.live) or _eta(s) > 0.1:
			continue
		var id: int = s.get_instance_id()
		if _f - int(_done_shots.get(id, -99)) < 20:
			continue
		_done_shots[id] = _f
		var move: String = ["slide", "dash", "jump"][_kind_of(s)]
		if _wrong:
			move = ["jump", "slide", "dash"][_kind_of(s)]
		if move == "slide":
			_p._set_low(true)
			_low_t = 14
		elif move == "jump" and not _wrong:
			_up_t = 14
		_p.melee.movement(move)


func _initialize() -> void:
	_check(LevelTheme.boss_for("sandstone", 2, 5) in LevelTheme.BOSSES.sandstone and LevelTheme.boss_for("sandstone", 1) == "",
		"a sandstone boss comes at the end of the second floor")
	_check(LevelTheme.boss_for("sandstone", 2, 77) == LevelTheme.boss_for("sandstone", 2, 77), "and a seed keeps its boss")


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_sandbox()
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		get_first_node_in_group("Dungeon").sandbox_boss_pit("sentry_boss")
		return false
	if _f < 200:
		return false
	if _f == 200:
		_p = get_first_node_in_group("Player")
		var scenes: Dictionary = get_first_node_in_group("Dungeon").BOSS_SCENES
		_check(LevelTheme.BOSSES.sandstone.all(func(k): return scenes.has(k)), "every sandstone boss has a scene")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.remove_from_group("Enemy")
				n.queue_free()
		_check(_e != null and _e.boss, "the boss stands in the pit")
		if _e == null:
			return _end()
		_eyes = _e.get_node("Eyes")
		_e.health_component.MaxHealth = 1.0e6
		_e.health_component.health = 1.0e6
		_p.set_physics_process(false)
		var d: Vector3 = _p.global_position - _e.global_position
		d.y = 0.0
		_at = _e.global_position + d.normalized() * 6.0 + Vector3.UP * 1.0
		_p.global_position = _at
		_step = "stage"
		_e.state_machine.transition_to("EnemyChase")
		_check(is_equal_approx(_e.hide_mult, _eyes.HIDE) and _e.boss_marks.size() == 4, "its hide is up and its four eyes are on the boss bar")
		_stage_t = _f
		return false
	if _step == "end":
		return _f > _t and _end()
	_seen[_state()] = int(_seen.get(_state(), 0)) + 1
	if _f - _stage_t > 60 * 60:
		_check(false, "stuck in step %s (state %s, eyes %s)" % [_step, _state(), str(_eyes.state)])
		return _end()
	var h: float = _p.health_component.health
	if h < 1.0e6:
		_hits += 1
		_p.health_component.health = 1.0e6
		_p.health_component.clear_invuln()
	_dance()
	match _step:
		"stage":                         # dodge everything; spend the marks when the attack is over
			_mark_most = maxi(_mark_most, _eyes.marked())
			for i in 4:
				if _eyes.state[i] == 2 and _state() != "Blinded" and _eyes.flare[i] > 0.0:
					_check(false, "a shut eye blazes")
			if _state() == "Blinded":
				_check(_hits == 0, "stage %d: every shot dodged with its eye's own move (hit %d times), blind after %.1f s, at most %d marked at once"
						% [_eyes.stage, _hits, (_f - _stage_t) / 60.0, _mark_most])
				_check(_e.exposed() and is_equal_approx(_e.hide_mult, 1.0) and _live_shots() == 0, "blind: Exposed, no hide, its shots gone out")
				_step = "blind"
				_t = _f
			elif _state() == "EnemyChase" and _eyes.marked() > 0:
				var swing := Attack.new(1.0, _p, 0.0)      # (a plain swing: no counter needed)
				swing.slashed = true
				_e.take_hit(swing)
		"blind":
			if _eyes.stage > _seen.get("stage", 0):
				_seen["stage"] = _eyes.stage
				print("        it lay open %.1f s" % ((_f - _t) / 60.0))
			if _state() != "Blinded":
				_check(_eyes.state.count(0) == 4 and _eyes.stage > 0 and is_equal_approx(_e.hide_mult, _eyes.HIDE), "awake again, every eye open, stage %d" % _eyes.stage)
				_check(not _e.exposed(), "and no longer Exposed")
				_hits = 0
				_mark_most = 0
				_stage_t = _f
				var turns := int(_seen.get("turns", 0)) + 1
				_seen["turns"] = turns
				_step = "stage" if turns < 3 else "slip"
				if _step == "slip":
					_check(int(_seen.get("Volley", 0)) > 0 and int(_seen.get("Sweep", 0)) > 0, "it used volleys and sweeps")
		"slip":                          # shut one eye, mark another, then get hit
			_eyes.begin_attack()
			_eyes.on_judged("dodge", 1)
			_eyes.shut_marked()
			_eyes.on_judged("dodge", 2)
			var ok: bool = _eyes.state == [0, 2, 1, 0]
			_eyes.on_judged("hit", 0)
			_check(ok and _eyes.state == [0, 0, 0, 0], "a hit loses the marks and opens a shut eye again")
			_eyes.on_judged("dodge", 1)
			_e.take_hit(Attack.new(10.0, _p, 0.0))
			_check(_eyes.state[1] == 2, "a spell's hit shuts a marked eye too")
			_eyes.on_judged("hit", 0)
			_check(_eyes.state[1] == 2, "but only one eye slips an attack")
			var hp: float = _e.health_component.health
			_e.take_hit(Attack.new(100.0, _p, 0.0))
			_check(hp - _e.health_component.health < 40.0, "its hide turns most of a blow (%.0f of 100)" % (hp - _e.health_component.health))
			_wrong = true
			_hits = 0
			_judged.clear()
			_eyes.state.fill(0)
			_step = "wrong"
			_stage_t = _f
			_seen.erase("Volley")
			_seen.erase("Sweep")
			for s in _eyes.shots:
				if is_instance_valid(s):
					s.judged.connect(func(r): _judged.append(r))
		"wrong":
			_mark_most = maxi(_mark_most, _eyes.marked())
			if _f - _stage_t > 60 * 22:
				_check(_hits >= 6 and _eyes.marked() == 0 and _mark_most == 0, "the wrong move for each eye gets you hit (%d times) and marks nothing (%d)" % [_hits, _mark_most])
				_wrong = false
				_e.health_component.health = 1.0
				_e.hide_mult = 1.0
				_e.take_hit(Attack.new(500.0, _p, 0.0))
				_check(_e.is_dead, "it dies")
				_step = "end"
				_t = _f + 30
	return false


func _live_shots() -> int:
	var n := 0
	for c in _e.get_parent().get_children():
		if (_is_beam(c) or (c.get_script() and String(c.get_script().resource_path).ends_with("sand_arc.gd"))) and not c.is_queued_for_deletion():
			n += 1
	return n


func _end() -> bool:
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
