class_name HubSweep
extends Node3D
## A pier on the hub course with stone arms turning round it at knee height, sweeping its isle clean: jump them. A hit throws you
## off the way it turns.

const ARMS := 3
const PERIOD := 6.0
const LONG := 4.0
const THICK := 0.36
const TOP := 0.62                # how high your feet must be
const THROW := 9.0

var t := 0.0
var _hit := 0.0
var _hub := Node3D.new()


func setup(b: RuinBuilder) -> void:
	position = RuinHub.at(RuinHub.SWEEP.x, RuinHub.SWEEP.y, RuinHub.SWEEP.z)
	add_child(_hub)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in ARMS:
		var turn := Basis(Vector3.UP, TAU * k / ARMS)
		for j in 4:
			RuinBlocks.block(st, Transform3D(turn, turn * Vector3(0.5 + (j + 0.5) * (LONG - 0.5) / 4.0, TOP - THICK * 0.5, 0)), Vector3((LONG - 0.5) / 4.0 - 0.02, THICK, THICK * (1.0 if j < 3 else 1.35)))
	RuinBlocks.block(st, Transform3D(Basis(), Vector3.UP * (TOP - THICK * 0.5)), Vector3(1.25, THICK + 0.16, 1.25))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = b._mat("block", "Bricks095").duplicate()
	(mi.material_override as StandardMaterial3D).uv1_world_triplanar = false
	_hub.add_child(mi)
	for k in ARMS:                                     # an iron band near each end
		var band := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, THICK + 0.08, THICK + 0.08)
		band.mesh = box
		band.material_override = b._iron_kit_mat()
		band.basis = Basis(Vector3.UP, TAU * k / ARMS)
		band.position = band.basis * Vector3(LONG - 1.0, TOP - THICK * 0.5, 0)
		_hub.add_child(band)


## Whether an arm is over a point (feet) `ahead` s from now.
func hits(feet: Vector3, ahead: float = 0.0) -> bool:
	var to := feet - global_position
	var r := Vector2(to.x, to.z).length()
	if to.y > TOP or to.y < -1.0 or r > LONG + 0.25 or r < 0.3:
		return false
	var a := fposmod(atan2(-to.z, to.x) - TAU * (t + ahead) / PERIOD, TAU / ARMS)
	return minf(a, TAU / ARMS - a) * r < THICK * 0.5 + 0.3


func _physics_process(delta: float) -> void:
	t += delta
	_hit -= delta
	_hub.rotation.y = TAU * t / PERIOD
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or _hit > 0.0 or not hits(p.global_position - Vector3.UP * Player.FEET):
		return
	_hit = 0.6
	var out := (p.global_position - global_position).slide(Vector3.UP).normalized()
	p.blow_away((Vector3.UP.cross(out) + out * 0.7).normalized() * THROW, 0.35, 2.5)
	Sfx.play("land_heavy")
	FX.debris(get_parent(), p.global_position, Color(0.6, 0.48, 0.38), 14, 3.0)
