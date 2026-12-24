extends RefCounted
class_name RuinGrowth
## Vines hanging off the Grotto's walls (Drayton, Dec 24 2026: "Overgrown green ruin"). Only to look at: no collision, all of
## them over head height, clear of torches and doorways. The moss and creepers are in the stone itself (RuinBuilder._green_mat).

const PER_M := 0.25              # clumps along each metre of wall
const LOWEST := 2.7              # a vine's end stays this far over the floor
const TOP := Vector2(4.8, 8.5)   # where they hang from, over the floor
const TORCH_CLEAR := 1.5         # sideways from a torch, so it never lights a leaf from inside
const DOOR_CLEAR := 2.6
const KINDS := 3

static var _shapes: Array[ArrayMesh] = []
static var _mat: ShaderMaterial = null


## Hang them in every room of `g`, once its colliders and torches are up.
static func hang(b: RuinBuilder, g: RuinGraph, space: PhysicsDirectSpaceState3D) -> int:
	var rng := RandomNumberGenerator.new()          # (its own, so a floor's seed still builds the same floor)
	rng.seed = hash([g.rng.seed, "vines"])
	var torches: Array[Vector3] = []
	for t in b.props.get_children():
		if t is Node3D and t.has_node("OmniLight3D"):
			torches.append((t as Node3D).global_position)
	var hung := 0
	for i in g.spaces.size():
		var s: Dictionary = g.spaces[i]
		var poly: PackedVector2Array = s.get("poly", PackedVector2Array())
		if poly.size() < 3:
			continue
		var round_m := 0.0
		for k in poly.size():
			round_m += poly[k].distance_to(poly[(k + 1) % poly.size()])
		var by := {}
		for _n in int(round_m * PER_M):
			var xf = _spot(rng, s, poly, torches, space)
			if xf != null:
				by.get_or_add(rng.randi() % KINDS, []).append(xf)
				hung += 1
		for kind: int in by:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _shape(kind)
			mm.instance_count = by[kind].size()
			for k in by[kind].size():
				mm.set_instance_transform(k, by[kind][k])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = _material()
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.solid.add_child(mmi)
			b.details.get_or_add("s%d" % i, []).append(mmi)
	return hung


## One clump's place on room `s`'s walls, or null if that spot won't do.
static func _spot(rng: RandomNumberGenerator, s: Dictionary, poly: PackedVector2Array, torches: Array[Vector3], space: PhysicsDirectSpaceState3D) -> Variant:
	var k := rng.randi() % poly.size()
	var p := poly[k].lerp(poly[(k + 1) % poly.size()], rng.randf())
	var up := rng.randf_range(TOP.x, TOP.y)
	var length := rng.randf_range(1.8, 4.2)
	var mid := Vector2(s.center.x, s.center.z)
	var inward := (poly[(k + 1) % poly.size()] - poly[k]).orthogonal().normalized()
	if inward.dot(mid - p) < 0.0:
		inward = -inward
	var y := float(s.center.y) + float(s.get("door_up", 0.0)) + up
	var from := Vector3(p.x + inward.x * 2.0, y, p.y + inward.y * 2.0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(inward.x, 0, inward.y) * 4.0, 1))
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.4:
		return null
	var out := Vector3(hit.normal.x, 0, hit.normal.z).normalized()
	var at: Vector3 = hit.position + out * 0.07
	length = minf(length, up - LOWEST)
	if length < 0.9:
		return null
	for d in s.doors:
		if Vector2(at.x - d.pos.x, at.z - d.pos.z).length() < DOOR_CLEAR:
			return null
	for t in torches:
		if Vector2(at.x - t.x, at.z - t.z).length() < TORCH_CLEAR and t.y < at.y + 0.5 and t.y > at.y - length - 1.0:
			return null
	var side := Vector3.UP.cross(out)
	return Transform3D(Basis(side * rng.randf_range(0.85, 1.2), Vector3.UP * length, out), at)


## A clump: strands side by side at different depths and lengths, 1 m long (each is stretched to its length).
static func _shape(kind: int) -> ArrayMesh:
	if _shapes.is_empty():
		for k in KINDS:
			var rng := RandomNumberGenerator.new()
			rng.seed = 40 + k
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in 6 + k * 2:
				var x := (j - (5 + k * 2) * 0.5) * 0.2 + rng.randf_range(-0.08, 0.08)
				var z := rng.randf_range(0.05, 0.45)
				var turn := rng.randf_range(-0.6, 0.6)
				var across := Vector3(cos(turn), 0, sin(turn)) * 0.24
				var len := rng.randf_range(0.5, 1.0)
				var u := (rng.randi() % 4) * 0.25
				var n := Vector3(-sin(turn), 0, cos(turn))
				for seg in 4:
					var v0 := seg / 4.0
					var v1 := (seg + 1) / 4.0
					var a := Vector3(x, -v0 * len, z + 0.05 * sin(v0 * 3.0))
					var c := Vector3(x, -v1 * len, z + 0.05 * sin(v1 * 3.0))
					for q in [[a - across, u, v0], [a + across, u + 0.25, v0], [c + across, u + 0.25, v1],
							[a - across, u, v0], [c + across, u + 0.25, v1], [c - across, u, v1]]:
						st.set_normal(n)
						st.set_uv(Vector2(q[1], q[2]))
						st.add_vertex(q[0])
			_shapes.append(st.commit())
	return _shapes[kind]


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/world/hanging_vine.gdshader")
		_mat.set_shader_parameter("tex", load("res://assets/textures/growth/vines.png"))
	return _mat
