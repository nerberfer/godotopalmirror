class_name LiveFloor
extends Node3D
## The island's floor turning to crystal under the Opalbuster boss's fists (AbLiveFloor). Cracks and small points creep out from
## him (`front`), so you see it coming and how long you have; when they stand up (`up`) the floor hurts. It
## grows as far as there is floor: only being off the ground helps. Looks: the Geodeback rings' own crystal.

const SPACING := 0.85
const LIE := 0.1                  # how tall the points lie while it only warns
const STAND := 0.42               # ... and once it is live
const COVER_UP := 2.9             # it grows on anything this far over the pit's floor (the climbing block is 1.8 m)
const FOOT := 0.2                 # your feet this close to it count as standing on it

var front := 0.0                  # m from him it has reached
var up := 0.0                     # 0 lying .. 1 standing
var heat := 0.0                   # the cracks' glow
var reach := 16.0
var _floor_y := 0.0
var _points: Array = []           # [set, index, position, distance, basis, size]
var _sets: Array[MultiMesh] = []
var _cracks: ShaderMaterial
var _drawn := Vector2(-1, -1)


## `middle` and `radius`: the pit's; this node stands where his fists went in.
func grow(middle: Vector3, radius: float) -> void:
	_floor_y = middle.y
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var space := get_world_3d().direct_space_state
	var n := int(radius / SPACING)
	var by_set := [[], []]
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var at := Vector3((i + 0.5 * (j & 1)) * SPACING, 0, j * SPACING * 0.87) + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
			var turn := rng.randf() * TAU
			var size := rng.randf_range(0.7, 1.15)
			if at.length() > radius:
				continue
			at += middle
			var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * COVER_UP, at + Vector3.DOWN * 0.6, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or hit.collider is OpalPillar or (hit.normal as Vector3).y < 0.6:
				continue
			var d := Vector2(hit.position.x - global_position.x, hit.position.z - global_position.z).length()
			if d < 1.0:
				continue
			reach = maxf(reach, d)
			by_set[rng.randi() % 2].append([hit.position - global_position, d, Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), size])
	var meshes := GeodeRing.meshes_of(GeodeRing.PIECES)
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes["PointA" if k == 0 else "PointB"]
		mm.instance_count = by_set[k].size()
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-34, -2, -34), Vector3(68, 6, 68))
		add_child(mi)
		_sets.append(mm)
		for i in by_set[k].size():
			_points.append([k, i] + by_set[k][i])
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0 * (reach + 1.0)
	_cracks = GeodeRing._shader(GeodeRing.CRACKS)
	_cracks.set_shader_parameter("trail", 60.0)
	_cracks.set_shader_parameter("rim", GeodeRing.rim_of(self))
	plane.material = _cracks
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position.y = 0.05
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_draw()


func _process(_delta: float) -> void:
	_cracks.set_shader_parameter("r", front)
	_cracks.set_shader_parameter("power", heat)
	_cracks.set_shader_parameter("fill", lerpf(0.1, 0.32, up))          # all of it lights up the moment it hurts
	if _drawn != Vector2(front, up):
		_draw()


func _draw() -> void:
	_drawn = Vector2(front, up)
	for p: Array in _points:
		var d: float = p[3]
		var h := clampf((front - d) / 0.9, 0.0, 1.0) * lerpf(LIE, STAND, up) * float(p[5])
		if h < 0.01:
			_sets[p[0]].set_instance_transform(p[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), p[2]))
			continue
		var wide := lerpf(0.16, 0.36, up) * float(p[5])
		_sets[p[0]].set_instance_transform(p[1], Transform3D((p[4] as Basis).scaled_local(Vector3(wide, h, wide)), p[2]))


## Is this player standing on it?
func under(p: Player) -> bool:
	var feet := p.global_position + Vector3.DOWN * Player.FEET
	if feet.y > _floor_y + COVER_UP:
		return false
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.4, feet + Vector3.DOWN * FOOT, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and not (hit.collider is OpalPillar)
