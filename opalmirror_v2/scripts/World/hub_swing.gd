class_name HubSwing
extends Node3D
## A great stone on a chain, swinging across the hub course's narrow walk. The three swing one after the other, timed so that
## a run started as the first one clears you takes you past all three without stopping. A hit throws you off the walk.

const PERIOD := 2.6
const REACH := 3.6               # m to either side
const LENGTH := 8.6
const STONE := 0.85
const THROW := 9.0

var _s := 0.0
var _lag := 0.0
var _arm := Node3D.new()
var _v := 0.0
var _hit := 0.0
var t := 0.0


func setup(s: float, b: RuinBuilder) -> void:
	_s = s
	_lag = (s - float(RuinHub.SWING[0])) / Player.RUN_SPEED
	position = RuinHub.at(s, 0.0, RuinHub.LOW + 1.05 + LENGTH)
	rotation.y = RuinHub.turn(s)                       # x: out across the walk
	add_child(_arm)
	for k in int(LENGTH):
		var link := MeshInstance3D.new()
		link.mesh = b._mesh("brazier_chain")
		link.material_override = b._iron_kit_mat()
		link.position.y = -k * 1.0
		_arm.add_child(link)
	var st := SurfaceTool.new()                        # a rough round stone, in facets
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ball := SphereMesh.new()
	ball.radius = STONE
	ball.height = STONE * 2.0
	ball.radial_segments = 10
	ball.rings = 6
	var faces := ball.get_faces()
	for k in range(0, faces.size(), 3):
		var n := (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).normalized()
		for j in 3:
			st.set_normal(n)
			st.set_color(Color.WHITE)
			st.add_vertex(faces[k + j])
	var stone := MeshInstance3D.new()
	stone.mesh = st.commit()
	stone.material_override = b._mat("block", "Bricks095").duplicate()
	(stone.material_override as StandardMaterial3D).uv1_world_triplanar = false
	stone.position.y = -LENGTH
	_arm.add_child(stone)
	for turn: float in [0.0, PI * 0.5]:                # iron bands
		var band := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = STONE - 0.06
		ring.outer_radius = STONE + 0.06
		ring.rings = 16
		ring.ring_segments = 4
		band.mesh = ring
		band.material_override = b._iron_kit_mat()
		band.position.y = -LENGTH
		band.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI * 0.5)
		_arm.add_child(band)


## How far out across the walk it hangs, `ahead` s from now.
func off(ahead: float = 0.0) -> float:
	return REACH * sin(TAU * (t + ahead - _lag) / PERIOD)


func _physics_process(delta: float) -> void:
	t += delta
	_hit -= delta
	var x := off()
	_v = (off(0.01) - x) / 0.01
	_arm.rotation.z = asin(x / LENGTH)
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null or _hit > 0.0:
		return
	var to := to_local(p.global_position) - Vector3(x, -sqrt(LENGTH * LENGTH - x * x), 0)
	if Vector2(to.x, to.z).length() < STONE + 0.35 and absf(to.y) < STONE + 0.9:
		_hit = 0.6
		var way := signf(_v) if absf(_v) > 1.5 else (signf(to.x) if to.x != 0.0 else 1.0)
		p.blow_away(global_transform.basis.x * way * THROW, 0.35, 2.5)
		Sfx.play("land_heavy")
		FX.debris(get_parent(), p.global_position, Color(0.6, 0.48, 0.38), 14, 3.0)
