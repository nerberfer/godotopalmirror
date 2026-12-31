extends SceneTree
## What the rooms and enemies built round the grappling hook promise (Drayton, Dec 31 2026), on a real floor with real input.
##   QA_PART=giant      hold on the huge pillar: more than a lap on one hook, clear of the walls; three scarabs side by side are
##                      wrapped up as one bundle; a Geodeback's roll can't break it
##   QA_PART=colonnade  swing from a shore round one column, let go, hook the next, land on the other shore; both shores joined on foot
##   QA_PART=round      three or four whole columns out in a round room, at least 6 m apart, each with a walker's way round it;
##                      a rolling Geodeback brings one down and lets go of you if you hang on it; the same with an Opalbuster's crystal
##   QA_PART=pack       a scarab pack hovers in one bunch, and still dives
## QA_FLOOR (default 1), QA_SEED (default 7), QA_LOG=1 prints the flight.
## godot --headless --path . --fixed-fps 60 -s tools/qa/hook_rooms_test.gd
const FEET := 1.1
var _f := 0
var _part := "giant"
var _failed := false
var _game
var _rs                          # RuinSandstone, loaded once the game is up (naming it needs the autoloads)
var _d
var _p
var _s: Dictionary
var _at := Vector3.ZERO


func _check(label: String, ok: bool, more := "") -> void:
	print("HOOKROOM ", "PASS " if ok else "FAIL ", label, "  ", more)
	_failed = _failed or not ok


