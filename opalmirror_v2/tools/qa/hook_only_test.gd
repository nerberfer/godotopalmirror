extends SceneTree
## The attacks only the grappling hook gets you out of (Drayton, Dec 31 2026): the Burrower's Sinkhole, the Puffer's Flood, the
## Geodeback's Quake. On a real floor with real input: standing, running, jumping and dashing all get hit; the hook gets clear.
## Never for another class, never without a hook in time, never two together.
##   QA_ONLY=Sinkhole|Flood|Quake|rules (default: all)   QA_LOG=1 prints the flight   QA_SEED (default 7)
##   QA_SHOTS=<folder>: pictures of the attack from your eyes instead (needs xvfb-run and --rendering-driver opengl3)
## godot --headless --path . --fixed-fps 60 -s tools/qa/hook_only_test.gd
const CASES := {"Sinkhole": "dune_burrower", "Flood": "spore_puffer", "Quake": "geodeback"}
const FEET := 1.1
var _failed := false
var _game
var _d
var _p
var _rs
var _s: Dictionary
var _at := Vector3.ZERO
var _way := Vector3.ZERO


func _check(label: String, ok: bool, more := "") -> void:
	print("HOOKONLY ", "PASS " if ok else "FAIL ", label, "  ", more)
	_failed = _failed or not ok


