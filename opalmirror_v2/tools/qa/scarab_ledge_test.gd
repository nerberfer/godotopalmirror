extends SceneTree
## A scarab that dives down from a high ledge stays down at your level afterwards (Drayton, Dec 21
## 2026: it kept the ledge's hover height and flew straight back up out of reach).
## Usage: godot --headless --path . -s tools/qa/scarab_ledge_test.gd
##   skid:   after diving off a 6 m ledge it skids at chest height over your floor
##   rise:   after the rise it hovers over your floor (hover_height 2.6), not over the ledge
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _p = null
var _a = null
var _floor := 0.0
var _skid_y := 99.0
var _results: Array = []


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	_p.get_parent().add_child(body)
	body.global_position = at


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.player_class = "guardian"
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _f == 50:
		_p = get_first_node_in_group("Player")
		_game.god = true
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn("scarab", [])
		return false
	if _f == 56:
		_a = get_nodes_in_group("Enemy")[0]
		# a test floor of its own far below the sandbox, with a 6 m ledge 9 m ahead of you
		var o := Vector3(0, -300, 0)
		_box(o, Vector3(80, 1, 80))
		_floor = o.y + 0.5
		_box(Vector3(0, _floor + 3.0, -9.0) + o * Vector3(1, 0, 1), Vector3(4, 6, 4))
		_p.global_position = Vector3(0, _floor + 1.0, 0)
		_p.velocity = Vector3.ZERO
		_a.global_position = Vector3(0, _floor + 6.0 + 2.6, -8.0)
		_a._hover_base = INF
		_a.attack_timer = 99.0
		return false
	if _f == 90:
		_a.attack_timer = 0.0
		_a.state_machine.transition_to("Dive")
		return false
	if _f > 90 and _f < 400:
		var st: String = _a.state_machine.current_state.name
		var dive = _a.get_node("StateMachine/Dive")
		if st == "Dive" and dive._phase == 2:
			_skid_y = minf(_skid_y, _a.global_position.y - _floor)
		return false
	if _f == 400:
		_a.attack_timer = 99.0
		var h: float = _a.global_position.y - _floor
		_check("skid", _skid_y < 2.0, "lowest height while skidding %.2f m" % _skid_y)
		_check("rise", h < 4.0, "height over your floor after the rise %.2f m (ledge top 6, hover 2.6), state %s" % [h, _a.state_machine.current_state.name])
		for r in _results:
			print(r)
		quit()
	return false
