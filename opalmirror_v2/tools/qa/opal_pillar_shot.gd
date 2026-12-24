extends SceneTree
## The Opalbuster boss's pillars and their attacks from your eyes, the same every time: standing ones, each of the three shots
## (warning, about to fire, firing), one coming up, one kicked once and then again, and one smashed.
##   QA_OUT=dir [QA_ONLY=stand,high,mid,low,grow,kick,smash] [QA_EVERY=2: a frame every so many, for a film] xvfb-run -a godot --path . \
##       --rendering-driver opengl3 --resolution 960x540 --fixed-fps 30 -s tools/qa/opal_pillar_shot.gd
## Files: <what>_<frame>.jpg.
const SHOTS := {"stand": [40], "high": [30, 64, 86, 116], "mid": [30, 64, 86, 116], "low": [30, 64, 86, 116],
		"grow": [2, 4, 6, 10, 20, 50], "kick": [4, 20, 50, 64, 70, 90], "smash": [6, 14, 24, 36, 60]}
const LONG := {"stand": 45, "high": 155, "mid": 155, "low": 155, "grow": 60, "kick": 110, "smash": 125}
var _f := 0
var _game = null
var _p = null
var _e = null
var _boss = null
var _list: Array = []
var _i := -1
var _n := 999
var _at := Vector3.ZERO           # from the island's middle: where you stand, and what you look at
var _look := Vector3.ZERO
var _pillar = null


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
		for i in load("res://scripts/World/level_theme.gd").THEMES.size():
			if load("res://scripts/World/level_theme.gd").THEMES[i].id == "amethyst":
				_game.sandbox_theme = i
		_game.start_sandbox()
	if _f == 20:
		get_first_node_in_group("Dungeon").sandbox_boss_pit("opalbuster_boss")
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
		_boss.set_physics_process(false)
		_e.sequences = []
		_pillar = load("res://scripts/Enemies/opal_pillar.gd")
		_list = Array(_env("QA_ONLY", "stand,high,mid,low,grow,kick,smash").split(","))
	if _f < 330:                              # (the floor's name fades)
		return false
	_n += 1
	if _i < 0 or _n > int(LONG[_list[_i]]):
		_i += 1
		if _i >= _list.size():
			quit()
			return true
		_n = 0
		_begin(_list[_i])
	_e.attack_timer = 9.0
	if _list[_i] == "kick" and _n in [1, 60]:
		_boss.pillars()[0].kicked(_boss.middle + Vector3(0, 1.4, 1.08))
	_p.global_position = _boss.middle + _at + Vector3.UP
	_p.velocity = Vector3.ZERO
	var to: Vector3 = _boss.middle + _look - _p.camera.global_position
	_p.get_node("Head").global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	if _n % int(_env("QA_EVERY", "1")) == 0 and (OS.get_environment("QA_EVERY") != "" or _n in SHOTS[_list[_i]]):
		root.get_texture().get_image().save_jpg("%s/%d_%s_%03d.jpg" % [_env("QA_OUT", "/tmp"), _i, _list[_i], _n], 0.9)
	if _list[_i] == "smash" and _n == 1:
		for w in _boss.pillars():
			w.shatter(Vector3(1, 0, 0.15).normalized())
	return false


func _begin(what: String) -> void:
	for w in _boss.pillars():
		w.remove_from_group("OpalPillar")
		w.queue_free()
	for b in _boss.beams():
		b.queue_free()
	_at = Vector3(0, 0, 6.5)
	_look = Vector3(0, 2.1, 0)
	_park(Vector3(0, 0, -40))
	seed(3)
	var one = _pillar.plant(_e.get_parent(), _boss.middle, 0.0, _e)
	one._t = 0.0 if what == "grow" else 5.0
	if what == "stand":
		_at = Vector3(-1.0, 0, 7.5)
		_look = Vector3(1.2, 2.3, 0)
		_pillar.plant(_e.get_parent(), _boss.middle + Vector3(_pillar.APART, 0, 0).rotated(Vector3.UP, PI / 6), 0.0, _e)._t = 5.0
	elif what in ["high", "mid", "low"]:
		load("res://scripts/Enemies/pillar_beam.gd").from(one, _boss, {"high": 0, "mid": 1, "low": 2}[what], 1.0)


func _park(at: Vector3) -> void:
	var y: float = _e.global_position.y - _e.floor_point().y
	_e.global_position = _boss.middle + at + Vector3.UP * y
	_e._seq.clear()
	_e.state_machine.current_state.emit_signal("Transitioned", _e.state_machine.current_state, "EnemyChase")
	for n in [_e, _e.state_machine]:
		n.set_physics_process(at.z > -20)
		n.set_process(at.z > -20)
