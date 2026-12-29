extends SceneTree
## The combo's alive sign (Drayton, Dec 27 2026): MeleeCombo.alive, the crosshair's lit circle and the HUD's combo_over. It lights on
## the first hit, stays lit without a gap through a timed combo and a primed move, goes out once, at once, on a mistimed click, a miss
## or a primed move run out, and at rest when nobody clicks; a dodge late in the recovery saves it.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/combo_alive_test.gd
## With QA_OUT=<dir>, under xvfb without --headless: pictures of it lit, primed, lost and saved by Steady Hands instead.
var _p
var _m
var _e
var _hud
var _hold := true                 # the dummy is kept in reach
var _overs := 0
var _over_was := 0.0
var _bad := false
var _shots := OS.get_environment("QA_OUT")


func _initialize() -> void:
	_run()


func _run() -> void:
	await _frames(3)
	var game = root.get_node("Game")
	game.player_class = "guardian"
	game.start_sandbox()
	game.combo_timer = false                    # (the rules before the combo timer; those have combo_timer_test.gd)
	await _frames(50)
	_p = get_first_node_in_group("Player")
	_m = _p.melee
	_hud = get_first_node_in_group("HUD")
	game.god = true
	if _shots == "":
		var ground := StaticBody3D.new()              # open ground: a wall beside you makes swings glance off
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
	get_first_node_in_group("Dungeon").sandbox_spawn("geodeback", [])
	await _frames(25)
	_e = get_first_node_in_group("Enemy")
	_e.make_dummy()
	if _shots != "":
		await _pictures()
		quit(0)
		return

	_check("dark at rest", not _m.alive)
	var lit := await _combo(4)
	_check("lit from the first hit to the fourth", lit and _m.alive and _overs == 0, "overs %d" % _overs)
	var waited := 0
	while _m.alive and waited < 300:
		await _frames(1)
		waited += 1
	_check("nobody clicks: out once, back at rest", _overs == 1 and _m.phase == "" and _hud._arcs._over_n == 4,
			"%.2f s after the click window, count %d" % [-_m.CLICK_LATE + waited / 60.0, _hud._arcs._over_n])

	await _rest()
	await _combo(3)
	while _m.beat_in() > -_m.CLICK_LATE - 0.05:
		await _frames(1)
	_m.press()
	await _frames(2)
	_check("a late click: out at once", not _m.alive and _overs == 1 and _m.phase != "")

	await _rest()
	await _combo(3)
	_m.press()
	_hold = false
	_e.global_position += Vector3(0, 0, 200)
	while _m.phase != "hold":
		await _frames(1)
	_check("a swing that misses: out", not _m.alive and _overs == 1, "count %d" % _m.combo)
	_hold = true

	await _rest()
	await _combo(3)
	_m.movement("dash")
	await _frames(20)
	var primed: bool = _m.armed and _m.alive
	await _frames(70)
	_check("a primed move: lit while it runs, out when it runs out", primed and not _m.armed and not _m.alive and _overs == 1)

	await _rest()
	await _combo(3)
	_m.press()
	while _m.phase != "wind":
		await _frames(1)
	while _m.phase != "active":
		await _frames(1)
	_m._prime("dash", _m.step_i + 1)
	_m.press()
	var asked := 0
	while _m.armed:
		asked += 1 if _m.ring_state().mode == "armed" else 0
		await _frames(1)
	_check("a click waiting for the swing to end: no blue ring asking for it again", asked == 0 and _m.phase == "wind")

	await _rest()
	await _combo(3)
	while _m.phase != "ret":
		await _frames(1)
	_m._counter("", false)
	await _frames(10)
	var saved: bool = _m.alive and _overs == 0
	_m.press()
	while not _m._contact_known or _m.phase == "wind":
		await _frames(1)
	await _frames(3)
	_check("a dodge in the recovery saves it", saved and _m.alive and _overs == 0 and _m.combo > 3, "count %d" % _m.combo)

	await _rest()
	await _combo(2)
	await _rest()
	_m._counter("", false)
	await _frames(5)
	_check("a dodge after it is over doesn't bring it back", not _m.alive and _m.armed)

	# a dodge or a perfect block in the wind-up of the first swing past a finisher goes on with the combo (it began a new one)
	for how in ["dodge", "block"]:
		await _rest()
		await _combo(3)
		_m.press()
		while _m.phase != "wind":
			await _frames(1)
		await _frames(3)
		if how == "block":
			_m.guard_cancel(0.2)
			await _frames(3)
			_m.perfect_block()
		else:
			_m._counter("", false)
		await _frames(3)
		_m.press()
		while not _m._contact_known or _m.phase == "wind":
			await _frames(1)
		await _frames(3)
		_check("a %s just past a finisher goes on with the combo" % how, _m.combo == 5 and _m.alive and _overs == 0, "3 combo became %d" % _m.combo)
	quit(1 if _bad else 0)


