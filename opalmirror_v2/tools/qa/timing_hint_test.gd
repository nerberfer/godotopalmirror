extends SceneTree
## Timing hint: three mistimed clicks in a row show "Too late: click as the ring meets the circle"
## under the reticle; two misses then a timed click don't, and the timed click resets the count.
## Bot in the sandbox against a Sand Sentry kept in reach (god mode). QA_OUT=path saves a screenshot
## while the hint is up (needs xvfb, without --headless).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/timing_hint_test.gd
var _f := 0
var _game; var _p; var _m; var _e; var _hud
var _pressed := false
var _plan: Array = []        # per swing: "late" or "timed"
var _swing := 0
var _results: Array = []
var _phase := ""
var _shot_f := -1
var _t := 0.0

func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])

func _start(plan: Array) -> void:
	_plan = plan
	_swing = 0
	_pressed = _phase != "a"     # later rounds wait for the next swing's wind-up (the last click already went to this one)
	_hud._timing_misses = 0
	_hud._timing_hint_t = 0.0
	_hud._timing_hint.hide()
	_t = 0.0

func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null: return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
		return false
	if _f < 60: return false
	if _f == 60:
		_p = get_first_node_in_group("Player"); _m = _p.melee
		_hud = get_first_node_in_group("HUD")
		_game.god = true
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy"); n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
		return false
	if _f == 66:
		_e = get_first_node_in_group("Enemy")
		_e.health_component.MaxHealth = 1.0e7
		_e.health_component.heal(1.0e7)
		_phase = "a"
		_start(["late", "late", "timed"])
		return false
	if _f < 66: return false
	_t += delta
	var head := _p.get_node("Head") as Node3D
	var fwd := -head.global_transform.basis.z; fwd.y = 0.0
	var spot: Vector3 = _p.global_position + fwd.normalized() * 1.6
	if Vector2(_e.global_position.x - spot.x, _e.global_position.z - spot.z).length() > 0.5:
		_e.global_position = Vector3(spot.x, _e.global_position.y, spot.z)
	if _shot_f > 0 and _f == _shot_f:
		var img := root.get_texture().get_image()
		img.save_png(OS.get_environment("QA_OUT"))
		print("saved ", OS.get_environment("QA_OUT"))
	# the bot: start a swing at rest, then one click per swing, late (after the window) or on the cue
	if _swing < _plan.size():
		if _m.phase == "" and not _p.viewmodel.swinging and _swing == 0 and not _pressed:
			_m.press(); _pressed = true
		elif _m.phase == "wind":
			_pressed = false
		elif _m._contact_known and not _pressed and _m.phase in ["active", "follow", "hold"]:
			var b: float = _m.beat_in()
			if _plan[_swing] == "late" and b <= -(_m.CLICK_LATE + 0.05):
				_m.press(); _pressed = true; _swing += 1
			elif _plan[_swing] == "timed" and b <= -0.05:
				_m.press(); _pressed = true; _swing += 1
		elif _m.phase == "" and not _p.viewmodel.swinging:
			_m.press(); _pressed = true                 # back at rest after a miss: swing again
		return false
	# plan done: wait a moment for the HUD, then check
	if _t < 0.0: return false
	_t = -0.3
	match _phase:
		"a":
			_check("two misses then a timed click: no hint", not _hud._timing_hint.visible and _hud._timing_misses == 0,
					"visible=%s misses=%d" % [_hud._timing_hint.visible, _hud._timing_misses])
			_phase = "b"
			_start(["late", "late", "late"])
		"b":
			var txt: String = _hud._timing_hint.text
			_check("three late misses: hint shows", _hud._timing_hint.visible and txt.begins_with("Too late"), "'%s'" % txt)
			_check("count restarts after the hint", _hud._timing_misses == 0, "misses=%d" % _hud._timing_misses)
			if OS.get_environment("QA_OUT") != "":
				_shot_f = _f + 2
			_phase = "c"
			_plan = ["timed"]; _swing = 0; _pressed = true
		"c":
			_check("a timed click fades the hint", _hud._timing_hint_t <= _hud.TIMING_HINT_FADE, "t=%.2f" % _hud._timing_hint_t)
			for r in _results:
				print("HINT " + r)
			quit(0)
	return false
