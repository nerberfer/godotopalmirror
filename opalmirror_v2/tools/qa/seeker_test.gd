extends SceneTree
## Spore Puffer seeker spores (Drayton, Dec 20 2026; they replace its triple pod volley).
## Usage: godot --headless --path . -s tools/qa/seeker_test.gd
##   wind-up:   Seekers winds up for WIND_STD (1.2 s) and is committed
##   launch:    three seekers come out of the mouth
##   speed:     hunting, they fly faster than you run (6.2 m/s)
##   dodge:     dashing at the puffer just before the first arrives: no damage, a dash counter,
##              "Dash dodge  Counter!" by the reticle
##   no orbit:  any it missed come back and land (or pop) instead of circling you
##   sidestep:  stepping 2.5 m aside at the last moment: the seeker misses, turns and comes back
##   hit:       standing still they hit you, as a small puff with no lingering cloud
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []
var _phase := 0
var _t := 0.0
var _hp0 := 0.0
var _pop := ""
var _top_speed := 0.0
var _side_seeker = null
var _side_t := -1.0
var _came_back := false
var _dash_t := -1.0
var _dash_checked := false


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _done() -> void:
	for r in _results:
		print("SEEKER " + r)
	quit(1 if _results.any(func(r): return r.begins_with("FAIL")) else 0)


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _look_at_puffer() -> void:
	var to: Vector3 = _e.global_position - _p.global_position
	to.y = 0.0
	var hd := _p.get_node("Head") as Node3D
	hd.look_at(hd.global_position + to, Vector3.UP)
	hd.rotation.x = 0.0
	hd.rotation.z = 0.0


func _seekers() -> Array:
	return get_nodes_in_group("SporeSeeker").filter(func(s): return not s._done)


func _min_eta() -> float:
	var best := 99.0
	for s in _seekers():
		best = minf(best, s.eta(_p))
	return best


func _volley() -> void:
	var ab = _e.get_node("StateMachine/Seekers")
	ab._cd = 0.0
	_e.attack_timer = 0.0
	_e.state_machine.transition_to("Seekers")
	_e.get_node("StateMachine/Spore")._cd = 999.0     # only seekers in this test


func _clouds() -> int:
	var n := 0
	for c in _e.get_parent().get_children():
		var sc = c.get_script()
		if sc and str(sc.resource_path).ends_with("spore_cloud.gd"):
			n += 1
	return n


func _physics_process(delta: float) -> bool:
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
		_p.health_component.clear_invuln()
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("puffer", [])
		return false
	if _f == 56:
		_e = get_nodes_in_group("Enemy")[0]
		_e.global_position = _p.global_position + _fwd() * 8.0 + Vector3.UP * 1.8
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		_look_at_puffer()
		_volley()
		var ab = _e.get_node("StateMachine/Seekers")
		_check("wind-up", absf(_e.winding - 1.2) < 0.05 and ab.committed and _e.state_machine.current_state == ab,
				"winding=%.2f committed=%s state=%s" % [_e.winding, ab.committed, _e.state_machine.current_state.name])
		_phase = 1
		_t = 0.0
		return false
	if _phase == 0:
		return false
	if not is_instance_valid(_e):
		_check("puffer alive", false, "freed mid-test")
		_done()
		return false
	_t += delta
	for s in _seekers():
		if s._hunt_t > 0.3:
			_top_speed = maxf(_top_speed, s.velocity.length())
	match _phase:
		1:   # first volley: dash through
			if _t > 1.35 and not _results.any(func(r): return r.contains(" launch ")):
				_check("launch", _seekers().size() == 3, "%d seekers out" % _seekers().size())
			_look_at_puffer()
			if _hp0 == 0.0 and _seekers().size() > 0 and _min_eta() < 0.2:
				_hp0 = _p.health_component.health
				_dash_t = 0.0
				Input.action_press("sprint")
			elif _hp0 > 0.0 and Input.is_action_pressed("sprint"):
				Input.action_release("sprint")
			if _pop == "" and _m._counter_kind != "":
				_pop = get_first_node_in_group("HUD")._combo_pop.text
			if _hp0 > 0.0 and _dash_t >= 0.0:
				_dash_t += delta
				if _dash_t > 0.4 and not _dash_checked:
					_dash_checked = true
					_check("dodge", _hp0 - _p.health_component.health < 0.5 and _m._counter_kind == "dash",
							"damage=%.0f counter=%s" % [_hp0 - _p.health_component.health, _m._counter_kind])
					_check("dodge popup", _pop.begins_with("Dash dodge"), "popup '%s'" % _pop)
			if _dash_checked and (_seekers().is_empty() or _t > 9.0):
				_check("speed", _top_speed > 6.2, "top speed %.1f m/s" % _top_speed)
				_check("no orbit", _seekers().is_empty(), "%d still out %.1f s in (circling you?)" % [_seekers().size(), _t])
				_phase = 2
				_t = 0.0
			elif _t > 9.0:
				_check("dodge", false, "no seeker ever came close (min eta %.2f)" % _min_eta())
				_done()
		2:   # let things settle, then a second volley
			if _t > 1.5:
				_m._counter_kind = ""
				_p.health_component.clear_invuln()
				_p.velocity = Vector3.ZERO
				_look_at_puffer()
				_volley()
				_phase = 3
				_t = 0.0
				_hp0 = _p.health_component.health
		3:   # sidestep the first one at the last moment, then stand still and get hit
			if _side_seeker == null and _seekers().size() > 0 and _min_eta() < 0.1:
				for s in _seekers():
					if s.eta(_p) < 0.1:
						_side_seeker = s
				_p.global_position += _fwd().cross(Vector3.UP) * 2.5
				_side_t = 0.0
			if _side_t >= 0.0:
				_side_t += delta
				if is_instance_valid(_side_seeker) and not _side_seeker._done and _side_t > 0.3 and _side_seeker.eta(_p) < 99.0:
					_came_back = true
			if _t > 9.5 or (_side_t > 0.0 and _seekers().is_empty()):
				_check("sidestep", _came_back, "the dodged seeker turned back toward you")
				_check("hit", _hp0 - _p.health_component.health > 0.5, "took %.1f" % (_hp0 - _p.health_component.health))
				_check("no cloud", _clouds() == 0, "%d spore clouds" % _clouds())
				_done()
	if _f > 56 + 60 * 25:
		_check("finished", false, "timed out in phase %d" % _phase)
		_done()
	return false
