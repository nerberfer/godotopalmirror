extends SceneTree
## The Grotto's own rooms, as the sandbox sets them out (scripts/World/test_rooms.gd; F1 > World):
##   walk    a walking route joins every doorway to the fight and to the other doorway
##   moves   a bot does each room's movement idea with real key presses
##   stones  a swinging stone throws you and enemies into the abyss; you come back beside it
##   water   it slows you and walking enemies, and a bank leads out
##   fight   the fight placed in each room stands on its floor and stays in the room
## QA_SHOTS=<folder> saves pictures of each room instead (needs xvfb-run).
## Usage: godot --headless --path . -s tools/qa/grotto_rooms_test.gd

## Per route: room, name, points [x, z, what to do on reaching it], and the height to end at (test_rooms_test.gd).
const ROUTES := [
	[0, "run the bridge between the swinging stones", [[0, 10, ""], [0, 8.4, "wait"], [0, -9, ""]], 0.0],
	[0, "dash over the abyss", [[6, 11, ""], [6, 5.6, "dash"], [6, -9, ""]], 0.0],
	[0, "run round its end", [[12.4, 6, ""], [12.4, -6, ""]], 0.0],
	[1, "slide down the root and leap", [[0, 17.6, ""], [0, 15.6, "slide"], [0, 6.4, "jump"], [0, -4, ""]], 0.0],
	[1, "slide under a low root", [[0, -6, ""], [-3.6, -8.3, "slide"], [-8.5, -11.6, ""]], 0.0],
	[1, "run back up the root", [[0, 3, ""], [0, 17.0, ""]], 4.0],
	[2, "jump from shore to stone to stone", [[0, 20, ""], [0.3, 17.4, "jump"], [0.5, 9, ""], [0.2, 0.9, "jump"], [-0.6, -8, ""]], 0.0],
	[2, "hop the small stones on one side", [[-2, 4, ""], [-5.0, 2.0, "jump"], [-8.3, 0.3, ""], [-9.2, -0.6, "jump"], [-11.5, -5.2, ""], [-10.4, -6.0, "jump"], [-3.5, -8, ""]], 0.0],
	[2, "hop the small stones on the other", [[3, 5.5, ""], [5.1, 2.7, "jump"], [9.3, -1.0, ""], [9.6, -2.2, "jump"], [10.8, -7.2, ""], [9.5, -7.6, "jump"], [2, -9, ""]], 0.0],
	[2, "go on to the farthest small stone", [[10.8, -6.2, ""], [10.5, -8.2, "jump"], [9.0, -14.4, ""]], 0.0],
	[2, "wade in and walk out up a bank", [[12.2, 7, ""], [2, 7, ""]], 0.0],
]
const KEYS := ["forward", "back", "left", "right", "jump", "sprint", "slide"]
const FIGHT_TIME := 10.0
const VIEWS := [[Vector3(5, 2, 15), Vector3(-1, 0.5, -4)], [Vector3(-11, 6.5, 9), Vector3(2, -1, -4)], [Vector3(0, 5.6, 17.4), Vector3(0, 0.5, -3)],
	[Vector3(-9, 5.5, 4), Vector3(4, 0, -7)], [Vector3(1, 2, 18.6), Vector3(0, -0.3, 0)], [Vector3(-12, 7, 7), Vector3(3, -1, -4)]]

var _f := 0
var _game: Node
var _d: Node
var _p: Node
var _rooms: Node3D
var _phase := "boot"
var _n := 0
var _pt := 0
var _t := 0.0
var _hold := ""
var _vmax := 0.0
var _low := INF
var _e: Node = null
var _seen := {}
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
				_d.sandbox_test_room(0, "grotto")
				_rooms = _d._test_rooms
			if _f >= 90 and (_f == 900 or _mapped()):
				if _shots == "":
					_walk()
				_go("shots" if _shots != "" else "moves")
		"moves":
			if _n >= ROUTES.size():
				_go("stone")
			elif _run_route(ROUTES[_n]):
				_release()
				_n += 1
				_pt = 0
				_t = 0.0
		"stone":
			_run_stone()
		"water":
			_run_water()
		"fight":
			if _n >= _rooms.rooms.size():
				quit(1 if _failed else 0)
				return true
			_run_fight()
		"shots":
			if _n >= VIEWS.size():
				quit(0)
				return true
			_run_shot()
	return false


