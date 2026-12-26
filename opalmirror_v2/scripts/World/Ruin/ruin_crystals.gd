extends RefCounted
class_name RuinCrystals
## Crystal clusters in the Amethyst Caverns (Drayton, Dec 24 2026: "Split-open geode"): big ones out of the walls over head
## height, small ones at the foot of them. Only to look at: no collision, so the low ones stay small and tight to the wall.
## They shine by their own colour and carry no lights (a room's walls are one mesh, which takes 8 lights at most in the Compatibility renderer; the game runs in Forward+, which has no such limit).

const HIGH_PER_M := 0.24         # clusters along each metre of wall: over head height
const LOW_PER_M := 0.32          # and at its foot
const HIGH := Vector2(3.2, 7.5)  # over the floor
const DOOR_CLEAR := 2.8
const TORCH_CLEAR := 1.3
const KINDS := 4
const FLOOR_TOL := 0.04

static var _shapes: Array[ArrayMesh] = []
static var _mat: ShaderMaterial = null


## Grow them in every room of `g`, once its colliders and torches are up.
static func grow(b: RuinBuilder, g: RuinGraph, space: PhysicsDirectSpaceState3D) -> int:
	var rng := RandomNumberGenerator.new()          # (its own, so a floor's seed still builds the same floor)
	rng.seed = hash([g.rng.seed, "crystals"])
	var torches: Array[Vector3] = []
	for t in b.props.get_children():
		if t is Node3D and t.has_node("OmniLight3D"):
			torches.append((t as Node3D).global_position)
	var grown := 0
	for i in g.spaces.size():
		var s: Dictionary = g.spaces[i]
		var poly: PackedVector2Array = s.get("poly", PackedVector2Array())
		if poly.size() < 3:
			continue
		var by := {}
		var round_m := 0.0
		for k in poly.size():
			round_m += poly[k].distance_to(poly[(k + 1) % poly.size()])
		var high := int(round_m * HIGH_PER_M * (0.45 if b.mine else 1.0))          # (the mine's are fewer and bigger)
		for k in high + int(round_m * LOW_PER_M):
			var xf = _spot(rng, b, "s%d" % i, s, k < high, torches, space)
			if xf != null:
				by.get_or_add(rng.randi() % KINDS, []).append(xf)
				grown += 1
		for kind: int in by:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = RuinMine.shape(kind) if b.mine else _shape(kind)
			mm.instance_count = by[kind].size()
			for k in by[kind].size():
				mm.set_instance_transform(k, by[kind][k])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = RuinMine.gem_mat() if b.mine else _material()
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.solid.add_child(mmi)
			b.details.get_or_add("s%d" % i, []).append(mmi)
	return grown


