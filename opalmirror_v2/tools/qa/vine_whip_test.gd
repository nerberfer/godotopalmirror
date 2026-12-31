extends SceneTree
## Vine Lasher High-low whip (Drayton, Dec 20 2026; AbVineWhip).
## Usage: godot --headless --path . -s tools/qa/vine_whip_test.gd
##   setup:     committed, WIND_STD wind-up, poise 4, the latch reaches in to where the whip stops
##   committed: a combo hold doesn't cut its wind-up
##   stand:     standing in front you're hit by both sweeps
##   jump/slide: jumping the low sweep is a counter, sliding under the high one is another
##   wrong:     jumping the high sweep or crouching under the low one doesn't help
##   dash out:  a dash out of the swept area is an exit counter
##   reach:     the vines sweep to ~7 m, so a step back 6 m out doesn't clear it; running clean out early is safe
##   order:     high first works the same way round (slide, then jump)
##   windows:   a jump up to 0.8 s early (still in the air) or just off the ground counts; a slide up to 0.6 s early
##   timing:    strike_in falls to the moment the edge reaches you
##   bite:      then it bites the floor: stuck, not Exposed (longer while held), then rips free
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _w = null
var _results: Array = []
var _heard: Dictionary = {}


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func _place(dist: float) -> void:
	_e.global_position = _p.global_position + _fwd() * dist + Vector3.DOWN * 1.0
	_e.velocity = Vector3.ZERO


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
	_e.close_weak()


func _move(kind: String) -> void:
	if kind == "dash":
		_p._dash_ago = 0.05
		_p.health_component.grant_dash_invuln(0.15)
	if kind == "slide":
		_p._set_low(true)
	_m.movement(kind)


## Step the whip until `t` s into it (or it ends).
func _run(t: float) -> void:
	for i in 600:
		if _state() != "Whip" or _w._t >= t:
			return
		_w.process(0.02)


func _start(dist: float, high_first: bool = false) -> float:
	_reset()
	_place(dist)
	_e.state_machine.transition_to("Whip")
	_w._high_first = high_first                      # enter() picks the order at random
	_w.dodged_by.assign(["slide" if high_first else "jump"])
	return _p.health_component.health


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	var sfx := root.get_node_or_null("Sfx")
	if sfx != null and not sfx.played.is_connected(_on_sound):
		sfx.played.connect(_on_sound)
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.enemy_holds = true                 # (its hold checks are about the rules before Dec 28 2026; fight_pace_test has today's)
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
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		var sm = _e.state_machine
		_w = sm.get_node("Whip")
		var snare = sm.get_node("Latch")
		_check("setup", String(_w.get_script().resource_path).ends_with("ab_vine_whip.gd") and _w.committed and is_equal_approx(_w.windup, 1.2) and is_equal_approx(_e.poise, 4.0)
				and snare.min_range <= _w.max_range and sm.get_node_or_null("Lash") == null,
				"windup %.1f poise %.1f whip to %.1f latch from %.1f" % [_w.windup, _e.poise, _w.max_range, snare.min_range])
		_start(2.0)
		_run(0.4)
		var held: bool = _e.beat_hold(1.0, 1.0)
		_check("a hold doesn't cut the committed whip", held and _state() == "Whip", "held %s state %s" % [held, _state()])
		_cases()
		return false
	if _f == 60:
		_done()
	return false


