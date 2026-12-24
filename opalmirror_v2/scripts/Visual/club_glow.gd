class_name ClubGlow
extends Node3D
## THE OPALBUSTER and its boss - which fist is coming. Drayton, Dec 22 2026: "i feel like his attack animations aren't very readable right
## now": a dark body in a dark pit, both fists alike. The one (or both) about to hit heats up as the blow nears and lights him and
## the floor round it, and draws its path behind it as it swings. A child of the boss (OpalBoss.glow) or of the regular
## one (AbRampage.glow).

const HOT := Color(1.0, 0.5, 0.85)
const WHITE := Color(1.0, 0.9, 1.0)
const PARTS := {"R": "ClubCrystalsR", "L": "ClubCrystalsL", "B": "BackShard"}      # B: the crystals on his back, open to a dive (AbLiveFloor)
const LIGHT := 5.0
const RANGE := 5.5
const WIDTH := 0.55              # m the trail is tall (or wide)

var trail := 0.2                 # s of its path that stay in the air
var _side := {}                  # "R" / "L" -> {node, meshes, overlay, light, now, want, rise, path, swing}
var _mesh := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()


func setup(model: EnemyModel) -> void:
	for s: String in PARTS:
		var n := model.part(PARTS[s])
		if n == null:
			continue
		var over := StandardMaterial3D.new()
		over.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		over.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		over.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		over.albedo_color = Color.BLACK
		var meshes: Array[MeshInstance3D] = []
		if n is MeshInstance3D:
			meshes.append(n)
		for c in n.find_children("*", "MeshInstance3D", true, false):
			var nm := String(c.name)
			if nm != Outline.NODE_NAME and not nm.begins_with(EnemyLooks.NODE_NAME):      # (its looks come and go: freed when it dies)
				meshes.append(c)
		var mid := Vector3.ZERO
		if not meshes.is_empty():
			mid = n.global_transform.affine_inverse() * (meshes[0].global_transform * meshes[0].get_aabb().get_center())
		var l := OmniLight3D.new()
		l.light_color = HOT
		l.light_energy = 0.0
		l.omni_range = RANGE
		add_child(l)
		_side[s] = {"node": n, "mid": mid, "meshes": meshes, "over": over, "light": l, "now": 0.0, "for": 0.0, "t": -1.0, "swing": 0.0, "path": []}
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 20.0
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	mi.material_override = _mat
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY


## The fists `sides` ("R", "L" or "RL") heat up and hit in `time` s, then leave a trail for `swing` s from just before.
func charge(sides: String, time: float, swing: float) -> void:
	for s: String in _side:
		var d: Dictionary = _side[s]
		if sides.contains(s):
			d["for"] = time
			d.t = 0.0
			d.swing = swing
			(d.path as Array).clear()
		else:
			d.t = -1.0


## Where that fist is now.
func fist(side: String, or_else: Vector3) -> Vector3:
	if not _side.has(side) or not is_instance_valid(_side[side].node):
		return or_else
	return (_side[side].node as Node3D).global_transform * (_side[side].mid as Vector3)


func off() -> void:
	for s: String in _side:
		_side[s].t = -1.0


func _process(delta: float) -> void:
	_mesh.clear_surfaces()
	for s: String in _side:
		var d: Dictionary = _side[s]
		if not is_instance_valid(d.node):
			continue
		var want := 0.0
		var at: Vector3 = (d.node as Node3D).global_transform * (d.mid as Vector3)
		if d.t >= 0.0:
			d.t += delta
			var u: float = d.t / maxf(d["for"], 0.01)
			want = 0.25 * clampf(u * 4.0, 0.0, 1.0) + 0.75 * clampf(u, 0.0, 1.0) ** 2      # lit at once, white hot as it lands
			if d.t > d["for"] + d.swing:
				d.t = -1.0
			if d.t > d["for"] - 0.14 and s != "B":
				(d.path as Array).push_front([at, 0.0])
		d.now = move_toward(d.now, want, delta * (6.0 if want > d.now else 3.5))
		var k: float = d.now
		for m in d.meshes:                                # (untyped: a freed one can't go in a typed variable)
			if is_instance_valid(m):
				m.material_overlay = d.over if k > 0.01 else null
		(d.over as StandardMaterial3D).albedo_color = Color(HOT.lerp(WHITE, k * k) * (0.7 * k), 1.0)
		var l: OmniLight3D = d.light
		l.global_position = at
		l.light_energy = LIGHT * k
		l.visible = k > 0.01
		_draw_trail(d, delta)


func _draw_trail(d: Dictionary, delta: float) -> void:
	var path: Array = d.path
	for p in path:
		p[1] += delta
	while not path.is_empty() and path.back()[1] > trail:
		path.pop_back()
	if path.size() < 2:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in path.size() - 1:
		var a: Vector3 = path[i][0]
		var b: Vector3 = path[i + 1][0]
		var ka: float = 1.0 - path[i][1] / trail
		var kb: float = 1.0 - path[i + 1][1] / trail
		var side := Vector3.UP if absf((a - b).normalized().y) < 0.7 else global_basis.x      # a sweep's trail stands, a slam's lies
		for q: Array in [[a, ka, 1.0], [b, kb, 1.0], [a, ka, -1.0], [a, ka, -1.0], [b, kb, 1.0], [b, kb, -1.0]]:
			_mesh.surface_set_color(Color(HOT.lerp(WHITE, q[1]) * (q[1] * 0.8), 1.0))
			_mesh.surface_add_vertex((q[0] as Vector3) + side * WIDTH * q[1] * q[2])
	_mesh.surface_end()
