extends SceneTree
## Sandstone's own rooms, as the sandbox sets them out (scripts/World/test_rooms.gd; F1 > World):
##   walk    a walking route joins every room's fight floor to its doorways (enemies can use every room)
##   moves   a bot does each room's movement idea with real key presses
##   fight   the fight placed in each room stands on its floor, reaches the player and stays in the room
## QA_SHOTS=<folder> saves a picture of each room from its doorway (the arches: from the middle) and from above instead (needs xvfb-run).
## QA_ONLY=moves or fight runs just that half, so the two can run side by side.
## Usage: godot --headless --path . -s tools/qa/test_rooms_test.gd

## Per route: room, name, points [x, z, what to do on reaching it], and the height to end at. "jump", "dash"
## (dash, then jump) and "kick" (jump at the stone in the middle, kick off it) are pressed there; "slide" is held
## until the next point.
const ROUTES := [
	[0, "slide in, run up the far side", [[0, 15.2, ""], [0, 13.6, "slide"], [0, 2, ""], [0, -15, ""]], 0.0],
	[1, "slide in under the south arch", [[0, 15.5, ""], [0, 12.5, "slide"], [0, 5, ""], [0, 0, ""]], 0.0],
	[1, "slide out under the east arch", [[0, 0, ""], [6, 0, "slide"], [13, 0, ""], [15.5, 0, ""]], 0.0],
	[1, "slide in under the west arch", [[-15.5, 0, ""], [-12.5, 0, "slide"], [-6, 0, ""], [0, 0, ""]], 0.0],
	[1, "slide out under the north arch", [[0, 0, ""], [0, -6, "slide"], [0, -13, ""], [0, -15.5, ""]], 0.0],
	[2, "dash to the island and off it", [[0, 15.8, ""], [0, 14.2, "dash"], [0, 0, ""], [0, -6.4, "dash"], [0, -15, ""]], 0.0],
	[3, "kick off the obelisk onto a block", [[7.3, -1.2, ""], [4.1, 2.0, "kick"], [5.66, 5.66, ""]], 2.8],
	[3, "dash jump on to the next block", [[6.9, 4.4, ""], [2.95, 7.1, "dash"], [-4.6, 6.4, ""]], 2.8],
	[4, "over the gap, down, and back under", [[0, 16.5, ""], [0, 4.0, "dash"], [0, -6, ""], [0, -8.4, "slide"], [0, -15.5, ""], [6, -13, ""],
		[9, -6, ""], [5.2, -6, "slide"], [-5.5, -6, ""], [-9, 0, ""]], 0.0],
]
const KEYS := ["forward", "back", "left", "right", "jump", "sprint", "slide"]
const FIGHT_TIME := 12.0
const STAND := [Vector3(5, 0, 5), Vector3(5, 0, 5), Vector3(5, 0, 5), Vector3(0, 0, 11), Vector3(-6, 0, 8)]   # where you wait, per room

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
var _kicked := false
var _near := {}
var _woken := false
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
					_go("fight" if _only == "fight" else "moves")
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
	elif _hold == "kick":
		if not _kicked:
			head.rotation.y = atan2(here.x - mid.x, here.z - mid.z)
			var touching: bool = _p._wall_normal() != Vector3.ZERO and not _p.is_on_floor()
			if _t < 0.1 or (_t > 0.2 and touching and _p.velocity.y < 1.5):
				Input.action_press("jump")
				_kicked = _t > 0.2
	var passed: bool = (at - from).normalized().dot(to) < 0.0 or to.length() < 0.6
	if passed:
		_hold = pts[_pt][2]
		_pt += 1
		_t = 0.0
		_kicked = false
		if _pt < pts.size():
			return false
	elif _t < 7.0:
		return false
	var end: float = _p.global_position.y - 1.0 - mid.y
	# (a point run past at the wrong height is a missed jump)
	_say(passed and absf(end - float(r[3])) < 0.6, "%s: %s (point %d of %d, height %.1f, top speed %.1f)" % [_rooms.ROOMS[r[0]].name, r[1], _pt, pts.size(), end, _vmax])
	return true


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
	if not _woken and _t > 0.5:                                   # (all of them after you at once: can they get to you?)
		_woken = true
		for e in get_nodes_in_group("Enemy"):
			var st = e.state_machine.current_state
			if e.global_position.x < -1500.0 and "alert_state" in st:
				st.Transitioned.emit(st, st.alert_state)
	for e in get_nodes_in_group("Enemy"):
		if e.global_position.x < -1500.0 and not e.is_queued_for_deletion():
			var dist: float = e.global_position.distance_to(_p.global_position)
			var who := "%s %d" % [e.scene_file_path.get_file().get_basename(), e.get_instance_id() % 1000]
			if who.begins_with("sand_sentry"):
				dist = 0.0                                        # (it never moves)
			_near[who] = minf(_near.get(who, INF), dist)
			if not Geometry2D.is_point_in_polygon(Vector2(e.global_position.x, e.global_position.z), _rooms.graph.spaces[_n].poly) or e.global_position.y < floor_y - 4.0:
				_near[who + " out"] = -1.0
	if _t > FIGHT_TIME:
		_near.erase("set")
		var bad := _near.values().any(func(v): return v < 0.0 or v > 8.0)
		var words: Array = _near.keys().map(func(k): return "%s %.1f" % [k, _near[k]])
		_say(not bad and _near.size() == 5, "fight in %s, nearest each came: %s" % [_rooms.ROOMS[_n].name, ", ".join(words)])
		_near = {}
		_woken = false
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
