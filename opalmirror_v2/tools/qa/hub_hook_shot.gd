extends SceneTree
## Not a pass/fail test: pictures of the Grappler's movement course in the hub, from where you stand before each part.
## QA_OUT (folder, default /tmp/hookcourse). For true light put the override.cfg from notes/hub.md beside project.godot meanwhile.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 -s tools/qa/hub_hook_shot.gd
## [from s, off, floor] and what you look at [s, off, height]
const VIEWS := [["swing", 7.0, 0.0, 0.0, 20.0, 0.0, 5.0], ["wall", 30.0, 0.0, 1.5, 42.0, 0.0, 4.5], ["two_swings", 44.0, 0.0, 5.6, 62.0, 0.0, 4.0],
	["low_hall", 81.0, 0.0, 1.5, 95.0, 0.0, 3.0], ["pillars", 88.0, -3.0, 1.5, 102.0, 0.5, 3.0], ["slams", 123.0, 0.0, 1.5, 136.0, 0.0, 2.5],
	["window", 143.0, 0.0, 1.5, 157.0, 0.0, 5.5], ["last_swing", 158.0, 0.0, 5.0, 178.0, 0.0, 3.0]]
var _f := 0
var _out := "/tmp/hookcourse"


func _process(_d: float) -> bool:
	_f += 1
	RenderingServer.render_loop_enabled = _f > 120 and (_f - 121) % 20 >= 10
	var game = root.get_node_or_null("Game")
	if _f == 3:
		if OS.has_environment("QA_OUT"):
			_out = OS.get_environment("QA_OUT")
		DirAccess.make_dir_recursive_absolute(_out)
		game.player_class = "grappler"
		game.go_hub()
	if _f < 121:
		return false
	var p = get_first_node_in_group("Player")
	if _f == 121:
		get_first_node_in_group("HUD").visible = false
		p.process_mode = Node.PROCESS_MODE_DISABLED
	var n := (_f - 121) / 20
	if n >= VIEWS.size():
		quit(0)
		return true
	var v: Array = VIEWS[n]
	var stone: Script = load("res://scripts/World/Ruin/ruin_hub.gd")
	if (_f - 121) % 20 == 0:
		p.global_position = stone.at(v[1], v[2], float(v[3]) + 1.15)
		var to: Vector3 = stone.at(v[4], v[5], v[6]) - p.camera.global_position
		p.head.global_rotation.y = atan2(-to.x, -to.z)
		p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if (_f - 121) % 20 == 19:
		root.get_texture().get_image().save_png("%s/%d_%s.png" % [_out, n, v[0]])
	return false
