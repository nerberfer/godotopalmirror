extends SceneTree
## Grapple strikes with real input on every weapon: tap to fly to an enemy 8 m off, click on the way in or on arrival, and hold to
## pull it in and click. Each must land the weapon's own strike and give the hook back. Then hooking from right beside the enemy,
## over and over, must be no faster than the weapon's beat.
## godot --headless --path . --fixed-fps 60 -s tools/qa/grapple_strike_test.gd
const AT := Vector3(0, 100, 0)
const SHAPE := {"sickle": "rip", "hatchet": "boarding", "spear": "joust", "pick": "flank", "maul": "wreck"}
const CASES := ["way in", "arrival", "pulled"]
var _f := 0
var _game = null
var _p = null
var _m = null
var _foe = null
var _i := 0
var _t := -1
var _hits: Array = []
var _clicked := false
var _shape := ""
var _failed := false
var _heads := ["sickle", "hatchet", "spear", "pick", "maul"]


func _check(label: String, ok: bool) -> void:
	print("STRIKE ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok


func _landed(hit: Dictionary) -> void:
	_hits.append([_f, hit.move, hit.grade])
	_shape = _m._shape_id


func _place(d: float) -> void:
	_p.release_grapple_for_strike()
	_m.cancel()
	_m.lose_combo()
	_p.global_position = AT
	_p.velocity = Vector3.ZERO
	_p.head.rotation = Vector3.ZERO
	_p.camera.rotation = Vector3.ZERO
	_p.hook_charges = 1
	_foe.global_position = AT + Vector3(0, -0.95, -d)
	_foe.velocity = Vector3.ZERO
	_foe._yank_t = 0.0
	_foe._knock = Vector3.ZERO
	_foe._stun = 0.0
	_foe._dummy_home = _foe.global_position
	_hits.clear()
	_clicked = false


func _tap(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _physics_process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _f == 3:
		_game.player_class = "grappler"
		_game.start_sandbox()
	elif _f == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_m.landed.connect(_landed)
		_game.god = true
		for e in get_nodes_in_group("Enemy"):
			e.queue_free()
		var floor := StaticBody3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(60, 1, 60)
		var c := CollisionShape3D.new()
		c.shape = box
		floor.add_child(c)
		root.add_child(floor)
		floor.global_position = AT + Vector3.DOWN * 1.5
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	elif _f == 60:
		_foe = get_nodes_in_group("Enemy").filter(func(e): return e.dummy)[0]
	if _f < 62:
		return false
	var head: String = _heads[_i / 4] if _i / 4 < _heads.size() else ""
	if head == "":
		quit(1 if _failed else 0)
		return true
	var mode := _i % 4
	if _t < 0:
		if mode == 0:
			_game.equipped.head.type = head
			_game.recalc()
			_p.viewmodel.rebuild()
		_place(8.0 if mode < 3 else 2.0)
		_t = 0
		return false
	_t += 1
	# QA_LOG=1 prints how each one goes
	if OS.get_environment("QA_LOG") != "" and mode < 3 and _t % 4 == 0:
		print("%s %s t%d hook '%s' charges %d foe z %.1f me z %.1f y %.1f phase '%s' ctx '%s' armed %s hits %s" % [head, CASES[mode], _t, _p._hook_state, _p.hook_charges,
				_foe.global_position.z, _p.global_position.z, _p.global_position.y, _m.phase, _m._ctx, _m.armed, _hits])
	if mode < 3:
		var gap: float = _foe.global_position.distance_to(_p.global_position)
		_tap("block", _t >= 10 and _t < (40 if mode == 2 else 14))
		var go: bool = (mode == 0 and _t > 14 and gap < 5.0) or (mode == 1 and _t > 20 and _p._hook_state == "" ) or (mode == 2 and _foe._yank_t > 0.0)
		if go and not _clicked:
			_clicked = true
			_tap("attack", true)
		elif _clicked:
			_tap("attack", false)
		if _t == 110:
			var ok: bool = _hits.size() > 0 and _hits[0][1] == "grapple" and _shape == SHAPE[head]
			_check("%s, %s: the grapple strike lands (grade %s) and the hook is back" % [head, CASES[mode], _hits[0][2] if ok else "-"],
					ok and _p.hook_charges == 1)
			_next()
	else:
		# beside it: hook, strike, hook, strike as fast as the hook allows
		_foe.velocity = Vector3.ZERO
		_foe.global_position = AT + Vector3(0, -0.95, -2.0)
		_tap("block", _t % 6 < 2)
		_tap("attack", _t % 6 >= 4)
		if _t == 300:
			var gaps := 0.0
			for k in range(1, _hits.size()):
				gaps += (_hits[k][0] - _hits[k - 1][0]) / 60.0
			gaps /= maxf(_hits.size() - 1, 1)
			_check("%s, spammed beside it: %.2f s a hit (beat %.2f), %d hits" % [head, gaps, _m._beat_len() / _m._tempo(), _hits.size()],
					_hits.size() > 2 and gaps >= _m._beat_len() / _m._tempo() * 0.95)
			_next()
	return false


func _next() -> void:
	_tap("block", false)
	_tap("attack", false)
	_i += 1
	_t = -1
