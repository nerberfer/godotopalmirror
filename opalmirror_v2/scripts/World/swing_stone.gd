class_name SwingStone
extends Node3D
## A great round stone hanging from the ceiling, swinging to and fro. It throws what it hits: you, and with `fells` enemies too
## (over an edge, if there's one that way). The hub course's three are HubSwing; the Grotto's hang on vines (RuinGrotto).
## (Nothing here names the Player class: checks build floors without the game running.)

var period := 2.6                # s, there and back
var reach := 3.6                 # m to either side
var length := 8.6                # from the ceiling to its middle
var stone := 0.85                # its radius
var throw := 9.0                 # m/s, you
var fells := false               # it hits enemies as well
var throw_foe := 26.0            # m/s, soon spent: about 3 m
var foe_damage := 0.2            # of an enemy's full health, each time
var t := 0.0
var _lag := 0.0
var _arm := Node3D.new()
var _v := 0.0
var _hit := 0.0
var _kept := Vector3.INF         # where you last stood solidly out of its way
var _foes := {}                  # enemy id -> when it can be hit again


## Hang it at `top` (local to its parent), swinging along local x turned by `yaw`, `lag` s behind the first.
func hang(b: RuinBuilder, top: Vector3, yaw: float, lag: float, vine := false) -> void:
	_lag = lag
	position = top
	rotation.y = yaw
	add_child(_arm)
	if vine:
		var stem := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.16
		tube.bottom_radius = 0.11
		tube.height = length
		tube.radial_segments = 7
		tube.rings = 1
		stem.mesh = tube
		stem.material_override = b._wood_kit_mat().duplicate()
		(stem.material_override as StandardMaterial3D).vertex_color_use_as_albedo = false
		(stem.material_override as StandardMaterial3D).albedo_color = Color(0.5, 0.72, 0.38)
		stem.position.y = -length * 0.5
		_arm.add_child(stem)
	else:
		for k in int(length):
			var link := MeshInstance3D.new()
			link.mesh = b._mesh("brazier_chain")
			link.material_override = b._iron_kit_mat()
			link.position.y = -k * 1.0
			_arm.add_child(link)
	var st := SurfaceTool.new()                        # a rough round stone, in facets
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ball := SphereMesh.new()
	ball.radius = stone
	ball.height = stone * 2.0
	ball.radial_segments = 10
	ball.rings = 6
	var faces := ball.get_faces()
	for k in range(0, faces.size(), 3):
		var n := (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).normalized()
		for j in 3:
			st.set_normal(n)
			st.set_color(Color.WHITE)
			st.add_vertex(faces[k + j])
	var rock := MeshInstance3D.new()
	rock.mesh = st.commit()
	rock.material_override = b._mat("block", "Bricks095").duplicate()
	(rock.material_override as StandardMaterial3D).uv1_world_triplanar = false
	rock.position.y = -length
	_arm.add_child(rock)
	for turn: float in [0.0, PI * 0.5]:                # iron bands (a vine wraps it the same way)
		var band := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = stone - 0.06
		ring.outer_radius = stone + 0.06
		ring.rings = 16
		ring.ring_segments = 4
		band.mesh = ring
		band.material_override = (_arm.get_child(0) as MeshInstance3D).material_override
		band.position.y = -length
		band.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI * 0.5)
		_arm.add_child(band)


## How far to the side it hangs, `ahead` s from now.
func off(ahead: float = 0.0) -> float:
	return reach * sin(TAU * (t + ahead - _lag) / period)


## The middle of the stone, `x` to the side (local).
func _at(x: float) -> Vector3:
	return Vector3(x, -sqrt(length * length - x * x), 0)


func _physics_process(delta: float) -> void:
	t += delta
	_hit -= delta
	var x := off()
	_v = (off(0.01) - x) / 0.01
	_arm.rotation.z = asin(x / length)
	if fells:
		for e: Node3D in get_tree().get_nodes_in_group("Enemy"):
			if t >= float(_foes.get(e.get_instance_id(), 0.0)) and e.has_method("swept") and _touches(e.center(), x, float(e.body_radius)):
				_foes[e.get_instance_id()] = t + 1.0
				if e.swept(global_transform.basis.x * _way(e.global_position) * throw_foe, foe_damage):
					Sfx.play_at("land_heavy", e.global_position)
					FX.debris(get_parent(), e.global_position, Color(0.6, 0.48, 0.38), 14, 3.0)
	var p = get_tree().get_first_node_in_group("Player")
	if p == null:
		return
	if fells:                                      # (fall here, and you're not put back in its way)
		var side := to_local(p.global_position)
		if absf(side.z) < 2.9 and absf(side.x) < reach + 2.0:
			if _kept != Vector3.INF:
				p._safe_pos = _kept
		else:
			_kept = p._safe_pos
	if _hit > 0.0:
		return
	if _touches(p.global_position, x, 0.35):
		_hit = 0.6 if not fells else 1.2          # (a wide swing would catch you up in the air)
		p.blow_away(global_transform.basis.x * _way(p.global_position) * throw, 0.35, 2.5)
		Sfx.play("land_heavy")
		FX.debris(get_parent(), p.global_position, Color(0.6, 0.48, 0.38), 14, 3.0)


func _touches(who: Vector3, x: float, r: float) -> bool:
	var to := to_local(who) - _at(x)
	return Vector2(to.x, to.z).length() < stone + r and absf(to.y) < stone + 0.9


## Which way it throws something there: the way it swings, or off to that thing's side as it turns.
func _way(who: Vector3) -> float:
	if absf(_v) > 1.5:
		return signf(_v)
	var side := to_local(who).x - off()
	return signf(side) if side != 0.0 else 1.0
