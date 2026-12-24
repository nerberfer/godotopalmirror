extends SceneTree
## Nothing gets out of a floor: balls the size of a player's head bounce about every room from its doorways, and none may fly off
## into the open. Prints each way out (RuinHeights' broken roofs had many: Drayton, Dec 24 2026).
## Env: QA_FLOOR=1  QA_SEEDS=4  QA_FROM=0  QA_LOOK=old (the old look)  QA_BALLS=3000 (bounces a room)
## Usage: godot --headless --path . -s tools/qa/look_leak_check.gd
const R := 0.3
var _f := 0
var _seed := 0
var _last := 0
var _wait := 0
var _bad := 0
var _rooms := 0
var _game


func _env(n: String, def: float) -> float:
	return float(OS.get_environment(n)) if OS.get_environment(n) != "" else def


func _physics_process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null or _f < 4:
		return false
	if _f == 4:
		_game.settings.new_look = OS.get_environment("QA_LOOK") != "old"
		_seed = 7300 + int(_env("QA_FROM", 0))
		_last = _seed + int(_env("QA_SEEDS", 4))
		_load()
		return false
	_wait -= 1
	if _wait > 0:
		return false
	_check(get_first_node_in_group("Dungeon"))
	_seed += 1
	if _seed >= _last:
		print("LEAK %s: %d rooms, %d ways out" % ["PASS" if _bad == 0 else "FAIL", _rooms, _bad])
		quit(1 if _bad else 0)
		return true
	_load()
	return false


func _load() -> void:
	_game.dev_floor = int(_env("QA_FLOOR", 1))
	_game.set_meta("ruin_seed", _seed)
	_game.start_run_as("grappler")
	_wait = 40


## A ball bounces about from each doorway: every way there is room for it is one a player could be thrown, reeled or jump.
func _check(d) -> void:
	var space: PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = R
	ball.shape = sh
	ball.collision_mask = 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var found := {}
	for i in d.ruin.spaces.size():
		var s: Dictionary = d.ruin.spaces[i]
		_rooms += 1
		for dr in s.doors:
			var start: Vector3 = dr.pos - dr.normal * 2.0 + Vector3.UP * 1.2
			var at := start
			var trail := [start]
			for k in int(_env("QA_BALLS", 3000)) / s.doors.size():
				var way := Vector3(rng.randfn(), rng.randfn() * 0.9 + 0.35, rng.randfn()).normalized() * 90.0
				# (a ray first: a ball's way is only worked out as far as that, or a long one takes ages)
				var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way, 1))
				var far: float = at.distance_to(ray.position) / 90.0 if not ray.is_empty() else 1.0
				ball.transform = Transform3D(Basis(), at)
				ball.motion = way * far
				var go: float = space.cast_motion(ball)[0]
				if go < 1.0 or far < 1.0:
					var next: Vector3 = at + way * far * go - way.normalized() * minf(0.06, 90.0 * far * go)
					ball.transform = Transform3D(Basis(), next)
					ball.motion = Vector3.ZERO
					if not space.intersect_shape(ball, 1).is_empty():     # (a ball that starts inside stone passes through it)
						continue
					at = next
					trail.append(at)
					if k % 12 == 11:                       # (back in, or it stays in the hallways)
						at = start
						trail = [start]
					continue
				if way.y < 0.0 and _abyss(d, at, way):
					at = start
					continue
				var r := _room(d, at)
				var last := []                                 # its last few bounces, in the room's own axes
				if r >= 0:
					var q: Dictionary = d.ruin.spaces[r]
					var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(q.get("angle", 0.0)))
					for p: Vector3 in trail.slice(-4) + [at + way * 0.1]:
						var o: Vector3 = p - q.center
						last.append("(%.1f %.1f %.1f)" % [o.dot(ax), o.dot(ax.cross(Vector3.UP)), o.y])
				else:
					for p: Vector3 in trail.slice(-12) + [at + way * 0.1]:
						last.append("(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z])
				found.get_or_add("s%d %s" % [r, d.ruin.spaces[r].kind] if r >= 0 else "between rooms", []).append(" ".join(last))
				at = start
				trail = [start]
	for key: String in found:
		_bad += 1
		print("LEAK seed %d %s: %d balls, e.g. %s" % [_seed, key, found[key].size(), "  |  ".join(found[key].slice(0, 2))])


## Does it fall away down a room's abyss (the void below hands you back)?
func _abyss(d, at: Vector3, way: Vector3) -> bool:
	for s: Dictionary in d.ruin.spaces:
		var p := at + way * maxf(at.y - (s.center.y - 7.0), 0.0) / -way.y
		if s.kind in ["chasm", "crossing", "island", "swing"] and absf(at.y - s.center.y) < 40.0 and Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), s.poly):
			return true
		if s.kind == "dune_bowl" and Vector2(p.x - s.center.x, p.z - s.center.z).length() < 2.6 and absf(at.y - s.center.y) < 40.0:      # (its hole)
			return true
	return false


func _room(d, p: Vector3) -> int:
	for i in d.ruin.spaces.size():
		if absf(p.y - d.ruin.spaces[i].center.y) < 40.0 and Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), d.ruin.spaces[i].poly):
			return i
	return -1
