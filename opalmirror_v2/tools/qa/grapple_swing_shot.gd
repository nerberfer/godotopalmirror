extends SceneTree
## Not a pass/fail test: a swing in a real room, a frame every 0.25 s with the HUD.
## QA_FLOOR (default 1), QA_SEED (default 7), QA_KIND (room kind, default nave), QA_OUT (folder, default /tmp/swing), QA_PITCH (deg up, default 50; about 5 whirls you round a pillar),
## QA_YAW (deg left of the room's middle)
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 -s tools/qa/grapple_swing_shot.gd
var _f := 0
var _t := -1
var _out := "/tmp/swing"


func _env(k: String, other: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else other


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if _f == 3:
		_out = _env("QA_OUT", _out)
		DirAccess.make_dir_recursive_absolute(_out)
		game.dev_floor = int(_env("QA_FLOOR", "1"))
		game.set_meta("ruin_seed", int(_env("QA_SEED", "7")))
		game.ruin_force_kind = _env("QA_KIND", "nave")
		game.start_run_as("grappler")
		game.god = true
	if _f < 90:
		return false
	var pl = get_first_node_in_group("Player")
	if _f == 90:
		var d = get_first_node_in_group("Dungeon")
		for s in d.ruin.spaces:
			if s.kind == _env("QA_KIND", "nave"):
				var door: Dictionary = s.doors[0]
				pl.global_position = Vector3(door.pos) - Vector3(door.normal) * 3.0 + Vector3.UP * 1.1
				var to: Vector3 = Vector3(s.center) - pl.global_position
				pl.head.global_rotation.y = atan2(-to.x, -to.z) + deg_to_rad(float(_env("QA_YAW", "0")))
				break
		for e in get_nodes_in_group("Enemy"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	if _f < 120:
		return false
	_t += 1
	# drawn only for the last frames before each picture (needs --fixed-fps; remove if the game gets GPU particles)
	RenderingServer.render_loop_enabled = _t % 15 in [5, 6, 7, 8, 9, 10] or _t < 7
	if _t == 0:
		pl.camera.rotation.x = deg_to_rad(float(_env("QA_PITCH", "50")))
	if _t == 6:
		root.get_texture().get_image().save_png(_out + "/000.png")
		Input.action_press("block")
		Input.action_press("forward")
	if _t == 40:
		pl.camera.rotation.x = deg_to_rad(8)
	if _t % 15 == 10:
		print("SHOT t%d '%s' speed %.1f at %s" % [_t, pl._hook_state, pl.velocity.length(), pl.global_position])
		root.get_texture().get_image().save_png("%s/%03d.png" % [_out, _t])
	if _t > 118:
		quit(0)
	return false
