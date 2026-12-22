extends MeshInstance3D
class_name LimbGold
## The gold Exposed outline round one limb of a skinned model (EnemyModel draws it round the whole body): the triangles
## that ride on the given bones, as a hull sharing the mesh's skin. The Thorn Hydra's stuck heads; and, in opal (`color`), the vine you can ride.

const FADE := 0.3                        # s it fades over when the limb is free again (Enemy.EXPOSURE_FADE)
static var _cut := {}                    # [mesh, bones] -> its hull, shared by every instance

var on := false
var color := Enemy.EXPOSURE_GOLD
var _a := 0.0
var _mat := StandardMaterial3D.new()


## One for the limb of `mi` that hangs on `bones` (names), a child of `mi`; null if it has none.
static func make(mi: MeshInstance3D, sk: Skeleton3D, bones: Array) -> LimbGold:
	var hull := _limb(mi, sk, bones)
	if hull == null:
		return null
	var g := LimbGold.new()
	g.mesh = hull
	g.skin = mi.skin
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.custom_aabb = mi.custom_aabb
	g.visible = false
	g._mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g._mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g._mat.cull_mode = BaseMaterial3D.CULL_FRONT
	g._mat.grow = true
	g._mat.grow_amount = EnemyModel.OUTLINE_WIDTH / maxf(mi.global_basis.get_scale().x, 0.001)
	g.material_override = g._mat
	mi.add_child(g)
	g.skeleton = g.get_path_to(sk)
	return g


func drop() -> void:
	on = false
	_a = 0.0
	visible = false


func alpha() -> float:
	return _a


func _process(delta: float) -> void:
	_a = move_toward(_a, 1.0 if on else 0.0, delta / (0.08 if on else FADE))
	visible = _a > 0.0
	_mat.albedo_color = Color(color, _a)


static func _limb(mi: MeshInstance3D, sk: Skeleton3D, bones: Array) -> ArrayMesh:
	var key := [mi.mesh, bones]
	if _cut.has(key):
		return _cut[key]
	var binds := {}                      # the skin's slots, which is what a vertex names
	for i in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(i))
		if nm == "" and mi.skin.get_bind_bone(i) >= 0:
			nm = sk.get_bone_name(mi.skin.get_bind_bone(i))
		if nm in bones:
			binds[i] = true
	var out: ArrayMesh = null
	var full := Outline._hull_for(mi.mesh)
	for s in (full.get_surface_count() if full else 0):
		var arr := full.surface_get_arrays(s)
		var ids: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var per := ids.size() / n
		var mine := PackedByteArray()
		mine.resize(n)
		for v in n:
			var w := 0.0
			for k in per:
				if binds.has(ids[v * per + k]):
					w += wts[v * per + k]
			mine[v] = int(w > 0.5)
		var keep := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			if mine[idx[t]] and mine[idx[t + 1]] and mine[idx[t + 2]]:
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		if keep.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		if out == null:
			out = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, full.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	_cut[key] = out
	return out
