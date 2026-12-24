extends Node3D
class_name ThrownAmethyst
## The Opalbuster's crystal in flight (AbThrow): the very spear he knocked out of the floor (the model's HeldShard,
## opalbuster_rig.amethyst), flying point first and spinning about its length like a bolt, with a trail of sparks (Drayton,
## Dec 24 2026: the throw was "pretty janky looking"; it used to tumble end over end). Where it lands it grows a CrystalPillar.

const SIZE := 1.25                       # opalbuster_rig SPEAR, x the thrower's own size
const SPIN := 13.0                       # rad/s

var _spin := 0.0


## Takes the shape of the crystal `held` (hidden on the thrower by now).
func wear(held: MeshInstance3D, size: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = held.mesh
	for s in held.mesh.get_surface_count():
		mi.set_surface_override_material(s, held.get_active_material(s))
	EnemyModel.detach_copy(mi)
	add_child(mi)
	Outline.apply(self, ["*"])
	scale = Vector3.ONE * SIZE * size
	_point()


func _ready() -> void:
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = 0.35
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.16
	p.spread = 25.0
	p.direction = Vector3.FORWARD
	p.gravity = Vector3.DOWN * 2.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.5
	p.color = Color(1.0, 0.6, 0.85)
	FX.shape(p, FX.STREAK, 0.12)
	add_child(p)


func _process(delta: float) -> void:
	_spin += SPIN * delta
	_point()


func _point() -> void:
	var v: Vector3 = get_parent().get("velocity")
	if v.length() > 0.1:
		var size := scale
		global_basis = Basis.looking_at(v, Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.RIGHT, true) * Basis(Vector3.BACK, _spin)
		scale = size
