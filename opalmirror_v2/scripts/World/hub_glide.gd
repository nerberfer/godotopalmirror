class_name HubGlide
extends AnimatableBody3D
## A stone gliding from side to side across the hub course, and you with it. They go one after the other, timed so that a hop
## onto the first as it passes the middle finds the next one there too.

const PERIOD := 4.4
const REACH := 2.3               # m to either side
const HOP := 0.95                # s from one to the next at a run

var t := 0.0
var _lag := 0.0
var _home := Vector3.ZERO
var _out := Vector3.RIGHT


## `g`: RuinHub.GLIDE's s, how long, how wide, top. `i`: which one it is.
func setup(g: Array, i: int, b: RuinBuilder) -> void:
	_lag = i * HOP
	_home = RuinHub.at(g[0], 0.0, float(g[3]) - 0.3)
	_out = RuinHub.at(g[0], 1.0) - RuinHub.at(g[0])
	transform = Transform3D(RuinHub._square(g[0]), _home)
	var size := Vector3(g[1], 0.6, g[2])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for half: float in [-1.0, 1.0]:
		RuinBlocks.block(st, Transform3D(Basis(), Vector3(0, 0, half * size.z * 0.25)), Vector3(size.x, size.y, size.z * 0.5 - 0.02))
	RuinBlocks.block(st, Transform3D(Basis(), Vector3.DOWN * 0.55), Vector3(size.x * 0.6, 0.6, size.z * 0.6))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = b._mat("block", "Bricks095").duplicate()
	(mi.material_override as StandardMaterial3D).uv1_world_triplanar = false     # (its stones go with it)
	add_child(mi)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	add_child(cs)
	var glow := MeshInstance3D.new()                   # cold light underneath: what holds it up
	var plate := BoxMesh.new()
	plate.size = Vector3(size.x * 0.5, 0.06, size.z * 0.5)
	glow.mesh = plate
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Hub.ICE
	glow.material_override = m
	glow.position.y = -0.88
	add_child(glow)


## How far out across the course it is, `ahead` s from now.
func off(ahead: float = 0.0) -> float:
	return REACH * sin(TAU * (t + ahead - _lag) / PERIOD)


func _ready() -> void:
	var p := get_tree().get_first_node_in_group("Player") as CharacterBody3D
	if p:                                              # a jump off it goes where you aim, not sideways with the stone
		p.platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING


func _physics_process(delta: float) -> void:
	t += delta
	global_position = _home + _out * off()
