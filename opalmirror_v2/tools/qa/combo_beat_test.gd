extends SceneTree
## Combo timing check in the sandbox: a bot swings at a tough enemy right in front of it.
##   timed:  clicks 0.12 s after the blade lands (on the beat) -> streak, finisher, no stamina back (plain steps)
##   mixed:  dashes on step 1's hit and jumps late in step 2's follow-through, each followed by a click 0.15 s later
##           -> steps 2 and 3 come out as dash and air specials, step 3 is the finisher (variety
##           bonus), stamina back
##   noclick: dashes on step 1's hit and never clicks -> the primed special runs out, streak 0
##   spam:   clicks every 0.1 s -> fewer swings than the timed run, no streak
##   offmove: dashes late (in the hold) instead of clicking -> the combo just ends, stays on step 1
##   early:  clicks during the wind-up, before the beat window -> the combo starts over every swing
##   late:   clicks just after the click window closes -> the combo starts over every swing
##   held:   holds the button (never on the beat) -> stays on step 1, no streak, no refund
## Prints each step (streak, finisher, damage multiplier) and the stamina gained per run
## (with stamina regen off, so it's only the special-step refund), and how far the predicted
## contact (end of wind-up) was from the real one, in ms.
## Usage: godot --headless --path . -s tools/qa/combo_beat_test.gd
var _f := 0
var _p: Node = null
var _d: Node = null
var _game: Node = null
var _phase := "boot"
var _scen := ["timed", "mixed", "noclick", "offmove", "early", "late", "held", "spam"]
var _cur := ""
var _t := 0.0
var _last_step := -1
var _stam0 := 0.0
var _pressed_this_step := false
var _log: Array = []
var _pred := -1.0
var _release := ""
var _click_in := -1
var _armed_seen := 0
var _errs: Array = []
var _gaps: Array = []
var _last_hit_f := -1
var _known_was := false
var _ring_log: Array = []
var _ring_was := ""
var _ring_f := 0
var _swings := 0
var _phase_was := ""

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
			var mc = _p.melee                     # each scenario starts from a clean combo
			mc.cancel()
			mc.step_i = 0
			mc.streak = 0
			mc._specials.clear()
			for a in ["sprint", "jump", "attack"]:
				Input.action_release(a)
			_release = ""
			for n in get_nodes_in_group("Enemy"):
				n.queue_free()
			_d.sandbox_spawn("geodeback", [])
			_t = 0.0
			_last_step = -1
			_log.clear()
			_errs.clear()
			_gaps.clear()
			_ring_log.clear()
			_ring_was = ""
			_swings = 0
			_last_hit_f = -1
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
			if _release != "":
				Input.action_release(_release)
				_release = ""
			if _click_in > 0:
				_click_in -= 1
				if _click_in == 0:
					m.press()                          # the click after the move fires the special
			if m.phase == "wind" and _phase_was != "wind":
				_swings += 1
			_phase_was = m.phase
			if m.armed:
				_armed_seen += 1
			var rm: String = m.ring_state().get("mode", "")
			if rm != _ring_was:
				if _ring_was != "":
					_ring_log.append("%s %.2fs" % [_ring_was, (_f - _ring_f) / 60.0])
				_ring_was = rm
				_ring_f = _f
			var known: bool = m.phase in ["active", "follow"] and m._contact_known
			if known and not _known_was:
				if _last_hit_f >= 0 and m.streak > 0:
					_gaps.append("%.2f" % ((_f - _last_hit_f) / 60.0))
				_last_hit_f = _f
			_known_was = known
			if _cur in ["mixed", "noclick"]:
				if m.phase == "" and not m.armed and _click_in < 0 and (_cur == "mixed" or _last_step < 0):
					m.press()
					_pressed_this_step = true
				elif m._contact_known and not _pressed_this_step and (m.phase in ["active", "follow"] \
						if int(m.step_i) == 0 else m.phase == "follow" and m._t >= float(m._step.follow) * 0.7):
					_pressed_this_step = true      # dash at contact; jump late in the follow-through
					if int(m.step_i) < 2:
						_release = "sprint" if int(m.step_i) == 0 else "jump"
						Input.action_press(_release)   # move on the beat...
						if _cur == "mixed":
							_click_in = 9              # ...then click ~0.15 s later
			if _cur == "offmove":
				if m.phase == "":
					m.press()
				elif m.phase == "hold" and m._t > (m.MOVE_HOLD + 0.05) * m._speed and not _pressed_this_step:
					_pressed_this_step = true
					_release = "sprint"
					Input.action_press(_release)       # dash after the beat: ends the combo
			if _cur == "spam" and _f % 6 == 0:
				m.press()
			if _cur == "held":
				Input.action_press("attack")
				if m.phase == "":
					m.press()
			elif _cur == "timed":
				if m.phase == "":
					m.press()
					_pressed_this_step = true
				elif m.phase in ["active", "follow", "hold"] and m._contact_known and not _pressed_this_step \
						and (m._clock - m._contact) / m._speed >= 0.12:
					m.press()                     # on the beat: reacting to the hit, 0.12 s after it
					_pressed_this_step = true
			if _cur == "early" and m.phase == "":
				m.press()
			if _cur == "early" and m.phase == "wind" and not _pressed_this_step:
				var d: float = (m._clock - m._contact) / m._speed
				if d > -(m.CLICK_EARLY + 0.1) and d < -(m.CLICK_EARLY + 0.03):
					m.press()                     # too early: just before the window opens
					_pressed_this_step = true
			if _cur == "late":
				if m.phase == "" :
					m.press()
				elif m.phase in ["follow", "hold"] and m._contact_known and not _pressed_this_step \
						and (m._clock - m._contact) / m._speed > m.CLICK_LATE + 0.05:
					m.press()                     # just after the click window: too late
					_pressed_this_step = true
			if m.phase == "wind" and m._t >= m._wind_len - 0.02:
				_pred = m._contact
			if m.phase in ["active", "follow"] and m._contact_known and _pred >= 0.0:
				_errs.append("%d" % roundi((m._contact - _pred) / m._speed * 1000.0))
				_pred = -1.0
			if m.phase == "wind" and (int(m.step_i) != _last_step or _cur in ["early", "late", "offmove", "held", "spam"] and m._t < 0.02):
				_last_step = int(m.step_i)
				_pressed_this_step = false
				_log.append("step %d%s streak %d finisher %s x%.2f" % [m.step_i + 1,
						"(" + m._ctx + ")" if m._ctx != "" else "", m.streak, m._finisher, m._beat_mult()])
			if _t > 5.0:
				Input.action_release("attack")
				print("COMBO %-6s %s | stamina +%.2f | contact error ms %s | primed frames %d, now streak %d step %d | s between chained hits %s" % [_cur,
						", ".join(_log.slice(0, 8)), _p.stamina - _stam0, " ".join(_errs.slice(0, 8)), _armed_seen, m.streak, m.step_i,
						" ".join(_gaps.slice(0, 8))])
				print("RING   %-6s %s" % [_cur, ", ".join(_ring_log.slice(0, 7))])
				print("SWINGS %-6s %d in %.1f s" % [_cur, _swings, _t - 0.3])
				_armed_seen = 0
				_click_in = -1
				_phase = "start"
	return false
