extends MeshInstance3D
class_name LimbGold
## The Exposed look on one limb of a skinned model (EnemyLooks draws it on the whole body): the triangles
## that ride on the given bones, sharing the mesh's skin. The Thorn Hydra's stuck heads; and, as a plain line in its own
## `color` (opal), the vine you can ride.

const LINE_WIDTH := 0.03                 # m, the plain line
const FADE := 0.3                        # s it fades over when the limb is free again (Enemy.EXPOSURE_FADE)
static var _cut := {}                    # [mesh, bones] -> its hull, shared by every instance

var on := false
var color := Enemy.EXPOSURE_COLOR
var _a := 0.0
var _t := 0.0                            # s into the pulse
var _mat: StandardMaterial3D             # a plain line
var _mats: Array = []                    # the Exposed look (EnemyLooks.exposed_mats)


## One for the limb of `mi` that hangs on `bones` (names), a child of `mi`; null if it has none. `line`: only a line, in that colour.
static func make(mi: MeshInstance3D, sk: Skeleton3D, bones: Array, line := Color.TRANSPARENT) -> LimbGold:
	var hull := _limb(mi, sk, bones)
	if hull == null:
		return null
	var g := LimbGold.new()
	g.mesh = hull
	g.skin = mi.skin
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.custom_aabb = mi.custom_aabb
	g.visible = false
	if line.a > 0.0:
		g.color = line
		g._mat = StandardMaterial3D.new()
		g._mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		g._mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g._mat.cull_mode = BaseMaterial3D.CULL_FRONT
		g._mat.grow = true
		g._mat.grow_amount = LINE_WIDTH / maxf(mi.global_basis.get_scale().x, 0.001)
		g.material_override = g._mat
	else:
		g._mats = EnemyLooks.exposed_mats(false)
		g.material_override = g._mats[0]
	mi.add_child(g)
	g.skeleton = g.get_path_to(sk)
	if not g._mats.is_empty():
		var round := MeshInstance3D.new()                    # the line round it, over the light
		round.mesh = hull
		round.skin = mi.skin
		round.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		round.custom_aabb = mi.custom_aabb
		round.material_override = g._mats[1]
		g.add_child(round)
		round.skeleton = round.get_path_to(sk)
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
	if _mat:
		_mat.albedo_color = Color(color, _a)
		return
	_t = _t + delta if _a > 0.0 else 0.0
	EnemyLooks.pulse_exposed(_mats, _a, _t)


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
