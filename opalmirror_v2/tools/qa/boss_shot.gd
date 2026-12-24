extends SceneTree
## The Geodeback boss's shell phase in game, scripted: armoured, shut in its shell, a plate breaking (the spin and its
## ring), most of the shell gone, the flip, on its back (Exposed, the boss bar gold) and righting itself. The player
## stands QA_DIST m away (default 5) looking at it (QA_PIT=1: on the island he fights on). Shots go to QA_OUT (default /tmp/boss_shots/).
## QA_RINGS=1 instead breaks three plates and shoots each ring's wind-up (early, late) and the ring on its way.
## (QA_RINGS=low, high or wall: only that one.)
## QA_RUBBLE=1 instead breaks two plates, shoots their stones on the floor, then the Shell Roll taking some back.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 -s tools/qa/boss_shot.gd
var _f := 0
var _game = null
var _p = null
var _e = null
var _wait := 0
var _out := ""
var _break_at := {}            # frame -> true: knock the facing plate off then
var _shots := {}               # frame -> name


## QA_CAM=8: from a camera of its own, that many metres from the boss and a bit above, instead of the player's eyes.
var _cam: Camera3D = null


func _follow() -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_p.get_parent().add_child(_cam)
	_cam.make_current()
	var far := float(OS.get_environment("QA_CAM"))
	var d: Vector3 = _p.global_position - _e.global_position
	d.y = 0.0
	d = d.normalized().rotated(Vector3.UP, 0.5)
	_cam.global_position = _e.global_position + d * far + Vector3.UP * far * 0.42
	_cam.look_at(_e.global_position + Vector3.UP * 0.8)


func _physics_process(_delta: float) -> bool:
	_f += 1
	if OS.get_environment("QA_CAM") != "" and _e != null and is_instance_valid(_e):
		_follow()
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		Engine.max_physics_steps_per_frame = 1     # (in step with drawing: a slow renderer otherwise shoots frames late)
		_out = OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/boss_shots/"
		DirAccess.make_dir_recursive_absolute(_out)
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		if OS.get_environment("QA_PIT") != "":          # in the sandbox's boss pit (F1: "In the boss pit")
			get_first_node_in_group("Dungeon").sandbox_boss_pit("geodeback_boss")
		else:
			get_first_node_in_group("Dungeon").sandbox_spawn("geodeback_boss", [])
		return false
	if _f < 56:
		return false
	if OS.get_environment("QA_PIT") != "" and _e == null and _wait < 70:      # (the way to the island is a new floor)
		_wait += 1
		_f = 56
		return false
	if _e == null:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		_e = get_first_node_in_group("Enemy")
		_e.state_machine.on_child_transitioned(_e.state_machine.current_state, "EnemyChase")   # (the bar comes up)
		if OS.get_environment("QA_RUBBLE") != "":
			_break_at = {165: true, 380: true}
			_shots = {180: "00_break", 370: "01_one_down", 590: "02_rubble", 790: "09_shut_again"}
			for k in 6:
				_shots[690 + k * 14] = "0%d_roll" % (3 + k)
			_p.set_physics_process(false)
		elif OS.get_environment("QA_RINGS") != "":
			for k in 3:
				_break_at[165 + k * 240] = true
			_shots = {100: "00_face"}
			_p.set_physics_process(false)            # (held where it stands: the rings would knock it about)
		else:
			_shots = {100: "01_armoured", 150: "02_shell", 175: "03_spin", 200: "04_ring", 240: "05_rest"}
			_break_at[165] = true
			for k in 6:
				_break_at[260 + k * 100] = true
		if OS.get_environment("QA_RINGS") != "" or OS.get_environment("QA_RUBBLE") != "":
			pass
		else:
			_shots[790] = "06_one_left"
			_break_at[810] = true
			_shots[835] = "07_flip_air"
			_shots[865] = "08_landed"
			_shots[950] = "09_on_its_back"
			_shots[1050] = "10_on_its_back_b"
			_shots[1290] = "11_righting"
			_shots[1345] = "12_back_up"
	if _f == 120 and OS.get_environment("QA_RINGS") in ["low", "high", "wall"]:
		_e.state_machine.get_node("ShellPhase")._bag.assign([["low", "high", "wall"].find(OS.get_environment("QA_RINGS"))])
		_break_at = {165: true}
	if _f == 120:
		_e.state_machine.on_child_transitioned(_e.state_machine.current_state, "ShellPhase")
	if _f == 600 and OS.get_environment("QA_RUBBLE") != "":
		_e.state_machine.on_child_transitioned(_e.state_machine.current_state, "ShellSpin")
	if _break_at.has(_f) and _e.plate_shell and OS.get_environment("QA_RINGS") != "":
		var ps = _e.plate_shell                         # (break an intact plate: a knocked-about player may face a bare one)
		var i: int = ps.nearest_intact()
		ps.hp[i] = 1.0
		ps._break(i, ps.plate_point(i), Vector3.FORWARD)
	elif _break_at.has(_f) and _e.plate_shell:
		_e.take_hit(Attack.new(1.0e5, _p, 0.0))
	if _break_at.has(_f) and _e.plate_shell:
		if OS.get_environment("QA_RINGS") != "":
			var ph = _e.state_machine.get_node("ShellPhase")
			var at := int(ph._ring_at * 60.0)
			var nm: String = ["low", "high", "wall"][ph._kind]
			_shots[_f + at / 4] = "%d_%s_a_early" % [_f, nm]
			_shots[_f + at / 2] = "%d_%s_b_half" % [_f, nm]
			_shots[_f + at - 6] = "%d_%s_c_late" % [_f, nm]
			_shots[_f + at + 9] = "%d_%s_d_ring" % [_f, nm]
			_shots[_f + at + 27] = "%d_%s_e_out" % [_f, nm]
	var dist := float(OS.get_environment("QA_DIST")) if OS.get_environment("QA_DIST") != "" else 5.0
	var away: Vector3 = _p.global_position - _e.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.BACK
	if _f < 62:
		_p.global_position = _e.global_position + away.normalized() * dist + Vector3.UP * 1.0
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	var to: Vector3 = _e.global_position + Vector3.UP * 1.3 - _p.camera.global_position
	(_p.get_node("Head") as Node3D).global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	# (only the frames round a shot are drawn: a software renderer is slow)
	RenderingServer.render_loop_enabled = _f < 60 or range(-1, 4).any(func(i: int) -> bool: return _shots.has(_f - i))
	if _shots.has(_f):
		_shot(_shots[_f])
	if _f > 1360 or (_f > 330 and OS.get_environment("QA_RINGS") in ["low", "high", "wall"]) or (_f > 820 and OS.get_environment("QA_RINGS") + OS.get_environment("QA_RUBBLE") != ""):
		quit(0)
		return true
	return false


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out + name + ".png")