func _go(phase: String) -> void:
	_phase = phase
	_n = 0
	_t = 0.0


func _say(ok: bool, what: String) -> void:
	print("GROTTO %s %s" % ["PASS" if ok else "FAIL", what])
	_failed = _failed or not ok


func _release() -> void:
	for k in KEYS:
		Input.action_release(k)


## The navigation map is made on its own thread: is it there yet?
func _mapped() -> bool:
	var map := _rooms.get_world_3d().navigation_map
	var c: Vector3 = _rooms.graph.spaces[2].center
	return not NavigationServer3D.map_get_path(map, c + Vector3(1, 0, 7), c + Vector3(-1, 0, -9), true).is_empty()


func _walk() -> void:
	var map := _rooms.get_world_3d().navigation_map
	NavigationServer3D.map_force_update(map)
	for i in _rooms.rooms.size():
		var sp: Dictionary = _rooms.graph.spaces[i]
		for spot: Vector3 in _rooms.rooms[i].fight:
			for d in sp.doors:
				var to: Vector3 = Vector3(d.pos) - Vector3(d.normal) * 1.5
				var path := NavigationServer3D.map_get_path(map, Vector3(sp.center) + spot, to, true)
				var left: float = path[-1].distance_to(to) if not path.is_empty() else INF
				_say(left < 1.0, "walk %s: from %s to the %s doorway, stops %.1f m short" % [_rooms.rooms[i].name, spot, "south" if d.normal.z > 0.0 else "north", left])


## One frame of a route. True when it's over.
func _run_route(r: Array) -> bool:
	var mid: Vector3 = _rooms.middle(r[0])
	var pts: Array = r[2]
	var head := _p.get_node("Head") as Node3D
	if _pt == 0 or (_pt == 1 and _t < 0.2):                       # (held there: a pull-up still going from the last route moves you)
		var g: Vector3 = _d.ground_hit(mid.x + pts[0][0], mid.z + pts[0][1], mid.y + 5.5, 14.0)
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
	elif _hold == "wait":                                         # (for the first stone to have gone by)
		Input.action_release("forward")
		if _t > 4.0 or (_swings()[0].off(0.75) > 4.0 and _swings()[0].off(0.75) > _swings()[0].off(0.7)):
			_hold = ""
			_t = 0.0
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
	_say(passed and absf(end - float(r[3])) < 0.6, "%s: %s (point %d of %d, height %.1f, top speed %.1f)" % [_rooms.rooms[r[0]].name, r[1], _pt, pts.size(), end, _vmax])
	return true


func _swings() -> Array:
	return _rooms.find_children("*", "", true, false).filter(func(n): return "fells" in n)      # (naming SwingStone would load Sfx before it is there)


## Stand on the bridge in the first stone's way, then a toad there.
func _run_stone() -> void:
	var mid: Vector3 = _rooms.middle(0)
	match _n:
		0:
			if _t < 0.1:
				_p.global_position = mid + Vector3(0, 1.05, 11)      # (solid ground to come back to)
				_p.velocity = Vector3.ZERO
			elif _t > 0.6 and _t < 0.7:
				_p.global_position = mid + Vector3(0, 1.05, 2.5)
			elif _t > 0.7:
				_low = minf(_low, _p.global_position.y)
				if _low < mid.y - 15.0 and _p.global_position.y > mid.y:
					var back: Vector3 = _p.global_position - mid
					_say(absf(back.y - 1.0) < 0.5 and back.z > 5.0, "Swinging stones: hit on the bridge, you fall and are back at %s" % back.snapped(Vector3.ONE * 0.1))
					_n = 1
					_t = 0.0
				elif _t > 9.0:
					_say(false, "Swinging stones: 8 s in its way and no fall (%s)" % (_p.global_position - mid))
					_n = 1
					_t = 0.0
		1:
			if _e == null:
				_p.global_position = mid + Vector3(0, 1.05, 12)
				_e = _d.ENEMY_SCENES.toad.instantiate()
				_d.entities.add_child(_e)
				_e.global_position = mid + Vector3(0, 0.1, 2.0)
				_d.register_enemy(_e, false)
			if is_instance_valid(_e) and not _e.is_dead and _e.health_component.health >= _e.health_component.MaxHealth and _t < 6.0:
				_e.global_position = mid + Vector3(0, 0.05, 2.5)      # (held there until it is struck)
			if not is_instance_valid(_e) or _e.is_dead:
				_say(true, "Swinging stones: a toad on the bridge is thrown into the abyss after %.1f s" % _t)
				_e = null
				_go("water")
			elif _t > 9.0:
				_say(false, "Swinging stones: the toad is still at %s, health %s" % [_e.global_position - mid, _e.health_component.health])
				_e = null
				_go("water")


