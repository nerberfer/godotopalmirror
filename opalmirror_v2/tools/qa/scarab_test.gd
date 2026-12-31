extends SceneTree
## Scarab Swarmer rework (Sandstone, Dec 2026): dive wind-up, pack turns, dodge-through counter,
## the skid window, and the counter shown in the string list.
## Usage: godot --headless --path . -s tools/qa/scarab_test.gd
##   wind-up:  a Dive winds up for WIND_QUICK (0.9 s)
##   turns:    while one scarab dives, a pack-mate won't pick an attack
##   dodge:    dashing sideways out of the dive's path just before it arrives: no damage, a
##             counter primed, "Dash dodge  Counter!" by the reticle
##   contact:  a dash or slide into the diving scarab doesn't dodge it: the hit lands
##   skid:     after the dive it stays down at chest height (about 1 m) for about 2 s, then rises
##   counter:  turning round during the skid and clicking fires the counter, which lands on it
##   list:     a counter step shows as "Dash dodge" then "<attack>  Counter" in the string list
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _m = null
var _a = null
var _b = null
var _results: Array = []
var _dmg0 := 0.0
var _skid_seen := 0.0
var _skid_h := 99.0
var _dashed := false
var _start_f := 0
var _hp0 := 0.0
var _dodge_pop := ""
var _aim_dist := 0.0


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _fwd() -> Vector3:
	var f := -(_p.get_node("Head") as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized()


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
		var d = get_first_node_in_group("Dungeon")
		d.sandbox_spawn("scarab", [])
		d.sandbox_spawn("scarab", [])
		return false
	if _f == 56:
		var es := get_nodes_in_group("Enemy")
		_a = es[0]
		_b = es[1]
		_b.global_position = _p.global_position + _fwd() * 9.0 + Vector3.RIGHT * 4.0
		_a.global_position = _p.global_position + _fwd() * 6.0 + Vector3.UP * 1.6
		_a.health_component.MaxHealth = 1.0e4
		_a.health_component.heal(1.0e4)
		_a.attack_timer = 0.0
		_a.get_node("StateMachine/Dive").twice = 0.0      # (the second dive: rhythm_test)
		_a.state_machine.transition_to("Dive")
		_check("wind-up", absf(_a.winding - 0.9) < 0.05, "winding=%.2f n=%d a=%s state=%s" % [_a.winding, es.size(), _a.name, _a.state_machine.current_state.name])
		_b.attack_timer = 0.0
		_b.get_node("StateMachine/Dive")._cd = 0.0
		var pick: String = _b.pick_ability()
		_check("turns", pick == "", "pack-mate picked '%s' while the first dives" % pick)
		_b.remove_from_group("Enemy")                  # out of the way (it may dive once the first is down)
		_b.queue_free()
		_dmg0 = _p.health_component.health
		_start_f = _f
		return false
	if _f > 56 and _f < 56 + 400:
		if not is_instance_valid(_a):
			_check("scarab alive", false, "it was freed mid-test")
			for r in _results:
				print("SCARAB " + r)
			quit(1)
			return false
		var dive = _a.get_node("StateMachine/Dive")
		if OS.has_environment("QA_DEBUG") and _f % 10 == 0:
			print("f=%d pos=%s hp=%.0f dead=%s phase=%d state=%s" % [_f, _a.global_position, _a.health_component.health, _a.is_dead, dive._phase, _a.state_machine.current_state.name])
		if not _dashed and dive._phase == 1 and _a.strike_in < 0.33:     # late in the window shown by strike_in (DODGE_TIME 0.35)
			var face: Vector3 = _a.global_position - _p.global_position
			face.y = 0.0
			var hd0 := _p.get_node("Head") as Node3D
			hd0.look_at(hd0.global_position + face, Vector3.UP)
			hd0.rotation.x = 0.0
			hd0.rotation.z = 0.0
			Input.action_press("right")                # facing it: sideways, out of its lane
			Input.action_press("sprint")
			_dashed = true
			return false
		if _dodge_pop == "" and _m._counter_kind != "":
			var h = get_first_node_in_group("HUD")
			_dodge_pop = h._combo_pop.text
		if _dashed and Input.is_action_pressed("sprint"):
			Input.action_release("sprint")
		if _dashed and dive._phase >= 2 and Input.is_action_pressed("right"):
			Input.action_release("right")
		if dive._phase == 2:
			if _skid_seen == 0.0:
				_hp0 = _a.health_component.health
				var to: Vector3 = _a.global_position - _p.global_position
				to.y = 0.0
				var hd := _p.get_node("Head") as Node3D
				hd.look_at(hd.global_position + to, Vector3.UP)
				hd.rotation.x = 0.0
				hd.rotation.z = 0.0
				_aim_dist = to.length()
				_m.press()
			_skid_seen += delta
			if _skid_seen < 0.8 and OS.has_environment("QA_DEBUG"):
				var to2: Vector3 = _a.global_position - _p.global_position
				print("t=%.2f phase=%s dh=%.2f ay=%.2f py=%.2f hit=%s whiff=%s yawdot=%.2f" % [_skid_seen, _m.phase, Vector2(to2.x, to2.z).length(), _a.global_position.y, _p.global_position.y, _m._step_hit, _m._whiffed, (-_p.camera.global_transform.basis.z).dot(to2.normalized())])
			var floor_y: float = _a._floor_y()
			_skid_h = minf(_skid_h, _a.global_position.y - floor_y) if _skid_seen > 0.6 else _skid_h
		if _dashed and dive._phase == 3 or (_skid_seen > 0.0 and _a.state_machine.current_state.name != "Dive"):
			var hud = get_first_node_in_group("HUD")
			var pop: String = _dodge_pop
			_check("dodge", _dmg0 - _p.health_component.health < 0.5 and _m._counter_kind == "dash",
					"damage=%.0f counter=%s" % [_dmg0 - _p.health_component.health, _m._counter_kind])
			_check("counter lands", _a.health_component.health < _hp0 and _m._step_counter,
					"scarab hp %.0f -> %.0f, %.1f m away, counter step=%s" % [_hp0, _a.health_component.health, _aim_dist, _m._step_counter])
			_check("skid", _skid_seen > 1.7 and _skid_seen < 3.3 and _skid_h > 0.25 and _skid_h < 1.5,
					"down for %.2f s at %.2f m above the floor" % [_skid_seen, _skid_h])
			# list: a counter step's rows
			hud.combo_string_start()
			hud.combo_hit(2, "Backhand", ["Counter"], false, 1.2, 1, "dash")
			var rows: Array = hud._combo_list._rows.map(func(r): return r[0])
			_check("list", rows == ["Dash dodge", "Backhand  Counter"] and hud._combo_pop.text.contains("Dodge counter"),
					"rows=%s popup='%s'" % [rows, hud._combo_pop.text])
			_check("dodge popup", pop.begins_with("Dash dodge"), "popup at the dodge was '%s'" % pop)
			# A move that was already clear must not steal the next dodge.
			dive._dir = Vector3.FORWARD
			dive._launch_pos = _a.center() - Vector3.FORWARD * 4.0
			_p.global_position = _a.center() + Vector3.RIGHT * 2.0
			_m.movement("slide")
			_p.global_position += Vector3.RIGHT
			_check("already clear", not dive._left_path(), "slide started outside")
			_p.global_position = _a.center() + Vector3.FORWARD * 2.5
			_m.movement("slide")
			_p.global_position += Vector3.RIGHT * 2.0
			_check("no early counter", not dive._left_path(), "still approaching (its hit sphere's front 0.9 m short)")
			_a.global_position += Vector3.FORWARD * 1.1      # the front of its hit sphere reaches the old position
			_check("slide clear", dive._left_path() and _m._counter_kind == "slide", "passed the old position")
			# Drayton, Dec 20 2026: running into the dive hurts, a slide or dash included.
			for mv in ["slide", "dash"]:
				_p.health_component.clear_invuln()
				_m.movement(mv)
				var before: float = _p.health_component.health
				var landed: bool = _a.strike_player(_p, 5.0, _a, 0.0, dive.dodged_by)
				_check("contact " + mv, landed and _p.health_component.health < before,
						"a %s into the dive: landed=%s damage=%.0f" % [mv, landed, before - _p.health_component.health])
			for r in _results:
				print("SCARAB " + r)
			quit(1 if _results.any(func(r): return r.begins_with("FAIL")) else 0)
		return false
	if _f >= 56 + 400:
		_check("finished", false, "the dive never ended")
		for r in _results:
			print("SCARAB " + r)
		quit(1)
	return false
