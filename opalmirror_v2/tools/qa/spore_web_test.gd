extends SceneTree
## Spore Puffer spore web (Drayton, Dec 20 2026; replaces its triple pod volley and the seekers).
## Usage: godot --headless --path . -s tools/qa/spore_web_test.gd
##   wind-up:   Web winds up to the kick (SporeWeb.KICK_AT, 2.4 s) and is committed
##   spit:      the pods leave the mouth one after another (none before 0.45 s, one by 0.55, all three by 0.95)
##   spun:      the web grows between them while the puffer holds it (harmless: eta 99), whole by 2.2 s
##   kick:      the kick sends it off toward you
##   launch:    one web out
##   speed:     hunting, it flies faster than you run (6.2 m/s)
##   dodge:     dashing at the puffer just before it arrives: no damage, a dash counter,
##              "Dash dodge  Counter!" by the reticle, the web snapped
##   wide:      stepping 1 m aside at the last moment doesn't clear it: you're caught
##   no cloud:  a catch is a small puff with no lingering cloud
##   ensnared:  caught, you're held still, then slowed (move and swing), the slow fading; it wears off
##   sidestep:  stepping 3 m aside at the last moment: it misses, turns and comes back
##   torn:      a swing tears a web that is still being spun
##   dies:      the puffer dying mid-spin leaves no web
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
var _spit := [false, false, false]
var _spun_checked := false
var _kick_checked := false
var _web0 = null
var _swing0 := 0.0
var _held_checked := false
var _slow_checked := false


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _done() -> void:
	for r in _results:
		print("WEB " + r)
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
	return get_nodes_in_group("SporeWeb").filter(func(s): return is_instance_valid(s) and not s._done)


func _min_eta() -> float:
	var best := 99.0
	for s in _seekers():
		best = minf(best, s.eta(_p))
	return best


## Puts the puffer 8 m away in a direction with a clear lane (the sandbox layout is random, and
## a web that meets a pillar or a wall on the way snaps harmlessly, which would spoil the check).
func _place_puffer() -> void:
	var space: PhysicsDirectSpaceState3D = _p.get_world_3d().direct_space_state
	var chest: Vector3 = _p.global_position + Vector3.UP * 1.05
	for i in 16:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var side := d.cross(Vector3.UP)
		var clear := true
		for off in [Vector3.ZERO, side * 2.0, -side * 2.0, Vector3.UP * 1.3 + side * 0.5, Vector3.DOWN * 0.8]:
			var q := PhysicsRayQueryParameters3D.create(chest + off, chest + off + d * 9.0, 1)
			if not space.intersect_ray(q).is_empty():
				clear = false
				break
		if clear:
			_e.global_position = _p.global_position + d * 8.0 + Vector3.UP * 1.8
			_e.velocity = Vector3.ZERO
			return


