extends SceneTree
## Swinging round walls and pillars with real input (hold the grapple on stone about your own height), on an open floor: a square and
## a round pillar, a wall of the room (it draws you in instead, and never turns you back), a column on the way to it, a drop, and
## enemies the rope wraps up. QA_LOG=1 prints the flight.
## godot --headless --path . --fixed-fps 60 -s tools/qa/grapple_whirl_test.gd
const AT := Vector3(0, 100, 0)
var _f := 0
var _t := -1
var _case := 0
var _p = null
var _game = null
var _stones: Array = []
var _failed := false
var _turn := 0.0
var _was := Vector3.ZERO
var _top := 0.0
var _least := 99.0
var _high := 0.0
var _on := 0
var _bent := 0
var _far := 0.0
var _y0 := 0.0
var _last := 0.0
var _back := 0.0
var _foe = null
var _wrapped := false
var _by = null
var _both := false
var _held := 0                   # frames it stayed tied, and Exposed, once you had let go
var _open := 0
var _began := 0
var _wind_was := 0.0


func _check(label: String, ok: bool) -> void:
	print("WHIRL ", "PASS " if ok else "FAIL ", label)
	_failed = _failed or not ok


func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _put(at: Vector3, shape: Shape3D) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	root.add_child(b)
	b.global_position = at
	_stones.append(b)


