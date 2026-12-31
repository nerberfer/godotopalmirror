extends SceneTree
## Sandstone's own rooms, as the sandbox sets them out (scripts/World/test_rooms.gd; F1 > World):
##   walk    a walking route joins every room's fight floor to its doorways (enemies can use every room)
##   moves   a bot does each room's movement idea with real key presses
##   fight   the fight placed in each room stands on its floor, reaches the player and stays in the room
## QA_SHOTS=<folder> saves a picture of each room from its doorway (the arches: from the middle) and from above instead (needs xvfb-run).
## QA_ONLY=moves or fight runs just that half, so the two can run side by side.
## Usage: godot --headless --path . -s tools/qa/test_rooms_test.gd

## Per route: room, name, points [x, z, what to do on reaching it], and the height to end at. "jump", "dash"
## (dash, then jump) are pressed there; "slide" is held
## until the next point.
const ROUTES := [
	[0, "slide in, jump the hole, run up the far side", [[0, 15.2, ""], [0, 13.6, "slide"], [0, 4.5, ""], [0, 2.9, "jump"], [0, -15, ""]], 0.0],
	[1, "slide in under the south arch", [[0, 15.5, ""], [0, 12.5, "slide"], [0, 5, ""], [0, 0, ""]], 0.0],
	[1, "slide out under the east arch", [[0, 0, ""], [6, 0, "slide"], [13, 0, ""], [15.5, 0, ""]], 0.0],
	[1, "slide in under the west arch", [[-15.5, 0, ""], [-12.5, 0, "slide"], [-6, 0, ""], [0, 0, ""]], 0.0],
	[1, "slide out under the north arch", [[0, 0, ""], [0, -6, "slide"], [0, -13, ""], [0, -15.5, ""]], 0.0],
	[2, "dash to the island, and off it", [[0, 15.8, ""], [0, 14.2, "dash"], [0, 0, ""], [-2.3, -5.7, "dash"], [-5.6, -13.8, ""], [-6.6, -14.9, ""]], 0.0],
	[3, "dash the gap in the bridge", [[0, 16.5, ""], [0, 4.0, "dash"], [0, -6, ""], [0, -16.5, ""]], 0.0],
]
const KEYS := ["forward", "back", "left", "right", "jump", "sprint", "slide"]
const FIGHT_TIME := 12.0
const PLATE := 1.55              # HangingPlatform.RADIUS (naming the class here would load the player before Game is there)
const STAND := [Vector3(5, 0, 5), Vector3(5, 0, 5), Vector3(5, 0, 5), Vector3(0, 3, 6.5), Vector3(5, 0, 5), Vector3(-6, 0, -13), Vector3(3, 0, 2)]   # where you wait, per room (the crossing: up on the bridge, off its brink: a burrower coming up inside you is pushed aside)

var _f := 0
var _game: Node
var _d: Node
var _p: Node
var _rooms: Node3D
var _phase := "boot"
var _n := 0                      # route, room or picture
var _pt := 0
var _t := 0.0
var _hold := ""
var _vmax := 0.0
var _low := INF                  # how far down you got
var _grabs: Array = []
var _near := {}
var _failed := false
var _shots := OS.get_environment("QA_SHOTS")
var _only := OS.get_environment("QA_ONLY")
var _cam: Camera3D