func _run_water() -> void:
	var mid: Vector3 = _rooms.middle(2)
	var head := _p.get_node("Head") as Node3D
	if _t < 0.2:
		_d._clear_test_rooms()
		_release()
		_p.global_position = mid + Vector3(9.5, -0.3, 6)
		_p.velocity = Vector3.ZERO
	elif _t < 1.4:
		head.rotation.y = 0.0
		Input.action_press("forward")
		_vmax = Vector2(_p.velocity.x, _p.velocity.z).length()
	else:
		_say(_vmax < 4.0 and _vmax > 2.5, "Stepping stones: wading at %.1f m/s (you run at 6.2)" % _vmax)
		_p.global_position = mid + Vector3(0, 1.05, 9)
		_release()
		_go("fight")


func _run_fight() -> void:
	var mid: Vector3 = _rooms.middle(_n)
	if _t < 0.1:
		_release()
		if _seen.is_empty():
			_d.sandbox_test_room(_n, "grotto")
			_p.global_position = mid + [Vector3(2, 1.1, 10), Vector3(0, 1.1, -1), Vector3(0, 1.1, 8)][_n]
			_seen = {"on": 0}
		return
	if _t < 0.3:
		return
	if _seen.on == 0:
		_seen.on = 1
		_d.sandbox_test_fight()
	var alive := 0
	for e in get_nodes_in_group("Enemy"):
		if e.global_position.x < -1500.0 and not e.is_queued_for_deletion():
			alive += 1
			var st = e.state_machine.current_state
			if st and "alert_state" in st:
				st.Transitioned.emit(st, st.alert_state)
			var who := "%s %d" % [e.scene_file_path.get_file().get_basename(), e.get_instance_id() % 1000]
			_seen[who] = minf(_seen.get(who, INF), e.global_position.distance_to(_p.global_position))
			var at := Vector2(e.global_position.x, e.global_position.z)
			var poly: PackedVector2Array = _rooms.graph.spaces[_n].poly
			if not (Geometry2D.is_point_in_polygon(at, poly) or Geometry2D.is_point_in_polygon(at + Vector2(0.013, 0.021), poly)):
				_seen["out of the room: " + who] = 0.0
	if _t > FIGHT_TIME:
		_seen.erase("on")
		var out: bool = _seen.keys().any(func(k): return String(k).begins_with("out"))
		_say(not out and _seen.size() == 4, "fight in %s, %d of 4 still up after %d s, nearest each came: %s" % [_rooms.rooms[_n].name, alive, int(FIGHT_TIME), _seen])
		_seen = {}
		_n += 1
		_t = 0.0


func _run_shot() -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 85.0
		_rooms.add_child(_cam)
		get_first_node_in_group("HUD").visible = false
		_p.process_mode = Node.PROCESS_MODE_DISABLED
		_p.viewmodel.visible = false
	if _t < 0.1:
		var mid: Vector3 = _rooms.middle(_n / 2)
		_cam.global_position = mid + VIEWS[_n][0]
		_cam.look_at(mid + VIEWS[_n][1])
		_cam.make_current()
		_p.global_position = _cam.global_position
	elif _t > 1.2:
		DirAccess.make_dir_recursive_absolute(_shots)
		_cam.get_viewport().get_texture().get_image().save_png("%s/%d.png" % [_shots, _n + 1])
		_n += 1
		_t = 0.0
