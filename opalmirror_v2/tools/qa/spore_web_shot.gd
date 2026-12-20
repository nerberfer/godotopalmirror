extends SceneTree
## Spore Puffer spore web in game: the puffer QA_DIST m away (default 9) spits a web at a player
## standing still and looking at it; a shot every QA_EVERY s (default 0.15) from the wind-up until the
## web is gone, named with its eta (the strands are fully taut under 0.35 s).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 --fixed-fps 60 -s tools/qa/spore_web_shot.gd
## (QA_FROM=2.4: start the shots later; QA_OUT folder, default /tmp/web_shots/; QA_SLOW=0.25 slows it down for a slow renderer;
## QA_SIDE=1: watch the spinning from a camera off to the side instead of through your eyes; QA_CATCH=1: no god
## mode, so the net catches you and the shots show its hold, the fungal threads at the screen edges)
var _f := 0
var _game = null
var _p = null
var _e = null
var _t := 0.0
var _next := 0.0
var _n := 0
var _out := ""


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_out = OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/web_shots/"
		DirAccess.make_dir_recursive_absolute(_out)
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_game.god = OS.get_environment("QA_CATCH") == ""      # QA_CATCH=1: take the hit and watch the net's hold
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("puffer", [])
		return false
	if _f < 56:
		return false
	if _e == null:
		_e = get_first_node_in_group("Enemy")
		var dist := float(OS.get_environment("QA_DIST")) if OS.get_environment("QA_DIST") != "" else 9.0
		var fwd := -(_p.get_node("Head") as Node3D).global_transform.basis.z
		fwd.y = 0.0
		_e.global_position = _p.global_position + fwd.normalized() * dist + Vector3.UP * 1.8
		_e.get_node("StateMachine/Spore")._cd = 999.0
		if OS.get_environment("QA_SLOW") != "":
			Engine.time_scale = float(OS.get_environment("QA_SLOW"))
		if OS.get_environment("QA_SIDE") != "":
			var cam := Camera3D.new()
			_p.camera.get_viewport().add_child(cam)
			var side := fwd.normalized().cross(Vector3.UP)
			var mid: Vector3 = _e.global_position - fwd.normalized() * 1.6 + Vector3.UP * 0.1
			cam.global_position = mid + side * 4.2 + Vector3.UP * 0.5 - fwd.normalized() * 2.6
			cam.look_at(mid, Vector3.UP)
			cam.fov = 60.0
			cam.make_current()
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	var to: Vector3 = _e.global_position + Vector3.UP * 0.3 - _p.camera.global_position
	(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if _f == 60:
		var ab = _e.get_node("StateMachine/Web")
		ab._cd = 0.0
		_e.attack_timer = 0.0
		_e.state_machine.current_state.emit_signal("Transitioned", _e.state_machine.current_state, "Web")
	if _f < 60:
		return false
	_t += delta
	var eta := 99.0
	for s in get_nodes_in_group("SporeWeb"):
		eta = minf(eta, s.eta(_p))
	var every := float(OS.get_environment("QA_EVERY")) if OS.get_environment("QA_EVERY") != "" else 0.15
	if _next == 0.0 and OS.get_environment("QA_FROM") != "":     # QA_FROM=2.4: first shot that many s in
		_next = float(OS.get_environment("QA_FROM"))
	if _t >= _next:
		_next += every
		_shot("%02d_t%.2f_eta%.2f" % [_n, _t, eta])
	if _t > 1.3 and get_nodes_in_group("SporeWeb").is_empty() and (OS.get_environment("QA_CATCH") == "" or _t > 5.5) or _t > 8.0 or _n > (int(OS.get_environment("QA_MAX")) if OS.get_environment("QA_MAX") != "" else 40):
		quit(0)
		return true
	return false


func _shot(name: String) -> void:
	_n += 1
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out + name + ".png")
