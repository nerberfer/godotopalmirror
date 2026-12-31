extends SceneTree
## Sentry jump counter, eye exposure, poise and grounded ring damage.
var _f := 0
var _game = null
var _p = null
var _m = null
var _e = null
var _results: Array = []
var _dmg0 := 0.0
var _jumped := false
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


func _reset_contact() -> void:
	_m.cancel()
	_m._last_move = ""
	_m._counter_kind = ""
	_p.health_component.clear_invuln()
	_dmg0 = _p.health_component.health

func _check_laser() -> void:
	# Keep the physics probes above the random dungeon geometry.
	_p.global_position += Vector3.UP * 100.0
	_e.global_position = _p.global_position + _fwd() * 6.0 + Vector3.DOWN
	var laser = _e.get_node("StateMachine/Laser")
	_e.state_machine.transition_to("Laser")
	var eye = laser._eye
	var start_alpha: float = eye.modulate.a
	laser.process(0.6)
	_check("eye charge", eye.visible and eye.get_parent() == _e.sprite and eye.modulate.a > start_alpha and laser._arc == null and is_equal_approx(laser.windup, 1.6))
	_e.state_machine.transition_to("Bolt")
	_check("eyeball release timed to its shot", is_equal_approx(_e._anim_speed * _e.get_node("StateMachine/Bolt").windup, 2.0))
	_e.state_machine.transition_to("EnemyKite")
	_check("interrupt", not eye.visible and laser._arc == null)
	for mode in ["stand", "crouch", "slide", "dash", "mirror"]:
		_reset_contact()
		_p._set_low(mode in ["crouch", "slide"])
		_e.state_machine.transition_to("Laser")
		laser.process(1.61)
		var arc = laser._arc
		if mode == "stand":
			_check("eye to arc", not eye.visible and arc.mesh.get_surface_count() == 1)
			var side: Vector3 = _fwd().rotated(Vector3.UP, deg_to_rad(46.0))
			_check("arc geometry", arc._distance(arc.global_position - side * 6.0) < 0.0 and absf(arc.eta(_p) - 5.0 / 7.0) < 0.001)
		for i in 46:
			if i == 39:
				if mode in ["slide", "dash"]:
					_m.movement(mode)
				if mode == "mirror":
					_game.stats.emblem = "reflect"
					_p.blocking = true
					_p._block_t = 0.0
			arc._physics_process(1.0 / 60.0)
		var hit: bool = _p.health_component.health < _dmg0
		var expected: bool = mode in ["stand", "dash"]
		_check("laser " + mode, hit == expected and (_m._counter_kind == "slide") == (mode == "slide"), "hit=%s counter=%s" % [hit, _m._counter_kind])
		if mode == "stand":
			arc._physics_process((9.25 - arc._radius) / 7.0)
			_check("fade", absf(arc._opacity() - 0.5) < 0.01)
			arc._physics_process(0.15)
			_check("10 m limit", arc.is_queued_for_deletion() and arc._radius == 10.0)
		if mode == "crouch":
			var home: Vector3 = _p.global_position
			var edge: Vector3 = arc.global_position - Vector3.UP * 0.7
			_p.global_position = edge + arc._ray(0.95) * 6.0
			_m.movement("dash")
			_p.global_position = edge + arc._ray(1.1) * 6.0
			arc._passed = false
			arc._cross_player(_p, 5.9)
			_check("dash out of laser", _m._counter_kind == "dash")
			_reset_contact()
			_m.movement("dash")
			arc._passed = false
			arc._cross_player(_p, 5.9)
			_check("dash already outside", _m._counter_kind == "")   # no dodge (the dash still primes a plain opener)
			_p.global_position = home
			arc._limits.fill(3.0)
			arc._draw_arc(1.0)
			_check("wall cutoff", arc.mesh.get_surface_count() == 0 and arc._distance(_p.global_position) < 0.0)
		if mode == "mirror":
			_p.blocking = false
			var hp: float = _e.health_component.health
			for i in 60:
				if arc.is_queued_for_deletion():
					break
				arc._physics_process(1.0 / 60.0)
			_check("return hits Sentry", arc._returning and _e.health_component.health < hp and arc.is_queued_for_deletion())
		arc.queue_free()
		_e.state_machine.transition_to("EnemyKite")


