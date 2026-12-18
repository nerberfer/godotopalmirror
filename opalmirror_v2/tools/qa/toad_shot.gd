extends SceneTree
## Toad Leaper's 3D model in game: the real AI against a player standing still QA_DIST m away (default 4.5),
## looking at it. Saves a shot whenever it changes state and a few times into each attack
## (QA_OUT folder, default /tmp/toad_shots/). Needs a display: xvfb-run -a godot --path . --rendering-driver opengl3 \
##   --resolution 960x540 -s tools/qa/toad_shot.gd
var _f := 0
var _game = null
var _p = null
var _e = null
var _last := ""
var _since := 0
var _n := 0
var _out := ""
const TIMES := [0.0, 0.6, 1.1, 1.4, 1.9]         # s into each state


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_out = OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/toad_shots/"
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
		get_first_node_in_group("Dungeon").sandbox_spawn("toad", [])
		return false
	if _f < 56:
		return false
	if _e == null:
		_e = get_first_node_in_group("Enemy")
	var dist := float(OS.get_environment("QA_DIST")) if OS.get_environment("QA_DIST") != "" else 4.5
	var away: Vector3 = _p.global_position - _e.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.BACK
	if _f < 62:
		_p.global_position = _e.global_position + away.normalized() * dist + Vector3.UP * 1.0
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	var to: Vector3 = _e.global_position + Vector3.UP * 1.2 - _p.camera.global_position
	(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	var st := String(_e.state_machine.current_state.name)
	if st != _last:
		_last = st
		_since = _f
	var t := (_f - _since) / 60.0
	for k in TIMES:
		if absf(t - k) < 0.5 / 60.0 and (k == 0.0 or st != "EnemyChase"):
			_shot("%02d_%s_%.1f" % [_n, st, k])
	if _e.exposed() and _f % 20 == 0:
		_shot("%02d_exposed" % _n)
	if _f > 60 * 25 or _n > 40:
		quit(0)
		return true
	return false


func _shot(name: String) -> void:
	_n += 1
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out + name + ".png")
