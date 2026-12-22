extends SceneTree
## The Unblinking Sentry's fight from the player's eyes, played with real key presses (sentry_bot.gd): a still every
## QA_EVERY frames (default 0: none) into QA_OUT (default /tmp/sentry_shots/), from QA_FROM to QA_TO (frames of the
## fight; it ends there). QA_STAGE: the stage it starts in. QA_CAM=9: from a camera of its own that far off.
## QA_FORCE=Volley, Sweep or Gust: only that attack. QA_SHUT: how many eyes start shut. QA_WRONG=1: the wrong dodges.
## QA_SEED: another roll. With --write-movie x.avi it films instead.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 -s tools/qa/sentry_boss_shot.gd
var _f := 0
var _t := -1
var _p = null
var _e = null
var _eyes = null
var _bot = null
var _cam: Camera3D = null


func _env(nm: String, d: float) -> float:
	return float(OS.get_environment(nm)) if OS.get_environment(nm) != "" else d


func _look() -> void:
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
		_bot = load("res://tools/qa/sentry_bot.gd").new(_p, _e)
		_bot.wrong = _env("QA_WRONG", 0.0) > 0.0
		for k in int(_env("QA_SHUT", 0)):
			_eyes.state[k] = 1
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
		_bot.let_go()
	else:
		_bot.tick()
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
