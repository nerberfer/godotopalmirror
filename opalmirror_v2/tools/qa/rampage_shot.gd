extends SceneTree
## The Opalbuster's three-hit combo (AbRampage) from your eyes: you stand still QA_DIST m away (default 3.0) in an amethyst room,
## and each blow is shot at the same moments. Can you tell which blow is coming, and what clears it?
##   QA_OUT=dir QA_DIST=3.0 xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 960x540 \
##       --fixed-fps 30 -s tools/qa/rampage_shot.gd
## Files: <n>_<blow>_<time>.jpg; QA_FILM=1 saves every frame instead (f_<n>.jpg)
const TIMES := [["slam", 0.4], ["slam", 0.8], ["slam", 1.1], ["slam", 1.24], ["low", 1.4], ["low", 1.65], ["low", 1.9], ["low", 2.03], ["low", 2.13],
		["high", 2.5], ["high", 2.75], ["high", 2.9], ["high", 3.0], ["high", 3.12], ["reel", 3.8]]
var _f := 0
var _game = null
var _p = null
var _e = null
var _at := Vector3.ZERO
var _way := Vector3.FORWARD
var _n := 0


func _env(n: String, def: String) -> String:
	return OS.get_environment(n) if OS.get_environment(n) != "" else def


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		seed(7)
		_game.set_meta("ruin_seed", 7)
		var themes: Array = load("res://scripts/World/level_theme.gd").THEMES
		for i in themes.size():
			if themes[i].id == "amethyst":
				_game.sandbox_theme = i
		_game.start_sandbox()
	if _f < 60:
		return false
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_game.god = true
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		_at = _p.global_position
		_way = _clear_way()
		get_first_node_in_group("Dungeon").sandbox_spawn("opalbuster", [])
		return false
	if _f < 70:
		return false
	if _f == 70:
		_e = get_first_node_in_group("Enemy")
		_e.global_position = _at + _way * float(_env("QA_DIST", "3.0")) + Vector3.DOWN * 0.95
		_e.attack_timer = 99.0
	if _f == 90:
		_e.state_machine.transition_to("Rampage")
	_p.global_position = _at
	_p.velocity = Vector3.ZERO
	_p.health_component.health = _p.health_component.MaxHealth
	_p.health_component.grant_invuln(1.0)
	var to: Vector3 = _e.global_position + Vector3.UP * float(_env("QA_LOOK", "1.5")) - _p.camera.global_position
	_p.get_node("Head").global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if _env("QA_FILM", "") != "":
		if _f > 80:
			root.get_texture().get_image().save_jpg("%s/f_%03d.jpg" % [_env("QA_OUT", "/tmp"), _f - 81], 0.9)
		return _f >= 240
	if _f <= 90 or _n >= TIMES.size():
		return _n >= TIMES.size()
	var st = _e.state_machine.current_state
	if st == null or st.name != "Rampage" or st._t >= float(TIMES[_n][1]):
		root.get_texture().get_image().save_jpg("%s/%02d_%s_%.2f.jpg" % [_env("QA_OUT", "/tmp"), _n, TIMES[_n][0], TIMES[_n][1]], 0.9)
		_n += 1
	return false


## The longest free line from where you stand.
func _clear_way() -> Vector3:
	var best := 0.0
	var way := Vector3.FORWARD
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
		var q := PhysicsRayQueryParameters3D.create(_at, _at + d * 20.0, 1)
		var hit: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
		var far: float = 20.0 if hit.is_empty() else _at.distance_to(hit.position)
		if far > best:
			best = far
			way = d
	return way
