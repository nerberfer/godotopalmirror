class_name RuinIrons
extends RefCounted
## What people left down here (new look, Drayton's pictures Dec 24 2026): iron stands and cups for the fires, floor grates down the
## middle of the long halls, shackles where a torch has burnt out, dried blood. Only looks: nothing here collides.

const STAND_H := 1.2             # its cup's rim over the floor
const CUP_H := 0.2
const GRATE := Vector2(2.4, 2.4)
const GRATE_SHARE := {1: 0.45, 2: 0.7, 3: 0.35, 4: 0.55}       # of the slots down a hall's middle, by floor
const BLOOD_SHARE := {1: 0.3, 2: 0.55, 3: 0.2, 4: 0.35}        # of the fires that show some
const BLOOD := ["drip", "smear", "pool"]
const PX := 64.0

static var _made := {}
static var _grate_mat: ShaderMaterial = null


## A fire's iron: three feet, a shaft with a collar and a spiked cup; or the cup alone, for the top of a post.
static func stand(tall: bool) -> ArrayMesh:
	var key := "stand" if tall else "cup"
	if _made.has(key):
		return _made[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := STAND_H if tall else CUP_H
	if tall:
		RuinHeights.beam(st, Vector3.UP * 0.22, Vector3.UP * (h - 0.1), Vector2(0.055, 0.055))
		RuinHeights.beam(st, Vector3.UP * 0.6, Vector3.UP * 0.68, Vector2(0.11, 0.11))
	for k in 3:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 3)
		if tall:
			RuinHeights.beam(st, Vector3.UP * 0.32, out * 0.22 + Vector3.UP * 0.2, Vector2(0.045, 0.045))
			RuinHeights.beam(st, out * 0.22 + Vector3.UP * 0.22, out * 0.32, Vector2(0.045, 0.045))
		else:
			RuinHeights.beam(st, out * 0.16, out * 0.13 + Vector3.UP * (h - 0.08), Vector2(0.05, 0.05))
	RuinHeights.beam(st, Vector3.UP * (h - 0.12), Vector3.UP * (h - 0.05), Vector2(0.28, 0.28))
	for k in 6:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 6)
		RuinHeights.beam(st, out * 0.12 + Vector3.UP * (h - 0.08), out * 0.19 + Vector3.UP * (h + 0.12), Vector2(0.035, 0.035))
	_made[key] = st.commit()
	return _made[key]


## A pair of shackles on their chains, hung from a plate at the origin; +Z is out of the wall.
static func shackles() -> ArrayMesh:
	if _made.has("shackles"):
		return _made.shackles
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sd: float in [-1.0, 1.0]:
		var at := Vector3(sd * 0.32, 0.0, 0.0)
		RuinHeights.beam(st, at + Vector3(0, 0.09, 0.02), at + Vector3(0, -0.09, 0.02), Vector2(0.16, 0.05))
		RuinHeights.beam(st, at + Vector3(0, 0.0, 0.02), at + Vector3(0, 0.0, 0.1), Vector2(0.05, 0.05))
		at += Vector3(0, -0.02, 0.09)
		for k in (7 if sd < 0.0 else 10):
			var wide := Vector2(0.07, 0.02) if k % 2 == 0 else Vector2(0.02, 0.07)
			RuinHeights.beam(st, at, at + Vector3.DOWN * 0.1, wide)
			at += Vector3.DOWN * 0.085
		for k in 8:                                        # the cuff
			var a := TAU * k / 8
			var e := TAU * (k + 1) / 8
			var mid := at + Vector3.DOWN * 0.11
			RuinHeights.beam(st, mid + Vector3(sin(a), cos(a), 0) * 0.1, mid + Vector3(sin(e), cos(e), 0) * 0.1, Vector2(0.07, 0.03))
	_made.shackles = st.commit()
	return _made.shackles


## What a heavy chain ends in, hanging from the origin.
static func ring() -> ArrayMesh:
	if _made.has("ring"):
		return _made.ring
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	RuinHeights.beam(st, Vector3.UP * 0.12, Vector3.DOWN * 0.1, Vector2(0.13, 0.13))
	for k in 12:
		var a := TAU * k / 12
		var e := TAU * (k + 1) / 12
		RuinHeights.beam(st, Vector3(sin(a), cos(a) - 1.0, 0) * 0.3 + Vector3.DOWN * 0.08, Vector3(sin(e), cos(e) - 1.0, 0) * 0.3 + Vector3.DOWN * 0.08, Vector2(0.08, 0.08))
	_made.ring = st.commit()
	return _made.ring