func _physics_process(delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null:
		return false
	_t += delta
	match _phase:
		"sand":
			if _run_sand():
				_go("moves")
		"boot":
			if _f == 3:
				_game.god = true
				_game.start_sandbox()
			if _f == 60:
				_d = get_first_node_in_group("Dungeon")
				_p = get_first_node_in_group("Player")
				_d.sandbox_test_room(0)
				_rooms = _d._test_rooms
			if _f == 80:
				if _shots != "":
					_go("shots")
				else:
					_walk()
					_go("fight" if _only == "fight" else "sand")
		"moves":
			if _n >= ROUTES.size():
				if _only == "moves":
					quit(1 if _failed else 0)
					return true
				_go("fight")
			elif _run_route(ROUTES[_n]):
				_release()
				_n += 1
				_pt = 0
				_t = 0.0
		"fight":
			if _n >= _rooms.ROOMS.size():
				quit(1 if _failed else 0)
				return true
			_run_fight()
		"shots":
			if _n >= _rooms.ROOMS.size() * 2:
				quit(0)
				return true
			_run_shot()
	return false


func _go(phase: String) -> void:
	_phase = phase
	_n = 0
	_t = 0.0


func _say(ok: bool, what: String) -> void:
	print("ROOMS %s %s" % ["PASS" if ok else "FAIL", what])
	_failed = _failed or not ok


func _release() -> void:
	for k in KEYS:
		Input.action_release(k)


func _walk() -> void:
	var map := _rooms.get_world_3d().navigation_map
	NavigationServer3D.map_force_update(map)
	for i in _rooms.ROOMS.size():
		var sp: Dictionary = _rooms.graph.spaces[i]
		var mid: Vector3 = Vector3(sp.center) + _rooms.ROOMS[i].get("fight", _rooms.SPOTS)[1]
		for d in sp.doors:
			if _rooms.ROOMS[i].name == "The island" or (_rooms.ROOMS[i].name == "The crossing" and d.normal.z < 0.0):
				continue                                 # (over the abyss: the moves dash it)
			var to: Vector3 = Vector3(d.pos) - Vector3(d.normal) * 1.5
			var path := NavigationServer3D.map_get_path(map, mid, to, true)
			var left: float = path[-1].distance_to(to) if not path.is_empty() else INF
			_say(left < 1.0, "walk %s: fight to the %s doorway, stops %.1f m short" % [_rooms.ROOMS[i].name, "south" if d.normal.z > 0.0 else "north", left])


## One frame of a route. True when it's over.
func _run_route(r: Array) -> bool:
	var mid: Vector3 = _rooms.middle(r[0])
	var pts: Array = r[2]
	var head := _p.get_node("Head") as Node3D
	if _pt == 0 or (_pt == 1 and _t < 0.2):                       # (held there: a pull-up still going from the last route moves you)
		var g: Vector3 = _d.ground_hit(mid.x + pts[0][0], mid.z + pts[0][1], mid.y + 4.5, 12.0)
		_p.global_position = g + Vector3.UP * 1.1
		_p.velocity = Vector3.ZERO
		_p.stamina = _p._stamina_max()
		if _pt == 0:
			_t = 0.0
		_pt = 1
		_hold = ""
		_vmax = 0.0
	var at := Vector3(mid.x + pts[_pt][0], 0, mid.z + pts[_pt][1])
	var from := Vector3(mid.x + pts[_pt - 1][0], 0, mid.z + pts[_pt - 1][1])
	var here := Vector3(_p.global_position.x, 0, _p.global_position.z)
	var to := at - here
	for k in KEYS:                                                # (a held slide stays held: a new press is a new slide)
		if k != "slide" or _hold != "slide":
			Input.action_release(k)
	if _t < 0.35 and _pt == 1:
		return false
	_vmax = maxf(_vmax, Vector2(_p.velocity.x, _p.velocity.z).length())
	Input.action_press("forward")
	head.rotation.y = atan2(-to.x, -to.z)
	if _hold == "slide":
		Input.action_press("slide")
	elif _hold == "dash":
		Input.action_press("sprint" if _t < 0.05 else "jump")
		if _t > 0.2:
			_hold = ""
	elif _hold == "jump":
		Input.action_press("jump")
		if _t > 0.1:
			_hold = ""
	var passed: bool = (at - from).normalized().dot(to) < 0.0 or to.length() < 0.6
	if passed:
		_hold = pts[_pt][2]
		_pt += 1
		_t = 0.0
		if _pt < pts.size():
			return false
	elif _t < 7.0:
		return false
	var end: float = _p.global_position.y - 1.0 - mid.y
	# (a point run past at the wrong height is a missed jump)
	_say(passed and absf(end - float(r[3])) < 0.6, "%s: %s (point %d of %d, height %.1f, top speed %.1f)" % [_rooms.ROOMS[r[0]].name, r[1], _pt, pts.size(), end, _vmax])
	return true


## The dune bowl's sand: where standing still takes you from, and whether you get back out. Then up on its platforms:
## a hanging one doesn't move you along, and no jump goes from one pair to the other. True when it's all over.
func _run_sand() -> bool:
	var mid: Vector3 = _rooms.middle(0)
	var tops: Array = _rooms.graph.spaces[0].platforms
	var low: Vector3 = tops[0]
	var high: Vector3 = tops[1]
	var out := (low - mid).slide(Vector3.UP).normalized()
	var side := out.cross(Vector3.UP)
	if (high - mid).dot(side) < 0.0:
		side = -side                                              # (away from the high one is -side)
	var head := _p.get_node("Head") as Node3D
	var flat := func() -> float: return (_p.global_position - mid).slide(Vector3.UP).length()
	var put := func(at: Vector3) -> void:
		if _t < 0.2:
			_p.global_position = at + Vector3.UP * 1.05
			_p.velocity = Vector3.ZERO
			_p.stamina = _p._stamina_max()
	if _hold != "up":                                             # (a held jump stays held: let go early and it's a short hop)
		_release()
	match _n:
		0:                                                        # from the rim, standing still
			var d: Vector3 = (out - side * 1.4).normalized()
			put.call(mid + d * 13.8)
			if _t > 9.5:
				_say(flat.call() < 5.0, "Dune bowl: standing still, the sand takes you from 13.8 to %.1f m from the middle in 9 s" % flat.call())
				_next()
		1:                                                        # walk back out against it
			put.call(mid + Vector3.DOWN * 3.0 + out * 4.0)
			if _t > 0.3:
				var d: Vector3 = (out - side * 1.4).normalized()
				var to: Vector3 = mid + d * 14.6 - _p.global_position
				head.rotation.y = atan2(-to.x, -to.z)
				Input.action_press("forward")
				if to.slide(Vector3.UP).length() < 0.7 or _t > 7.0:
					_say(_t < 5.0, "Dune bowl: run from the middle to the rim against the sand in %.1f s" % (_t - 0.3))
					_next()
		2:                                                        # on a platform it can't
			put.call(low)
			if _t > 3.0:
				var moved: float = (_p.global_position - low).slide(Vector3.UP).length()
				_say(moved < 0.15 and absf(_p.global_position.y - 1.0 - low.y) < 0.3, "Dune bowl: standing on a platform for 3 s moves you %.2f m" % moved)
				_next()
		3, 4, 5:                                                  # rim to low, slope to low, low to high
			var from: Vector3 = [mid + out * 14.6, mid + out * 12.1 + Vector3.DOWN * 0.75, low - (high - low).slide(Vector3.UP).normalized() * 0.8][_n - 3]
			var goal := high if _n == 5 else low
			put.call(from)
			if _t > 0.3:
				var to: Vector3 = goal - _p.global_position
				head.rotation.y = atan2(-to.x, -to.z)
				if to.slide(Vector3.UP).length() > 0.5:
					Input.action_press("forward")
				else:
					Input.action_release("forward")
				var edge: float = to.slide(Vector3.UP).length() - PLATE
				if (edge < [1.7, 0.9, 3.75][_n - 3] and edge > 0.0) and _hold == "":
					_hold = "up"
					Input.action_press("jump")
				elif _hold == "up" and not _p.is_on_floor() and _p.velocity.y < 1.0:      # (at its edge: a mantle takes a press)
					var way := to.slide(Vector3.UP).normalized()
					if Input.is_action_pressed("jump") or _p._ledge(Vector2(way.x, way.z)).is_empty():
						Input.action_release("jump")
					else:
						Input.action_press("jump")
				if _t > 3.0:
					_hold = ""
					var name: String = ["the rim to a low platform", "the slope up onto a low platform", "a low platform to its high one"][_n - 3]
					_say(absf(_p.global_position.y - 1.0 - goal.y) < 0.4, "Dune bowl: %s (height %.1f, wanted %.1f)" % [name, _p.global_position.y - 1.0 - mid.y, goal.y - mid.y])
					_next()
		6:
			var least := INF
			for a: Vector3 in tops.slice(0, 2):
				for b: Vector3 in tops.slice(2):
					least = minf(least, (a - b).slide(Vector3.UP).length() - PLATE * 2.0)
			_say(least > 14.1, "Dune bowl: %.1f m from one pair of platforms to the other (a dash jump with an air dash reaches 14.1)" % least)
			_next()
		7:                                                        # off the island's south ledge into the abyss
			var isle: Vector3 = _rooms.middle(2)
			if _t < 1.0:
				put.call(isle + Vector3(0, 0, 15.2))
			elif _t < 1.2:
				_p.global_position = isle + Vector3(0, 1.0, 10.5)
				_p.velocity = Vector3.ZERO
			elif _t < 6.0:
				_low = minf(_low, _p.global_position.y)
			else:
				var back: Vector3 = _p.global_position - isle
				_say(_low < isle.y - 15.0 and absf(back.y - 1.0) < 0.4 and back.z > 13.0, "The island: fall %.0f m into the abyss, and you're back on the ledge (%s)" % [isle.y - _low, back.snapped(Vector3.ONE * 0.1)])
				_low = INF
				_next()
		8:                                                        # stand still by the bowl's hole: it takes you, and you're put back clear of it
			put.call(mid + Vector3.DOWN * 3.0 + out * 3.2)
			_low = minf(_low, _p.global_position.y)
			if _low < mid.y - 12.0 and _p.global_position.y > mid.y - 4.0:
				_say(flat.call() > 5.0 and flat.call() < 7.0, "Dune bowl: the sand takes you into the hole in %.1f s, and you're back %.1f m from its middle" % [_t, flat.call()])
				_low = INF
				_next()
			elif _t > 12.0:
				_say(false, "Dune bowl: 12 s by the hole and never back from it (%s)" % (_p.global_position - mid))
				return true
		9:                                                        # no hands on the sand: jump at the slope all round, and at the hole's edge from inside
			var turn := int(_t)
			if turn >= 24:
				_say(_grabs.is_empty(), "Dune bowl: jump up the slope 16 ways and fall down the hole 8 ways, mantles on sand: %s" % [_grabs])
				return true
			var into := turn >= 16
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * turn / (8.0 if into else 16.0) + 0.1)
			var here := _t - turn
			if here < 0.1:
				var from: Vector3 = mid + way * (1.5 if into else 7.6)
				_p._mantle_t = 0.0
				_p.global_position = Vector3(from.x, mid.y - 3.0 + (0.6 if into else 1.05), from.z)
				_p.velocity = Vector3.ZERO
			else:
				head.rotation.y = atan2(-way.x, -way.z)
				Input.action_press("forward")
				if not into and fmod(here, 0.45) > 0.1:
					Input.action_press("jump")
				if _p._mantle_t > 0.0 and not _grabs.has(turn):
					_grabs.append(turn)
	return false


