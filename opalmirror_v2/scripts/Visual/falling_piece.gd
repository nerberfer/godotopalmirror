class_name FallingPiece
extends Node3D
## A piece of a model knocked loose (a Geodeback shell stone, PlateShell): a copy of its mesh that flies off,
## tumbling, falls, bounces once on the floor and shrinks away. `spawn` copies a part of a skinned model where its
## bone holds it now.

const GRAVITY := 16.0
const LIFE := 1.3
const SHRINK := 0.35             # the last this many seconds it shrinks to nothing

var velocity := Vector3.ZERO
var spin_axis := Vector3.UP
var spin_speed := 6.0
var floor_y := -INF
var _t := 0.0
var _bounced := false
var _scale0 := Vector3.ONE


## A copy of `part` (a MeshInstance3D of a skinned model, riding bone `bone` of `skel`) placed where it is now,
## flung along `fling`. Its materials are copied without their next passes (no Exposed outline riding along).
static func spawn(parent: Node, part: MeshInstance3D, skel: Skeleton3D, bone: int, fling: Vector3,
		floor_at: float) -> FallingPiece:
	if part == null or part.mesh == null or parent == null:
		return null
	var p := FallingPiece.new()
	# the mesh hangs inside the node, offset so the node's origin is the piece's middle: it tumbles in place
	# instead of swinging round the model's origin
	var mid := part.mesh.get_aabb().get_center()
	var inner := MeshInstance3D.new()
	inner.mesh = part.mesh
	inner.position = -mid
	p.add_child(inner)
	for i in part.mesh.get_surface_count():
		var mat := part.get_active_material(i)
		if mat is StandardMaterial3D:
			var own := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			if own.next_pass != null:
				own.next_pass = null
			inner.set_surface_override_material(i, own)
		elif mat != null:
			inner.set_surface_override_material(i, mat)
	parent.add_child(p)
	var xf := part.global_transform
	if skel != null and bone >= 0:
		# the bone's move from its rest: the mesh's vertices sit at rest, the bone carries them
		xf = skel.global_transform * skel.get_bone_global_pose(bone) * skel.get_bone_global_rest(bone).affine_inverse() \
			* skel.global_transform.affine_inverse() * part.global_transform
	p.global_transform = xf * Transform3D(Basis.IDENTITY, mid)
	p.velocity = fling
	p.spin_axis = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized()
	if p.spin_axis.length() < 0.1:
		p.spin_axis = Vector3.RIGHT
	p.spin_speed = randf_range(4.0, 9.0)
	p.floor_y = floor_at
	p._scale0 = p.scale
	return p


func _process(delta: float) -> void:
	_t += delta
	velocity.y -= GRAVITY * delta
	global_position += velocity * delta
	rotate(spin_axis, spin_speed * delta)
	var bottom := global_position.y - 0.12
	if bottom < floor_y and velocity.y < 0.0:
		global_position.y = floor_y + 0.12
		if _bounced:
			velocity = Vector3(velocity.x * 0.4, 0.0, velocity.z * 0.4)
			spin_speed *= 0.5
		else:
			_bounced = true
			velocity = Vector3(velocity.x * 0.55, -velocity.y * 0.3, velocity.z * 0.55)
			spin_speed *= 0.6
	var left := LIFE - _t
	if left < SHRINK:
		scale = _scale0 * maxf(left / SHRINK, 0.001)
	if left <= 0.0:
		visible = false
		# drop the copied materials while the mesh still holds them: freed together with the node, the renderer
		# looked up a material already gone ("material is null")
		for c in get_children():
			var mi := c as MeshInstance3D
			if mi and mi.mesh:
				for i in mi.mesh.get_surface_count():
					mi.set_surface_override_material(i, null)
		queue_free()
