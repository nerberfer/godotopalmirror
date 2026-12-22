extends SceneTree
## An enemy's 3D model in game (QA_ENEMY: its sandbox spawn key, default toad; QA_LOOK: the height looked at, default 1.2): the real AI against a player standing still QA_DIST m away (default 4.5),
## looking at it. Saves a shot whenever it changes state and a few times into each attack
## (QA_OUT folder, default /tmp/toad_shots/). Needs a display: xvfb-run -a godot --path . --rendering-driver opengl3 \
##   --resolution 960x540 -s tools/qa/toad_shot.gd      (QA_SIDE=5: a camera 5 m off to the side instead of your eyes;
##   QA_TIMES=0.5,1.4: when to shoot, in s into each state; QA_PIN=1: keep the player in place even when hit)
var _f := 0
var _game = null
var _p = null
var _e = null
var _last := ""
var _since := 0
var _n := 0
var _out := ""
var _side: Camera3D
const TIMES := [0.0, 0.6, 1.1, 1.25, 1.3, 1.4, 1.5, 1.6, 1.9]         # s into each state


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_out = OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/toad_shots/"
		DirAccess.make_dir_recursive_absolute(_out)
		if OS.get_environment("QA_THEME") != "":             # QA_THEME=1: the rooms and light of that LevelTheme (LevelTheme.THEMES order)
			_game.sandbox_theme = int(OS.get_environment("QA_THEME"))
		if OS.get_environment("QA_SEED") != "":              # QA_SEED=7: the same rooms and spot every run, to compare looks
			seed(int(OS.get_environment("QA_SEED")))
			_game.set_meta("ruin_seed", int(OS.get_environment("QA_SEED")))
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
		get_first_node_in_group("Dungeon").sandbox_spawn(OS.get_environment("QA_ENEMY") if OS.get_environment("QA_ENEMY") != "" else "toad", [])
		return false
	if _f < 56:
		return false
	if _e == null:
		_e = get_first_node_in_group("Enemy")
		if OS.get_environment("QA_BREAK") != "" and _e.plate_shell:   # QA_BREAK=0,1: those plates knocked off (Geodeback)
			for i in OS.get_environment("QA_BREAK").split(","):
				_e.plate_shell.intact(0)
				_e.plate_shell.hp[int(i)] = 0.0
				_e.plate_shell._break(int(i), _e.plate_shell.plate_point(int(i)), Vector3.ZERO)
	var dist := float(OS.get_environment("QA_DIST")) if OS.get_environment("QA_DIST") != "" else 4.5
	var away: Vector3 = _p.global_position - _e.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.BACK
	if _f < 62 or OS.get_environment("QA_PIN") != "":     # QA_PIN=1: held in place, even when hit
		_p.global_position = _e.global_position + away.normalized() * dist + Vector3.UP * 1.0
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	var look := float(OS.get_environment("QA_LOOK")) if OS.get_environment("QA_LOOK") != "" else 1.2
	var to: Vector3 = _e.global_position + Vector3.UP * look - _p.camera.global_position
	(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if OS.get_environment("QA_SIDE") != "":             # QA_SIDE=1: watch from the side (to see the tongue's whole length)
		if _side == null:
			_side = Camera3D.new()
			_p.camera.get_parent().add_child(_side)
			_side.top_level = true
			_side.fov = 60.0
		var mid: Vector3 = (_e.global_position + _p.global_position) * 0.5 + Vector3.UP * 0.6
		var off: Vector3 = away.normalized().cross(Vector3.UP) * float(OS.get_environment("QA_SIDE")) + away.normalized() * 2.0 + Vector3.UP * 1.2
		_side.global_position = mid + off
		_side.look_at(mid + Vector3.UP * 0.6)
		_side.current = true
	var st := String(_e.state_machine.current_state.name)
	var force := OS.get_environment("QA_FORCE")         # QA_FORCE=Tongue: only that attack, again and again
	if force != "" and st in ["EnemyChase", "EnemyKite"] and _f - _since > 30:
		_e.state_machine.current_state.emit_signal("Transitioned", _e.state_machine.current_state, force)
		st = String(_e.state_machine.current_state.name)
	if OS.get_environment("QA_SLOW") != "":             # QA_SLOW=0.1: slow motion, so a slow renderer still catches fast moves
		Engine.time_scale = float(OS.get_environment("QA_SLOW"))
	if st != _last:
		_last = st
		_since = _f
	var t := (_f - _since) / 60.0
	var times: Array = TIMES
	if OS.get_environment("QA_LASH") != "":             # QA_LASH=1: the tongue's lash, a shot every 0.05 s (run with --fixed-fps 60)
		times = [1.0, 1.22, 1.27, 1.32, 1.37, 1.42, 1.47, 1.52, 1.57, 1.62, 1.67, 1.72, 1.8, 1.9]
	if OS.get_environment("QA_TIMES") != "":            # QA_TIMES=0.5,1.4: shot times into each state
		times = Array(OS.get_environment("QA_TIMES").split(",")).map(func(x): return float(x))
	for k in times:
		if absf(t - k) < 0.5 / 60.0 and (k == 0.0 or not st in ["EnemyChase", "EnemyKite"]):
			_shot("%02d_%s_%.2f" % [_n, st, k])
	if _e.exposed() and _f % 20 == 0:
		_shot("%02d_exposed" % _n)
	if _f > 60 * 25 or _n > (maxi(14, times.size() + 4) if force != "" else 40):
		quit(0)
		return true
	return false


func _shot(name: String) -> void:
	_n += 1
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out + name + ".png")
