extends SceneTree
## Hatchet charge (MeleeCombo.CHARGE_*). Two tough enemies in a line (1.6 m and 3.0 m ahead).
##   tap:   quick click -> plain strike, back enemy untouched
##   full:  hold through a full charge, let go on it -> x2, cleaves the back one, combo goes on
##   early: let go half-charged -> more damage, but the combo ends (next click starts over)
##   mid:   click step 1, then hold the on-beat click into a charge -> step 2 charged, streak kept
## Prints each run's charge, whether the combo carried on, and damage to the front / back enemy.
## Usage: godot --headless --path . -s tools/qa/charge_test.gd
var _f := 0
var _p = null
var _m = null
var _d = null
var _game = null
var _phase := "boot"
var _scen := ["tap", "full", "early", "mid"]
var _cur := ""
var _t := 0.0
var _e: Array = []
var _hp0: Array = []
var _stage := 0
var _rel_at := -1
var _log := ""

func _hold(on: bool) -> void:
	if on:
		Input.action_press("attack")
	else:
		Input.action_release("attack")

func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	match _phase:
		"boot":
			if _f == 3:
				_game.player_class = "guardian"
				_game.start_sandbox()
			if _f == 50:
				_p = get_first_node_in_group("Player")
				_m = _p.melee
				_d = get_first_node_in_group("Dungeon")
				_game.god = true
				_game.equipped.head.type = "hatchet"
				_game.equipped.haft.type = "wood"
				_game.recalc()
				_p.viewmodel.rebuild()
				_phase = "start"
		"start":
			if _scen.is_empty():
				quit(0)
				return true
			_cur = _scen.pop_front()
			_hold(false)
			_m.cancel()
			_m.step_i = 0
			_m.streak = 0
			for n in get_nodes_in_group("Enemy"):
				n.queue_free()
			_d.sandbox_spawn("geodeback", [])
			_d.sandbox_spawn("geodeback", [])
			_t = 0.0
			_stage = 0
			_log = ""
			_phase = "place"
		"place":
			_t += delta
			if _t < 0.3:
				return false
			_e = get_nodes_in_group("Enemy")
			_hp0 = []
			for e in _e:
				var hc = e.get("health_component")
				hc.MaxHealth = 1.0e7
				hc.heal(1.0e7)
				_hp0.append(hc.health)
			_t = 0.0
			_phase = "run"
		"run":
			_t += delta

			var head := _p.get_node("Head") as Node3D
			var fwd := -head.global_transform.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			for i in _e.size():
				if is_instance_valid(_e[i]):
					_e[i].global_position = _p.global_position + fwd * (1.6 if i == 0 else 3.5) + Vector3.DOWN * 0.95
					_e[i].velocity = Vector3.ZERO
					_e[i].attack_timer = 99.0
			if _rel_at >= 0 and _f >= _rel_at:
				_rel_at = -1
				_hold(false)
			match _stage:
				0:
					_hold(true)
					if _cur in ["tap", "mid"]:
						_rel_at = _f + 3
					_stage = 1
				1:
					if _m.phase == "charge":
						var want := 0.85 if _cur in ["full"] else (0.35 if _cur == "early" else 99.0)
						if _m._charge_t >= want:
							_hold(false)
					if _t > 4.0:
						print("STUCK step1 phase=", _m.phase, " ct=", _m._charge_t, " held=", Input.is_action_pressed("attack"), " e=", _e.size())
						_stage = 4
					if _m._contact_known:
						_log += "step1 charge_k=%.2f broken=%s" % [_m._charge_k, _m._broken]
						_stage = 2
						_t = 0.0
				2:
					if _m.beat_in() <= -0.05:
						_hold(true)                   # click on the beat
						if _cur != "mid":
							_rel_at = _f + 3
						_stage = 3
						_t = 0.0
				3:
					if _cur == "mid" and _m.phase == "charge" and _m._charge_t >= 0.85:
						_hold(false)
					if not _m._contact_known:
						set_meta("fresh", true)          # the next step has started
					if has_meta("fresh") and _m._contact_known:
						remove_meta("fresh")
						_log += " | next: step %d streak %d charge_k=%.2f broken=%s" % [_m.combo_step, _m.streak, _m._charge_k, _m._broken]
						_stage = 4
						_t = 0.0
					elif _t > 3.0:
						_log += " | next: none (phase %s)" % _m.phase
						_stage = 4
						_t = 0.0
				4:
					if _t > 0.6:
						var dmg := []
						for i in _e.size():
							dmg.append("%.0f" % (_hp0[i] - _e[i].get("health_component").health))
						print("CHARGE %-5s %s | damage front/back %s" % [_cur, _log, dmg])
						_phase = "start"
	return false
