extends SceneTree
## A timed click after the finisher starts the swings over and the combo goes on (Drayton, Dec 24 2026), at the beat's own
## pace; a mistimed one ends it. Clicks a combo on a dummy: timed for 7 swings, then too late after a finisher.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/combo_loop_test.gd
var _f := 0
var _t := 0.0
var _p
var _m
var _e
var _was := 0.0
var _known := false
var _hits: Array = []            # [time, step, count, milestones]
var _pressed := false
var _missed_at := -1
var _stam := 0.0


func _physics_process(dt: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.start_sandbox()
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		game.god = true
		var floor_body := StaticBody3D.new()         # open ground: a wall beside you makes swings glance off
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(40, 1, 40)
		floor_body.add_child(box)
		_p.get_parent().add_child(floor_body)
		floor_body.global_position = _p.global_position + Vector3.UP * 80.0
		_p.global_position = floor_body.global_position + Vector3.UP * 1.6
	if _f == 60:
		for n in get_nodes_in_group("Enemy"):
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("geodeback", [])
	if _f == 90:
		_e = get_first_node_in_group("Enemy")
		_e.make_dummy()
	if _f < 91:
		return false
	_t += dt
	var fwd: Vector3 = -_p.get_node("Head").global_transform.basis.z
	fwd.y = 0.0
	_e.global_position = _p.global_position + fwd.normalized() * 2.0 + Vector3.DOWN * 0.95
	_e.velocity = Vector3.ZERO
	if _m.phase == "wind" and _m._t < _was:
		_pressed = false
	_was = _m._t if _m.phase == "wind" else 99.0
	var known: bool = _m.phase in ["active", "follow"] and _m._contact_known
	if known and not _known:
		_hits.append([_t, _m.step_i, _m.live_count(), _m._milestones])
		if _hits.size() == 1:                        # from here only timed hits fill it
			root.get_node("Game").stats.stamina_regen = 0.0
			_p.stamina = 0.0
		elif _hits.size() == 4:
			_stam = _p.stamina
	_known = known
	if _m.phase == "" and _missed_at < 0:
		_m.press()
	elif known and not _pressed and _hits.size() < 9 and _m.beat_in() <= -0.03:
		_pressed = true
		_m.press()
	elif _hits.size() == 9 and _missed_at < 0 and _m.phase in ["follow", "hold", "ret"] and _m.beat_in() < -_m.CLICK_LATE - 0.05:
		_missed_at = _m.streak                       # the third finisher: too late
		_m.press()
	if _hits.size() >= 10 or _t > 16.0:
		if _hits.size() < 10:
			_check("ten swings landed", false, "only %d, phase %s, player %s, dummy %s" % [_hits.size(), _m.phase, _p.global_position, _e.global_position])
			quit(1)
			return true
		var n: int = _m._chain().size()
		var steps: Array = _hits.map(func(h): return h[1])
		var gaps: Array = []
		for i in range(1, 9):
			gaps.append(snappedf(_hits[i][0] - _hits[i - 1][0], 0.01))
		_check("the swings start over after the finisher", n == 3 and steps.slice(0, 9) == [0, 1, 2, 0, 1, 2, 0, 1, 2], str(steps))
		_check("the combo keeps growing through it", _hits[8][2] == 9 and _hits[8][3] == 1, "count %d milestones %d" % [_hits[8][2], _hits[8][3]])
		_check("at one pace", gaps.max() - gaps.min() < 0.2, str(gaps))
		_check("three timed plain hits earn a dash", absf(_stam - 1.0) < 0.01, "%.2f stamina" % _stam)
		_check("a late click after a finisher ends it", _missed_at == 8 and _hits.size() == 10 and _hits[9][2] == 1 and _hits[9][3] == 0, str(_hits.back()))
		quit(1 if _bad else 0)
	return false


var _bad := false
func _check(what: String, ok: bool, more: String) -> void:
	_bad = _bad or not ok
	print("LOOP %s %s  %s" % ["PASS" if ok else "FAIL", what, more])
