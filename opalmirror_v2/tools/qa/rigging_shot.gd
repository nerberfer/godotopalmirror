extends SceneTree
## Not a pass/fail test: pictures of what a floor's rooms offer the hook (RuinRigging): each stone stand from 11 m off, and each great
## or chasm hall's fire bowls from its doorway, looking up. Enemies held still.
## QA_FLOOR (default 1), QA_SEED (default 4), QA_KIND (force a room kind), QA_OUT (folder, default /tmp/rigging)
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 -s tools/qa/rigging_shot.gd
var _f := 0
var _views: Array = []
var _out := "/tmp/rigging"


func _env(k: String, other: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else other


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	# drawn only for the last frames before each picture (needs --fixed-fps; remove if the game gets GPU particles)
	RenderingServer.render_loop_enabled = _f > 90 and (_f - 91) % 16 >= 9
	if _f == 3:
		_out = _env("QA_OUT", _out)
		DirAccess.make_dir_recursive_absolute(_out)
		game.dev_floor = int(_env("QA_FLOOR", "1"))
		game.set_meta("ruin_seed", int(_env("QA_SEED", "4")))
		game.ruin_force_kind = _env("QA_KIND", "")
		game.start_run_as("grappler")
		game.god = true
	if _f < 90:
		return false
	var d = get_first_node_in_group("Dungeon")
	var pl = get_first_node_in_group("Player")
	if _f == 90:
		get_first_node_in_group("HUD").visible = false
		pl.process_mode = Node.PROCESS_MODE_DISABLED
		for e in get_nodes_in_group("Enemy"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		for grp: String in d.ruin_builder.roosts:
			var s: Dictionary = d.ruin.spaces[int(grp.substr(1))]
			for top: Vector3 in d.ruin_builder.roosts[grp]:
				var way: Vector3 = Vector3(s.doors[0].pos) - top
				way.y = 0.0
				_views.append([top + way.normalized() * 11.0 + Vector3.DOWN * (top.y - s.center.y - 1.1), top + Vector3.UP, "stand_%s" % s.kind])
		for s: Dictionary in d.ruin.spaces:
			if s.kind in ["great", "chasm"]:
				var at: Vector3 = Vector3(s.doors[0].pos) - Vector3(s.doors[0].normal) * 2.0 + Vector3.UP * 1.1
				_views.append([at, Vector3(s.center) + Vector3.UP * 8.0, "bowls_%s" % s.kind])
		return false
	var n := (_f - 91) / 16
	if n >= _views.size():
		quit(0)
		return true
	var v: Array = _views[n]
	if (_f - 91) % 16 == 0:
		pl.global_position = v[0]
		var to: Vector3 = v[1] - pl.camera.global_position
		pl.head.global_rotation.y = atan2(-to.x, -to.z)
		pl.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if (_f - 91) % 16 == 15:
		root.get_texture().get_image().save_png("%s/%d_%s.png" % [_out, n, v[2]])
		print("SHOT %d %s" % [n, v[2]])
	return false
