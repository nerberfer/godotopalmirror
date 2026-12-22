class_name CrystalPoint
extends RefCounted
## A crystal point like the ones on its back: a six-sided prism with an off-centre tip, each facet its own shade of
## violet, glowing pink at the root (tools/models/amethyst_kit.py). Radius 1 at the widest, height 1, centred.
## Used in its fallen stones (FallingPiece).

static var _mesh: ArrayMesh = null


static func mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shade := [Color("8a72cc"), Color("6048ab"), Color("46328a"), Color("7d64c6"), Color("523b9a"), Color("9d86da")]
	var roots := [Color("ff96c8"), Color("c25a9c")]
	var tip := Vector3(0.12, 0.5, -0.08)
	for i in 6:
		var a0 := TAU * i / 6.0
		var a1 := TAU * (i + 1) / 6.0
		var top0 := 0.18 + 0.07 * float(i % 3)
		var top1 := 0.18 + 0.07 * float((i + 1) % 3)
		var b0 := Vector3(cos(a0) * 0.85, -0.5, sin(a0) * 0.85)
		var b1 := Vector3(cos(a1) * 0.85, -0.5, sin(a1) * 0.85)
		var m0 := Vector3(cos(a0), top0, sin(a0))
		var m1 := Vector3(cos(a1), top1, sin(a1))
		var c: Color = shade[i]
		var root: Color = roots[i % 2]
		var light := c.lightened(0.25)
		for tri in [[b0, root, m1, c, m0, c], [b0, root, b1, root, m1, c], [m0, light, m1, light, tip, light]]:
			st.set_normal((tri[4] - tri[0]).cross(tri[2] - tri[0]).normalized())
			for k in 3:
				st.set_color(tri[k * 2 + 1])
				st.add_vertex(tri[k * 2])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	st.set_material(mat)
	_mesh = st.commit()
	return _mesh
