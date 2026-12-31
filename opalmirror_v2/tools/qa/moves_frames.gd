extends SceneTree
## Weapon move frames: the class's combo chain (timed clicks) and its dash / slide / air
## specials (fired after step 1 and, for the dash, after step 2), each captured at the end of
## the wind-up, mid-strike and late in the follow-through (held poses: the 3D weapon renders a
## frame or two behind, so captures at a phase change show an in-between pose).
## Writes /tmp/sk_NN.png and /tmp/sk_list.txt ("path|label tag" per line).
## QA_HEAD=pick (QA_HAFT=wood) swaps in another weapon head. QA_DIST: dummy distance (default
## 1.8 m; use ~2.6 for the spear, whose thrusts start reaching at ~1.6 m).
## Usage: QA_CLASS=grappler xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 -s tools/qa/moves_frames.gd
var _f := 0
var _game = null
var _p = null
var _m = null
var _seq := 0
var _phase_was := ""
var _mid_done := false
var _fol_done := false
var _wind_done := false
var _shots: Array = []
var _label := ""
var _pressed := false
var _step_was := -1
## QA_PLAN=grapple_L (comma separated) films only those.
var PLAN: Array = Array(OS.get_environment("QA_PLAN").split(",")) if OS.get_environment("QA_PLAN") != "" else ["chain", "dash_L", "slide_L", "air_L", "dash_R", "grapple_L"]
func _shot(tag: String) -> void:
	var path := "/tmp/sk_%02d.png" % _shots.size()
	root.get_texture().get_image().save_png(path)
	_shots.append([path, "%s %s" % [_label, tag]])

func _physics_process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = OS.get_environment("QA_CLASS") if OS.get_environment("QA_CLASS") != "" else "grappler"
		_game.start_sandbox()
		return false
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_game.god = true
		if OS.get_environment("QA_HEAD") != "":
			_game.equipped.head.type = OS.get_environment("QA_HEAD")
			_game.equipped.haft.type = OS.get_environment("QA_HAFT") if OS.get_environment("QA_HAFT") != "" else "wood"
			_game.recalc()
			_p.viewmodel.rebuild()
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
		return false
	if _f == 70:
		var e = get_first_node_in_group("Enemy")
		var head := _p.get_node("Head") as Node3D
		var fwd := -head.global_transform.basis.z
		fwd.y = 0.0
		e.global_position = _p.global_position + fwd.normalized() * float(OS.get_environment("QA_DIST") if OS.get_environment("QA_DIST") != "" else "1.8") + Vector3.DOWN * 0.95
		return false
	if _f < 80:
		return false
	var what: String = PLAN[_seq] if _seq < PLAN.size() else ""
	if what == "":
		var f := FileAccess.open("/tmp/sk_list.txt", FileAccess.WRITE)
		for s in _shots:
			f.store_line("%s|%s" % s)
		quit(0)
		return false
	# capture on phase changes
	if _m.phase == "wind" and _phase_was != "wind":
		_mid_done = false
		_fol_done = false
		_wind_done = false
	if _m.phase == "wind" and not _wind_done and _m._t >= _m._wind_len - 0.012:
		_shot("wind")
		_wind_done = true
	if _m.phase == "active" and not _mid_done and _m._t >= float(_m._step.active) * 0.5:
		_shot("mid")
		_mid_done = true
	if _m.phase == "follow" and not _fol_done and _m._t >= float(_m._step.follow) * 0.7:
		_shot("follow")
		_fol_done = true
	_phase_was = _m.phase
	if what == "chain":
		_label = "step %d" % (_m.step_i + 1)
		if _m.phase == "" and _step_was < 0:
			_m.press()
			_step_was = 0
		elif _m.phase == "wind":
			_pressed = false
		elif _m._contact_known and not _pressed and _m.beat_in() <= -0.05:
			_m.press()
			_pressed = true
		if _m.phase == "ret" or (_m.phase == "" and _step_was >= 0 and _m.step_i == 0 and _f % 200 == 0):
			_m.cancel(); _seq += 1; _step_was = -1; _phase_was = ""
		return false
	# specials: swing step 1 (ends left) or 2 (ends right), then prime and fire the special
	var ctx: String = what.split("_")[0]
	var side: String = what.split("_")[1]
	_label = "%s (after %s)" % [ctx, "fore, blade left" if side == "L" else "back, blade right"]
	if _m.phase == "" and not _m.armed and _step_was < 0:
		_m.step_i = 0 if side == "L" else 1
		_m._ctx = ""
		_m._perfect_next = false
		_m._start_step()
		_step_was = 0
		_phase_was = "x"
	elif _step_was == 0 and _m.phase == "follow" and _m._ctx == "":
		_m._prime(ctx, _m.step_i + 1)
		_m.press()
		_step_was = 1
		_phase_was = "x"
	elif _step_was == 1 and _m.phase in ["hold", "ret"]:
		_m.cancel(); _seq += 1; _step_was = -1; _phase_was = ""
	return false