func _cases() -> void:
	var t_low: float = _w._t_first
	var t_high: float = _w._t_second
	var sweep: float = _w.SWEEP
	# standing: both sweeps land
	var hp0 := _start(2.0)
	_run(t_low + sweep)
	var after_low: float = _p.health_component.health
	_p.health_component.clear_invuln()
	_run(t_high + sweep)
	_check("standing: the low sweep hits", after_low < hp0, "damage %.1f" % (hp0 - after_low))
	_check("standing: the high sweep hits", _p.health_component.health < after_low,
			"damage %.1f" % (after_low - _p.health_component.health))
	# timing: strike_in counts down to the edge reaching you (mid-sweep, straight ahead)
	_start(2.0)
	_run(t_low - 0.2)
	var si0: float = _e.strike_in
	_check("strike_in counts to the low edge reaching you", absf(si0 - (0.2 + sweep * 0.5)) < 0.05,
			"%.2f s, expected %.2f" % [si0, 0.2 + sweep * 0.5])
	_e.state_machine.transition_to("EnemyKite")
	# jump the low, slide under the high
	hp0 = _start(2.0)
	_run(t_low + sweep * 0.5 - 0.15)
	_move("jump")
	_p.global_position.y += 0.8
	_run(t_low + sweep)
	_p.global_position.y -= 0.8
	var jumped: String = _m._counter_kind
	_check("jumping the low sweep: a counter", _p.health_component.health == hp0 and jumped == "jump",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, jumped])
	_m.cancel()
	_m._last_move = ""
	_m._counter_kind = ""
	_m._counter_pending = false
	_run(t_high + sweep * 0.5 - 0.15)
	_move("slide")
	_run(t_high + sweep)
	_check("sliding under the high sweep: a counter", _p.health_component.health == hp0 and _m._counter_kind == "slide",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_p._set_low(false)
	# the bite: stuck, not Exposed, longer while held, then it rips free
	_run(_w._t_bite + 0.05)
	_check("then it bites the floor: stuck, not Exposed", _state() == "Whip" and _w._phase == _w.Phase.STUCK and not _e.exposed(),
			"state %s phase %d exposed %s" % [_state(), _w._phase, _e.exposed()])
	var bite_t: float = _w._t
	_e._hold_t = 1.0
	_run(bite_t + _w.STUCK + 0.1)
	_check("a hold keeps it stuck", _w._phase == _w.Phase.STUCK, "phase %d" % _w._phase)
	_e._hold_t = 0.0
	_run(bite_t + 10.0)
	_check("it rips free and the attack ends", _state() != "Whip", "state %s" % _state())
	# the wrong move for each height
	hp0 = _start(2.0)
	_run(t_low + sweep * 0.5 - 0.15)
	_move("slide")
	_run(t_low + sweep)
	_check("crouching under the low sweep doesn't help", _p.health_component.health < hp0 and _m._counter_kind == "",
			"damage %.1f" % (hp0 - _p.health_component.health))
	_p._set_low(false)
	_p.health_component.clear_invuln()
	var hp1: float = _p.health_component.health
	_run(t_high + sweep * 0.5 - 0.15)
	_move("jump")
	_p.global_position.y += 0.6
	_run(t_high + sweep)
	_p.global_position.y -= 0.6
	_check("a small hop into the high sweep doesn't help", _p.health_component.health < hp1,
			"damage %.1f" % (hp1 - _p.health_component.health))
	_e.state_machine.transition_to("EnemyKite")
	# dash out of the swept area just before it arrives: an exit counter
	hp0 = _start(5.5)
	_run(t_low + sweep * 0.5 - 0.15)
	_move("dash")
	_p.global_position -= _fwd() * 2.4
	_run(t_low + sweep)
	_check("dashing out of the low sweep: an exit counter", _p.health_component.health == hp0 and _m._counter_kind == "dash",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_p.global_position += _fwd() * 2.4
	_e.state_machine.transition_to("EnemyKite")
	# the vines reach: standing 6 m out, a step back after the lock doesn't clear the low sweep
	hp0 = _start(6.0)
	_run(t_low - 0.1)
	_p.global_position -= _fwd() * 0.6
	_run(t_low + sweep)
	_check("6 m out, a step back still gets swept", _p.health_component.health < hp0,
			"damage %.1f" % (hp0 - _p.health_component.health))
	_p.global_position += _fwd() * 0.6
	_e.state_machine.transition_to("EnemyKite")
	# running clean out of reach in the wind-up: safe, no counter
	hp0 = _start(5.0)
	_run(0.6)
	_p.global_position -= _fwd() * 3.0
	_run(t_high + sweep)
	_check("running out of reach early: safe, no counter", _p.health_component.health == hp0 and _m._counter_kind == "",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_p.global_position += _fwd() * 3.0
	_e.state_machine.transition_to("EnemyKite")
	# timing (Drayton, Dec 20 2026: the jump and slide dodges didn't register consistently): an early jump still
	# in the air, a jump just off the ground and a slide still under the high line all count; a crouch long after
	# its slide is safe but gives nothing
	for c in [[0.6, 1.0, "early jump (0.6 s), high in the air"], [0.15, 0.58, "late jump (0.15 s), just clear"]]:
		hp0 = _start(2.0)
		_run(t_low + sweep * 0.5 - 0.1)
		_move("jump")
		_m._last_move_ago = c[0]                     # the test's clock doesn't run between steps: set the age
		_p.global_position.y += c[1]
		_run(t_low + sweep)
		_p.global_position.y -= c[1]
		_check(c[2] + ": a counter", _p.health_component.health == hp0 and _m._counter_kind == "jump",
				"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
		_e.state_machine.transition_to("EnemyKite")
	for c in [[0.5, "jump", "early slide (0.5 s), still under: a counter"], [1.0, "", "crouching long after a slide: safe, no counter"]]:
		hp0 = _start(2.0, true)
		_run(t_low + sweep * 0.5 - 0.1)
		_move("slide")
		_m._last_move_ago = c[0]
		_run(t_low + sweep)
		var want: String = "slide" if c[1] != "" else ""
		_check("high sweep, " + c[2], _p.health_component.health == hp0 and _m._counter_kind == want,
				"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
		_p._set_low(false)
		_e.state_machine.transition_to("EnemyKite")
	# another storey (Codex review, Dec 2026): 8 m above it a jump earned the low sweep's counter, and 8 m below
	# a slide counted as ducking the high one; neither is in its reach, so no hit, no counter, no strike_in
	for c in [[8.0, false, "jump", "8 m above, jumping the low sweep"], [-8.0, true, "slide", "8 m below, sliding at the high sweep"]]:
		hp0 = _start(2.0, c[1])
		_p.global_position.y += c[0]
		_run(t_low - 0.2)
		var si_far: float = _e.strike_in
		_run(t_low + sweep * 0.5 - 0.1)
		_move(c[2])
		_run(t_low + sweep)
		_p.global_position.y -= c[0]
		_check(c[3] + ": not in reach", _p.health_component.health == hp0 and _m._counter_kind == "" and si_far > 50.0,
				"damage %.1f counter '%s' strike_in %.2f" % [hp0 - _p.health_component.health, _m._counter_kind, si_far])
		_p._set_low(false)
		_e.state_machine.transition_to("EnemyKite")
	# high first: slide under the first sweep, then jump the low one
	hp0 = _start(2.0, true)
	_run(t_low + sweep * 0.5 - 0.15)
	_move("slide")
	_run(t_low + sweep)
	_check("high first: sliding under the first sweep counters", _p.health_component.health == hp0 and _m._counter_kind == "slide",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_p._set_low(false)
	_m.cancel()
	_m._last_move = ""
	_m._counter_kind = ""
	_m._counter_pending = false
	_run(t_high + sweep * 0.5 - 0.15)
	_move("jump")
	_p.global_position.y += 0.8
	_run(t_high + sweep)
	_p.global_position.y -= 0.8
	_check("high first: then jumping the low sweep counters", _p.health_component.health == hp0 and _m._counter_kind == "jump",
			"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
	_e.state_machine.transition_to("EnemyKite")
	hp0 = _start(2.0, true)
	_run(t_low + sweep)
	var after_hi: float = _p.health_component.health
	_p.health_component.clear_invuln()
	_run(t_high + sweep)
	_check("high first, standing: both sweeps hit", after_hi < hp0 and _p.health_component.health < after_hi,
			"damage %.1f then %.1f" % [hp0 - after_hi, after_hi - _p.health_component.health])
	_e.state_machine.transition_to("EnemyKite")
	_reset()                                         # left running, its order as enter() picked: _done checks the clip
	_place(2.0)
	_e.state_machine.transition_to("Whip")

func _on_sound(sname: String) -> void:
	if sname.begins_with("vine_"):
		_heard[sname] = true


func _done() -> void:
	var clip: String = _e.model._clip if _e.model else ""
	var want := ("whip_h" if _w._high_first else "whip_") + ("r" if _w._side > 0.0 else "l")
	_check("the model plays its whip clip", clip == want, "clip '%s', expected '%s'" % [clip, want])
	_check("the bite chomps", _heard.has("vine_chomp"), str(_heard.keys()))
	var failed := false
	for r in _results:
		print("WHIP ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
