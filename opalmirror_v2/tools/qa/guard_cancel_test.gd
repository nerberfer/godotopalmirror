extends SceneTree
## Guardian shield cancel (MeleeCombo.guard_cancel): raising the shield mid-swing.
## Usage: godot --headless --path . -s tools/qa/guard_cancel_test.gd
##   strike:   the strike can be cancelled too; before it lands, the counter fires that same step
##   recovery: a cancel in recovery lowers the weapon, keeps the streak for the perfect-block
##             window, and locks plain attacks as a missed click would (until MISS_DELAY after the cue)
##   perfect:  a perfect block in that window primes a block counter into the next chain step
##             (overriding the lock), and the click fires it as a timed step: the streak goes on
##   plain:    no perfect block: when the window runs out the string ends (streak 0)
##   wind-up:  a cancel during the wind-up counters into that same step
##   input:    pressing block mid-recovery raises the shield; a click with it up fires the counter
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _results: Array = []
var _stage := 0
var _streak_before := 0
var _step_before := 0
var _wait_f := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _place_dummy() -> void:
	var e = get_first_node_in_group("Enemy")
	if e == null:
		return
	var head := _p.get_node("Head") as Node3D
	var fwd := -head.global_transform.basis.z
	fwd.y = 0.0
	e.global_position = _p.global_position + fwd.normalized() * 1.6 + Vector3.DOWN * 0.95


## Click exactly on the cue for the next step, so the string keeps chaining.
func _on_beat_click() -> void:
	if _m.phase in ["active", "follow", "hold"] and _m._can_chain() and absf(_m.beat_in()) < 0.03 and not _m._buffered:
		_m.press()


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = true
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
		return false
	if _f == 55:
		_place_dummy()
		_m.cancel()
		_m.press()
		_stage = 1
		return false
	if _f > 900:
		_check("finished", false, "stage %d" % _stage)
		_done()
		return true
	match _stage:
		1:  # strike: can't cancel; then chain to step 2 and cancel in its recovery
			if _m.phase == "active" and _m.step_i == 0:
				var landed: bool = _m._hits > 0
				var step: int = _m.step_i
				var ok: bool = _m.guard_cancel(0.18)
				_m.perfect_block()
				var want: int = step + 1 if landed else step
				_check("the strike can be cancelled too", ok and _m.phase == "" and _m.armed and _m._armed_step == want,
						"ok=%s phase=%s armed_step=%d want=%d landed=%s" % [ok, _m.phase, _m._armed_step, want, landed])
				_m.cancel()
				_m._guard_lock = 0.0
				_m._guard_restart = false
				_m.press()
				_stage = 2
		2:
			_on_beat_click()
			if _m.step_i == 1 and _m.phase == "follow":
				_m.streak = maxi(_m.streak, 1)               # (a whiff on the dummy would reset it)
				_streak_before = _m.streak
				_step_before = _m.step_i
				var did: bool = _m.guard_cancel(0.18)
				var lock: float = _m._guard_lock
				_m.press()                                   # plain click during the lock: ignored
				_check("recovery cancel holds the string and locks attacks",
						did and _m.phase == "" and _m.streak == _streak_before and lock > 0.0 and lock <= _m.MISS_DELAY + 0.01 and not _m.armed,
						"did=%s phase=%s streak=%d lock=%.2f" % [did, _m.phase, _m.streak, lock])
				_m.perfect_block()
				_check("perfect block primes a counter into the next step",
						_m.armed and _m._counter_pending and _m._armed_step == _step_before + 1 and _m._guard_lock == 0.0,
						"armed=%s step=%d want=%d lock=%.2f" % [_m.armed, _m._armed_step, _step_before + 1, _m._guard_lock])
				_m.press()
				_check("the counter fires as a timed step and the streak goes on",
						_m.phase != "" and _m.step_i == _step_before + 1 and _m._perfect and _m.streak >= _streak_before,
						"phase=%s step=%d perfect=%s streak=%d" % [_m.phase, _m.step_i, _m._perfect, _m.streak])
				_stage = 3
		3:  # plain: cancel in recovery, no perfect block -> the string ends after the window
			if _m.phase in ["follow", "hold", "ret"]:
				_m.streak = maxi(_m.streak, 2)               # (the dummy may have been knocked out of reach)
				_m._running = true                           # (...so whether its combo timer is running is set here too)
				_m.time_left = 5.0
				_m.guard_cancel(0.18)
				_wait_f = _f + 20                            # ~0.33 s > 0.23 s window
				_stage = 4
		4:
			if _f == _wait_f:
				_check("no perfect block: back to the first swing, the combo itself goes on (combo timer)",
						_m.running() and _m.streak >= 2 and _m.step_i == 0 and not _m.armed,
						"streak=%d step=%d armed=%s" % [_m.streak, _m.step_i, _m.armed])
				_stage = 5
		5:  # wind-up: once the lock is over, start a swing and cancel it in its wind-up
			if _m._guard_lock <= 0.0 and _m.phase == "":
				var restart: bool = _m._guard_restart
				_m.press()
				if restart:
					_check("the first swing after a cancel is a miss restart", _m.phase == "wind" and _m._sloppy,
							"phase=%s sloppy=%s" % [_m.phase, _m._sloppy])
			elif _m.phase == "wind":
				var step: int = _m.step_i
				_m.guard_cancel(0.18)
				_m.perfect_block()
				_check("wind-up cancel counters into the same step", _m.armed and _m._armed_step == step,
						"armed=%s armed_step=%d step=%d" % [_m.armed, _m._armed_step, step])
				_m.cancel()
				_m._guard_lock = 0.0
				_m._guard_wait = 0.0
				_m.press()
				_stage = 6
		6:  # through the player's input: pressing block mid-recovery raises the shield
			if _m.phase in ["follow", "hold"]:
				Input.action_press("block")
				_wait_f = _f + 2
				_stage = 7
		7:
			if _f == _wait_f:
				_check("pressing block mid-recovery cancels the swing and raises the shield",
						_m.phase == "" and _p.blocking, "phase=%s blocking=%s" % [_m.phase, _p.blocking])
				_m.perfect_block()
				Input.action_press("attack")
				_wait_f = _f + 2
				_stage = 8
		8:
			if _f == _wait_f:
				Input.action_release("attack")
				Input.action_release("block")
				_check("clicking with the shield up fires the counter instead of a bash",
						_m.phase != "" and _m._perfect, "phase=%s perfect=%s" % [_m.phase, _m._perfect])
				_done()
				return true
	return false


func _done() -> void:
	var failed := false
	for r in _results:
		print("GUARD ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
