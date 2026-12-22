extends MeshInstance3D
class_name FlyingSpore
## One live spore in the air between the Sporemother and your weapon: off a dodged attack to the weapon (SporeLoad.catch_from),
## or off the weapon back into her (PufferBoss). It follows its target, which may move, and calls `arrived` once it is there.

const COLOR := SporeWeb.COLOR
var _from := Vector3.ZERO
var _to: Callable                 # -> Vector3, where it is going now
var _arrived: Callable
var _time := 0.4
var _t := 0.0
var _bow := Vector3.ZERO
static var _ball: ArrayMesh


static func send(parent: Node, from: Vector3, to: Callable, time: float, wait: float, arrived: Callable) -> void:
	var s := FlyingSpore.new()
	s._from = from
	s._to = to
	s._time = time
	s._t = -wait
	s._arrived = arrived
	s._bow = Vector3(randf_range(-0.6, 0.6), randf_range(0.3, 0.9), randf_range(-0.6, 0.6))
	parent.add_child(s)
	s.global_position = from


## The spore pod's look, small: SporeWeb's round pods with their nubs, in one mesh.
static func mesh_of() -> ArrayMesh:
	if _ball == null:
		_ball = pod_mesh(0.09, SporeWeb.POD_ALBEDO, 0.42)
	return _ball


static func pod_mesh(r: float, albedo: Color, glow: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	var ball := SphereMesh.new()
	ball.radius = r
	ball.height = r * 2.0
	ball.radial_segments = 10
	ball.rings = 5
	st.append_from(ball, 0, Transform3D.IDENTITY)
	var nub := CylinderMesh.new()
	nub.top_radius = 0.0
	nub.bottom_radius = r * 0.3
	nub.height = r * 0.8
	nub.radial_segments = 5
	nub.rings = 1
	for j in 9:
		var h := 1.0 - 2.0 * (j + 0.5) / 9.0
		var d := Vector3(cos(j * 2.4) * sqrt(1.0 - h * h), h, sin(j * 2.4) * sqrt(1.0 - h * h))
		st.append_from(nub, 0, Transform3D(Basis(Quaternion(Vector3.UP, d)), d * r * 1.05))
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = COLOR
	m.emission_energy_multiplier = glow
	st.set_material(m)
	return Outline.mesh_with_outline(st.commit())


func _ready() -> void:
	mesh = mesh_of()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = _t >= 0.0


func _process(delta: float) -> void:
	_t += delta
	visible = _t >= 0.0
	if _t < 0.0:
		return
	var u := clampf(_t / _time, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	if not _to.is_valid():
		queue_free()
		return
	global_position = _from.lerp(_to.call() as Vector3, e) + _bow * 4.0 * e * (1.0 - e)
	# (smaller close to your eyes, or one flying to your hand fills the screen)
	var cam := get_viewport().get_camera_3d()
	var near := clampf(cam.global_position.distance_to(global_position) / 2.6, 0.3, 1.0) if cam else 1.0
	scale = Vector3.ONE * near * (1.0 + 0.2 * sin(_t * 30.0))
	if u >= 1.0:
		if _arrived.is_valid():
			_arrived.call()
		queue_free()
