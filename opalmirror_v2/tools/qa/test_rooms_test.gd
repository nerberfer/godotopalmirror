extends SceneTree
## The Sandstone test rooms (scripts/World/test_rooms.gd; F1 > World):
##   walk    a walking route joins the doorways of all five rooms' fight floors (enemies can use every room)
##   moves   a bot does each room's movement idea with real key presses
##   fight   the fight placed in each room stands on its floor, reaches the player and stays in the room
## QA_SHOTS=<folder> saves a picture of each room from its doorway and from above instead (needs xvfb-run).
## Usage: godot --headless --path . -s tools/qa/test_rooms_test.gd

## Per route: room, name, points [x, z, what to do on reaching it], and the height to end at. "jump", "dash"
## (dash, then jump) and "kick" (up between two fins) are pressed there; "slide" is held until the next point.
const ROUTES := [
	[0, "slide in, run up the far side", [[0, 15.5, ""], [0, 12.9, "slide"], [0, 2, ""], [0, -15.5, ""]], 0.0],
	[1, "slide under the arch", [[0, 15.5, ""], [0, 11.5, "slide"], [0, 5, ""], [0, 0, ""]], 0.0],
	[2, "short gap, wide gap, short, wide", [[-1.5, 15, ""], [2.7, 15, "jump"], [11, 15, ""], [14.8, 13.5, ""], [14.8, 10.3, "dash"],
		[14.8, 0, ""], [14.8, -2.7, "jump"], [14.8, -11, ""], [13, -14.8, ""], [10.3, -14.8, "dash"], [0, -14.8, ""]], 0.0],
	[2, "back up a ramp", [[0, 0, ""], [5, 0, ""], [14.8, 0, ""]], 0.0],
	[3, "kick up a west slot", [[-6, 5, ""], [-10.3, 5, "kick"], [-14, 5, ""]], 3.0],
	[3, "kick up the east slot", [[6, -5, ""], [10.3, -5, "kick"], [14, -5, ""]], 3.0],
	[3, "round the ledge and off", [[14.5, 9, ""], [14.5, 0, ""], [14.5, -15, ""], [0, -15, ""], [0, -4, ""]], 0.0],
	[4, "a whole lap", [[-14.7, 12, ""], [-14.7, 0, ""], [-14.7, -14.7, ""], [-3.8, -14.7, "dash"], [8, -14.7, ""], [14.7, -14.7, ""],
		[14.7, -6.5, "slide"], [14.7, 9, ""], [14.7, 14.5, ""], [-13, 14.5, ""]], 0.0],
]
const KEYS := ["forward", "back", "left", "right", "jump", "sprint", "slide"]
const FIGHT_TIME := 12.0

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
var _side := 1
var _next_kick := 0.0
var _near := {}
var _failed := false
var _shots := OS.get_environment("QA_SHOTS")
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
					_go("moves")
		"moves":
			if _n >= ROUTES.size():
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
		var mid: Vector3 = _rooms.middle(i) + Vector3.UP * float(_rooms.ROOMS[i].floor)
		for door in [["south", 15.8], ["north", -15.8]]:
			var to: Vector3 = _rooms.middle(i) + Vector3(0, 0, door[1])
			var path := NavigationServer3D.map_get_path(map, mid, to, true)
			var left: float = path[-1].distance_to(to) if not path.is_empty() else INF
			if i == 2:
				_say(left > 1.0, "walk Broken causeway: the %s doorway is a jump away, so enemies stay below" % door[0])
				continue
			_say(left < 1.0, "walk %s: middle to the %s doorway, stops %.1f m short" % [_rooms.ROOMS[i].name, door[0], left])


## One frame of a route. True when it's over.
func _run_route(r: Array) -> bool:
	var mid: Vector3 = _rooms.middle(r[0])
	var pts: Array = r[2]
	var head := _p.get_node("Head") as Node3D
	if _pt == 0:
		var g: Vector3 = _d.ground_hit(mid.x + pts[0][0], mid.z + pts[0][1], mid.y + 4.5, 12.0)
		_p.global_position = g + Vector3.UP * 1.1
		_p.velocity = Vector3.ZERO
		_p.stamina = _p._stamina_max()
		_pt = 1
		_t = 0.0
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
		# between the fins: jump, then off one and the other, then over the ledge
		var along: float = signf(pts[_pt][0])
		head.rotation.y = -along * PI / 2.0
		Input.action_press("right" if _side > 0 else "left")
		var touching: bool = _p._wall_normal() != Vector3.ZERO and not _p.is_on_floor()
		if _t < 0.1 or (_t > 0.2 and touching and _t >= _next_kick and _p.velocity.y < 0.6):
			Input.action_press("jump")
			_next_kick = _t + 0.15
			if _t > 0.2:
				_side = -_side
	var passed: bool = (at - from).normalized().dot(to) < 0.0 or to.length() < 0.6
	if passed:
		_hold = pts[_pt][2]
		_pt += 1
		_t = 0.0
		_side = 1
		_next_kick = 0.0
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
	var floor_y: float = mid.y + float(_rooms.ROOMS[_n].floor)
	if _t < 0.1:
		_release()
		if _near.is_empty():
			_d.sandbox_test_room(_n)
			_p.global_position = Vector3(mid.x + 5.0, floor_y + 1.1, mid.z + 5.0)
			_near = {"set": false}
		return
	if not _near.set:
		_near = {"set": true}
		_d.sandbox_test_fight()
		return
	for e in get_nodes_in_group("Enemy"):
		if e.global_position.x < -1500.0 and not e.is_queued_for_deletion():
			var dist: float = e.global_position.distance_to(_p.global_position)
			var who := "%s %d" % [e.scene_file_path.get_file().get_basename(), e.get_instance_id() % 1000]
			if who.begins_with("sand_sentry"):
				dist = 0.0                                        # (it never moves)
			_near[who] = minf(_near.get(who, INF), dist)
			var l: Vector3 = e.global_position - mid
			if absf(l.x) > 17.0 or absf(l.z) > 20.0 or e.global_position.y < floor_y - 4.0:
				_near[who + " out"] = -1.0
	if _t > FIGHT_TIME:
		_near.erase("set")
		var bad := _near.values().any(func(v): return v < 0.0 or v > 8.0)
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
		_cam.global_position = mid + (Vector3(-15.5, 9.8, 15.5) if above else Vector3(0, 1.7, 16.5))
		_cam.look_at(mid + (Vector3(1, -2, -1) if above else Vector3(0, 0.6, 0)))
		_cam.make_current()
	elif _t > 0.5:
		DirAccess.make_dir_recursive_absolute(_shots)
		_cam.get_viewport().get_texture().get_image().save_png("%s/%d_%s.png" % [_shots, i + 1, "above" if above else "door"])
		_n += 1
		_t = 0.0