## One mesh put down many times: a room's stands, cups or shackles.
static func put(b: RuinBuilder, mesh: Mesh, xs: Array, grp: String, mat: Material = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat if mat != null else b._iron_kit_mat()
	b.props.add_child(mmi)
	b.details.get_or_add(grp, []).append(mmi)


## Grates down the middle of a long hall, in runs with paving between, wherever the floor is flat and nothing lies on it.
static func grates(b: RuinBuilder, s: Dictionary, grp: String, space: PhysicsDirectSpaceState3D, floor_num: int) -> Array:
	var laid := []
	if not (String(s.kind) in ["nave", "great"]):
		return laid
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	var ac := ax.cross(Vector3.UP)
	var c: Vector3 = s.center
	var n := int(float(s.length) / GRATE.x) - 2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in n:
		if b.look_rng.randf() > float(GRATE_SHARE.get(floor_num, 0.4)):
			continue
		var at := c + ax * (k - (n - 1) * 0.5) * GRATE.x
		var ok := true
		for i in 25:
			var p := at + ax * (i % 5 - 2) * 0.25 * GRATE.x + ac * (i / 5 - 2) * 0.25 * GRATE.y
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 0.3, 1))
			if hit.is_empty() or absf(hit.position.y - c.y) > 0.03:
				ok = false
				break
		if not ok:
			continue
		laid.append(at)
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(ax, 1.0))
			st.set_uv(q * GRATE)
			st.add_vertex(at + ax * (q.x - 0.5) * GRATE.x + ac * (q.y - 0.5) * GRATE.y + Vector3.UP * 0.02)
	if laid.is_empty():
		return laid
	if _grate_mat == null:
		_grate_mat = ShaderMaterial.new()
		_grate_mat.shader = preload("res://shaders/world/floor_grate.gdshader")
		_grate_mat.set_shader_parameter("size", GRATE)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _grate_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.props.add_child(mi)
	b.details.get_or_add(grp, []).append(mi)
	return laid


## Dried blood by some of the fires: run down the stone behind, dragged off across the floor.
static func blood(b: RuinBuilder, floor_num: int) -> void:
	RenderingServer.decals_set_filter(RenderingServer.DECAL_FILTER_NEAREST_MIPMAPS)
	var share := float(BLOOD_SHARE.get(floor_num, 0.3))
	for f in b.floor_fires:                                    # [foot of the stand, point on the stone, out of it, group]
		if b.look_rng.randf() > share:
			continue
		var foot: Vector3 = f[0]
		var out: Vector3 = f[2]
		var side := Vector3.UP.cross(out)
		var wall: Vector3 = f[1]
		wall.y = foot.y + b.look_rng.randf_range(0.7, 1.3)
		_mark(b, "drip", Transform3D(Basis(side, out, -Vector3.UP), wall + side * b.look_rng.randf_range(-0.25, 0.25)), Vector2(1.0, 2.0), 0.7, String(f[3]))
		var run := out.rotated(Vector3.UP, b.look_rng.randf_range(-0.7, 0.7))
		_mark(b, "smear", Transform3D(Basis(run, Vector3.UP, run.cross(Vector3.UP)), foot + run * 1.7), Vector2(3.0, 1.0), 0.5, String(f[3]))
		if b.look_rng.randf() < 0.5:
			_mark(b, "pool", Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), foot + run * 3.4), Vector2(1.5, 1.5), 0.5, String(f[3]))


## at: the basis' Y out of the surface.
static func _mark(b: RuinBuilder, what: String, at: Transform3D, size: Vector2, deep: float, grp: String) -> void:
	var m := Decal.new()
	m.texture_albedo = load("res://assets/textures/ruin/blood_%s.png" % what)
	m.modulate = Color(0.36, 0.3, 0.3)
	m.size = Vector3(size.x, deep, size.y)
	m.upper_fade = 0.0001
	m.lower_fade = 0.0001
	m.normal_fade = 0.5
	m.distance_fade_enabled = true
	m.distance_fade_begin = 26.0
	m.distance_fade_length = 6.0
	b.props.add_child(m)
	m.global_transform = at
	b.details.get_or_add(grp, []).append(m)
