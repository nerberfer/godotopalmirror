class_name ShardTrail
## The crystals (XP) lying about a ruin floor, set out as lines that lead you through a move (Drayton, Dec 23 2026;
## notes/world-movement.md, "Quiet rooms"): a slide under a fallen arch or down the dune bowl, a dash over the island's
## abyss, the jumps to a room's hanging platforms, and in any other room a running jump over open floor. They only drift
## to you from close by (PULL), so you take them by making the move.

const PULL := 0.9                # m from your middle (a loose crystal comes from 3 m)
const SLIDE_Y := 0.55            # over the floor
const HOP := [1.1, 1.95, 2.35, 1.95, 1.1]      # a running jump's crystals: only the first and last in reach from the floor
const HOP_LONG := 5.4            # m from the first to the last of them
const SPACE := 0.45              # clear round each


## The points of space i's trail in order, or [] where none fits.
static func plan(d: Node, i: int) -> PackedVector3Array:
	var s: Dictionary = d.ruin.spaces[i]
	var ways: Array = []
	match String(s.kind):
		"island":
			ways = _over_abyss(s)
		"dune_bowl":
			ways = _down_slope(d, s)
		"fallen_arches", "nave", "cavern", "great":
			ways = _under_arches(d, i)
	ways.shuffle()
	var hang: Array = s.get("hang_routes", []).duplicate()
	hang.shuffle()
	for route: Array in hang:
		ways.append(_to_platform(route))
	for way: PackedVector3Array in ways:
		if _clear(d, way):
			return way
	return _hop(d, i)


static func place(d: Node, i: int) -> int:
	var way := plan(d, i)
	for at in way:
		var c = d.SHARD_SCENE.instantiate()
		c.pop = false
		c.magnet_range = PULL
		d.entities.add_child(c)
		c.global_position = at
	return way.size()


static func _under_arches(d: Node, i: int) -> Array:
	var out: Array = []
	for a: Array in d.ruin_builder.arch_slides:            # [middle, way through, group]
		if a[2] != "s%d" % i:
			continue
		var way := PackedVector3Array()
		for k in 5:
			way.append(a[0] + a[1] * (k - 2) * 1.5 + Vector3.UP * SLIDE_Y)
		out.append(way)
	return out


static func _down_slope(d: Node, s: Dictionary) -> Array:
	var out: Array = []
	for door: Dictionary in s.doors:
		var o := Vector3(door.pos.x - s.center.x, 0, door.pos.z - s.center.z).normalized()
		var way := PackedVector3Array()
		for k in 5:
			var p: Vector3 = s.center + o * (RuinSandstone.BOWL_FOOT + RuinSandstone.SLOPE * (1.0 - k * 0.25))
			var g: Vector3 = d.ground_hit(p.x, p.z, s.center.y + float(s.door_up) + 1.5, 8.0)
			if g != Vector3.INF:
				way.append(g + Vector3.UP * SLIDE_Y)
		if way.size() == 5:
			out.append(way)
	return out


## From a doorway's ledge onto the island, along a dash jump.
static func _over_abyss(s: Dictionary) -> Array:
	var out: Array = []
	for door: Dictionary in s.doors:
		var from: Vector3 = door.pos - door.normal * RuinSandstone.LEDGE
		var to := Vector3(s.center.x, from.y, s.center.z)
		to += (from - to).normalized() * (RuinSandstone.ISLAND - 0.6)
		out.append(_arc(from, to, 1.1, 1.0, 6))
	return out


static func _to_platform(route: Array) -> PackedVector3Array:
	var from: Vector3 = route[0]
	var top: Vector3 = route[2]
	return _arc(from, top, 1.1, 1.0, 5)


## `n` points from over `a` to over `b`, `lift` above both and `rise` higher in the middle: your own middle's way.
static func _arc(a: Vector3, b: Vector3, lift: float, rise: float, n: int) -> PackedVector3Array:
	var way := PackedVector3Array()
	for k in n:
		var t := float(k) / (n - 1)
		way.append(a.lerp(b, t) + Vector3.UP * (lift + rise * 4.0 * t * (1.0 - t)))
	return way


## A running jump over the room's open floor.
static func _hop(d: Node, i: int) -> PackedVector3Array:
	for tries in 40:
		var mid: Vector3 = d._floor_in(i)
		if mid == Vector3.INF:
			continue
		var dir := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		var way := PackedVector3Array()
		for k in HOP.size():
			var p := mid + dir * HOP_LONG * (float(k) / (HOP.size() - 1) - 0.5)
			var g: Vector3 = d.ground_hit(p.x, p.z, mid.y + 1.5, 3.0)
			if g == Vector3.INF or absf(g.y - mid.y) > 0.25:
				break
			way.append(g + Vector3.UP * float(HOP[k]))
		if way.size() == HOP.size() and _clear(d, way):
			return way
	return PackedVector3Array()


## Room round every point, and nothing solid from each to the next.
static func _clear(d: Node, way: PackedVector3Array) -> bool:
	var space: PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = SPACE
	for k in way.size():
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.transform = Transform3D(Basis(), way[k])
		q.collision_mask = 1 | 64
		if not space.intersect_shape(q, 1).is_empty():
			return false
		if k > 0 and not space.intersect_ray(PhysicsRayQueryParameters3D.create(way[k - 1], way[k], 1 | 64)).is_empty():
			return false
	return not way.is_empty()
