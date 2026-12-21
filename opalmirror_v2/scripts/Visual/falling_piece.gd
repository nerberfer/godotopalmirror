class_name FallingPiece
extends Node3D
## A piece of a model knocked loose (a Geodeback shell stone, PlateShell): a copy of its mesh that flies off,
## tumbling, falls, bounces once on the floor and shrinks away. `spawn` copies a part of a skinned model where its
## bone holds it now. With `lay` it stays: it settles flat where it lands (the real floor under it, off walls) and
## lies there until `fly_to` calls it back to the shell or `crumble` takes it (the Elder Geodeback's rubble).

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

const LIFT := 0.3                # called back: it trembles loose and rises this long
const FLY := 0.45                # then this long in the air to the shell
const FLY_ARC := 0.9             # m it arcs up on the way
const FALL_MAX := 12.0           # m below its floor it gives up falling (over a ledge) and stays

enum Go { FALL, REST, LIFT, FLY, CRUMBLE }
var stay := false
var going := Go.FALL
var _rest_rot := Quaternion.IDENTITY    # how it lies: its outer face up, tipped a little
var _rest_h := 0.12                     # its middle's height over the floor lying like that
var _settle := 0.0
var _from := Vector3.ZERO
var _target := Callable()               # where it is wanted now (the shell moves and turns)
var _docked := Callable()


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


## Make it stay: it will lie with `outward` (its outer face, in the world as it is now) turned up.
func lay(outward: Vector3) -> void:
	stay = true
	var up := outward.normalized() if outward.length() > 0.01 else Vector3.UP
	var rot := global_basis.get_rotation_quaternion()
	var tip := Quaternion(Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized(), deg_to_rad(randf_range(4.0, 14.0)))
	var flat := Quaternion(up, Vector3.UP) if up.dot(Vector3.UP) > -0.99 else Quaternion(Vector3.RIGHT, PI)
	_rest_rot = (Quaternion(Vector3.UP, randf() * TAU) * tip * flat * rot).normalized()
	# how far its lowest corner hangs under its middle, lying like that
	var b := Basis(_rest_rot).scaled_local(global_basis.get_scale())
	var low := 0.0
	var mi := get_child(0) as MeshInstance3D
	for i in mi.mesh.get_surface_count():
		for v: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			low = minf(low, (b * (v + mi.position)).y)
	_rest_h = maxf(-low - 0.03, 0.03)               # (bedded in a little)


## Its shell's crystal still in it: a few points standing out of the slab, and the dark stone lifted a little so it reads
## on a dark floor (the Elder Geodeback's rubble).
func add_crystals(n: int, tall: float) -> void:
	var mi := get_child(0) as MeshInstance3D
	var box := mi.mesh.get_aabb().size
	tall = minf(tall, maxf(box.x, maxf(box.y, box.z)) * 0.5)
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i) as StandardMaterial3D
		if m and not m.emission_enabled and m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			m.emission_enabled = true
			m.emission_texture = m.albedo_texture
			m.emission = Color.WHITE if m.albedo_texture else m.albedo_color
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY if m.albedo_texture else BaseMaterial3D.EMISSION_OP_ADD
			m.emission_energy_multiplier = 0.35
	var up := _rest_rot.inverse() * Vector3.UP
	# rooted in the slab's upper side (it is an arch: its middle is thin air)
	var top := []
	for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		top.append(v + mi.position)
	top.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.dot(up) > b.dot(up))
	top.resize(maxi(top.size() / 3, 1))
	for i in n:
		var c := MeshInstance3D.new()
		c.mesh = Outline.mesh_with_outline(CrystalPoint.mesh())
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lean := (up + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.6).normalized()
		var h := tall * randf_range(0.6, 1.0)
		var b := Basis(Quaternion(Vector3.UP, lean) if lean.y > -0.99 else Quaternion(Vector3.RIGHT, PI)).scaled_local(Vector3(h * 0.22, h, h * 0.22))
		c.transform = Transform3D(b, top[randi() % top.size()] * 0.85 + lean * h * 0.3)
		add_child(c)


## Called back: it shakes loose, lifts and flies to where `target` (a Callable giving a world point) is by then, and
## calls `docked` as it gets there. `wait` s first (so a heap of them doesn't leave at once).
func fly_to(target: Callable, docked: Callable, wait := 0.0) -> void:
	going = Go.LIFT
	_t = -wait
	_from = global_position
	_target = target
	_docked = docked


func lying() -> bool:
	return stay and (going == Go.FALL or going == Go.REST)


## Shrink away into dust where it lies.
func crumble() -> void:
	if going != Go.CRUMBLE:
		going = Go.CRUMBLE
		_t = -randf() * 0.5


func _stay_step(delta: float) -> void:
	_t += delta
	match going:
		Go.FALL:
			velocity.y -= GRAVITY * delta
			var step := velocity * delta
			var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step + step.normalized() * 0.15, 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and hit.normal.y < 0.5:
				velocity = velocity.bounce(hit.normal) * 0.4            # off a wall
				return
			global_position += step
			var under := floor_y
			q = PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.DOWN * FALL_MAX, 1)
			hit = get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				under = hit.position.y
			elif global_position.y > floor_y - FALL_MAX:
				under = floor_y - FALL_MAX
			if _bounced:
				# after the bounce it turns over onto its back as it comes down
				_settle = minf(_settle + delta * 5.0, 1.0)
				var sc := global_basis.get_scale()
				var r := global_basis.get_rotation_quaternion().slerp(_rest_rot, 1.0 - exp(-12.0 * delta))
				global_basis = Basis(r if _settle < 1.0 else _rest_rot).scaled_local(sc)
			else:
				rotate(spin_axis, spin_speed * delta)
			if global_position.y < under + _rest_h and velocity.y < 0.0:
				global_position.y = under + _rest_h
				if not _bounced and velocity.y < -2.0:
					_bounced = true
					velocity = Vector3(velocity.x * 0.55, -velocity.y * 0.3, velocity.z * 0.55)
				else:
					_bounced = true
					velocity = Vector3(velocity.x * 0.6, 0.0, velocity.z * 0.6)
					if _settle >= 1.0:
						going = Go.REST
						velocity = Vector3.ZERO
		Go.LIFT:
			if _t > 0.0:
				var u := minf(_t / LIFT, 1.0)
				global_position = _from + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.03 + Vector3.UP * 0.35 * u * u
				if u >= 1.0:
					going = Go.FLY
					_t = 0.0
					_from = global_position
		Go.FLY:
			var u := minf(_t / FLY, 1.0)
			var to: Vector3 = _target.call() if _target.is_valid() else _from
			global_position = _from.lerp(to, u * u) + Vector3.UP * FLY_ARC * sin(u * PI)
			rotate(spin_axis, spin_speed * 1.6 * delta)
			if u >= 1.0:
				if _docked.is_valid():
					_docked.call()
				_vanish()
		Go.CRUMBLE:
			if _t > 0.0:
				scale = _scale0 * maxf(1.0 - _t / 0.6, 0.001)
				if _t >= 0.6:
					_vanish()


func _process(delta: float) -> void:
	if stay:
		_stay_step(delta)
		return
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
		_vanish()


func _vanish() -> void:
	visible = false
	# drop the copied materials while the mesh still holds them: freed together with the node, the renderer
	# looked up a material already gone ("material is null")
	for c in get_children():
		var mi := c as MeshInstance3D
		if mi and mi.mesh:
			for i in mi.get_surface_override_material_count():
				mi.set_surface_override_material(i, null)
	queue_free()