## n timed hits on the dummy, up to just inside the last one's click window. True if it stayed lit from the first on.
func _combo(n: int) -> bool:
	_overs = 0
	var lit := true
	_m.press()
	for i in n:
		var guard := 0
		while not (_m.phase in ["active", "follow"] and _m._contact_known and _m.beat_in() <= -0.03):
			await _frames(1)
			lit = lit and (i == 0 or _m.alive)
			guard += 1
			if guard > 400:
				_check("hit %d of %d landed" % [i + 1, n], false, _m.phase)
				return false
		await _frames(1)
		if i < n - 1:
			_m.press()
			while _m.phase != "wind":
				await _frames(1)
				lit = lit and _m.alive
	return lit


func _rest() -> void:
	for i in 400:
		await _frames(1)
		if _m.phase == "" and not _m.armed and not _m.alive:
			break
	await _frames(20)
	_overs = 0


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		if _hud:
			_overs += 1 if _hud._arcs._over > _over_was else 0
			_over_was = _hud._arcs._over
		if _e and _hold:
			var fwd: Vector3 = -_p.get_node("Head").global_transform.basis.z
			fwd.y = 0.0
			_e.global_position = _p.global_position + fwd.normalized() * 2.0 + Vector3.DOWN * 0.95
			_e.velocity = Vector3.ZERO


func _check(what: String, ok: bool, more := "") -> void:
	_bad = _bad or not ok
	print("ALIVE %s %s  %s" % ["PASS" if ok else "FAIL", what, more])


func _shot(id: String) -> void:
	RenderingServer.render_loop_enabled = true       # (off between pictures, to be quick; needs --fixed-fps)
	await process_frame
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(_shots)
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots, id])
	print("saved ", id)
	RenderingServer.render_loop_enabled = false


func _pictures() -> void:
	RenderingServer.render_loop_enabled = false
	await _combo(5)
	_m.press()
	while _m.phase != "wind":
		await _frames(1)
	await _frames(12)
	await _shot("1_alive")
	while not (_m.phase in ["active", "follow"] and _m._contact_known and _m.beat_in() <= 0.0):
		await _frames(1)
	await _shot("2_click_now")
	_hud.beat_held()
	await _frames(9)
	await _shot("3_steady_hands")
	while _m.phase != "ret":
		await _frames(1)
	_hud._arcs._held = 0.0
	await _shot("3b_window_gone")
	_m._counter("dash", false)
	for i in 20:
		_m.keep_counter()
		await _frames(1)
	_m._kept = 1.0
	await _shot("3c_held")
	_m._kept = 0.0
	await _frames(24)
	await _shot("4_primed")
	while _m.alive:
		await _frames(1)
	await _frames(4)
	await _shot("5_lost_a")
	await _frames(7)
	await _shot("6_lost_b")
	await _frames(40)
	await _shot("7_over")
