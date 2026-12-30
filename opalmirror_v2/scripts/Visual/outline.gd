class_name Outline
## The game's one outline (Drayton, Dec 20 2026, after an audit found five different ones: thick on the hands,
## a hairline on 3D enemies that thinned with distance, none on weapons or the Sand Sentry): everything you
## fight, hold or pick up gets the same line, WIDTH_PX pixels of the 960x540 world or viewmodel view whatever
## its distance (shaders/outline/outline.gdshader). The environment stays unlined.
##
## The .glb builders (tools/models/glb_kit.py) bake a black inverted hull grown in metres; apply() hides that
## and draws a hull of its own instead, from the mesh's real surfaces with welded normals, as a child that
## shares the mesh's skin. Meshes the builder gave no hull get one only when named in `add` ("*" = all).
## Call it right after instantiating a model, before code that walks its materials.

const WIDTH_PX := 1.0
const SHADER := preload("res://shaders/outline/outline.gdshader")
const NODE_NAME := "ScreenOutline"
## Enemies draw no hull nearer than this (m): as an arm swung through your eyes, the inside of its hull blacked out the
## screen for a frame (the Opalbuster's combo, Dec 24 2026).
const NEAR_ENEMY := 1.0

static var _hulls := {}        # source Mesh -> its hull ArrayMesh (shared by every instance), or null
static var _mats := {}         # [line colour, near clip] -> ShaderMaterial
static var _hidden: ShaderMaterial


## add: mesh names (or prefixes ending in "*", or "*" alone) to outline even without a baked hull.
static func apply(root: Node, add: Array = [], near := 0.0) -> void:
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null or mi.name == NODE_NAME or mi.has_node(NODE_NAME):
			continue
		if mi.mesh.get_surface_count() > 0 and mi.mesh.surface_get_material(0) != null and mi.mesh.surface_get_material(0).resource_name.begins_with("fx_"):
			continue                                         # (a part's glow: PartModel)
		var col := Color.BLACK
		var baked := false
		for s in mi.mesh.get_surface_count():
			if _is_hull(mi.mesh.surface_get_material(s)):
				baked = true
				col = (mi.mesh.surface_get_material(s) as StandardMaterial3D).albedo_color
				mi.set_surface_override_material(s, _hidden_mat())
		var asked := _wanted(String(mi.name), add)
		if not baked and not asked:
			continue
		var hull := _hull_for(mi.mesh, asked)
		if hull == null:
			continue
		var o := MeshInstance3D.new()
		o.name = NODE_NAME
		o.mesh = hull
		o.material_override = _mat(Color(col.r, col.g, col.b, 1.0), near)
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.layers = mi.layers
		o.extra_cull_margin = maxf(mi.extra_cull_margin, 0.5)
		if mi.skin:
			o.skin = mi.skin
			o.skeleton = NodePath("../" + String(mi.skeleton))
		mi.add_child(o)


## The same mesh with its baked hull swapped for the screen outline, as one mesh (for a MultiMesh, which
## can't carry a child): its own surfaces, then the hull's.
static func mesh_with_outline(mesh: Mesh) -> Mesh:
	if not (mesh is ArrayMesh):
		return mesh
	var src := mesh as ArrayMesh
	var out := ArrayMesh.new()
	var col := Color.BLACK
	for s in src.get_surface_count():
		var m := src.surface_get_material(s)
		if _is_hull(m):
			col = (m as StandardMaterial3D).albedo_color
			continue
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), src.surface_get_arrays(s), [], {},
				src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(out.get_surface_count() - 1, m)
	var hull := _hull_for(src, true)
	if hull:
		for s in hull.get_surface_count():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hull.surface_get_arrays(s))
			out.surface_set_material(out.get_surface_count() - 1, _mat(Color(col.r, col.g, col.b, 1.0)))
	return out


## The glb builders' hull: an unshaded material named "outline".
static func _is_hull(m: Material) -> bool:
	return m is StandardMaterial3D and (m as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED \
			and m.resource_name.to_lower().begins_with("outline")


static func _wanted(n: String, add: Array) -> bool:
	for a in add:
		var s := String(a)
		if s == "*" or s == n or (s.ends_with("*") and n.begins_with(s.trim_suffix("*"))):
			return true
	return false


## A mesh drawn only as an outline: its own surfaces are hidden, its ScreenOutline child still draws (a block
## made of many shards outlined as one, e.g. the Sand Sentry's Shell meshes).
static func outline_only(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, _hidden_mat())


static func _hidden_mat() -> ShaderMaterial:
	if _hidden == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\n"
		_hidden = ShaderMaterial.new()
		_hidden.shader = sh
	return _hidden


static func _mat(col: Color, near := 0.0) -> ShaderMaterial:
	var key := [col, near]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("line_color", col)
		m.set_shader_parameter("width_px", WIDTH_PX)
		m.set_shader_parameter("near_clip", near)
		_mats[key] = m
	return _mats[key]


## A hull from the mesh's own triangle surfaces (not its baked hull, nor see-through ones whose hull would
## outline the whole quad): the same vertices with normals averaged over every face that
## meets at a point, so pushing them out never splits a corner. Bone weights carry over for skinned models.
## Double-sided surfaces only when the mesh was asked for (`add`: the weapons, whose closed shapes Blender
## exported double-sided): in the builders' models they are thin layers (wings, vambrace plates) the baked
## hull also left out.
static func _hull_for(mesh: Mesh, double_too := false) -> ArrayMesh:
	var ck := [mesh, double_too]
	if _hulls.has(ck):
		return _hulls[ck]
	var srcs := []
	var acc := {}
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if _is_hull(m) or (m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
			continue
		if not double_too and m is BaseMaterial3D and (m as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED:
			continue
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		for t in range(0, idx.size() - 2, 3):
			var a := v[idx[t]]
			var fn := (v[idx[t + 1]] - a).cross(v[idx[t + 2]] - a)     # area-weighted
			if not nrm.is_empty() and fn.dot(nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]) < 0.0:
				fn = -fn            # Godot's winding is the reverse of glTF's: face it the way the mesh's normals do
			for k in 3:
				var key := _key(v[idx[t + k]])
				acc[key] = acc.get(key, Vector3.ZERO) + fn
		srcs.append([s, arr, v, idx])
	if srcs.is_empty():
		_hulls[ck] = null
		return null
	var hull := ArrayMesh.new()
	for src in srcs:
		var s: int = src[0]
		var arr: Array = src[1]
		var v: PackedVector3Array = src[2]
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		var n := PackedVector3Array()
		n.resize(v.size())
		for i in v.size():
			var a: Vector3 = acc.get(_key(v[i]), Vector3.UP)
			n[i] = a.normalized() if a.length_squared() > 0.0 else Vector3.UP
		out[Mesh.ARRAY_VERTEX] = v
		out[Mesh.ARRAY_NORMAL] = n
		out[Mesh.ARRAY_INDEX] = src[3]
		var flags := 0
		if arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
			out[Mesh.ARRAY_BONES] = arr[Mesh.ARRAY_BONES]
			out[Mesh.ARRAY_WEIGHTS] = arr[Mesh.ARRAY_WEIGHTS]
			if mesh is ArrayMesh:
				flags = (mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	_hulls[ck] = hull
	return hull


static func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 1.0e4), roundi(p.y * 1.0e4), roundi(p.z * 1.0e4))
