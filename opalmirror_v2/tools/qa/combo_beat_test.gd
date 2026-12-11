extends SceneTree
## Combo timing check in the sandbox: a bot swings at a tough enemy right in front of it.
##   timed:  clicks right after impact (on the beat) -> streak, finisher, no stamina back (plain steps)
##   mixed:  as timed, but steps 2+ play as dash attacks -> they can be the finisher (with the
##           variety bonus) and each timed one hands back stamina
##   early:  clicks at the very start of the strike, before the blade can hit -> the combo starts over every swing
##   held:   holds the button (never on the beat) -> stays on step 1, no streak, no refund
## Prints each step (streak, finisher, damage multiplier) and the stamina gained per run
## (with stamina regen off, so it's only the special-step refund).
## Usage: godot --headless --path . -s tools/qa/combo_beat_test.gd
var _f := 0
var _p: Node = null
var _d: Node = null
var _game: Node = null
var _phase := "boot"
var _scen := ["timed", "mixed", "early", "held"]
var _cur := ""
var _t := 0.0
var _last_step := -1
var _stam0 := 0.0
var _pressed_this_step := false
var _log: Array = []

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
				_d = get_first_node_in_group("Dungeon")
				_game.god = true
				_phase = "start"
		"start":
			if _scen.is_empty():
				quit(0)
				return true
			_cur = _scen.pop_front()
			for n in get_nodes_in_group("Enemy"):
				n.queue_free()
			_d.sandbox_spawn("geodeback", [])
			_t = 0.0
			_last_step = -1
			_log.clear()
			_phase = "place"
		"place":
			_t += delta
			if _t < 0.3:
				return false
			var e := get_first_node_in_group("Enemy") as Node3D
			if e == null:
				return false
			var head := _p.get_node("Head") as Node3D
			var fwd := -head.global_transform.basis.z
			fwd.y = 0.0
			e.global_position = _p.global_position + fwd.normalized() * 1.6 + Vector3.DOWN * 0.95
			e.set("health_component", e.get("health_component"))
			var hc = e.get("health_component")
			if hc:
				hc.MaxHealth = 1.0e7
				hc.heal(1.0e7)
			_game.stats.stamina_regen = 0.0        # so only the special-step refund adds stamina
			_p.stamina = 0.5
			_stam0 = _p.stamina
			_t = 0.0
			_phase = "swing"
		"swing":
			_t += delta
			var m = _p.melee
			if _cur == "held":
				Input.action_press("attack")
				if m.phase == "":
					m.press()
			elif _cur in ["timed", "mixed"]:
				if _cur == "mixed" and _last_step >= 0:
					_p._dash_ago = 0.0                # "just dashed": later steps play as dash attacks
				if m.phase == "":
					m.press()
					_pressed_this_step = true
				elif m.phase == "follow" and not _pressed_this_step:
					m.press()                     # on the beat (just after impact)
					_pressed_this_step = true
			if _cur == "early" and m.phase == "active" and m._t < float(m._step.active) * 0.2 and not _pressed_this_step:
				m.press()                         # too early: before the blade can hit
				_pressed_this_step = true
			if m.phase == "wind" and (int(m.step_i) != _last_step or _cur == "early" and m._t < 0.02):
				_last_step = int(m.step_i)
				_pressed_this_step = false
				_log.append("step %d%s streak %d finisher %s x%.2f" % [m.step_i + 1,
						"(" + m._ctx + ")" if m._ctx != "" else "", m.streak, m._finisher, m._beat_mult()])
			if _t > 4.0:
				Input.action_release("attack")
				print("COMBO %-6s %s | stamina +%.2f" % [_cur, ", ".join(_log.slice(0, 8)), _p.stamina - _stam0])
				_phase = "start"
	return false
