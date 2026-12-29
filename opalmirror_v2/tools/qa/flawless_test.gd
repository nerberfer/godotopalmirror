extends "res://tools/qa/combo_timer_test.gd"
## Flawless hits (Drayton, Dec 28 2026; Game.flawless_timing): a true click and good spacing, their count and its rising note, the
## counters that always are one, and the switch back.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/flawless_test.gd
var _far := 0.0                    # m from you to its middle: set to the weapon's sweet range
var _game


func _run() -> void:
	_shots = "x"
	await _frames(3)
	_game = root.get_node("Game")
	_game.player_class = "guardian"
	_game.start_sandbox()
	await _frames(50)
	_p = get_first_node_in_group("Player")
	_m = _p.melee
	_hud = get_first_node_in_group("HUD")
	_game.god = true
	var ground := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(40, 1, 40)
	ground.add_child(box)
	_p.get_parent().add_child(ground)
	ground.global_position = _p.global_position + Vector3.UP * 80.0
	_p.global_position = ground.global_position + Vector3.UP * 1.6
	for n in get_nodes_in_group("Enemy"):
		n.queue_free()
	await _frames(5)
	get_first_node_in_group("Dungeon").sandbox_spawn("sentry", [])
	await _frames(25)
	_e = get_first_node_in_group("Enemy")
	_e.make_dummy()
	var sw: Array = _m._moveset().get("sweet", _m.SWEET)
	_far = float(_game.stats.reach) * (float(sw[0]) + float(sw[1])) * 0.5 + _e.body_radius

	var got := await _hits([0.0, 0.0, 0.0])
	_check("true clicks at a good distance: a swing from rest, then Flawless ones", got == [[1, 0], [2, 1], [2, 2], [2, 3]], str(got))
	_check("...each making the timer 1 s longer, and filling it", is_equal_approx(_m.timer_full(), 5.0 + 0.5 * _m.combo + 3.0) and _m.time_left > _m.timer_full() - 0.6, "%.1f of %.1f s" % [_m.time_left, _m.timer_full()])
	var n: int = _m.flawless_count
	var had: int = _m.combo
	_m.flawless_count = 9
	_m.combo = 40
	_check("...up to 5 s more, 20 in all", is_equal_approx(_m.timer_full(), 20.0), "%.1f s" % _m.timer_full())
	_m.flawless_count = n
	_m.combo = had
	var with: float = _m._bonus_mult()
	_m._step_grade = 1
	_check("...worth no more damage than the glow says", is_equal_approx(with, _m._bonus_mult()), "x%.3f, x%.3f" % [with, _m._bonus_mult()])
	await _rest_up()
	got = await _hits([0.0, 0.15, 0.0])
	_check("a click in time but not true is Solid, and the count goes on after it", got == [[1, 0], [2, 1], [1, 1], [2, 2]] and _m.combo == 4, str(got))
	await _still()
	got = await _hits([0.0])
	_check("a swing from rest leaves the count alone", got == [[1, 2], [2, 3]], str(got))
	await _rest_up()
	var was := _far
	_far = _e.body_radius + 0.25
	got = await _hits([0.0])
	_check("true clicks too close aren't", got[1][0] < 2 and _m.flaw() == "near", "%s %s" % [got, _m.flaw()])
	_far = was
	for c: Array in [["a last-moment dodge", 0.1, true], ["an early one", 0.3, false]]:
		await _rest_up()
		_m._last_move = "dash"
		_m._last_move_ago = c[1]
		_m.try_dodge(["dash"])
		_m.press()
		await _land()
		_check("%s: %s counter" % [c[0], "a Flawless" if c[2] else "an ordinary"], (_m._step_grade == 2) == c[2] and _m._step_counter, "grade %d" % _m._step_grade)
	await _rest_up()
	_m.perfect_block()
	_m.press()
	await _land()
	_check("a perfect block: a Flawless counter", _m._step_grade == 2 and _m.flawless_count == 1)
	var notes: Array = range(1, 25).map(func(n): return _m.get_node("/root/Sfx").director.flawless_note(n))
	var up := true
	for i in range(1, notes.size()):
		up = up and notes[i] > notes[i - 1]
	_check("the notes climb, a step each, without end", up, str(notes))
	_m.lose_combo()
	_check("a lost combo starts it over", _m.flawless_count == 0)
	await _rest_up()
	_game.flawless_timing = false
	got = await _hits([0.15])
	_check("switched off: spacing alone", got[0][0] == 2 and got[1][0] == 2, str(got))
	quit(1 if _bad else 0)


## A swing from rest, then one clicked `offs` s after the cue each: [grade, run] of every hit.
func _hits(offs: Array) -> Array:
	var out: Array = []
	_m.press()
	await _land()
	out.append([_m._step_grade, _m.flawless_count])
	for off: float in offs:
		while _m.beat_in() > -off + 0.004:
			await _frames(1)
		_m.press()
		while _m.phase != "wind":
			await _frames(1)
		await _land()
		out.append([_m._step_grade, _m.flawless_count])
	return out


func _land() -> void:
	for i in 300:
		if _m.phase in ["active", "follow"] and _m._step_hit:
			return
		await _frames(1)
	_check("a swing landed", false, _m.phase)


func _rest_up() -> void:
	await _still()
	_m.lose_combo()
	await _frames(20)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		if _e and _far > 0.0:
			var fwd: Vector3 = -_p.get_node("Head").global_transform.basis.z
			fwd.y = 0.0
			_e.global_position = _p.global_position + fwd.normalized() * _far + Vector3.DOWN * 0.95
			_e.velocity = Vector3.ZERO
