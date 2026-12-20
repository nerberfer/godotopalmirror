extends SceneTree
## 3D enemy deaths (Drayton, Dec 20 2026): every 3D enemy plays its own death clip and its body stays on the
## floor; past EnemyModel.CORPSE_MAX bodies the oldest breaks up and is freed. Kills one of each kind (the scarab
## and the puffer in the air), checks each settles as a corpse with its clip played, then kills scarabs until the
## count passes the cap and checks it holds there.
## Usage: godot --headless --path . -s tools/qa/death_test.gd
var _f := 0
var _game = null
var _p = null
var _kinds := ["sentry", "scarab", "burrower", "toad", "puffer"]
var _i := -1
var _e = null
var _m = null
var _t0 := 0
var _fails := 0
var _killed := false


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
		for n in get_nodes_in_group("Enemy"):
			n.remove_from_group("Enemy")
			n.queue_free()
	if _m == null:
		_i += 1
		if _i >= _kinds.size() + EnemyModel.CORPSE_MAX:
			var n := EnemyModel._corpses.size()
			var live := 0
			for c in EnemyModel._corpses:
				live += 1 if is_instance_valid(c) else 0
			if n != EnemyModel.CORPSE_MAX or live != n:
				_fail("corpses: %d listed, %d valid (cap %d)" % [n, live, EnemyModel.CORPSE_MAX])
			print("DEATH %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
			quit(0)
			return true
		var kind: String = _kinds[_i] if _i < _kinds.size() else "scarab"
		get_first_node_in_group("Dungeon").sandbox_spawn(kind, [])
		_e = null
		_killed = false
		_m = "spawned"
		_t0 = _f
		return false
	var k := _f - _t0
	if not _killed and k >= 4:
		_e = get_first_node_in_group("Enemy")
		if _e == null and k < 60:
			return false
		if _e == null or _e.model == null:
			_fail("%s: no 3D model" % _kinds[mini(_i, _kinds.size() - 1)])
			_m = null
			return false
		_m = _e.model
		_killed = true
		_e.react_hit(Vector3.RIGHT, 1.6, true)
		var a := Attack.new(1.0e5, _p, 4.0)
		a.slashed = true
		_e.health_component.damage(a)
	if _killed and k > 4 + 60 * 5:
		var m = _m
		var nm := String(m.get_parent().name) if is_instance_valid(m) else "?"
		if not is_instance_valid(m) and _i < _kinds.size():
			_fail("%s: body gone" % _kinds[_i])
		elif _i < _kinds.size():
			if not m._corpse:
				_fail("%s: not settled after 5 s" % _kinds[_i])
			var clip := String(m.ap.current_animation) if m.ap else ""
			var played := String(m.ap.assigned_animation) if m.ap else ""
			if not played.begins_with("die"):
				_fail("%s: played %s, not its death" % [_kinds[_i], played])
			var floor_y: float = _floor_under(m.global_position)
			if absf(m.global_position.y - floor_y) > 0.25:
				_fail("%s: model origin %.2f m off the floor" % [_kinds[_i], m.global_position.y - floor_y])
			print("  %s: %s, lying in %s, %.2f m over the floor, %s" % [_kinds[_i], played, nm,
					m.global_position.y - floor_y, "playing" if clip != "" else "held"])
		_m = null
	return false


func _floor_under(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 6.0, 1)
	var r: Dictionary = _p.get_world_3d().direct_space_state.intersect_ray(q)
	return r.position.y if r else p.y


func _fail(msg: String) -> void:
	_fails += 1
	print("  FAIL ", msg)
