extends SceneTree
## Toad Leaper rework (Drayton, Dec 13 2026) and the two systems it needs.
## Usage: godot --headless --path . -s tools/qa/toad_test.gd
##   setup:     wind-ups, dodges, poise 3, a hidden throat weak spot
##   committed: a combo hold doesn't cut the tongue's wind-up; it does cut the swipe's
##   tongue:    standing in its line you're hit and pulled; sliding (crouched) under it is a counter
##   chain:     after the tongue it can go straight into a committed hop; without it the throat opens
##   swipe:     jumping over it is a counter and it skips back
##   chained:   a second dodge while a counter is ready restarts its window and adds a link
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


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
	_p.health_component._invuln = 0.0
	_p.velocity = Vector3.ZERO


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
		get_first_node_in_group("Dungeon").sandbox_spawn("toad", [])
		return false
	if _f == 56:
		_e = get_first_node_in_group("Enemy")
		_p.set_physics_process(false)
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		_place(4.0)
		var sm = _e.state_machine
		var tongue = sm.get_node("Tongue")
		var hop = sm.get_node("Hop")
		var swipe = sm.get_node("Swipe")
		_check("setup", is_equal_approx(tongue.windup, 1.2) and tongue.committed and tongue.dodged_by == ["dash", "slide"]
				and is_equal_approx(hop.windup, 1.2) and hop.dodged_by == ["jump", "dash"] and not hop.committed
				and is_equal_approx(swipe.windup, 1.2) and swipe.dodged_by == ["jump"]
				and is_equal_approx(_e.poise, 3.0) and _e.weak_hidden,
				"tongue %.1f %s, hop %.1f %s, swipe %.1f %s, poise %.1f" % [tongue.windup, tongue.dodged_by, hop.windup,
				hop.dodged_by, swipe.windup, swipe.dodged_by, _e.poise])
		sm.transition_to("Tongue")
		return false
	if _f == 70:                                     # mid wind-up
		var held: bool = _e.beat_hold(1.0, 1.0)
		_check("a hold doesn't cut the committed tongue", held and _state() == "Tongue" and _e.strike_in < 50.0,
				"held %s state %s strike_in %.2f" % [held, _state(), _e.strike_in])
		_e._hold_t = 0.0
		_e.state_machine.transition_to("Swipe")
		return false
	if _f == 80:
		_e.beat_hold(1.0, 1.0)
		_check("a hold still cuts the swipe", _state() != "Swipe", "state %s" % _state())
		_e._hold_t = 0.0
		_e._hold_cd = 0.0
		return false
	if _f == 90:
		# tongue, standing in its line: hit and pulled
		_reset()
		_place(4.0)
		_e.state_machine.transition_to("Tongue")
		var tongue = _e.state_machine.get_node("Tongue")
		tongue._track()
		var hp0: float = _p.health_component.health
		tongue._check_hit(tongue._len)
		_check("standing in the tongue's line: hit and pulled", _p.health_component.health < hp0 and _p.velocity.length() > 3.0,
				"damage %.1f pull %.1f len %.1f" % [hp0 - _p.health_component.health, _p.velocity.length(), tongue._len])
		# crouched (slid) under it, the slide just before: a counter, no damage
		_reset()
		_p._set_low(true)
		_m.movement("slide")
		tongue._under = false
		tongue._hit = false
		hp0 = _p.health_component.health
		tongue._check_hit(tongue._len)
		_check("sliding under the tongue: a counter", _p.health_component.health == hp0 and _m._counter_kind == "slide" and _m.armed,
				"damage %.1f counter '%s'" % [hp0 - _p.health_component.health, _m._counter_kind])
		_p._set_low(false)
		# chained into the hop
		_reset()
		tongue.chain_chance = 1.0
		tongue.finish()
		var hop = _e.state_machine.get_node("Hop")
		_check("the tongue can chain into a committed hop", _state() == "Hop" and hop.committed and hop.chained,
				"state %s committed %s (arc clear %s)" % [_state(), hop.committed, hop._arc_clear()])
		_e.beat_hold(1.0, 1.0)
		_check("a hold doesn't cut the chained hop", _state() == "Hop", "state %s" % _state())
		_e._hold_t = 0.0
		_e._hold_cd = 0.0
		return false
	if _f == 100:
		# without the hop: the throat opens
		_e.state_machine.transition_to("EnemyChase")
		_e.close_weak()
		_e.state_machine.transition_to("Tongue")
		var tongue = _e.state_machine.get_node("Tongue")
		tongue.chain_chance = 0.0
		tongue.finish()
		_check("without the hop, its throat opens", _e.weak_open() and _state() != "Hop", "open %s state %s" % [_e.weak_open(), _state()])
		_e.close_weak()
		# swipe: jump over it
		_reset()
		_place(2.0)
		_e.state_machine.transition_to("Swipe")
		_p.set_physics_process(true)
		_p.global_position += Vector3.UP * 1.2
		_p.velocity = Vector3.UP * 2.0
		return false
	if _f == 103:
		var swipe = _e.state_machine.get_node("Swipe")
		_m._last_move = "jump"
		_m._last_move_ago = 0.2
		var hp0: float = _p.health_component.health
		swipe._t = 0.0
		swipe.process(0.0)
		_check("jumping over the swipe: a counter, and it skips back", _p.health_component.health == hp0
				and _m._counter_kind == "jump" and _e._knock.length() > 10.0,
				"on floor %s damage %.1f counter '%s' knock %.1f" % [_p.is_on_floor(), hp0 - _p.health_component.health,
				_m._counter_kind, _e._knock.length()])
		_p.set_physics_process(false)
		# chained dodges: slide, then jump, then the counter
		_reset()
		_m._last_move = "slide"
		_m._last_move_ago = 0.0
		_m.try_dodge(["slide"])
		_m._armed_t = 1.0
		_m._last_move = "jump"
		_m._last_move_ago = 0.0
		var dodged: bool = _m.try_dodge(["jump"])
		_check("a second dodge restarts the counter's window", dodged and _m.armed and _m._armed_t == 0.0 and _m._chain_dodges == 1,
				"armed %s t %.2f chain %d" % [_m.armed, _m._armed_t, _m._chain_dodges])
		_m.streak = 2
		_m.press()
		_check("the counter adds a link for each dodge", _m.streak == 5 and _m._chain_dodges == 0,
				"streak %d (2 + timed 1 + two dodges)" % _m.streak)
		_done()
		return true
	if _f > 400:
		_check("finished", false)
		_done()
		return true
	return false


func _done() -> void:
	var failed := false
	for r in _results:
		print("TOAD ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