func _next() -> void:
	_n += 1
	_t = 0.0


func _run_fight() -> void:
	var mid: Vector3 = _rooms.middle(_n)
	var floor_y: float = mid.y - _rooms.floor_down(_n)
	if _t < 0.1:
		_release()
		if _near.is_empty():
			_d.sandbox_test_room(_n)
			_p.global_position = Vector3(mid.x, floor_y + 1.1, mid.z) + STAND[_n]
			_near = {"set": false}
		return
	if not _near.set:
		_near = {"set": true}
		_d.sandbox_test_fight()
		return
	if _t > 0.5:                      # (all of them after you, and kept so: one that starts too far off gives up. Can they get to you?)
		for e in get_nodes_in_group("Enemy"):
			var st = e.state_machine.current_state
			if e.global_position.x < -1500.0 and st and "alert_state" in st:
				st.Transitioned.emit(st, st.alert_state)
	if _n == 0:                       # (the sand would take you: held there, and across the hole and back every 3 s)
		_p.global_position = Vector3(mid.x, floor_y + 1.0, mid.z) + STAND[0] * (1.0 if fmod(_t, 6.0) < 3.0 else -1.0)
		_p.velocity = Vector3.ZERO
	for e in get_nodes_in_group("Enemy"):
		if e.global_position.x < -1500.0 and not e.is_queued_for_deletion():
			var dist: float = e.global_position.distance_to(_p.global_position)
			var who := "%s %d" % [e.scene_file_path.get_file().get_basename(), e.get_instance_id() % 1000]
			if who.begins_with("sand_sentry"):
				dist = 0.0                                        # (it never moves)
			_near[who] = minf(_near.get(who, INF), dist)
			var at := Vector2(e.global_position.x, e.global_position.z)
			var poly: PackedVector2Array = _rooms.graph.spaces[_n].poly
			# (a hair to the side too: the check is wrong for a point exactly in line with a corner)
			var inside := Geometry2D.is_point_in_polygon(at, poly) or Geometry2D.is_point_in_polygon(at + Vector2(0.013, 0.021), poly)
			if not inside or e.global_position.y < floor_y - 4.0:
				_near[who + " out"] = -1.0
	var most := 10.5 if _n == 3 else 8.0                         # (the crossing: you're up on the bridge, a burrower may circle below)
	var bad := _near.keys().any(func(k): return k != "set" and (_near[k] < 0.0 or _near[k] > most))
	if _t > FIGHT_TIME and not (bad and _t < FIGHT_TIME * 2.0):     # (a burrower can throw sand from 8.5 m for a while first)
		_near.erase("set")
		var words: Array = _near.keys().map(func(k): return "%s %.1f" % [k, _near[k]])
		_say(not bad and _near.size() == 5, "fight in %s, nearest each came: %s" % [_rooms.ROOMS[_n].name, ", ".join(words)])
		_near = {}
		_n += 1
		_t = 0.0


func _run_shot() -> void:
	var i := _n / 2
	var above := _n % 2 == 1
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 80.0
		_rooms.add_child(_cam)
		get_first_node_in_group("HUD").visible = false
		_p.process_mode = Node.PROCESS_MODE_DISABLED
		_p.viewmodel.visible = false
	if _t < 0.1:
		var mid: Vector3 = _rooms.middle(i)
		_cam.global_position = mid + (Vector3(-9.5, 5.5, 9.5) if above else Vector3(0, 1.7, 15.4) if i != 1 else Vector3(3.5, 1.7, 1.5))
		_cam.look_at(mid + (Vector3(1, -2, -1) if above else Vector3(0, 0.6, 0) if i != 1 else Vector3(-1, 1.6, -9.5)))
		_cam.make_current()
	elif _t > 0.5:
		DirAccess.make_dir_recursive_absolute(_shots)
		_cam.get_viewport().get_texture().get_image().save_png("%s/%d_%s.png" % [_shots, i + 1, "above" if above else "door"])
		_n += 1
		_t = 0.0
