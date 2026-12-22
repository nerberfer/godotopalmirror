extends SceneTree
## The chest on the obelisk (RuinSandstone._obelisk): the floor's chest is up there, a bot reaches it by the way the room
## is built for (floor, kick to a block, kick to the high platform, jump to the ledge), and no way without a wall
## kick gets there. Each kick is tried from a few places and at a few moments, as people do: most must work.
## Env: QA_SEEDS=2  QA_FROM=0. Exits 1 on any problem.
## Usage: godot --headless --fixed-fps 60 --path . -s tools/qa/obelisk_climb_test.gd
const KEYS := ["forward", "back", "left", "right", "jump", "sprint", "slide"]
const PLATE := 1.55

var _f := 0
var _queue: Array = []
var _seed := 0
var _inst: Node = null
var _d: Node
var _p: Node
var _wait := 0
var _tries: Array = []           # {what, from, at, goal, kick, dash, r}
var _t := 0.0
var _pressed := 0                # frames the jump has been held
var _step := 0
var _top := 0.0                  # the highest your feet got
var _tally := {}
var _bad := 0
var _rooms := 0


func _physics_process(delta: float) -> bool:
	_f += 1
	if _f == 3:
		for s in int(OS.get_environment("QA_SEEDS") if OS.get_environment("QA_SEEDS") != "" else "2"):
			_queue.append(7000 + int(OS.get_environment("QA_FROM")) + s)
	if _f < 4:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0 and _inst != null:
			_plan()
		return false
	if not _tries.is_empty():
		_t += delta
		if _go(_tries[0]):
			_tries.pop_front()
			_t = 0.0
			_step = 0
			for k in KEYS:
				Input.action_release(k)
		return false
	if _inst != null:
		_judge()
		_inst.queue_free()
		_inst = null
		_wait = 3
		return false
	if _queue.is_empty():
		print("CLIMB %s: %d rooms, %d problems" % ["PASS" if _bad == 0 and _rooms > 0 else "FAIL", _rooms, _bad])
		quit(0 if _bad == 0 and _rooms > 0 else 1)
		return true
	_seed = _queue.pop_front()
	seed(_seed)
	var game = root.get_node("Game")
	game.sandbox = false
	game.new_run()
	game.floor_num = 1
	game.dev_run = true
	game.god = true
	game.ruin_force_kind = "obelisk"
	game.set_meta("ruin_seed", _seed)
	_inst = load("res://scenes/game_root.tscn").instantiate()
	_d = _inst.get_node("WorldView/WorldViewport/Dungeon")
	root.add_child(_inst)
	current_scene = _inst
	_wait = 40
	return false


func _problem(what: String) -> void:
	_bad += 1
	print("CLIMB FAIL seed %d: %s" % [_seed, what])


func _plan() -> void:
	_p = get_first_node_in_group("Player")
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	_tally = {}
	var spaces: Array = _d.ruin.spaces.filter(func(s): return s.kind == "obelisk")
	if spaces.is_empty():
		return
	_rooms += 1
	var s: Dictionary = spaces[0]
	var c: Vector3 = s.center
	var chests := get_nodes_in_group("Chest")
	if chests.size() != 1 or absf(chests[0].global_position.y - c.y - 6.2) > 0.3 or chests[0].global_position.distance_to(s.climb[3]) > 1.6:
		_problem("the chest isn't on the ledge (%s)" % [chests.map(func(x): return (x.global_position - c).snapped(Vector3.ONE * 0.1))])
	var high: Vector3 = s.climb[2]
	var ledge: Vector3 = s.climb[3]
	for k in 2:
		var block: Vector3 = s.climb[k]
		var out := (block - c).slide(Vector3.UP).normalized()
		var to := (high - c).slide(Vector3.UP).normalized()
		var side := (to - out * to.dot(out)).normalized()          # along the block, toward the high platform
		for along: float in ([0.3, 1.1, 1.8] if k == 0 else []):
			for late: float in [1.0, -2.2]:
				_tries.append({"what": "kick to the high platform", "from": block + side * (along - 0.7) + out * 0.3, "at": c + out * 3.0 + side * along, "goal": high, "kick": true, "late": late, "r": PLATE + 0.3})
		for along: float in [1.0, 2.2, 3.0]:                        # without a kick: straight at it, jumping as late as you can
			for dash in [false, true]:
				_tries.append({"what": "no kick, block to platform", "from": block + side * (along - 1.0) + out * 0.2, "goal": high, "dash": dash, "r": PLATE + 0.3})
		for dash in [false, true]:
			_tries.append({"what": "no kick, block to ledge", "from": block + side * 1.0, "goal": ledge, "dash": dash, "r": 1.6})
	var low: Vector3 = s.platforms[1]
	for k in 5:
		var off := (c - high).slide(Vector3.UP).normalized().rotated(Vector3.UP, 0.4 * (k - 2))
		_tries.append({"what": "platform to the ledge", "from": high - off * 0.7, "goal": ledge, "r": 1.6})
	for g: Vector3 in [high, ledge]:
		_tries.append({"what": "no kick, low platform", "from": low + (c - low).slide(Vector3.UP).normalized() * -0.8, "goal": g, "dash": true, "r": 1.7})


