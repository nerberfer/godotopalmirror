class_name ReticleSign
extends Node3D
## The sign over the lessons' plinth in the practice arena: the combo's ring closing on its circle, gold as they meet.

const TALL := 2.15
const SMALL := 0.3               # the circle, m
const WIDE := 0.85               # where the ring starts
const LOOP := 1.7                # s from one to the next
const CLOSE := 1.15              # s it closes for

var _ring: MeshInstance3D
var _mat: StandardMaterial3D
var _still: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	position.y = TALL
	_still = _paint()
	_mat = _paint()
	_hoop(_still, SMALL, 0.035)
	_ring = _hoop(_mat, 1.0, 0.045)
	for k in 4:                                        # the crosshair
		var bar := BoxMesh.new()
		bar.size = Vector3(0.12, 0.03, 0.03)
		var mi := MeshInstance3D.new()
		mi.mesh = bar
		mi.material_override = _still
		mi.rotation.z = k * PI * 0.5
		mi.position = Vector3(0.1, 0, 0).rotated(Vector3.BACK, k * PI * 0.5)
		add_child(mi)


func _paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.86, 0.78, 0.62)
	return m


func _hoop(m: Material, r: float, thick: float) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r - thick
	t.outer_radius = r
	t.rings = 40
	t.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = m
	mi.rotation.x = PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t = fmod(_t + delta, LOOP)
	var k := clampf(_t / CLOSE, 0.0, 1.0)
	_ring.scale = Vector3.ONE * lerpf(WIDE, SMALL, k * k * (3.0 - 2.0 * k))
	var hit := clampf(1.0 - (_t - CLOSE) / (LOOP - CLOSE), 0.0, 1.0) if _t > CLOSE else 0.0
	var c := Color(0.86, 0.78, 0.62).lerp(Color(1.0, 0.78, 0.3) * 1.3, hit)
	_mat.albedo_color = c
	_still.albedo_color = c
