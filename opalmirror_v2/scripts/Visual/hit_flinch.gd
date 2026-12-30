extends SkeletonModifier3D
## A hit snaps the part it landed on. EnemyModel adds one when its `flinch` is set (joint -> the most degrees a Solid
## hit turns it) and calls `strike` for each blow. The joints nearest the contact take most of it, each turned the way
## the blow pushes that spot about it. The snap is over in two frames, holds through the hit-stop and springs back
## once, on top of whatever clip is playing: the clip, its timing and what an attack hits are untouched.
##
## A joint is a bone, a node of the model (the Scarab's Head, the Wisp's Crown) or a bone of `chain`: a body whose
## bones have no parents (the Burrower's W00..W42), where everything further along turns with it.

const REACH := 0.75               # m from the contact at which a joint takes about a third
const SNAP := 70.0                # per s: how fast it goes over
const HOLD := 0.05                # s it stays over at the least (the hit-stop is usually longer)
const SPRING_K := 190.0           # then back: one small overshoot, no shaking
const SPRING_C := 19.0
const MOST := 1.6                 # times a Solid hit
const LAST_HOLD := 0.1            # the blow that kills: thrown further, held, then let go of slowly into the death clip
const LAST_K := 34.0
const LAST_C := 11.5
const BUSY := 0.5                 # while an attack winds up, so its pose still reads
const REEL_RATE := 5.2            # rad/s it rolls round while staggered
## A `chain` is a worm: a blow buckles it where it lands and the bend runs out along the body, it doesn't tip over whole.
const WAVE := 0.07                # s per m from the contact before a joint feels it
const CHAIN_SNAP := 24.0
const CHAIN_ARM := 0.35           # m from the contact at which a joint gets the full turn
const REEL_LAG := 0.15            # rad each joint trails the one below it in the reel

## The head follows you between attacks, ahead of the body and up as you jump (`look`).
const LOOK_TOP := 5.0             # rad/s at most
const LOOK_MOVE := 0.07           # rad you must be off its aim before it looks again: it glances, it isn't a turret

static var on := true             # F1: off = as before, to compare

var parts := {}                   # joint -> degrees
var jaw := ""                     # a joint that drops open with the blow...
var jaw_deg := 0.0                # ... this far
var chain := ""                   # bone name prefix of a body without parents
var reel := {}                    # joint -> degrees it rolls round while staggered (a model with no clip for it)
var look := {}                    # joint -> its share of the turn toward you
var look_most := Vector2(0.9, 0.5)      # rad to a side, and up or down
var look_rate := 9.0              # per s: how fast it takes up a new aim
var forward := Vector3.BACK
var _look := Vector2.ZERO          # now
var _look_to := Vector2.ZERO
var model: Node3D
var _j: Array[Joint] = []
var _links: Array[int] = []       # the chain's bones, in order
var _at_link := {}                # bone -> its joint, on the chain
var _going := false
var _last := false                # dead: what it is thrown into is the last thing it does
var _reel_k := 0.0
var _droop := Vector3.ZERO         # the axis a chain hangs over
var _t := 0.0


class Joint:
	var bone := -1
	var node: Node3D
	var most := 0.0               # radians
	var open := false             # the jaw: always opens, whatever was hit
	var roll := 0.0
	var sees := 0.0               # its share of the look
	var turn := Vector3.ZERO      # now (axis x radians, model space)
	var speed := Vector3.ZERO
	var wait := 0.0               # s before the blow reaches it
	var hold := 0.0
	var to := Vector3.ZERO
	var base := Quaternion.IDENTITY     # a node: its clip's own turn, and what was last put on it
	var put := Quaternion.IDENTITY


func setup(ap: AnimationPlayer) -> void:
	var sk := get_skeleton()
	if chain != "":
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).begins_with(chain):
				_links.append(i)
	var names := parts.keys()
	for nm in reel:
		if not nm in names:
			names.append(nm)
	for nm in look:
		if not nm in names:
			names.append(nm)
	if jaw != "":
		names.append(jaw)
	var nodes := false
	for nm: String in names:
		var j := Joint.new()
		j.bone = sk.find_bone(nm)
		if j.bone < 0:
			j.node = model.find_child(nm, true, false) as Node3D
			if j.node == null:
				push_warning("HitFlinch: no joint %s" % nm)
				continue
			nodes = true
		elif j.bone in _links:
			_at_link[j.bone] = j
		j.open = nm == jaw
		j.most = deg_to_rad(absf(jaw_deg) if j.open else float(parts.get(nm, 0.0)))
		j.roll = deg_to_rad(float(reel.get(nm, 0.0)))
		j.sees = float(look.get(nm, 0.0))
		_j.append(j)
	if nodes and ap:
		ap.mixer_applied.connect(_turn_nodes)


