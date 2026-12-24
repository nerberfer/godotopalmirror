extends Node3D
class_name HydraSap
## Opal sap running up the Thorn Hydra's taut neck from its jaws in the floor to the heart behind the hedge (HydraBoss): the
## colour of everything you move by in this game, going the way the neck will throw you. Only shown while you can jump on.

const N := 9
const SPEED := 0.55              # of the neck a second, quickening toward the heart
var _drops: Array[MeshInstance3D] = []
var _mat: StandardMaterial3D
var _t := 0.0
var _k := 0.0
var _to := 1.0
var _light: OmniLight3D
var _rise: CPUParticles3D


func _init() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(0.42, 0.78, 1.0)
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 8
	m.rings = 5
	for i in N:
		var d := MeshInstance3D.new()
		d.mesh = m
		d.material_override = _mat
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(d)
		_drops.append(d)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.62, 0.9, 1.0)
	_light.omni_range = 4.5
	add_child(_light)
	# where you can reach it from the floor, the same streaks rise as over a vent: jump here
	_rise = CPUParticles3D.new()
	_rise.amount = 26
	_rise.lifetime = 0.9
	_rise.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rise.direction = Vector3.UP
	_rise.spread = 3.0
	_rise.gravity = Vector3.ZERO
	_rise.initial_velocity_min = 2.0
	_rise.initial_velocity_max = 3.6
	FX.shape(_rise, FX.STREAK, 0.12)
	_rise.color = Color(0.62, 0.9, 1.0)
	add_child(_rise)


func run(pts: PackedVector3Array) -> void:
	if pts.size() < 2:
		return
	for i in N:
		var u := fposmod(_t * SPEED + float(i) / N, 1.0)
		var f := (1.0 - u * u * 0.35 - u * 0.65) * (pts.size() - 1)
		var k := clampi(int(f), 0, pts.size() - 2)
		var at := pts[k].lerp(pts[k + 1], f - k)
		var along := (pts[k] - pts[k + 1]).normalized()
		var fat := (0.27 + 0.07 * sin(u * PI)) * minf(u * 8.0, 1.0) * _k
		var b := Basis(Quaternion(Vector3.UP, along)) if along.y > -0.99 else Basis.IDENTITY
		_drops[i].global_transform = Transform3D(b.scaled_local(Vector3(fat, fat * 1.9, fat)), at + Vector3.UP * 0.05)
	var low := pts[pts.size() - 2]
	var up := pts[pts.size() - 5]
	var way := Vector3(up.x - low.x, 0.0, up.z - low.z)
	_rise.emission_box_extents = Vector3(0.35, 0.05, way.length() * 0.5)
	_rise.global_position = Vector3((low.x + up.x) * 0.5, low.y - 0.1, (low.z + up.z) * 0.5)
	_rise.rotation.y = atan2(way.x, way.z)
	_light.global_position = pts[pts.size() - 3] + Vector3.UP * 0.6
	_light.light_energy = (1.6 + 0.5 * sin(_t * 9.0)) * _k


func fade() -> void:
	_to = 0.0
	_rise.emitting = false


func _process(delta: float) -> void:
	_t += delta
	_k = move_toward(_k, _to, delta * 4.0)
	if _to <= 0.0:
		for d in _drops:
			d.scale *= 0.8
		_light.light_energy *= 0.8
		if _k <= 0.0:
			queue_free()
