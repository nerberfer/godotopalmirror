extends Node
class_name StuckSpores
## The live spores thrown back into the Sporemother, stuck in her hide where you can count them (PufferBoss): each lands on the side you
## hit her from, swells, and they all throb together, faster and more orange the closer she is to bursting: the same signs as on your own
## weapon (SporeLoad). They ride her head bone, so they go with every move she makes, from
## outside her model: its status looks (EnemyLooks) keep hold of every mesh they find in there.

const MOST := 26
const SIZE := 0.085               # m, before her own scale
const R := Vector3(0.5, 0.45, 0.48)      # her head's radii (spore_body.py)

var full := 0.0                   # 0 none .. 1 about to burst (PufferBoss)
var _on: BoneAttachment3D
var _holder: Node3D
var _pods: Array[MeshInstance3D] = []
var _age: Array[float] = []
var _slots: Array[Vector3] = []   # free places, outward
var _mat: StandardMaterial3D
var _phase := 0.0
static var _mesh: ArrayMesh


func setup(model: Node3D) -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = SporeWeb.POD_ALBEDO
	_mat.emission_enabled = true
	for sk in model.find_children("*", "Skeleton3D", true, false):
		if (sk as Skeleton3D).find_bone("Head") >= 0:
			_on = BoneAttachment3D.new()
			_on.bone_name = "Head"
			sk.add_child(_on)
			break
	_holder = Node3D.new()
	_holder.top_level = true
	add_child(_holder)
	_free_all()


func _free_all() -> void:
	_slots.clear()
	for i in 60:
		var h := 1.0 - 2.0 * (i + 0.5) / 60.0
		var d := Vector3(cos(i * 2.4) * sqrt(1.0 - h * h), h, sin(i * 2.4) * sqrt(1.0 - h * h))
		if h < -0.45 or d.z > 0.45 and h < 0.12:     # (not down among her tentacles, nor over her eyes and mouth)
			continue
		_slots.append(d)


## A free place on the side `from` is on, taken: where in her head's space it is. ZERO when there is none left.
func take(from: Vector3) -> Vector3:
	if _on == null or _slots.is_empty():
		return Vector3.ZERO
	var to := _on.to_local(from).normalized()
	var best := 0
	for i in _slots.size():
		if _slots[i].dot(to) + randf() * 0.35 > _slots[best].dot(to) + 0.17:
			best = i
	return _slots.pop_at(best)


func at(slot: Vector3) -> Vector3:
	if not is_instance_valid(_on) or slot == Vector3.ZERO:
		return (get_parent().get_parent() as Enemy).center()
	return _on.to_global(slot * R)


func stick(slot: Vector3) -> void:
	if not is_instance_valid(_on) or slot == Vector3.ZERO or _pods.size() >= MOST:
		return
	if _mesh == null:
		_mesh = FlyingSpore.pod_mesh(SIZE, SporeWeb.POD_ALBEDO, 1.0)
	var pod := MeshInstance3D.new()
	pod.mesh = _mesh
	pod.set_surface_override_material(0, _mat)
	pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holder.add_child(pod)
	pod.position = slot * R * 1.03
	pod.rotation = Vector3(slot.x * 9.0, slot.z * 7.0, 0.0)
	pod.scale = Vector3.ONE * 0.01
	_pods.append(pod)
	_age.append(0.0)


## She bursts, and they go with her.
func burst(level: Node) -> void:
	for pod in _pods:
		if is_instance_valid(pod):
			FX.puffs(level, pod.global_position, SporeWeb.COLOR, 6, 3.0, 0.2, -1.0, 0.6)
			FX.burst(level, pod.global_position, SporeLoad.RIPE, 3, 5.0, 0.09, -3.0, 0.4)
			pod.queue_free()
	_pods.clear()
	_age.clear()
	_free_all()


func _process(delta: float) -> void:
	if _pods.is_empty() or not is_instance_valid(_on):
		return
	_holder.global_transform = _on.global_transform
	_phase += delta * lerpf(0.8, 3.6, full * full)
	var beat := 0.5 + 0.5 * cos(TAU * _phase)
	var ripe := smoothstep(0.45, 1.0, full)
	_mat.emission = SporeWeb.COLOR.lerp(SporeLoad.RIPE, ripe * (0.35 + 0.5 * beat))
	_mat.emission_energy_multiplier = 0.3 + 0.25 * beat + 0.7 * ripe * beat
	for i in _pods.size():
		_age[i] += delta
		var a := _age[i]
		var land := smoothstep(0.0, 0.08, a) * (1.0 + 0.6 * exp(-a * 7.0) * cos(a * 24.0))
		var sz := (0.8 + 0.45 * absf(sin(i * 5.1))) * land * (1.0 + 0.25 * full + (0.08 + 0.22 * ripe) * beat)
		_pods[i].scale = Vector3.ONE * sz
