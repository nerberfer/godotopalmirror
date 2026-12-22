extends SceneTree
## Vine Lasher Latch (Drayton, Dec 20 2026; AbVineLatch, replaces the Snare).
## Usage: godot --headless --path . -s tools/qa/vine_latch_test.gd
##   setup:    committed, WIND_STD wind-up, no way through, the Snare is gone, it starts where the whip's reach ends
##   stand:    standing 8 m out, the head bites you and yanks you back toward the plant
##   strafe:   walking sideways the whole time doesn't clear it (it turns after you)
##   dash:     dashing at it as it arrives doesn't help
##   walked:   a late dash on along your walk, out of its line, is an exit counter
##   early:    a dash too early is followed
##   slide:    a slide doesn't help
##   immune:   bitten while still immune from an earlier hit, or fully blocked: no hold, no yank
##   exit:     a late dash sideways out of its locked line is an exit counter
##   timing:   strike_in counts down to the head reaching you
##   model:    the model plays its latch clip and the vine stretches out to the head (VineReach)
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _l = null
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func _state() -> String:
	return String(_e.state_machine.current_state.name) if _e.state_machine.current_state else ""


func _reset() -> void:
	_m.cancel()
	_m._last_move = ""
	_m._counter_kind = ""
	_m._counter_pending = false
	_p._set_low(false)
	_p.health_component.clear_invuln()
	_p.velocity = Vector3.ZERO
	_e._hold_t = 0.0
	_e._hold_cd = 0.0


func _move(kind: String) -> void:
	if kind == "dash":
		_p._dash_ago = 0.05
		_p.health_component.grant_dash_invuln(0.15)
	if kind == "slide":
		_p._set_low(true)
	_m.movement(kind)


var _home := Vector3.ZERO

## A flat, open floor far from the sandbox's random layout (walls and pillars stopped the head in some
## runs), as in wisp_test.
const ARENA := Vector3(400.0, 40.0, 400.0)
func _arena() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	cs.shape = box
	body.add_child(cs)
	current_scene.add_child(body)
	body.global_position = ARENA

func _start(dist: float) -> float:
	_reset()
	_p.global_position = _home
	_e.global_position = _home + _fwd() * dist + Vector3.DOWN * 1.0
	_e.velocity = Vector3.ZERO
	_e.state_machine.transition_to("Latch")
	return _p.health_component.health


## Step the lunge until the head reaches you or misses (bounded): its ETA varies with the vine's pose
## at launch, so a fixed time made the test flaky (Codex review, Dec 2026).
func _run_lunge(limit: float = 1.5) -> float:
	var el := 0.0
	while el < limit and _state() == "Latch" and _l._phase <= _l.Phase.LUNGE:
		_l.process(0.02)
		el += 0.02
	return el


## Step the latch; `walk` moves you sideways at run speed; `act` is called each step with the step's strike_in.
func _run(t: float, walk: float = 0.0, act: Callable = Callable()) -> void:
	var start: float = Time.get_ticks_msec()
	var el := 0.0
	while el < t and _state() == "Latch":
		_l.process(0.02)
		el += 0.02
		if walk != 0.0:
			_p.global_position += _side() * walk * 0.02
		if act.is_valid():
			act.call(_e.strike_in)


## Walk sideways (`way`), dash on that way once the head is `at` s off (10 m/s for 0.24 s, as the player's), walk on.
func _dash_run(way: float, at: float) -> void:
	var dash := [-1.0]
	var el := 0.0
	while el < 1.8 and _state() == "Latch" and _l._phase <= _l.Phase.LUNGE:
		if dash[0] < 0.0 and _l._phase == _l.Phase.LUNGE and _e.strike_in < at:
			dash[0] = 0.0
			_move("dash")
		_m._last_move_ago += 0.02 if dash[0] >= 0.0 else 0.0
		_l.process(0.02)
		el += 0.02
		var v := 6.2
		if dash[0] >= 0.0:
			dash[0] += 0.02
			v = 10.0 if dash[0] <= 0.24 else 6.2
		_p.global_position += _side() * way * v * 0.02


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
		_game.god = false
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("lasher", [])
		return false
	if _f == 56:
		_e = get_first_node_in_group("Enemy")
		_p.set_physics_process(false)
		_arena()
		_home = ARENA + Vector3(0.0, 1.5, 10.0)
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		var sm = _e.state_machine
		_l = sm.get_node("Latch")
		var whip = sm.get_node("Whip")
		_check("setup", String(_l.get_script().resource_path).ends_with("ab_vine_latch.gd") and _l.committed
				and is_equal_approx(_l.windup, 1.2) and _l.dodged_by == [] and sm.get_node_or_null("Snare") == null
				and _l.min_range <= whip.max_range,
				"windup %.1f dodged_by %s latch from %.1f whip to %.1f" % [_l.windup, _l.dodged_by, _l.min_range, whip.max_range])
		_cases()
		return false
	if _f == 60:
		_done()
	return false


