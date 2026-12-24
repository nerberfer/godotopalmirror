extends SceneTree
## Can a jump and a mantle get you out of a generated floor? Floods everywhere you can walk, drop or mantle to from the
## start (LedgeClimb itself, from the ground and from the top of a jump), then reports every spot that has open sky
## above and nothing round it on most sides: the top of an outer wall, or beyond it. Exits 1 if there is one.
## Env: QA_FLOOR=1  QA_SEEDS=3  QA_FROM=0  QA_REACH=2.1 (compare another reach)
## Usage: godot --headless --path . -s tools/qa/mantle_escape_test.gd
const CELL := 0.8
const APEX := 1.04
var _f := 0
var _queue: Array = []
var _inst: Node
var _wait := 0
var _bad := 0
var _seed := 0


func _env(n: String, def: float) -> float:
	return float(OS.get_environment(n)) if OS.get_environment(n) != "" else def


func _physics_process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		for i in int(_env("QA_SEEDS", 3)):
			_queue.append(7100 + int(_env("QA_FROM", 0)) + i)
	if _f < 4:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0 and _inst:
			_flood()
			_inst.queue_free()
			_inst = null
			_wait = 3
		return false
	if _queue.is_empty():
		print("ESCAPE %s" % ("all good" if _bad == 0 else "%d spots outside" % _bad))
		quit(1 if _bad else 0)
		return true
	_seed = _queue.pop_front()
	seed(_seed)
	var game = root.get_node("Game")
	game.sandbox = false
	game.new_run()
	game.floor_num = int(_env("QA_FLOOR", 1))
	game.dev_run = true
	game.god = true
	game.set_meta("ruin_seed", _seed)
	_inst = load("res://scenes/game_root.tscn").instantiate()
	root.add_child(_inst)
	current_scene = _inst
	_wait = 40
	return false


func _flood() -> void:
	var p: Node = get_first_node_in_group("Player")
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var climb = load("res://scripts/Player/ledge_climb.gd")
	var reach := _env("QA_REACH", p.MANTLE_REACH)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	var seen := {}
	var todo: Array[Vector3] = [p.global_position]
	var mantles := 0
	var out := 0
	while not todo.is_empty() and seen.size() < 40000:
		var at: Vector3 = todo.pop_back()
		var key := Vector3i((at / Vector3(CELL, 1.0, CELL)).round())
		if seen.has(key):
			continue
		seen[key] = true
		if _outside(space, at):
			out += 1
			if out <= 5:
				print("ESCAPE FAIL floor %d seed %d: outside at %s" % [int(_env("QA_FLOOR", 1)), _seed, at])
			continue
		for k in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
			q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.35)       # (over a step or a stair)
			q.motion = dir * CELL
			var free: bool = space.cast_motion(q)[0] >= 1.0
			if free:
				var to := at + dir * CELL
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(to + Vector3.UP * 0.3, to + Vector3.DOWN * 13.0, 1))
				if not hit.is_empty() and hit.normal.y > 0.7:
					todo.append(hit.position + Vector3.UP * 1.03)
				continue
			for up: float in [0.0, APEX]:
				p.global_position = at + Vector3.UP * up
				var l: Dictionary = climb.find(p, dir, reach)
				if not l.is_empty():
					mantles += 1
					todo.append(l.to)
					break
	_bad += out
	print("ESCAPE floor %d seed %d: %d spots reached, %d by a mantle, %d outside" % [int(_env("QA_FLOOR", 1)), _seed, seen.size(), mantles, out])


func _outside(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * 60.0, 1)).is_empty():
		return false
	var open := 0
	for k in 12:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + 0.5) / 12.0)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.UP + dir * 90.0, 1)).is_empty():
			open += 1
	return open >= 4
