class_name LedgeClimb
## Finds the ledge you can haul yourself onto (Player's mantle), from the level's own collision.
## Drayton, Dec 23 2026: "the best way up something too tall to jump on is to jump, wall jump, then barely mantle
## with no animation. i want to avoid this weird wall jump ascension of walls (and especially thin platforms)".
## So the reach alone gets you up what a jump and a kick used to, and the top may be as thin as a plank.

const RADIUS := 0.5              # the body's
const FEET := 1.0                # body centre -> feet (Player.FEET)
const MIN_RISE := 0.25           # lower lips are stepped over
const PROBES := [0.56, 0.66, 0.78, 0.92, 1.08]   # m ahead of your middle: the first with a top under it has the lip
const INTO := [0.4, 0.28, 0.16]  # m past the lip you end up, as far as the top is deep and clear
const SLOPE := 0.7               # a face you can walk up is a slope, not a ledge (Drayton, Dec 23 2026: the dune bowl's side)
const FACING := 0.5              # you have to push at the ledge, not along it


## The ledge ahead of `p`, going `dir` (flat), whose top is at most `reach` above your feet: {to: where your middle ends
## up, lip: the point on its edge ahead of you, fwd: flat, straight at it, rise, body}. Empty if there is none.
static func find(p: CollisionObject3D, dir: Vector3, reach: float) -> Dictionary:
	var f := Vector3(dir.x, 0.0, dir.z).normalized()
	if f == Vector3.ZERO:
		return {}
	var space := p.get_world_3d().direct_space_state
	var c := p.global_position
	var feet := c.y - FEET
	var over := feet + reach + 0.1
	# how far ahead it is open just above the reach (a wall that goes on up is not a ledge)
	var open: float = PROBES[-1] + 0.05
	var hit := _ray(space, p, Vector3(c.x, over, c.z), Vector3(c.x, over, c.z) + f * open)
	if not hit.is_empty():
		open = Vector2(hit.position.x - c.x, hit.position.z - c.z).length()
	var top := {}
	for d: float in PROBES:
		if d > open - 0.05:
			return {}
		var at := Vector3(c.x, over, c.z) + f * d
		top = _ray(space, p, at, Vector3(at.x, feet + MIN_RISE, at.z))
		if not top.is_empty():
			break
	if top.is_empty() or (top.normal as Vector3).y < 0.7 or top.collider.has_method("kicked"):
		return {}                                   # (a boss crystal is for kicking off, never for standing on)
	for sand in p.get_tree().get_nodes_in_group("loose_sand"):
		if top.collider is StaticBody3D and not top.collider is AnimatableBody3D and sand.holds(top.position):
			return {}                               # (nothing to hold on to: SandPull)
	var y: float = top.position.y
	# its face: where the edge is, and which way it looks
	var fwd := f
	var lip: Vector3 = top.position
	var side := _ray(space, p, Vector3(c.x, y - 0.06, c.z), Vector3(top.position.x, y - 0.06, top.position.z) + f * 0.05)
	if not side.is_empty():
		if (side.normal as Vector3).y > SLOPE:
			return {}
		lip = Vector3(side.position.x, y, side.position.z)
		var n := Vector3(side.normal.x, 0.0, side.normal.z)
		if n.length() > 0.3:
			fwd = -n.normalized()
			if fwd.dot(f) < FACING:
				return {}
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS - 0.06                    # (you may be leaning on the face)
	shape.height = 2.2
	for d: float in INTO:
		var on := lip + fwd * d
		var under := _ray(space, p, on + Vector3.UP * 0.3, on + Vector3.DOWN * 0.15)
		if under.is_empty() or (under.normal as Vector3).y < 0.7:
			continue
		var to := Vector3(on.x, under.position.y + FEET + 0.03, on.z)
		if _clear(space, p, shape, c, to):
			return {"to": to, "lip": lip, "fwd": fwd, "rise": y - feet, "body": top.collider}
	return {}


## Room to go straight up beside the ledge, then over it, and to stand there.
static func _clear(space: PhysicsDirectSpaceState3D, p: CollisionObject3D, shape: Shape3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	q.exclude = [p.get_rid()]
	var lift := Vector3.UP * 0.17                   # the capsule sits 0.15 above the body's middle
	var above := Vector3(from.x, maxf(to.y, from.y), from.z)
	q.transform = Transform3D(Basis.IDENTITY, from + lift)
	q.motion = above - from
	if q.motion.length() > 0.01 and space.cast_motion(q)[0] < 1.0:
		return false
	q.transform.origin = above + lift
	q.motion = Vector3(to.x, above.y, to.z) - above
	if space.cast_motion(q)[0] < 1.0:
		return false
	q.transform.origin = to + lift
	q.motion = Vector3.ZERO
	return space.intersect_shape(q, 1).is_empty()


static func _ray(space: PhysicsDirectSpaceState3D, p: CollisionObject3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, [p.get_rid()]))
