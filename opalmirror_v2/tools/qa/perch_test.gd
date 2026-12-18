extends SceneTree
## Enemies never rest on your head (Drayton, Dec 18 2026: "enemies can get stuck on your head", the toad's
## slam too). Drops a toad and a test dummy (an Opalbuster) straight onto a player standing still and
## checks each has slid off and is on the floor a moment later.
## Usage: godot --headless --path . -s tools/qa/perch_test.gd
var _f := 0
var _game = null
var _p = null
var _kinds := ["toad", "dummy"]
var _i := -1
var _e = null
var _t0 := 0
var _fails := 0
var _busy := false


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	if _f == 3:
		_game.start_sandbox()
		return false
	if _f < 50:
		return false
	if _p == null:
		_p = get_first_node_in_group("Player")
		_p.health_component.MaxHealth = 1.0e6
		_p.health_component.health = 1.0e6
	_p.velocity.x = 0.0
	_p.velocity.z = 0.0
	if not _busy:
		_busy = true
		_i += 1
		if _i >= _kinds.size():
			print("PERCH %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
			quit(0)
			return true
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
		get_first_node_in_group("Dungeon").sandbox_spawn(_kinds[_i], [])
		_t0 = _f
		return false
	return false


func _process(_delta: float) -> bool:
	if _p == null or _i < 0 or _i >= _kinds.size():
		return false
	if _e == null:
		if _f - _t0 < 4:
			return false
		_e = get_first_node_in_group("Enemy")
		if _e == null:
			return false
		_e.set_physics_process(true)
		for c in _e.state_machine.get_children():      # no AI: only the fall matters
			c.set_process(false)
			c.set_physics_process(false)
		_e.state_machine.set_process(false)
		_e.state_machine.set_physics_process(false)
		_e.stop()
		_e.global_position = _p.global_position + Vector3.UP * 2.6
		_e.velocity = Vector3.ZERO
		_t0 = _f
		return false
	if _f - _t0 == 120:
		var flat: Vector3 = _e.global_position - _p.global_position
		var up: float = flat.y
		flat.y = 0.0
		var ok: bool = flat.length() > 0.6 and up < 0.6
		if not ok:
			_fails += 1
		print("PERCH %s %s dropped on your head: 2 s later %.2f m aside, %.2f m above your middle" % ["PASS" if ok else "FAIL", _kinds[_i], flat.length(), up])
		_e.remove_from_group("Enemy")
		_e.queue_free()
		_e = null
		_busy = false
	return false
