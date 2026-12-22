extends SceneTree
## The Opalbuster boss's wind-ups as you see them: you stand still QA_DIST m from him (default 3.4), looking at QA_LOOK m up him
## (default 2.0), and every attack is shot at the same shares of its wind-up. Can each be told from the others by its shape alone?
##   QA_OUT=dir QA_DIST=3.4 [QA_ONLY=slam,low,high,Pillars,Floor,Ring,Charge] xvfb-run -a godot --path . \
##       --rendering-driver opengl3 --resolution 960x540 --fixed-fps 30 -s tools/qa/opal_boss_shot.gd
## QA_HOP=1: with the leap back that comes before the big ones in the fight. QA_ONLY's order is kept.
## Files: <attack>_<n>.jpg, n = the place in SHARES (1.0 = it lands).
const SHARES := [0.25, 0.5, 0.75, 0.93, 1.02]
var _f := 0
var _game = null
var _p = null
var _e = null
var _boss = null
var _list: Array = []
var _i := -1
var _n := 0
var _t := 0.0
var _wait := 0.0
var _dist := 3.4


func _env(n: String, def: String) -> String:
	return OS.get_environment(n) if OS.get_environment(n) != "" else def


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		seed(7)
		_game.set_meta("ruin_seed", 7)
		for i in load("res://scripts/World/level_theme.gd").THEMES.size():
			if load("res://scripts/World/level_theme.gd").THEMES[i].id == "amethyst":
				_game.sandbox_theme = i
		_game.start_sandbox()
		return false
	if _f == 20:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("opalbuster_boss")
		return false
	if _f < 80:
		return false
	if _f == 80:
		_p = get_first_node_in_group("Player")
		_game.god = true
		for n in get_nodes_in_group("Enemy"):
			if n.boss:
				_e = n
			else:
				n.queue_free()
		_boss = _e.get_node("Boss")
		_e.sequences = []
		_dist = float(_env("QA_DIST", "3.4"))
		_list = Array(_env("QA_ONLY", "slam,low,high,Pillars,Floor,Ring,Charge").split(","))
		_wait = 0.5
	_t += delta
	_p.health_component.health = _p.health_component.MaxHealth
	_p.global_position = _boss.middle + Vector3(_dist, 1.0, 0)
	_p.velocity = Vector3.ZERO
	if _i < 0 or _n >= SHARES.size():
		_wait -= delta
		if _wait <= 0.0:
			_i += 1
			if _i >= _list.size():
				quit()
				return true
			_begin()
		_look()
		return false
	_look()
	if _e.state_machine.current_state.name == "Back":
		_t = 0.0
	var wind := _wind()
	if _t >= wind * float(SHARES[_n]):
		root.get_texture().get_image().save_jpg("%s/%d_%s_%d.jpg" % [_env("QA_OUT", "/tmp"), _i, _list[_i], _n], 0.9)
		_n += 1
		_wait = 0.4
	return false


func _look() -> void:
	var to: Vector3 = _e.global_position + Vector3.UP * float(_env("QA_LOOK", "2.0")) - _p.camera.global_position
	_p.get_node("Head").global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _begin() -> void:
	var what: String = _list[_i]
	_n = 0
	_t = 0.0
	for w in _boss.pillars():
		w.queue_free()
		w.remove_from_group("OpalPillar")
	var pillar = load("res://scripts/Enemies/opal_pillar.gd")
	if what in ["Floor", "Ring", "Charge"]:
		pillar.plant(_e.get_parent(), _boss.middle + Vector3(-3, 0, 5), 0.0, _e)
	_e._seq.clear()
	if OS.get_environment("QA_HOP") != "" and not what in ["slam", "low", "high"]:
		_e._seq.append(what)
	_e.global_position = _boss.middle + Vector3.UP * (_e.global_position.y - _e.floor_point().y)
	var st = _e.state_machine.current_state
	var club := what in ["slam", "low", "high"]
	st.emit_signal("Transitioned", st, "EnemyChase")
	st = _e.state_machine.current_state
	st.emit_signal("Transitioned", st, "Clubs" if club else "Back" if OS.get_environment("QA_HOP") != "" else what)
	if club:
		st = _e.state_machine.current_state
		var plan: Array[String] = [what, "low" if what != "low" else "slam"]
		st.plan = plan
		st._wind(1.2)


func _wind() -> float:
	return {"Floor": 1.1, "Charge": 2.0}.get(_list[_i], 1.2)