func _env(k: String, other: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else other


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _aim(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	_p.head.global_rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _hold(a: String, on: bool) -> void:
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _stand(at: Vector3) -> void:
	_p.release_grapple_for_strike()
	_p.velocity = Vector3.ZERO
	_p.global_position = at + Vector3.UP * FEET
	_p.hook_charges = 1
	_p.reset_physics_interpolation()
	await _frames(12)
	_p.hook_charges = 1


func _spawn(kind: String, at: Vector3):
	var e = load("res://scenes/enemies/%s.tscn" % kind).instantiate()
	_d.entities.add_child(e)
	e.global_position = at
	return e


func _clear() -> void:
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	await _frames(3)


func _run() -> void:
	await _frames(3)
	_part = _env("QA_PART", "giant")
	_game = root.get_node("Game")
	_rs = load("res://scripts/World/Ruin/ruin_sandstone.gd")
	_game.dev_floor = int(_env("QA_FLOOR", "1"))
	_game.set_meta("ruin_seed", int(_env("QA_SEED", "7")))
	_game.ruin_force_kind = {"giant": "giant", "colonnade": "colonnade"}.get(_part, "rotunda")
	_game.start_run_as("grappler")
	_game.god = true
	await _frames(90)
	_d = get_first_node_in_group("Dungeon")
	_p = get_first_node_in_group("Player")
	for s: Dictionary in _d.ruin.spaces:
		if s.kind == _game.ruin_force_kind:
			_s = s
	_at = _s.center
	for x in get_nodes_in_group("Surprise"):
		x.queue_free()
	await _clear()
	await call("_" + _part)
	print("HOOKROOM ", "FAILED" if _failed else "OK")
	quit(1 if _failed else 0)


## Hold on `at` for `secs` or until it lets go; `each` runs every frame.
func _swing(at: Vector3, secs: float, each: Callable) -> void:
	_aim(at)
	await _frames(2)
	_hold("block", true)
	_hold("right", true)
	for i in 40:
		await physics_frame
		if _p.swinging():
			break
	_hold("right", false)
	_hold("forward", true)
	for i in int(secs * 60):
		await physics_frame
		if not _p.swinging():
			break
		if each.call():
			break
		if OS.has_environment("QA_LOG") and i % 10 == 0:
			var o: Vector3 = _p.global_position - _at
			print("  %.2f  at %.1f %.1f %.1f  r %.1f  speed %.1f  rope %.1f" % [i / 60.0, o.x, o.y, o.z, Vector2(o.x, o.z).length(), _p.velocity.length(), _p._swing_len])
	_hold("block", false)
	_hold("forward", false)


func _giant() -> void:
	var way: Vector3 = _rs._dir(_s, 0.0)
	await _stand(_at + way * 8.0)
	var turn := [0.0, _p.global_position - _at, 0.0]
	await _swing(_at + Vector3.UP * 2.4, 6.0, func() -> bool:
		var o: Vector3 = _p.global_position - _at
		turn[0] += absf(Vector2(turn[1].x, turn[1].z).angle_to(Vector2(o.x, o.z)))
		turn[1] = o
		turn[2] = maxf(turn[2], Vector2(o.x, o.z).length())
		return false)
	_check("more than a lap on one hook", turn[0] > TAU, "%.0f degrees, at most %.1f m out" % [rad_to_deg(turn[0]), turn[2]])
	await _frames(60)
	# three scarabs side by side, in the way of the rope
	await _stand(_at + way * 9.5)
	var foes: Array = []
	var side: Vector3 = way.cross(Vector3.UP)
	for k in 3:
		var e = _spawn("sand_scarab", _at + way.rotated(Vector3.UP, -1.1) * 6.0 + side * (k - 1) * 0.6 + way * (1.1 if k == 1 else 0.0) + Vector3.UP * 2.6)
		e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
		foes.append(e)
	var most := [0]
	_game.perks["hangman"] = true
	await _swing(_at + Vector3.UP * 2.4, 5.0, func() -> bool:
		most[0] = maxi(most[0], foes.filter(func(e) -> bool: return e.bound()).size())
		return most[0] == 3)
	_check("one rope ties up the whole pack", most[0] == 3, "%d of 3" % most[0])
	_check("and with Hangman's Rope they are Exposed", foes.all(func(e) -> bool: return e.exposed()), str(foes.map(func(e): return [e._weak_t, e.get_meta("wrapped", false)])))
	_check("the huge pillar is no column to break", get_nodes_in_group("FightColumn").all(func(c) -> bool: return c.global_position.distance_to(_at) > 3.0))


func _colonnade() -> void:
	var ax: Vector3 = _rs._dir(_s, 0.0)
	var ac: Vector3 = _rs._dir(_s, 0.25)
	var map: RID = _d.nav_region.get_navigation_map()
	var a := _at - ax * 13.0
	var b := _at + ax * 13.0
	var path := NavigationServer3D.map_get_path(map, a, b, true)
	var long := 0.0
	for i in range(1, path.size()):
		long += path[i].distance_to(path[i - 1])
	_check("walkers cross by the bridge", not path.is_empty() and path[-1].distance_to(b) < 1.5 and long < 60.0, "%.0f m" % long)
	var cols: Array = _s.columns
	cols.sort_custom(func(p, q) -> bool: return absf((p - _at).dot(ac)) < absf((q - _at).dot(ac)))
	var first: Vector3 = cols[0] if (cols[0] - _at).dot(ax) < 0.0 else cols[1]
	var second: Vector3 = cols[1] if first == cols[0] else cols[0]
	var over := []
	for off: float in [-3.5, -2.0, 0.0, 2.0, 3.5]:         # from anywhere along the shore, not one lucky spot
		await _stand(first - ax * 7.0 + ac * off)
		var low := [9.0]
		var watch := func() -> bool:
			low[0] = minf(low[0], _p.global_position.y - FEET - _at.y)
			return (_p.global_position - first).dot(ax) > 0.5
		await _swing(first + Vector3.UP * 2.4, 4.0, watch)
		await _frames(3)
		_p.hook_charges = 1
		var got: bool = (_p.global_position - first).dot(ax) > 0.0
		await _swing(second + Vector3.UP * 2.4, 4.0, func() -> bool:
			low[0] = minf(low[0], _p.global_position.y - FEET - _at.y)
			return (_p.global_position - second).dot(ax) > 1.5 and _p.velocity.normalized().dot(ax) > 0.75)
		for i in 90:
			await physics_frame
			if _p.is_on_floor():
				break
		var u: float = (_p.global_position - _at).dot(ax)
		over.append(got and _p.is_on_floor() and u > 8.0 and absf(_p.global_position.y - FEET - _at.y) < 1.0)
		print("  from %.1f: past the first %s, ended %.1f m along, %.1f m up, lowest %.1f" % [off, got, u, _p.global_position.y - FEET - _at.y, low[0]])
	_check("two swings from shore to shore", over.count(true) >= 4, str(over))


func _round() -> void:
	var cols: Array = get_nodes_in_group("FightColumn").filter(func(c) -> bool: return c.global_position.distance_to(_at) < float(_s.r))
	var near := 99.0
	for i in cols.size():
		for j in i:
			near = minf(near, cols[i].global_position.distance_to(cols[j].global_position))
	_check("three or four whole columns, well apart", cols.size() in [3, 4] and near > 6.0, "%d, %.1f m" % [cols.size(), near])
	var wall := 99.0
	for c in cols:
		wall = minf(wall, _rs._wall_dist(_s.poly, c.global_position))
	_check("room for a big one to pass between them and the wall", wall > 3.5, "%.1f m" % wall)
	if cols.is_empty():
		return
	for kind: String in (["column", "crystal"] if _s.get("wall_tex", "") != "Rock030" else ["column"]):      # (the mine's middle is taken)
		var c = cols[0]
		if kind == "crystal":
			c = load("res://scripts/Enemies/crystal_pillar.gd").plant(_d.entities, _at, null)
			await _frames(20)
		var at: Vector3 = c.global_position
		var way: Vector3 = (_at - at if kind == "column" else cols[1].global_position - _at).slide(Vector3.UP).normalized().rotated(Vector3.UP, PI * 0.5 if kind == "column" else PI / cols.size())
		await _stand(at + way * 5.5)
		var foe = _spawn("geodeback", at - way * 3.4 + Vector3.UP * 0.1)
		await _frames(5)
		_aim(at + Vector3.UP * 2.2)
		_hold("block", true)
		for i in 40:
			await physics_frame
			if _p.swinging():
				break
		var on: bool = _p.swinging()
		foe.state_machine.transition_to("ShellSpin")
		var ab = foe.state_machine.current_state
		ab._phase = ab.Phase.SPIN
		ab._t = 2.0
		ab._dir = way
		ab.turn_rate = 0.0
		var hung := false
		for i in 60:
			await physics_frame
			if not is_instance_valid(c):
				hung = _p.swinging()
				break
		_hold("block", false)
		_check("a rolling Geodeback brings the %s down" % kind, not is_instance_valid(c), "swinging on it before: %s" % on)
		_check("and nobody hangs on nothing (%s)" % kind, on and not hung)
		foe.queue_free()
		await _frames(30)


func _pack() -> void:
	var foes: Array = []
	for k in 3:
		foes.append(_spawn("sand_scarab", _at + Vector3(3, 2.6, 0).rotated(Vector3.UP, TAU * k / 3.0)))
	var way: Vector3 = _rs._dir(_s, 0.0)
	await _stand(_at + way * 6.0)
	var tight := 0
	var seen := 0
	var dives := 0
	var was := {}
	for i in 60 * 24:
		await physics_frame
		var up: Array = foes.filter(func(e) -> bool: return is_instance_valid(e) and String(e.state_machine.current_state.name) == "EnemyKite")
		for e in foes:
			var n := String(e.state_machine.current_state.name)
			if n == "Dive" and was.get(e, "") != "Dive":
				dives += 1
			was[e] = n
		if i > 180 and up.size() >= 2:
			seen += 1
			var wide := 0.0
			for a in up:
				for b in up:
					wide = maxf(wide, a.global_position.distance_to(b.global_position))
			tight += int(wide < 2.8)
	_check("the hovering ones keep in a bunch", tight > seen * 0.6, "%d%% of the time" % roundi(100.0 * tight / maxi(seen, 1)))
	_check("and they still dive", dives >= 5, "%d dives in 24 s" % dives)