func _cases() -> void:
	var w: float = _l.windup
	# standing: bitten and yanked toward the plant
	var hp0 := _start(8.0)
	_run(w + 0.04)
	var si: float = _e.strike_in
	var took: float = _run_lunge()
	# (the ETA itself varies with the vine's pose at launch, ~0.2-0.5 s: check it against the real arrival)
	_check("strike_in counts to the head reaching you", si > 0.1 and si < 0.7 and absf(took - si) < 0.1,
			"%.2f s at launch, reached you after %.2f s" % [si, took])
	var dmg: float = hp0 - _p.health_component.health
	_check("standing 8 m out: bitten", dmg > 0.0 and _l._phase == _l.Phase.HELD, "damage %.1f phase %d" % [dmg, _l._phase])
	var r = _l._reach[_l._v] if _l._v < _l._reach.size() else null
	_check("the vine stretches out to the head", r != null and r.influence > 0.99 and r.target.distance_to(_l._head) < 0.01,
			"reach %s" % r)
	_run(_l.HOLD + 0.02)
	var toward: Vector3 = (_e.global_position - _p.global_position)
	toward.y = 0.0
	_check("then yanks you toward the plant", _p.velocity.dot(toward.normalized()) > 10.0, "velocity %s" % _p.velocity)
	_run(2.0)
	_check("and the attack ends", _state() != "Latch", "state %s" % _state())
	_p.velocity = Vector3.ZERO
	# strafing: it turns after you
	hp0 = _start(8.0)
	_run(w - 0.3)
	_run(1.3, 6.2)                                   # from just before it strikes
	_check("walking sideways doesn't clear it", _p.health_component.health < hp0, "damage %.1f" % (hp0 - _p.health_component.health))
	_e.state_machine.transition_to("EnemyKite")
	# dashing at it as it arrives: bitten
	hp0 = _start(8.0)
	_run(w)
	var dashed := [false]
	_run(1.0, 0.0, func(s: float):
		if not dashed[0] and s < 0.12:
			dashed[0] = true
			_move("dash"))
	_check("a dash through the head doesn't help", dashed[0] and _p.health_component.health < hp0 and _m._counter_kind == "",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_run(2.0)
	_p.velocity = Vector3.ZERO
	# walking sideways, then a real dash's worth of ground the same way, 0.25 s before it lands: an exit counter
	for way in [1.0, -1.0]:
		hp0 = _start(8.0)
		_run(w - 0.3, 0.0)
		_dash_run(way, 0.25)
		_check("walking %s, a late dash on that way: an exit counter" % ("right" if way > 0.0 else "left"),
				_p.health_component.health == hp0 and _m._counter_kind == "dash",
				"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
		_run(2.0)
	# too early: it turns after you
	for _try in 8:                                   # (the vine's pose at launch decides how long it flies: a long one)
		hp0 = _start(11.0)
		_run(w + 0.04)
		if _e.strike_in > 0.5:
			break
		_run(2.0)
	_dash_run(1.0, 0.62)
	_check("a dash too early doesn't counter", _m._counter_kind == "", "damage %.1f" % (hp0 - _p.health_component.health))
	_run(2.0)
	_p.velocity = Vector3.ZERO
	# a slide doesn't help
	hp0 = _start(8.0)
	_run(w)
	var slid := [false]
	_run(1.0, 0.0, func(s: float):
		if not slid[0] and s < 0.12:
			slid[0] = true
			_move("slide"))
	_check("a slide doesn't help", _p.health_component.health < hp0 and _m._counter_kind == "",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_p._set_low(false)
	_run(2.0)
	_p.velocity = Vector3.ZERO
	# still immune from an earlier hit: the bite does nothing, so no hold and no yank (Codex review)
	hp0 = _start(8.0)
	_run(w)
	_p.health_component._invuln = 2.0
	_run_lunge()
	var held := [_l._phase == _l.Phase.HELD]
	_run(1.5, 0.0, func(_s: float):
		if _l._phase == _l.Phase.HELD:
			held[0] = true)
	_check("immune after a hit: no hold, no yank", _p.health_component.health == hp0 and not held[0] and _p.velocity.length() < 1.0,
			"damage %.1f held %s vel %s" % [hp0 - _p.health_component.health, held[0], _p.velocity])
	_run(2.0)
	_p.velocity = Vector3.ZERO
	# fully blocked (a perfect block or Ward soaks it): no hold, no yank either
	hp0 = _start(8.0)
	var hook: Callable = _p.health_component.block_hook
	_p.health_component.block_hook = func(_a): return null
	_run(w)
	_run_lunge()
	var held_b := [_l._phase == _l.Phase.HELD]
	_run(1.5, 0.0, func(_s: float):
		if _l._phase == _l.Phase.HELD:
			held_b[0] = true)
	_p.health_component.block_hook = hook
	_check("fully blocked: no hold, no yank", _p.health_component.health == hp0 and not held_b[0] and _p.velocity.length() < 1.0,
			"damage %.1f held %s vel %s" % [hp0 - _p.health_component.health, held_b[0], _p.velocity])
	_run(2.0)
	_p.velocity = Vector3.ZERO
	# a late dash sideways out of its locked line: an exit counter
	hp0 = _start(8.0)
	_run(w)
	var out := [false]
	_run(1.0, 0.0, func(s: float):
		if not out[0] and s < 0.12:
			out[0] = true
			_move("dash")
			_p.global_position += _side() * 2.4)
	_check("a late dash out of its line: an exit counter", _p.health_component.health == hp0 and _m._counter_kind == "dash",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_run(2.0)
	_start(8.0)                                      # left running: _done checks the model's clip


func _done() -> void:
	var clip: String = _e.model._clip if _e.model else ""
	_check("the model plays its latch clip", clip == "latch_%d" % _l._v, "clip '%s'" % clip)
	var failed := false
	for r in _results:
		print("LATCH ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