func _face(at: Vector3) -> void:
	var to: Vector3 = at - _p.global_position
	(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)


func _go(j: Dictionary) -> bool:
	_top = maxf(_top, _p.global_position.y - 1.0) if _t > 0.25 else -99.0
	if _t < 0.25:
		if _t < 0.05:
			var g: Vector3 = _d.ground_hit(j.from.x, j.from.z, j.from.y + 1.5, 4.0)
			if g == Vector3.INF:
				_count(j, false)
				return true
			_p.global_position = g + Vector3.UP * 1.05
			_p.velocity = Vector3.ZERO
			_p.stamina = _p._stamina_max()
		return false
	var at: Vector3 = j.at if j.get("kick", false) and _step < 2 else j.goal
	var flat: float = (at - _p.global_position).slide(Vector3.UP).length()
	_face(at)
	if flat > 0.35:
		Input.action_press("forward")
	else:
		Input.action_release("forward")
	if _pressed > 0:
		_pressed -= 1
		if _pressed == 0:
			Input.action_release("jump")
	match _step:
		0:                                                        # run to the edge and jump
			if j.get("dash", false) and _t < 0.3:
				Input.action_press("sprint")
			if _edge() or (j.get("dash", false) and _t > 0.45) or not _p.is_on_floor():
				Input.action_release("sprint")
				Input.action_press("jump")
				_pressed = 30
				_step = 1
		1:                                                        # touching the stone: kick off it, early or late
			if j.get("kick", false) and not _p.is_on_floor() and _p._wall_normal() != Vector3.ZERO and _p.velocity.y < float(j.late):
				_step = 2
				Input.action_release("jump")
		2:
			_face(j.goal)
			Input.action_press("jump")
			_pressed = 30
			_step = 3
	if _t < 2.8:
		return false
	_count(j, absf(_p.global_position.y - 1.0 - j.goal.y) < 0.5 and flat < j.r and _p.is_on_floor())
	return true


## Nothing under your feet a step ahead.
func _edge() -> bool:
	var v := Vector3(_p.velocity.x, 0, _p.velocity.z)
	if v.length() < 2.0:
		return false
	var a: Vector3 = _p.global_position + v.normalized() * 0.35
	var q := PhysicsRayQueryParameters3D.create(a, a + Vector3.DOWN * 1.6, 1)
	return (_d.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D).intersect_ray(q).is_empty()


func _count(j: Dictionary, ok: bool) -> void:
	var n: Array = _tally.get_or_add(j.what, [0, 0])
	n[0] += int(ok)
	n[1] += 1
	if OS.get_environment("QA_VERBOSE") != "":
		print("  %s %s step %d top %.2f height %.2f, %.1f m aside" % [j.what, "yes" if ok else "no", _step, _top - j.goal.y, _p.global_position.y - 1.0 - j.goal.y, (j.goal - _p.global_position).slide(Vector3.UP).length()])


func _judge() -> void:
	for what: String in _tally:
		var n: Array = _tally[what]
		print("CLIMB seed %d %s: %d of %d" % [_seed, what, n[0], n[1]])
		if what.begins_with("no kick") and n[0] > 0:
			_problem("%s works" % what)
		elif not what.begins_with("no kick") and n[0] * 2 < n[1]:
			_problem("%s fails too often" % what)