## Where a joint is, and its parent's frame, in the skeleton's space.
func _origin(j: Joint) -> Vector3:
	var sk := get_skeleton()
	return sk.global_transform.affine_inverse() * j.node.global_position if j.node else sk.get_bone_global_pose(j.bone).origin


## `at`: where the blow landed, `blow`: the way it pushes (both world), `strength`: 1 for a Solid hit.
func strike(at: Vector3, blow: Vector3, strength: float, busy: bool) -> void:
	var sk := get_skeleton()
	if not on or sk == null or blow.length() < 0.01:
		return
	var inv := sk.global_transform.affine_inverse()
	var c := inv * at
	var f := (inv.basis * blow).normalized()
	var per_m := sk.global_basis.get_scale().x
	var s := strength if _last else minf(strength, MOST) * (BUSY if busy else 1.0)
	var near := 0.0001
	var ws: Array[float] = []
	for j in _j:
		var d := (c - _origin(j)).length() * per_m
		ws.append(0.0 if j.open or j.most <= 0.0 else exp(-d * d / (REACH * REACH)))
		near = maxf(near, ws[-1])
	for i in _j.size():
		var j := _j[i]
		var turn := Vector3.ZERO
		j.wait = 0.0
		j.hold = LAST_HOLD if _last else HOLD
		if j.open:
			turn = Vector3.RIGHT * deg_to_rad(jaw_deg) * s
		elif not _links.is_empty() and j.most > 0.0:
			# below the blow it bends away, above it whips the other way: an S that starts at the contact
			var arm := (c - _origin(j)) * per_m
			j.wait = arm.length() * WAVE
			turn = (arm / CHAIN_ARM).limit_length(1.0).cross(f) * j.most * s * ws[i] / near
		elif j.most > 0.0:
			var r := c - _origin(j)
			r = (r + Vector3.UP * 0.4 * r.length()).normalized()      # a blow straight at the joint still throws it back
			turn = r.cross(f).limit_length(1.0) * j.most * s * lerpf(0.25, 1.0, ws[i] / near)
		j.to = (j.turn * 0.35 + turn).limit_length(j.most * (s if _last else MOST))
		j.speed = Vector3.ZERO
	_going = true


## The blow that kills (EnemyModel._felled).
func last(at: Vector3, blow: Vector3, strength: float) -> void:
	_last = on
	strike(at, blow, strength, false)


## Once a frame (EnemyModel). `held`: stopped by the hit. `reeling`: a stagger has it.
func step(delta: float, held: bool, reeling: bool) -> void:
	if not reel.is_empty():
		if _reel_k <= 0.0:
			_t = 0.0
		_reel_k = move_toward(_reel_k, 1.0 if reeling and on else 0.0, delta * (6.0 if _links.is_empty() else 3.5))
		if not held:
			_t += delta
	if not _going:
		return
	var snap := SNAP if _links.is_empty() else CHAIN_SNAP
	var rest := true
	var k := LAST_K if _last else SPRING_K
	var c := LAST_C if _last else SPRING_C
	for j in _j:
		if j.wait > 0.0:
			rest = false
			if not held:
				j.wait -= delta
			continue
		if held or j.hold > 0.0:
			rest = false
			j.hold -= delta
			j.turn = j.turn.lerp(j.to, 1.0 - exp(-snap * delta))
			continue
		var left := minf(delta, 0.1)
		while left > 0.0:
			var dt := minf(left, 1.0 / 120.0)
			left -= dt
			j.speed += (-j.turn * k - j.speed * c) * dt
			j.turn += j.speed * dt
		if j.turn.length() > 0.002 or j.speed.length() > 0.02:
			rest = false
	if rest:
		_going = false
		for j in _j:
			j.turn = Vector3.ZERO
			j.speed = Vector3.ZERO


