extends SceneTree
## Sand Sentry rework (Sandstone, Dec 2026): Sandblast up close, dodging through it, the vent
## (its eye opens as a weak spot), and poise for a full string.
## Usage: godot --headless --path . -s tools/qa/sentry_test.gd
##   close:    at 2.5 m it only picks the Sandblast (bolts are for range)
##   wind-up:  the Sandblast winds up for WIND_STD (1.2 s)
##   poise:    four holds, the fifth breaks free
##   dodge:    dashing back out of the blast just before it lands (evading, not through): no
##             damage, a dash counter primed
##   vent:     after the blast its eye is open for ~2.4 s: a contact at eye height is on the
##             weak spot, one at its feet isn't
##   eye hit:  the counter strike, aimed level at the eye, lands on the weak spot
##   hit:      standing in the blast without moving: you take the hit
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []
var _dmg0 := 0.0
var _dashed := false
var _t0 := 0
var _vent_seen := 0.0
var _hp0 := 0.0
var _pressed := false
var _stage := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _place() -> void:
	_e.global_position = _p.global_position + _fwd() * 2.5 + Vector3.DOWN * 1.0
	var hd := _p.get_node("Head") as Node3D
	hd.rotation.x = 0.0


func _done() -> void:
	for r in _results:
		print("SENTRY " + r)
	quit(0)


func _physics_process(delta: float) -> bool:
	_f += 1
	if _f % 60 == 0 and OS.has_environment("QA_DEBUG"):
		print("f=%d stage=%d results=%d state=%s" % [_f, _stage, _results.size(), _e.state_machine.current_state.name if _e else "-"])
	if _f > 1500:
		_check("finished", false, "timed out at stage %d" % _stage)
		_done()
		return false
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
		get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
		return false
	if _f == 55:
		_e = get_first_node_in_group("Enemy")
		_e.health_component.MaxHealth = 1.0e4
		_e.health_component.heal(1.0e4)
		_place()
		return false
	if _f == 60:
		var picks := {}
		for i in 30:
			_e.attack_timer = 0.0
			for c in _e.state_machine.get_children():
				if c.has_method("usable"):
					c._cd = 0.0
			var a: String = _e.pick_ability()
			picks[a] = true
		_check("close", picks.keys() == ["Blast"], "picked %s at 2.5 m" % [picks.keys()])
		var held := []
		for i in 5:
			held.append(_e.beat_hold(1.0, 1.0))
		_check("poise", held == [true, true, true, true, false], "holds %s" % [held])
		return false
	if _f == 70:
		_e._hold_cd = 0.0
		_e._hold_t = 0.0
		_place()
		_e.state_machine.transition_to("Blast")
		_check("wind-up", absf(_e.winding - 1.2) < 0.05, "winding=%.2f" % _e.winding)
		_dmg0 = _p.health_component.health
		_stage = 1
		return false
	if _stage == 1:
		var blast = _e.get_node("StateMachine/Blast")
		if not _dashed and blast._phase == 0 and _e.winding < 0.15:
			# a well-timed dash BACK out of it (not through): evading on the cue counts
			_p.global_position = _e.global_position + Vector3.UP * 1.0 - _fwd() * 5.6
			_m.movement("dash")
			_dashed = true
		if blast._phase == 1:
			_check("dodge", _dmg0 - _p.health_component.health < 0.5 and _m._counter_kind == "dash",
					"damage=%.0f counter=%s" % [_dmg0 - _p.health_component.health, _m._counter_kind])
			var eye: Vector3 = _e.global_position + Vector3.UP * _e.body_height * 0.59
			_check("vent", _e.weak_open() and _e.on_weak_spot(eye) and not _e.on_weak_spot(_e.global_position + Vector3.UP * 0.3),
					"open=%s eye=%s feet=%s" % [_e.weak_open(), _e.on_weak_spot(eye), _e.on_weak_spot(_e.global_position + Vector3.UP * 0.3)])
			_stage = 15
		return false
	if _stage == 15:
		if _p.is_on_floor():
			# counter, aimed level at the eye (from striking range, on the ground)
			_place()
			var eye: Vector3 = _e.global_position + Vector3.UP * _e.body_height * 0.59
			var to: Vector3 = _e.global_position - _p.global_position
			to.y = 0.0
			var hd := _p.get_node("Head") as Node3D
			hd.look_at(hd.global_position + to, Vector3.UP)
			var eye_to: Vector3 = eye - (_p.camera as Node3D).global_position
			hd.rotation.x = 0.0
			(_p.camera as Node3D).rotation.x = atan2(eye_to.y, Vector2(eye_to.x, eye_to.z).length())
			_hp0 = _e.health_component.health
			_m.press()
			_stage = 2
			_t0 = _f
		return false
	if _stage == 2:
		if OS.has_environment("QA_DEBUG") and (_f - _t0) % 6 == 0 and _f - _t0 < 80:
			var to2: Vector3 = _e.global_position - _p.global_position
			print("t=%d phase=%s ctx=%s hit=%s whiff=%s dh=%.2f pitch=%.1f armed=%s surge=%.2f" % [_f - _t0, _m.phase, _m._ctx, _m._step_hit, _m._whiffed, Vector2(to2.x, to2.z).length(), rad_to_deg((_p.camera as Node3D).rotation.x), _m.armed, _m._surge_dist])
		if _e.weak_open():
			_vent_seen += delta
		if _f - _t0 > 200:
			_check("eye hit", _e.weak_hits > 0 and _e.health_component.health < _hp0,
					"weak hits=%d hp %.0f -> %.0f" % [_e.weak_hits, _hp0, _e.health_component.health])
			_check("vent time", _vent_seen > 1.5 and _vent_seen < 3.4, "open for %.2f s after the blast" % _vent_seen)
			(_p.camera as Node3D).rotation.x = 0.0
			_m.cancel()
			_e._hold_cd = 0.0
			_e._hold_t = 0.0
			_place()
			_e.get_node("StateMachine/Blast")._cd = 0.0
			_e.state_machine.transition_to("Blast")
			_p.health_component._invuln = 0.0
			_m._last_move = ""
			_dmg0 = _p.health_component.health
			_stage = 3
			_t0 = _f
		return false
	if _stage == 3:
		_place()
		if _e.get_node("StateMachine/Blast")._phase == 1:
			_check("hit", _dmg0 - _p.health_component.health > 0.5, "damage=%.0f" % (_dmg0 - _p.health_component.health))
			_done()
		elif _f - _t0 > 200:
			_check("hit", false, "the blast never came")
			_done()
	return false