func _volley() -> void:
	_place_puffer()
	_look_at_puffer()
	var ab = _e.get_node("StateMachine/Web")
	ab.then_spore = 0.0                  # (the pod that may follow has its own check in rhythm_test)
	ab._cd = 0.0
	_e.attack_timer = 0.0
	_e.state_machine.transition_to("Web")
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
		var ab = _e.get_node("StateMachine/Web")
		_check("wind-up", absf(_e.winding - load("res://scripts/Enemies/spore_web.gd").KICK_AT) < 0.05 and ab.committed and _e.state_machine.current_state == ab,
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
		1:   # first volley: watch it spun and kicked, then dash through
			if _web0 == null and _seekers().size() > 0:
				_web0 = _seekers()[0]
			if is_instance_valid(_web0):
				var shown: int = _web0._balls.filter(func(b): return b.visible).size()
				if _t > 0.35 and not _spit[0]:
					_spit[0] = true
					_check("spit (none yet)", shown == 0, "%d pods out at %.2f s" % [shown, _t])
				elif _t > 0.6 and not _spit[1]:
					_spit[1] = true
					_check("spit (one)", shown == 1, "%d pods out at %.2f s" % [shown, _t])
				elif _t > 1.0 and not _spit[2]:
					_spit[2] = true
					_check("spit (all)", shown == 3, "%d pods out at %.2f s" % [shown, _t])
				if _t > 2.2 and not _spun_checked:
					_spun_checked = true
					_check("spun", _web0._held and _web0._grow >= 1.0 and _web0.eta(_p) >= 99.0,
							"held=%s grow=%.2f eta=%.1f" % [_web0._held, _web0._grow, _web0.eta(_p)])
				if _t > 2.55 and not _kick_checked:
					_kick_checked = true
					var to: Vector3 = (_p.global_position - _web0.global_position).normalized()
					_check("kick", not _web0._held and _web0.velocity.dot(to) > 4.0,
							"held=%s speed toward you %.1f" % [_web0._held, _web0.velocity.dot(to)])
			if _t > 2.55 and not _results.any(func(r): return r.contains(" launch ")):
				_check("launch", _seekers().size() == 1, "%d webs out" % _seekers().size())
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
				_check("snapped", _seekers().is_empty(), "%d still out %.1f s in" % [_seekers().size(), _t])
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
		3:   # step 1 m aside at the last moment: the net is too wide, you're caught
			if _swing0 == 0.0:
				_swing0 = _m._current_speed()
			if _side_t < 0.0 and _seekers().size() > 0 and _min_eta() < 0.1:
				_p.global_position += _fwd().cross(Vector3.UP) * 1.0
				_side_t = 0.0
			if _side_t >= 0.0:
				_side_t += delta
				if _side_t > 0.25 and not _held_checked:
					_held_checked = true
					var hv := Vector2(_p.velocity.x, _p.velocity.z).length()
					_check("ensnared (held)", _p.snared_still() and hv < 0.05, "still=%s speed %.2f" % [_p.snared_still(), hv])
				if _side_t > 0.9 and not _slow_checked:
					_slow_checked = true
					var k: float = _p.snare_k()
					var ratio: float = _m._current_speed() / _swing0
					_check("ensnared (slowed)", not _p.snared_still() and k > 0.2 and k < 1.0 and absf(ratio - (1.0 - _p.SNARE_SWING * k)) < 0.01,
							"k=%.2f swing x%.2f" % [k, ratio])
			if _side_t > 1.0 or _t > 9.0:
				_check("wide", _hp0 - _p.health_component.health > 0.5, "took %.1f after a 1 m step" % (_hp0 - _p.health_component.health))
				_check("no cloud", _clouds() == 0, "%d spore clouds" % _clouds())
				_phase = 4
				_t = 0.0
				_side_t = -1.0
		4:
			if _t > 2.4:
				_check("ensnared (wears off)", _p.snare_k() == 0.0, "k=%.2f" % _p.snare_k())
				_p.health_component.clear_invuln()
				_look_at_puffer()
				_volley()
				_phase = 5
				_t = 0.0
		5:   # step 3 m aside at the last moment: it misses, turns and comes back
			if _side_seeker == null and _seekers().size() > 0 and _min_eta() < 0.1:
				_side_seeker = _seekers()[0]
				_p.global_position += _fwd().cross(Vector3.UP) * 3.0
				_side_t = 0.0
			if _side_t >= 0.0:
				_side_t += delta
				if is_instance_valid(_side_seeker) and not _side_seeker._done and _side_t > 0.3 and _side_seeker.eta(_p) < 99.0:
					_came_back = true
			if _came_back or _t > 9.0:
				_check("sidestep", _came_back, "the dodged web turned back toward you")
				_phase = 6
				_t = 0.0
		6:
			if _t > 1.5:
				for w in _seekers():
					w._snap(false)
				_p.health_component.clear_invuln()
				_hp0 = _p.health_component.health
				_look_at_puffer()
				_volley()
				_phase = 7
				_t = 0.0
		7:   # a swing tears a web still being spun
			if _t > 1.5 and _t - delta <= 1.5:
				for w in _seekers():
					w.struck()
			if _t > 1.7:
				_check("torn", _seekers().is_empty() and _p.health_component.health >= _hp0 - 0.5, "%d webs left" % _seekers().size())
				_phase = 8
				_t = 0.0
		8:
			if _t > 1.5:
				_e.get_node("StateMachine/Web")._cd = 0.0
				_volley()
				_phase = 9
				_t = 0.0
		9:   # the puffer dies mid-spin: the half-spun web falls apart
			if _t > 1.5 and _t - delta <= 1.5:
				_e.on_death()
			if _t > 1.75:
				_check("dies", _seekers().is_empty(), "%d webs left" % _seekers().size())
				_done()
	if _f > 56 + 60 * 40:
		_check("finished", false, "timed out in phase %d" % _phase)
		_done()
	return false