## Once a frame: the head comes round to `at` (world), or back to its clip if `watching` is off.
func watch(delta: float, at: Vector3, watching: bool) -> void:
	if look.is_empty():
		return
	var to := Vector2.ZERO
	if watching and on:
		var eye := Vector3.ZERO
		for j in _j:
			if j.sees > 0.0:
				eye = _origin(j)
		var d := get_skeleton().global_transform.affine_inverse() * at - eye
		to.x = clampf(angle_difference(atan2(forward.x, forward.z), atan2(d.x, d.z)), -look_most.x, look_most.x)
		to.y = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -look_most.y, look_most.y)
		if to.distance_to(_look_to) < LOOK_MOVE:
			to = _look_to
	_look_to = to
	_look += ((to - _look) * (1.0 - exp(-look_rate * delta))).limit_length(LOOK_TOP * delta)
	if not watching and _look.length() < 0.002:
		_look = Vector2.ZERO


## It is bent out of its clip's pose: whatever aims by where its parts are should wait.
func bent() -> bool:
	return _going or _reel_k > 0.0


func _turn_of(j: Joint) -> Quaternion:
	var v := j.turn
	if j.sees > 0.0:
		v += (Vector3.UP * _look.x + forward.cross(Vector3.UP) * _look.y) * j.sees
	if _reel_k > 0.0 and j.roll > 0.0:
		var a := _t * REEL_RATE
		var k := smoothstep(0.0, 1.0, _reel_k)
		if _links.is_empty():
			v += Vector3(0.45 + 0.6 * cos(a), 0.0, sin(a)) * j.roll * k
		else:
			# it hangs the way its head points, and the sway climbs it from the sand to the head
			var i := _j.find(j)
			a -= REEL_LAG * i
			v += (_droop * (0.3 + 0.2 * cos(a)) + _droop.cross(Vector3.UP) * 0.6 * sin(a)) * j.roll * k
	return Quaternion(v.normalized(), v.length()) if v.length() > 0.0005 else Quaternion.IDENTITY


func _process_modification_with_delta(_delta: float) -> void:
	if not _going and _reel_k <= 0.0 and _look == Vector2.ZERO:
		return
	var sk := get_skeleton()
	for j in _j:
		if j.node or _at_link.has(j.bone):
			continue
		var q := _turn_of(j)
		if q == Quaternion.IDENTITY:
			continue
		var up := sk.get_bone_parent(j.bone)
		var pb := sk.get_bone_global_pose(up).basis.orthonormalized().get_rotation_quaternion() if up >= 0 else Quaternion.IDENTITY
		sk.set_bone_pose_rotation(j.bone, (pb.inverse() * q * pb * sk.get_bone_pose_rotation(j.bone)).normalized())
	if _links.is_empty():
		return
	if _reel_k <= 0.0 or _droop == Vector3.ZERO:
		var lean := sk.get_bone_pose_position(_links[-1]) - sk.get_bone_pose_position(_links[-4])
		lean.y = 0.0
		_droop = Vector3.UP.cross(lean.normalized()) if lean.length() > 0.02 else Vector3.RIGHT
	var carry := Transform3D.IDENTITY           # what the joints so far do to the rest of the body
	for b in _links:
		var here := carry * sk.get_bone_pose_position(b)
		if _at_link.has(b):
			var r := Basis(_turn_of(_at_link[b]))
			carry = Transform3D(r, here - r * here) * carry
		if carry == Transform3D.IDENTITY:
			continue
		sk.set_bone_pose_position(b, here)
		sk.set_bone_pose_rotation(b, (carry.basis.get_rotation_quaternion() * sk.get_bone_pose_rotation(b)).normalized())


## Nodes get their turn once the clip has put them in place (a node the clip leaves alone keeps its own base).
func _turn_nodes() -> void:
	var sk := get_skeleton()
	for j in _j:
		if j.node == null:
			continue
		var now := j.node.quaternion
		if not now.is_equal_approx(j.put) or j.put == Quaternion.IDENTITY:
			j.base = now
		var q := _turn_of(j)
		if q != Quaternion.IDENTITY:
			var pb := (sk.global_basis.inverse() * (j.node.get_parent() as Node3D).global_basis).orthonormalized().get_rotation_quaternion()
			q = pb.inverse() * q * pb
		j.put = (q * j.base).normalized()
		if j.put != now:
			j.node.quaternion = j.put