## One cluster's place on room `s`'s walls (`high`) or at their foot, or null if that spot won't do.
static func _spot(rng: RandomNumberGenerator, b: RuinBuilder, grp: String, s: Dictionary, high: bool, torches: Array[Vector3], space: PhysicsDirectSpaceState3D) -> Variant:
	var poly: PackedVector2Array = s.poly
	var k := rng.randi() % poly.size()
	var p := poly[k].lerp(poly[(k + 1) % poly.size()], rng.randf())
	var up := rng.randf_range(HIGH.x, HIGH.y) if high else 0.5
	var lean := rng.randf_range(-0.6, 0.35)
	var turn := rng.randf() * TAU
	var size := rng.randf_range(1.1, 2.4) if high else rng.randf_range(0.55, 1.0)
	if b.mine and high:
		size = lerpf(1.6, 4.2, pow(rng.randf(), 1.8))
	var inward := (poly[(k + 1) % poly.size()] - poly[k]).orthogonal().normalized()
	if inward.dot(Vector2(s.center.x, s.center.z) - p) < 0.0:
		inward = -inward
	var floor_y := float(s.center.y)
	var from := Vector3(p.x + inward.x * 2.0, floor_y + up, p.y + inward.y * 2.0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(inward.x, 0, inward.y) * 4.0, 1))
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.6 or (hit.collider as Node).is_in_group("NoHook"):      # (a broken window's pane)
		return null
	var out := Vector3(hit.normal.x, 0, hit.normal.z).normalized()
	var at: Vector3 = hit.position
	for w: Dictionary in s.get("breaks", []):
		if Vector2(at.x - w.at.x, at.z - w.at.z).length() < float(w.half) + 0.8 and at.y > float(w.at.y) + float(w.sill) - 1.0:
			return null
	for d in s.doors:
		if Vector2(at.x - d.pos.x, at.z - d.pos.z).length() < DOOR_CLEAR and absf(at.y - float(d.pos.y)) < 6.0:
			return null
	for t in torches:
		if Vector2(at.x - t.x, at.z - t.z).length() < TORCH_CLEAR + size * 0.4 and absf(t.y - at.y) < 2.5:
			return null
	var axis := (out + Vector3.UP * lean).normalized()
	if not high:
		at += out * 0.12
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN, 1))
		if ground.is_empty() or absf(float(ground.position.y) - floor_y) > FLOOR_TOL:
			return null
		at = ground.position
		axis = (Vector3.UP + out * 0.45).normalized()
		var q := Vector2(at.x, at.z)
		for ns in b.nospawn:
			if q.distance_to(ns[0]) < float(ns[1]):
				return null
		var chest = b.chest_spots.get(grp)
		if chest != null and q.distance_to(Vector2(chest.x, chest.z)) < 1.8:
			return null
	var side := axis.cross(Vector3(0.21, 0.31, 0.93)).normalized()
	return Transform3D(Basis(side, axis, side.cross(axis)).rotated(axis, turn).scaled(Vector3.ONE * size), at)


## A cluster 1 m tall: one long six-sided point, shorter ones splayed round it.
static func _shape(kind: int) -> ArrayMesh:
	if _shapes.is_empty():
		for k in KINDS:
			var rng := RandomNumberGenerator.new()
			rng.seed = 70 + k
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in 7 + k:
				var spread := 0.0 if j == 0 else rng.randf_range(0.25, 0.8)
				var way := Vector3(cos(j * 2.4 + k), 0, sin(j * 2.4 + k))
				_point(st, rng, way * spread * 0.22, (Vector3.UP + way * spread).normalized(), 1.0 if j == 0 else rng.randf_range(0.28, 0.72))
			_shapes.append(st.commit())
	return _shapes[kind]


static func _point(st: SurfaceTool, rng: RandomNumberGenerator, base: Vector3, axis: Vector3, length: float) -> void:
	var r := length * rng.randf_range(0.1, 0.16)
	var x := axis.cross(Vector3(0.3, 0.1, 0.9)).normalized()
	var z := x.cross(axis)
	base -= axis * 0.15
	var tip := base + axis * (length + 0.15) + (x * rng.randf_range(-0.5, 0.5) + z * rng.randf_range(-0.5, 0.5)) * r
	var shoulder := base + axis * (length * rng.randf_range(0.62, 0.8) + 0.15)
	for f in 6:
		var u0 := x * cos(f * TAU / 6.0) + z * sin(f * TAU / 6.0)
		var u1 := x * cos((f + 1) * TAU / 6.0) + z * sin((f + 1) * TAU / 6.0)
		var a := base + u0 * r * 0.85
		var b := base + u1 * r * 0.85
		var c := shoulder + u0 * r
		var d := shoulder + u1 * r
		var shade: float = [1.0, 0.72, 0.86, 0.62, 0.95, 0.78][f]
		for tri: Array in [[a, c, d], [a, d, b], [c, tip, d]]:
			var n: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
			if n.dot(u0 + u1) < 0.0:
				n = -n
			for v: Vector3 in tri:
				var along := (v - base).dot(axis)
				st.set_normal(n)
				st.set_uv(Vector2((v - base).dot((u1 - u0).normalized()) + f * 0.37, along))
				st.set_color(Color(clampf((along - 0.1) / length, 0.0, 1.0), shade * (1.15 if v == tip else 1.0), 0.0))
				st.add_vertex(v)


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/world/crystal.gdshader")
		_mat.set_shader_parameter("split", load("res://assets/textures/geode/split.png"))
	return _mat