func _done() -> void:
	for r in _results:
		print("SENTRY " + r)
	quit(1 if _results.any(func(r): return r.begins_with("FAIL")) else 0)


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
		_check("close", picks.keys() == ["Shockwave"], "picked %s at 2.5 m" % [picks.keys()])
		var held := []
		for i in 5:
			held.append(_e.beat_hold(1.0, 1.0))
		_check("poise", held == [true, false, false, false, false], "holds %s" % [held])
		return false
	if _f == 70:
		var blast = _e.get_node("StateMachine/Shockwave")
		_e._hold_cd = 0.0
		_e._hold_t = 0.0
		_e.state_machine.transition_to("Shockwave")
		blast.process(0.7)
		var lifting: bool = blast._body_sprite.center_offset.y > 0.0
		var held: bool = _e.beat_hold(0.5, 1.0)
		var kept: bool = _e.state_machine.current_state == blast and blast._cue.playing   # a hold no longer cuts it
		_e.stagger(1.0, true)                                                              # a shield bash does
		_e._hard_stun = 0.0
		_check("held ring keeps lifting", kept)
		_check("interrupted ring resets lift and silences cue", lifting and held and blast._body_sprite.center_offset.y == 0.0 and not blast._cue.playing and not is_instance_valid(blast._wave) and not _e.exposed())
		_e._hold_cd = 0.0
		_e._hold_t = 0.0
		_place()
		_e.state_machine.transition_to("Shockwave")
		_check("wind-up", absf(_e.winding - 1.2) < 0.05, "winding=%.2f" % _e.winding)
		_dmg0 = _p.health_component.health
		_stage = 1
		return false
	if _stage == 1:
		var blast = _e.get_node("StateMachine/Shockwave")
		if not _jumped and blast._phase == 0 and _e.winding < 0.15:
			_p.velocity.y = _p.JUMP_VELOCITY
			_m.movement("jump")
			_jumped = true
		if blast._phase == 1:
			if _vent_seen == 0.0:
				_check("slam cue follows ring release", is_instance_valid(blast._wave) and blast._cue.stream == blast.IMPACT and _e.winding == 0.0)
			_vent_seen += delta
			if _vent_seen < 0.35:
				return false
			_check("dodge", _dmg0 - _p.health_component.health < 0.5 and _m._counter_kind == "jump",
					"damage=%.0f counter=%s" % [_dmg0 - _p.health_component.health, _m._counter_kind])
			_check("vent, not Exposed", not _e.exposed(), "exposed=%s" % _e.exposed())
			_stage = 15
		return false
	if _stage == 15:
		_vent_seen += delta
		if _p.is_on_floor():
			# Aim low so the descending mace contacts the eye before the end of its arc.
			_place()
			var eye: Vector3 = _e.global_position + Vector3.UP * _e.body_height * 0.59
			var to: Vector3 = _e.global_position - _p.global_position
			to.y = 0.0
			var hd := _p.get_node("Head") as Node3D
			hd.look_at(hd.global_position + to, Vector3.UP)
			var eye_to: Vector3 = eye - Vector3.UP * 0.95 - (_p.camera as Node3D).global_position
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
		if _e.state_machine.current_state.name == "Shockwave" and _e.state_machine.current_state._phase == 1:
			_vent_seen += delta
		if _f - _t0 > 200:
			_check("hit as it vents", _e.health_component.health < _hp0,
					"hp %.0f -> %.0f" % [_hp0, _e.health_component.health])
			_check("vent time", _vent_seen > 1.6 and _vent_seen < 2.0, "open for %.2f s after the wave" % _vent_seen)
			(_p.camera as Node3D).rotation.x = 0.0
			_m.cancel()
			_e._hold_cd = 0.0
			_e._hold_t = 0.0
			_place()
			_e.get_node("StateMachine/Shockwave")._cd = 0.0
			_e.state_machine.transition_to("Shockwave")
			_p.health_component.clear_invuln()
			_m._last_move = ""
			_dmg0 = _p.health_component.health
			_stage = 3
			_t0 = _f
		return false
	if _stage == 3:
		_place()
		if _e.get_node("StateMachine/Shockwave")._phase == 1 and _f - _t0 > 100:
			_check("hit", _dmg0 - _p.health_component.health > 0.5, "damage=%.0f" % (_dmg0 - _p.health_component.health))
			_check_laser()
			# Keep the player fixed. Reset the airborne Sentry before each shot.
			_p.set_physics_process(false)
			_e.state_machine.set_process(false)
			_e.state_machine.set_physics_process(false)
			_e.set_physics_process(false)
			_p.blocking = false
			_game.stats.emblem = ""
			_stage = 4
			_t0 = _f + 1
		elif _f - _t0 > 200:
			_check("hit", false, "the wave never came")
			_done()
	if _stage == 4 and _f >= _t0:
		var modes := ["crouch", "slide", "dash", "walk", "exit", "dash exit", "already clear"]
		var idx := floori(float(_f - _t0) / 60.0)
		var frame := (_f - _t0) % 60
		var mode: String = modes[idx]
		if frame == 0:
			for shot in get_nodes_in_group("EnemyShot"):
				shot.queue_free()
			_reset_contact()
			_e.global_position = _p.global_position + _fwd() * 6.0 + Vector3.DOWN
			_e.velocity = Vector3.ZERO
			_p._set_low(mode != "dash")
			_e.get_node("StateMachine/Bolt")._fire()
		if frame < 40 and mode == "walk":
			_p.global_position += _fwd().cross(Vector3.UP) * 6.2 / 60.0
		if frame == 29 and mode == "already clear":
			_p.global_position += _fwd().cross(Vector3.UP) * 2.0
		if frame == (30 if mode == "already clear" else 22) and mode not in ["crouch", "walk"]:
			if mode in ["exit", "dash exit", "already clear"]:
				_m.movement("dash" if mode == "dash exit" else "slide")
				_p.global_position += _fwd().cross(Vector3.UP) * 2.0
			else:
				_m.movement(mode)
		if frame == 59:
			var hit: bool = _p.health_component.health < _dmg0
			_check("eyeball " + mode, hit == (mode in ["crouch", "slide", "dash"]) and _m._counter_kind == {"exit": "slide", "dash exit": "dash"}.get(mode, ""), "hit=%s counter=%s" % [hit, _m._counter_kind])
			if idx == modes.size() - 1:
				_done()
	return false
