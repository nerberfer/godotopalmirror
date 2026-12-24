extends SceneTree
## Hanging platforms on seeded Sandstone floors (RuinSandstone._platform): each hangs in clear space with room for you
## on top and under it, clear of the fires, and a bot makes every jump the room is built for (s.hang_routes) with
## plain running jumps. Env: QA_KIND=great|chasm|island|crossing (required)  QA_SEEDS=4  QA_FROM=0. Exits 1 on any problem.
const PLATE := 1.55
const KEYS := ["forward", "back", "left", "right", "jump", "sprint", "slide"]

var _f := 0
var _queue: Array = []
var _seed := 0
var _inst: Node = null
var _d: Node = null
var _p: Node = null
var _wait := 0
var _jumps: Array = []
var _t := 0.0
var _held := false
var _again := false
var _off := INF
var _bad := 0
var _rooms := 0
var _plates := 0
var _made := 0


func _physics_process(delta: float) -> bool:
	_f += 1
	if _f == 3:
		for s in int(OS.get_environment("QA_SEEDS") if OS.get_environment("QA_SEEDS") != "" else "4"):
			_queue.append(7000 + int(OS.get_environment("QA_FROM")) + s)
	if _f < 4:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0 and _d != null:
			_look()
		return false
	if not _jumps.is_empty():
		_t += delta
		if _jump(_jumps[0]):
			_jumps.pop_front()
			_t = 0.0
			_held = false
		return false
	if _inst != null:
		_inst.queue_free()
		_inst = null
		_d = null
		_wait = 3
		return false
	if _queue.is_empty():
		var ok := _bad == 0 and _made > 0
		print("HANG %s %s: %d rooms, %d platforms, %d jumps made, %d problems" % ["PASS" if ok else "FAIL", OS.get_environment("QA_KIND"), _rooms, _plates, _made, _bad])
		quit(0 if ok else 1)
		return true
	_seed = _queue.pop_front()
	seed(_seed)
	var game = root.get_node("Game")
	game.sandbox = false
	game.new_run()
	game.floor_num = 1
	game.dev_run = true
	game.god = true
	game.ruin_force_kind = OS.get_environment("QA_KIND")
	game.set_meta("ruin_seed", _seed)
	_inst = load("res://scenes/game_root.tscn").instantiate()
	_d = _inst.get_node("WorldView/WorldViewport/Dungeon")
	root.add_child(_inst)
	current_scene = _inst
	_wait = 40
	return false


func _problem(s: Dictionary, what: String) -> void:
	_bad += 1
	print("HANG FAIL seed %d %s: %s" % [_seed, s.kind, what])


func _look() -> void:
	_p = get_first_node_in_group("Player")
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	var space: PhysicsDirectSpaceState3D = _d.get_world_3d().direct_space_state
	for s: Dictionary in _d.ruin.spaces:
		if s.kind != OS.get_environment("QA_KIND"):
			continue
		_rooms += 1
		var fires: Array = _d.ruin_builder.braziers.filter(func(b): return b[2] == "s%d" % _d.ruin.spaces.find(s))
		for top: Vector3 in s.get("platforms", []):
			_plates += 1
			# room to stand and jump on it, and nothing touching its rim
			var over := CylinderShape3D.new()
			over.radius = PLATE + 0.25
			over.height = 3.0
			var rim := CylinderShape3D.new()
			rim.radius = PLATE + 0.3
			rim.height = 0.5
			for t in [[over, 1.7, "over"], [rim, -0.2, "beside"]]:
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = t[0]
				q.transform = Transform3D(Basis(), top + Vector3.UP * float(t[1]))
				q.collision_mask = 1
				for hit in space.intersect_shape(q):
					if not hit.collider is AnimatableBody3D:
						_problem(s, "something %s a platform at %s" % [t[2], top - Vector3(s.center)])
						break
			# you walk under it
			if s.kind != "chasm":
				for k in 9:
					var at := top + Vector3.DOWN * 0.4 + (Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 8.0) * PLATE if k < 8 else Vector3.ZERO)
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 12.0, 1))
					if not hit.is_empty() and at.y - hit.position.y < 2.5:
						_problem(s, "only %.1f m under a platform at %s" % [at.y - hit.position.y, top - Vector3(s.center)])
						break
			for f in fires:
				var bowl: Vector3 = f[0] + Vector3.DOWN * float(f[1])
				if Vector2(bowl.x - top.x, bowl.z - top.z).length() < 2.6 and bowl.y < top.y + 6.0:
					_problem(s, "a fire hangs %.1f m from a platform" % Vector2(bowl.x - top.x, bowl.z - top.z).length())
		for r in s.get("hang_routes", []):
			_jumps.append([s] + r)
	_t = 0.0
	_held = false


## A running jump: start, how far from the platform's rim to leave the ground, the platform. True when it's over.
func _jump(j: Array) -> bool:
	var goal: Vector3 = j[3]
	var from: Vector3 = j[1]
	if _t < 0.3:
		for k in KEYS:
			Input.action_release(k)
		var g: Vector3 = _d.ground_hit(from.x, from.z, from.y + 1.5, 4.0)
		if g == Vector3.INF:
			_problem(j[0], "no floor to start from at %s" % (from - Vector3(j[0].center)))
			return true
		var way := (goal - from).slide(Vector3.UP).normalized()
		var back: float = 0.9 if j[0].get("platforms", []).has(from) else 0.0          # (off a platform: a run-up across it)
		_p.global_position = g + Vector3.UP * 1.05 - way * back
		_p.velocity = Vector3.ZERO
		_off = INF
		return false
	var to: Vector3 = goal - _p.global_position
	var flat := to.slide(Vector3.UP).length()
	(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
	if flat > 0.4:
		Input.action_press("forward")
	else:
		Input.action_release("forward")
	if not _held and (flat - PLATE < float(j[2]) or (_t > 0.4 and not _p.is_on_floor())):
		_held = true
		_off = flat - PLATE
		_again = false
		Input.action_press("jump")
	elif _held and not _again and not _p.is_on_floor() and _p.velocity.y < 1.0:
		var way := to.slide(Vector3.UP).normalized()                 # at the rim: a mantle takes a press of its own
		if Input.is_action_pressed("jump"):
			Input.action_release("jump")
		elif not _p._ledge(Vector2(way.x, way.z)).is_empty():
			_again = true
			Input.action_press("jump")
	if _t < 3.2:
		return false
	for k in KEYS:
		Input.action_release(k)
	if absf(_p.global_position.y - 1.0 - goal.y) < 0.4 and flat < PLATE + 0.3:
		_made += 1
	else:
		_problem(j[0], "missed the jump from %s to %s (left the ground %.1f m off its rim, ended %.1f m from its top, %.1f m aside)"
				% [(from - Vector3(j[0].center)).snapped(Vector3.ONE * 0.1), (goal - Vector3(j[0].center)).snapped(Vector3.ONE * 0.1), _off, _p.global_position.y - 1.0 - goal.y, flat])
	return true
