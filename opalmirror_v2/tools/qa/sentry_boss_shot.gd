extends SceneTree
## The Unblinking Sentry's fight from the player's eyes, scripted (its pit, a player who dodges with the right move and
## counters after each attack): a still every QA_EVERY frames (default 0: none) into QA_OUT (default /tmp/sentry_shots/),
## from QA_FROM to QA_TO (frames of the fight; it ends there). QA_DIST: metres away (default 6). QA_STAGE: the stage it
## starts in. QA_CAM=9: from a camera of its own that far off. QA_FORCE=Volley or Sweep: only that attack. QA_SHUT: how
## many eyes start shut. With --write-movie x.avi it films instead.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 -s tools/qa/sentry_boss_shot.gd
var _f := 0
var _t := -1
var _p = null
var _e = null
var _eyes = null
var _at := Vector3.ZERO
var _low_t := 0
var _up_t := 0
var _swing := 0
var _done := {}
var _cam: Camera3D = null


func _env(nm: String, d: float) -> float:
	return float(OS.get_environment(nm)) if OS.get_environment(nm) != "" else d


func _script_is(n, f: String) -> bool:
	return n.get_script() != null and String(n.get_script().resource_path).ends_with(f)


func _move_for(s) -> String:
	if _script_is(s, "eye_beam.gd"):
		return ["slide", "dash", "jump"][s.kind]
	if _script_is(s, "sand_arc.gd"):
		return "jump" if s.height < 0.8 else "slide"
	return "dash"


func _dance() -> void:
	_low_t -= 1
	_up_t -= 1
	if _low_t == 0:
		_p._set_low(false)
	var u := clampf(1.0 - _up_t / 26.0, 0.0, 1.0)
	_p.global_position = _at + Vector3.UP * (4.0 * 1.1 * u * (1.0 - u) if _up_t > 0 else 0.0)
	var ring = _e.state_machine.get_node("Blinded")._wave
	if is_instance_valid(ring) and ring.time_to_contact(_p) < 0.2 and _up_t < 0:
		_up_t = 26
		_p.melee.movement("jump")
	for s in _eyes.shots:
		if not is_instance_valid(s) or (_script_is(s, "eye_beam.gd") and not s.live):
			continue
		var move := _move_for(s)
		if s.eta(_p) > (0.25 if move == "dash" else 0.2) or _t - int(_done.get(s.get_instance_id(), -99)) < 30:
			continue
		_done[s.get_instance_id()] = _t
		if move == "slide":
			_p._set_low(true)
			_low_t = 26
		elif move == "jump":
			_up_t = 26
		_p.melee.movement(move)


func _look() -> void:
	var to: Vector3 = _e.global_position + Vector3.UP * 2.0 - _p.camera.global_position
	(_p.get_node("Head") as Node3D).global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if _env("QA_CAM", 0.0) > 0.0:
		if _cam == null:
			_cam = Camera3D.new()
			_cam.fov = 60.0
			_p.get_parent().add_child(_cam)
		_cam.make_current()
		var d: Vector3 = (_p.global_position - _e.global_position) * Vector3(1, 0, 1)
		_cam.global_position = _e.global_position + d.normalized().rotated(Vector3.UP, 0.7) * _env("QA_CAM", 9.0) + Vector3.UP * 3.2
		_cam.look_at(_e.global_position + Vector3.UP * 1.6)


func _physics_process(_delta: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		Engine.max_physics_steps_per_frame = maxi(int(_env("QA_STEPS", 1)), 1)      # (2 to film at --fixed-fps 30)
		if OS.get_environment("QA_SEED") != "":
			seed(int(_env("QA_SEED", 0)))
		DirAccess.make_dir_recursive_absolute(_out())
		game.start_sandbox()
	if _f == 30:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("sentry_boss")
	if _f < 100:
		return false
	if _t < 0:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
		_eyes = _e.get_node("Eyes")
		_p.set_physics_process(false)
		var d: Vector3 = (_p.global_position - _e.global_position) * Vector3(1, 0, 1)
		_at = _e.global_position + d.normalized() * _env("QA_DIST", 6.0) + Vector3.UP
		for k in int(_env("QA_SHUT", 0)):
			_eyes.state[k] = 2
		_eyes._show_marks()
		_eyes._set_stage(int(_env("QA_STAGE", 0)))
		if OS.get_environment("QA_FORCE") != "":
			_e.sequences = [[OS.get_environment("QA_FORCE")]]
		_e.state_machine.transition_to("EnemyChase")
	_t += 1
	if not is_instance_valid(_e):
		quit()
		return true
	_look()
	if _e.is_dead:
		return _still()
	_dance()
	var st := String(_e.state_machine.current_state.name)
	# step in to swing once the shots are past (or it lies open), step back out for the next attack
	var open: bool = st == "Blinded" and _e.exposed()
	var clear: bool = st != "Blinded" and _eyes.shots.all(func(s): return not is_instance_valid(s) or s.eta(_p) > 50.0) and _e.strike_in > 50.0
	var go: bool = open or (clear and _eyes.marked() > 0)
	var out: Vector3 = (_at - _e.global_position) * Vector3(1, 0, 1)
	var want := move_toward(out.length(), 2.3 if go else _env("QA_DIST", 6.0), 6.2 / 60.0)
	_at = _e.global_position + out.normalized() * want + Vector3.UP
	_swing -= 1
	if go and want < 2.6 and _swing <= 0 and _p.melee.phase in ["", "idle", "rest", "hold", "follow"]:
		_swing = 12
		_p.melee.press()
	return _still()


func _still() -> bool:
	var every := int(_env("QA_EVERY", 0))
	if every > 0:                       # (only the frames round a still are drawn: a software renderer is slow)
		RenderingServer.render_loop_enabled = _t >= int(_env("QA_FROM", 0)) - 3 and (_t % every == 0 or _t % every >= every - 3)
	if every > 0 and _t >= int(_env("QA_FROM", 0)) and _t % every == 0:
		RenderingServer.frame_post_draw.connect(_save.bind(_t), CONNECT_ONE_SHOT)
	if _t > int(_env("QA_TO", 600)):
		quit()
		return true
	return false


func _out() -> String:
	return OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/sentry_shots/"


func _save(t: int) -> void:
	if not is_instance_valid(_e):
		return
	root.get_texture().get_image().save_png(_out() + "%04d_%s.png" % [t, _e.state_machine.current_state.name])
