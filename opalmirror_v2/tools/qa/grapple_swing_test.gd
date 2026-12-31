extends SceneTree
## Swinging on the grapple with real input, over a floor with stone 17 m up: hold to hang from it, push along the arc, let go and
## keep the speed. Checks that a tap still zips, that the rope holds and never drags you over the floor, that swing follows swing
## (the hook comes back), and that a strike out of a swing is a grapple strike which hits harder the faster you go.
## QA_LOG=1 prints the flight.
## godot --headless --path . --fixed-fps 60 -s tools/qa/grapple_swing_test.gd
const AT := Vector3(0, 100, 0)
const ROOF := 17.0
var _f := 0
var _game = null
var _p = null
var _m = null
var _foe = null
var _case := 0
var _t := -1
var _failed := false
var _hits: Array = []
var _top := 0.0
var _low := 99.0
var _far := 0.0
var _swings := 0
var _was := ""
var _count := 0
var _dmg := {}


func _check(label: String, ok: bool) -> void:
	print("SWING ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok


func _tap(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _slab(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = size
	var c := CollisionShape3D.new()
	c.shape = box
	b.add_child(c)
	root.add_child(b)
	b.global_position = at


func _next() -> void:
	for a in ["block", "attack", "forward", "jump"]:
		_tap(a, false)
	_case += 1
	_t = -1


func _physics_process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _f == 3:
		_game.player_class = "grappler"
		_game.start_sandbox()
	elif _f == 50:
		_p = get_first_node_in_group("Player")
		_m = _p.melee
		_m.landed.connect(func(hit): _hits.append([hit.move, _m.grapple_speed]))
		_game.god = true
		for e in get_nodes_in_group("Enemy"):
			e.queue_free()
		_slab(AT + Vector3.DOWN * 1.5, Vector3(40, 1, 400))
		_slab(AT + Vector3.UP * (ROOF - 0.5), Vector3(40, 1, 400))
		get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	elif _f == 60:
		_foe = get_nodes_in_group("Enemy").filter(func(e): return e.dummy)[0]
	if _f < 62:
		return false
	if _t < 0:
		_p.release_grapple_for_strike()
		_m.cancel()
		_m.lose_combo()
		_p.global_position = AT
		_p.velocity = Vector3.ZERO
		_p.head.rotation = Vector3.ZERO
		_p.camera.rotation = Vector3(deg_to_rad(55), 0, 0)
		_game.stats.hook_range = 21.0
		_p.hook_charges = 1
		_foe.global_position = AT + Vector3(12, -0.95, 60)
		_foe._dummy_home = _foe.global_position
		_hits.clear()
		_top = 0.0
		_low = 99.0
		_far = 0.0
		_swings = 0
		_was = ""
		_t = 0
		return false
	_t += 1
	var spd: float = _p.velocity.length()
	var y: float = _p.global_position.y - AT.y
	if _p._hook_state == "swing":
		_top = maxf(_top, spd)
		if _p._swing_t > 0.6:
			_low = minf(_low, y)
		if _was != "swing":
			_swings += 1
		_far = maxf(_far, (_p._hook_point - _p._rope_at()).length() - _p._swing_len)
	_was = _p._hook_state
	if OS.get_environment("QA_LOG") != "" and _t % 6 == 0:
		print("case %d t%d '%s' z %.1f y %.1f v %.1f vy %.1f rope %.1f charges %d armed %s" % [_case, _t, _p._hook_state, _p.global_position.z, y, spd, _p.velocity.y, _p._swing_len, _p.hook_charges, _m.armed])
	match _case:
		0:      # a tap zips
			_tap("block", _t >= 5 and _t < 9)
			if _t == 60:
				_check("a tap overhead zips you up there", _swings == 0 and y > 4.0)
				_next()
		1:      # hold: three seconds on one rope, pushing the way you go
			_tap("block", _t >= 5)
			var f: Vector3 = _p._look_flat()
			_tap("forward", _p.velocity.dot(f) > 0.0)
			if _t == 200:
				_check("held, you swing: %.1f m/s at most, %.1f m over standing at the lowest" % [_top, _low], _swings == 1 and _top > 12.0 and _low > 0.2 and _low < 5.0)
				_check("the rope holds (%.2f m over)" % _far, _far < 1.0)
				_next()
		2:      # swing to swing
			_tap("forward", true)
			if _p._hook_state == "swing":
				_tap("block", not (_p.velocity.y > 4.0 and _p._swing_t > 0.4))
			else:
				_tap("block", _p._hook_state in ["fly", "taut"] or (_t > 5 and (_p.velocity.y < 1.0 and _p.hook_charges > 0)))
			if _t == 420:
				_check("swing to swing: %d swings, %.0f m in 7 s, %.1f m/s at most" % [_swings, -_p.global_position.z, _top], _swings >= 3 and _p.global_position.z < -60.0)
				_next()
		3, 4:   # a strike out of a swing, then one from a pull at rest
			if _case == 4 and _t == 1:
				_p.camera.rotation = Vector3.ZERO
				_foe.global_position = AT + Vector3(0, -0.95, -5)
				_foe._dummy_home = _foe.global_position
			if _case == 3 and _t == 1:
				_foe.global_position = AT + Vector3(0, -0.95, -23)
				_foe._dummy_home = _foe.global_position
			_tap("forward", _case == 3)
			_tap("block", _t >= 5 and (_case == 3 and _hits.is_empty() and _p.global_position.z > -13.0 or _case == 4))
			if _case == 3 and _t > 60:
				_p.camera.rotation.x = deg_to_rad(-15)
			var gap: float = _foe.global_position.distance_to(_p.global_position)
			_tap("attack", _hits.is_empty() and ((_case == 3 and gap < 6.5) or (_case == 4 and _t > 24)) and _t % 2 == 0)
			if _t == 260:
				var ok: bool = not _hits.is_empty() and _hits[0][0] == "grapple"
				var speed: float = _hits[0][1] if ok else 0.0
				_dmg[_case] = speed
				_check("%s lands a grapple strike at %.1f m/s" % ["a swing" if _case == 3 else "a pull", speed], ok)
				if _case == 4:
					_m._ctx = "grapple"
					_m.grapple_speed = _dmg[3]
					var fast: float = _p.skill_fx.step_mult(_m)
					_m.grapple_speed = _dmg[4]
					_check("it hits %.0f%% harder for it" % ((fast / _p.skill_fx.step_mult(_m) - 1.0) * 100.0), fast > _p.skill_fx.step_mult(_m) * 1.1)
				_next()
		5:
			quit(1 if _failed else 0)
			return true
	return false