func _env(k: String, other: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else other


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _aim(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	_p.head.global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _hold(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _let_go() -> void:
	for a in ["block", "forward", "jump", "sprint", "right"]:
		Input.action_release(a)


func _spawn(kind: String, at: Vector3):
	var e = load("res://scenes/enemies/%s.tscn" % kind).instantiate()
	_d.entities.add_child(e)
	e.global_position = at
	return e


func _clear() -> void:
	_let_go()
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	await _frames(170)                                  # (what the last attack left on the floor goes too)


func _run() -> void:
	if OS.has_environment("QA_SHOTS"):
		# drawn only just before each picture: needs --fixed-fps, and must go if the game gets GPU particles
		RenderingServer.render_loop_enabled = false
	await _frames(3)
	_game = root.get_node("Game")
	_rs = load("res://scripts/World/Ruin/ruin_sandstone.gd")
	_game.dev_floor = 1
	_game.set_meta("ruin_seed", int(_env("QA_SEED", "7")))
	_game.ruin_force_kind = "giant"
	_game.start_run_as("grappler")
	await _frames(90)
	_d = get_first_node_in_group("Dungeon")
	_p = get_first_node_in_group("Player")
	for s: Dictionary in _d.ruin.spaces:
		if s.kind == _game.ruin_force_kind:
			_s = s
	_at = _s.center
	_way = _rs._dir(_s, 0.0)
	for x in get_nodes_in_group("Surprise"):
		x.queue_free()
	await _clear()
	var only := _env("QA_ONLY", "")
	if OS.has_environment("QA_SHOTS"):
		await _pictures(only)
		quit()
		return
	for a: String in CASES:
		if only in ["", a]:
			for how: String in ["stand", "run", "jump", "dash", "hook"]:
				await _one(a, how)
	if only in ["", "rules"]:
		await _rules()
	print("HOOKONLY ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


func _ready_up() -> void:
	_p.release_grapple_for_strike()
	_p.velocity = Vector3.ZERO
	_p.global_position = _at + _way * 9.0 + Vector3.UP * FEET
	_p.reset_physics_interpolation()
	_p.hook_charges = 1
	_p.health_component.MaxHealth = 1000.0
	_p.health_component.health = 1000.0
	_p.stamina = 99.0
	await _frames(8)


func _start(a: String):
	await _ready_up()
	var side: Vector3 = _way.cross(Vector3.UP)
	var e = _spawn(CASES[a], _at + _way * 9.0 + side * 6.0 + Vector3.UP * 0.2)
	await _frames(4)
	e.state_machine.transition_to(a)
	return e


func _one(a: String, how: String) -> void:
	var e = await _start(a)
	var ab = e.state_machine.current_state
	var lead: float = ab.lands_in()
	var side: Vector3 = _way.cross(Vector3.UP)
	var t := 0.0
	var top := -9.0
	var landed := -1.0
	var hits := 0
	var was := 1000.0
	while t < lead + 3.2:
		await physics_frame
		t += 1.0 / 60.0
		var on: bool = t > lead - (2.0 if a == "Sinkhole" and how != "hook" else 0.5)
		var f := Engine.get_physics_frames()
		match how:
			"run":
				_aim(_p.camera.global_position - side)
				_hold("forward", t > 0.3)
			"jump":
				_aim(_p.camera.global_position - side)
				_hold("forward", on)
				_hold("jump", on and f % 6 < 3)
			"dash":
				_aim(_p.camera.global_position - side)
				_hold("forward", on)
				_hold("sprint", on and f % 24 < 3)
				_hold("jump", on and f % 24 in [8, 9, 10])
			"hook":
				if not _p.on_rope() and _p._hook_state == "":
					_aim(_at + Vector3.UP * (2.0 if a == "Sinkhole" else 2.6))      # the big pillar
				_hold("block", on)
				_hold("right", on and t < lead + 0.2)
				_hold("forward", on and _p.swinging())
		var h: float = _p.health_component.health
		if h < was:
			hits += 1
			was = h
			if landed < 0.0:
				landed = t
		if OS.has_environment("QA_LOG") and f % 12 == 0:
			var o: Vector3 = _p.global_position - _at
			print("   %.2f  %.1f %.2f %.1f  r %.1f  v %.1f  pulled %.1f  %s  hp %.0f" % [t, o.x, o.y - FEET, o.z, Vector2(o.x, o.z).length(), _p.velocity.length(), _p.undertow.length(), _p._hook_state, h])
	var lost: float = 1000.0 - _p.health_component.health
	if how == "hook":
		_check("%s: the hook gets you clear" % a, lost <= 0.0, "lost %.0f in %d hits" % [lost, hits])
	else:
		_check("%s: %s doesn't" % [a, how], lost > 0.0, "lost %.0f in %d hits, first at %.2f s (due %.2f)" % [lost, hits, landed, lead])
	await _clear()


func _rules() -> void:
	var fair: GDScript = load("res://scripts/Enemies/hook_only.gd")
	for a: String in CASES:
		await _ready_up()
		var e = _spawn(CASES[a], _at + _way * 9.0 + _way.cross(Vector3.UP) * 6.0)
		await _frames(4)
		e.process_mode = Node.PROCESS_MODE_DISABLED
		var ab = e.state_machine.get_node(a)
		fair._last = -99.0
		_check("%s may come" % a, ab.usable(6.0, true))
		_game.stats.grapple = false
		_check("%s never for a class without the hook" % a, not ab.usable(6.0, true))
		_game.stats.grapple = true
		var cd: float = _game.stats.hook_cd
		_game.stats.hook_cd = 9.0
		_p.hook_charges = 0
		_check("%s waits for the hook" % a, not ab.usable(6.0, true))
		_game.stats.hook_cd = cd
		_p.hook_charges = 1
		fair.begin()
		_check("%s never right after another" % a, not ab.usable(6.0, true))
		await _clear()
	# a fight with all three, left to themselves
	fair._last = -99.0
	await _ready_up()
	var foes := []
	var i := 0
	for a: String in CASES:
		foes.append(_spawn(CASES[a], _at + _way.rotated(Vector3.UP, 0.5 * (i - 1) + (0.25 if i > 1 else -0.25)) * 7.0))
		i += 1
	var began := []
	var last := {}
	var all := 0
	for f in 60 * 45:
		await physics_frame
		_p.health_component.health = 1000.0
		_p.hook_charges = 1
		for e in foes:
			var st := String(e.state_machine.current_state.name)
			if st != last.get(e, ""):
				last[e] = st
				if st in CASES:
					began.append([f / 60.0, st])
				elif e.state_machine.current_state.get("windup") != null:
					all += 1
	var close := 99.0
	for k in range(1, began.size()):
		close = minf(close, began[k][0] - began[k - 1][0])
	_check("in 45 s of fighting all three they come now and then, never close together", began.size() >= 1 and close >= 13.9, "%s, among %d other attacks" % [began, all])
	await _clear()


func _pictures(only: String) -> void:
	var out := _env("QA_SHOTS", "/tmp")
	DirAccess.make_dir_recursive_absolute(out)
	_game.god = true
	for a: String in CASES:
		if not only in ["", a]:
			continue
		var e = await _start(a)
		var lead: float = e.state_machine.current_state.lands_in()
		var t := 0.0
		var times: Array = [lead - 1.9, lead - 0.8, lead + 0.35, lead + 0.9, lead + 1.6]
		while t < lead + 2.2:
			await physics_frame
			t += 1.0 / 60.0
			if a == "Quake":                          # over the rings, as from a swing
				_p.global_position.y = _at.y + FEET + 1.0
			var look: Vector3 = e.floor_point() + Vector3.UP * (0.6 if a != "Flood" else 0.9)
			if a == "Sinkhole" and t < lead:
				look = _p.global_position + _way.cross(Vector3.UP) * 2.2 + Vector3.DOWN * 1.0
			_aim(look)
			if a != "Sinkhole":
				_p.velocity = Vector3.ZERO
			RenderingServer.render_loop_enabled = times.any(func(k: float) -> bool: return t > k - 0.1 and t < k + 0.02)
			for k: float in times:
				if absf(t - k) < 0.5 / 60.0:
					await RenderingServer.frame_post_draw
					root.get_viewport().get_texture().get_image().save_png("%s/%s_%.2f.png" % [out, a, k])
		await _clear()
