extends SceneTree
## Not a pass/fail test: the Opal Mirror (exit_portal.tscn) in a real room. Kills nothing: stands one in front of you,
## lets it arrive, wakes it, then walks round it. QA_FLOOR (default 1), QA_OUT file prefix (default /tmp/mirror).
## Saves rise, asleep, wake (halfway), flash, awake, side and back.
## xvfb-run -a godot --path . --rendering-driver vulkan --resolution 1920x1080 --fixed-fps 60 -s tools/qa/mirror_shot.gd
const AT := 120                                  # it arrives
const WAKE := 220
const SHOTS := {AT + 25: "rise", WAKE - 2: "asleep", WAKE + 33: "wake", WAKE + 66: "flash", WAKE + 130: "awake", WAKE + 140: "side", WAKE + 150: "back"}
var _f := 0
var _m
var _fwd := Vector3.FORWARD
var _eye := 0.0


func _process(_d: float) -> bool:
	_f += 1
	RenderingServer.render_loop_enabled = SHOTS.keys().any(func(s): return _f >= s - 3 and _f <= s)
	var game = root.get_node_or_null("Game")
	if _f == 3:
		game.dev_floor = int(OS.get_environment("QA_FLOOR")) if OS.get_environment("QA_FLOOR") != "" else 1
		game.start_run_as("guardian")
		game.god = true
	if _f < AT:
		return false
	var pl = get_first_node_in_group("Player")
	if _f == AT:
		_stand(pl)
	if _f == WAKE:
		_m.set_awake(true)
	var turn := 0.75 if _f > WAKE + 131 else 0.0
	if _f > WAKE + 141:
		turn = PI * 0.9
	var d := _fwd.rotated(Vector3.UP, turn)
	pl.global_position = _m.global_position - d * 3.6 + Vector3.UP * _eye
	pl.velocity = Vector3.ZERO
	pl.get_node("Head").rotation.y = atan2(-d.x, -d.z)
	pl.camera.rotation.x = 0.0
	if SHOTS.has(_f):
		var out := OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/mirror"
		root.get_texture().get_image().save_png("%s_%s.png" % [out, SHOTS[_f]])
	if _f > WAKE + 152:
		quit()
	return false


## The mirror 3.6 m away, down the longest clear way from where you start.
func _stand(pl) -> void:
	var hud = get_first_node_in_group("HUD")
	if hud._skill_panel.visible:
		hud._close_skills()
	for n in get_nodes_in_group("Enemy"):
		n.process_mode = Node.PROCESS_MODE_DISABLED
	var sp = pl.get_world_3d().direct_space_state
	var base: Vector3 = pl.global_position
	var best := 0.0
	for k in 24:
		var d := Vector3.BACK.rotated(Vector3.UP, TAU * k / 24.0)
		var side := d.cross(Vector3.UP)
		var low := base + Vector3.DOWN * 0.5
		var hit: Dictionary = sp.intersect_ray(PhysicsRayQueryParameters3D.create(low, low + d * 30.0, 1))
		var l: float = 30.0 if hit.is_empty() else base.distance_to(hit.position)
		for w: float in [-1.6, -0.8, 0.8, 1.6]:
			if not sp.intersect_ray(PhysicsRayQueryParameters3D.create(low + d * 0.6 + side * w * 0.4, low + d * 5.0 + side * w, 1)).is_empty():
				l = 0.1
		if l > best:
			best = l
			_fwd = d
	var at := base + _fwd * 3.6
	var g: Dictionary = sp.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 4.0, 1))
	_m = load("res://scenes/world/exit_portal.tscn").instantiate()
	pl.get_parent().add_child(_m)
	_m.global_position = g.position if not g.is_empty() else at
	_eye = base.y - _m.global_position.y
	_m.arrive()