func _box(at: Vector3, size: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = size
	_put(at, s)


func _build() -> void:
	for b in _stones:
		b.queue_free()
	_stones.clear()
	if _case != 6:
		_box(AT + Vector3.DOWN * 1.5, Vector3(80, 1, 80))
	match _case:
		0, 1, 2, 7: _box(AT + Vector3(0, 3, -8), Vector3(1.6, 8, 1.6))
		3, 6:
			var s := CylinderShape3D.new()
			s.radius = 1.1
			s.height = 20.0
			_put(AT + Vector3(0, 3, -8), s)
		4, 9, 10:
			_box(AT + Vector3(0, 3, -14 if _case > 8 else -8), Vector3(40, 8, 1))
			if _case == 9:
				_box(AT + Vector3(2.2, 3, -7), Vector3(1.2, 8, 1.2))
		5:
			for x: float in [-4.5, 4.5]:
				_box(AT + Vector3(x, 3, -2), Vector3(1, 8, 14))
			_box(AT + Vector3(0, 3, -8), Vector3(10, 8, 1))


## Hold on the enemy until frame `off`, then let go and count.
func _wrap_up(off: int) -> void:
	_hold("block", _t >= 5 and _t < off)
	if _t == 4:
		_foe.process_mode = Node.PROCESS_MODE_INHERIT        # (fighting back)
	if OS.get_environment("QA_LOG") != "" and _t % 20 == 0:
		print("  hooked %s, off %.2f, by tied %s dead %s under %s" % [_p._hook_enemy, _foe.center().distance_to(_by.center()) if _by else 0.0, _by.bound() if _by else null, _by.is_dead if _by else null, _by.is_under() if _by else null])
	if _by:
		_by.global_position = AT + Vector3(0, 2.6, -8)
	_both = _both or _by != null and _by.bound()
	if _t > off:
		_held += int(_foe.bound())
		_open += int(_foe.exposed())


func _next() -> void:
	for a in ["block", "left", "right", "forward", "jump"]:
		_hold(a, false)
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
		_game.god = true
		for e in get_nodes_in_group("Enemy"):
			e.queue_free()
	if _f < 60:
		return false
	if _t < 0:
		_build()
		_p.release_grapple_for_strike()
		_p.global_position = AT
		_p.velocity = Vector3.ZERO
		_p.head.rotation = Vector3.ZERO
		_p.camera.rotation = Vector3.ZERO
		_game.stats.hook_range = 20.0
		_game.stats.glove = "binder" if _case == 8 else ""
		_game.perks.erase("hangman")
		if _case == 8:
			_game.perks["hangman"] = true
		_p.hook_charges = 1
		_turn = 0.0
		_top = 0.0
		_least = 99.0
		_high = 0.0
		_on = 0
		_bent = 0
		_back = 0.0
		_wrapped = false
		if _foe != null and is_instance_valid(_foe):
			_foe.queue_free()
		_foe = null
		if _by != null:
			_by.queue_free()
			_by = null
		_held = 0
		_both = false
		_open = 0
		if _case in [8, 11]:                                # one more, 3.6 m off (over it, out of your way)
			_by = load("res://scenes/enemies/sand_sentry.tscn").instantiate()
			_by.process_mode = Node.PROCESS_MODE_DISABLED
			current_scene.add_child(_by)
			_by.global_position = AT + Vector3(0, 2.6, -8)
		if _case in [8, 10, 11, 12]:
			_foe = load("res://scenes/enemies/%s.tscn" % ["dune_burrower", "sand_sentry", "sentry_boss"][1 if _case == 8 else _case - 10]).instantiate()
			_foe.process_mode = Node.PROCESS_MODE_DISABLED
			current_scene.add_child(_foe)
			_foe.global_position = AT + (Vector3(2.4, -1, -7) if _case == 10 else Vector3(0, -1, -8))
		_t = 0
		return false
	_t += 1
	if _t < 3:
		_p.velocity = Vector3.ZERO
		_p.global_position = AT
		return false
	var swings: bool = _p._hook_state == "swing"
	var out: Vector3 = _p.global_position - (AT + Vector3(0, 0, -8))
	out.y = 0.0
	if swings:
		if _on > 0:
			_turn += _was.signed_angle_to(out, Vector3.UP)
		_on += 1
		_top = maxf(_top, _p.velocity.length())
		if _on > 20:
			_least = minf(_least, maxf(Vector2(_p.velocity.x, _p.velocity.z).length(), _last))      # (not the one frame it meets a wall)
			_last = Vector2(_p.velocity.x, _p.velocity.z).length()
		_high = maxf(_high, _p.global_position.y - AT.y)
		_bent = maxi(_bent, _p._bends.size())
		_back = maxf(_back, _p.velocity.z)
	_was = out
	if OS.get_environment("QA_LOG") != "" and _t % 8 == 0:
		print("case %d t%d '%s' at %s v %.1f len %.1f to %.1f bends %d" % [_case, _t, _p._hook_state, _p.global_position - AT, _p.velocity.length(), _p._swing_len, _p._swing_to, _p._bends.size()])
	match _case:
		0:
			_hold("block", _t >= 5 and _t < 9)
			if _t == 60:
				_check("a tap still pulls you to the wall (%.1f m off)" % out.length(), _on == 0 and out.length() < 3.5)
				_next()
		1, 2:
			_hold("block", _t >= 5)
			_hold("right" if _case == 1 else "left", _t < 40)
			if _t == 190:
				_check("held, pushing %s: %.0f degrees round a square pillar, %.1f to %.1f m/s, %.1f m up, %d bends" % ["right" if _case == 1 else "left", rad_to_deg(_turn), _least, _top, _high, _bent],
						_turn * (1.0 if _case == 1 else -1.0) > TAU * 0.75 and _least > 6.0 and _top < 20.0 and _high < 2.0 and _high > 0.3 and _bent > 0)
				_next()
		3:
			_hold("block", _t >= 5)
			if _t == 260:
				_check("a round pillar, no key: %.0f degrees, then it sets you down ('%s')" % [rad_to_deg(_turn), _p._hook_state], absf(_turn) > TAU and _p._hook_state == "")
				_next()
		4:
			_hold("block", _t >= 5)
			_hold("right", _t < 40)
			if _t == 90:
				_check("a wall of the room: drawn in on a curve (%.1f m to the side), then it's over ('%s'); %.1f m/s back at the most" % [_p.global_position.x, _p._hook_state, _back],
						_p.global_position.z < AT.z - 5.5 and _p._hook_state == "" and _p.global_position.x > 1.5 and _back < 1.0)
				_next()
		5:
			_hold("block", _t >= 5)
			_hold("right", _t < 40)
			if _t == 130:
				_check("a tight room: on along its side, %.1f m/s back at the most" % _back, _on > 15 and _back < 1.0)
				_next()
		6:
			_hold("block", _t >= 5)
			_p.camera.rotation.x = 0.0
			if _t == 60:
				_check("over a drop it carries you: %.1f m down after %.1f s" % [AT.y - _p.global_position.y, _on / 60.0], swings and _p.global_position.y > AT.y - 4.0)
				_next()
		7:
			_hold("block", _t >= 5 and _t < 70)
			if _t == 69:
				_y0 = _p.velocity.length()
			if _t == 74:
				_check("let go, you fly on at %.1f of %.1f m/s, a strike from it is a grapple strike, the hook is back" % [_p.velocity.length(), _y0],
						_p.velocity.length() > _y0 * 0.85 and _p.grapple_strike_ready() and _p.hook_charges > 0)
				_next()
		8:
			_wrap_up(130)
			if _t == 420:
				_check("Binder's Grip: tied %.1f s after you let go, and the one 3.6 m off with it %s" % [_held / 60.0, _both], absf(_held / 60.0 - 3.5) < 0.2 and _both)
				_check("Hangman's Rope: Exposed for %.1f s of it, and 1 s more" % (_open / 60.0), _open >= _held + 50)
				_next()
		9, 10:
			_hold("block", _t >= 5)
			_hold("right", _t < 100)
			if _foe and _t == 6:
				_foe.process_mode = Node.PROCESS_MODE_INHERIT
				_foe.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
			_wrapped = _wrapped or _foe and _foe.bound()
			if _t == 150:
				_check("on the way to a wall the rope catches %s: %d bends%s" % ["a column" if _case == 9 else "an enemy", _bent, ", wrapped up %s" % _wrapped if _foe else ""], _bent > 0 and (_foe == null or _wrapped))
				_next()
		11, 12:
			_wrap_up(130)
			_wrapped = _wrapped or _foe.bound()
			if _foe.bound() and _foe.winding > 0.0 and _wind_was <= 0.0:
				_began += 1
			_wind_was = _foe.winding
			if _t == 320:
				_check("hold on %s: round it, wrapped up %s (attacks begun while it was: %d), then loose %s" % [_foe.display_name, _wrapped, _began, not _foe.bound()], _on > 60 and _began == 0 and _wrapped == (_case == 11) and not _foe.bound())
				if _case == 11:
					_check("without them: tied %.1f s, never Exposed, the one 3.6 m off left out" % (_held / 60.0), absf(_held / 60.0 - 2.0) < 0.2 and _open == 0 and not _both)
				_next()
		13:
			quit(1 if _failed else 0)
			return true
	return false
