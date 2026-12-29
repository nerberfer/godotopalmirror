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
const BUSY := 0.5                 # while an attack winds up, so its pose still reads
const REEL_RATE := 5.2            # rad/s it rolls round while staggered

static var on := true             # F1: off = as before, to compare

var parts := {}                   # joint -> degrees
var jaw := ""                     # a joint that drops open with the blow...
var jaw_deg := 0.0                # ... this far
var chain := ""                   # bone name prefix of a body without parents
var reel := {}                    # joint -> degrees it rolls round while staggered (a model with no clip for it)
var model: Node3D
var _j: Array[Joint] = []
var _links: Array[int] = []       # the chain's bones, in order
var _at_link := {}                # bone -> its joint, on the chain
var _hold := 0.0
var _going := false
var _reel_k := 0.0
var _t := 0.0


class Joint:
	var bone := -1
	var node: Node3D
	var most := 0.0               # radians
	var open := false             # the jaw: always opens, whatever was hit
	var roll := 0.0
	var turn := Vector3.ZERO      # now (axis x radians, model space)
	var speed := Vector3.ZERO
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
	var s := minf(strength, MOST) * (BUSY if busy else 1.0)
	var near := 0.0001
	var ws: Array[float] = []
	for j in _j:
		var d := (c - _origin(j)).length() * per_m
		ws.append(0.0 if j.open or j.most <= 0.0 else exp(-d * d / (REACH * REACH)))
		near = maxf(near, ws[-1])
	for i in _j.size():
		var j := _j[i]
		var turn := Vector3.ZERO
		if j.open:
			turn = Vector3.RIGHT * deg_to_rad(jaw_deg) * s
		elif j.most > 0.0:
			var r := c - _origin(j)
			r = (r + Vector3.UP * 0.4 * r.length()).normalized()      # a blow straight at the joint still throws it back
			turn = r.cross(f).limit_length(1.0) * j.most * s * lerpf(0.25, 1.0, ws[i] / near)
		j.to = (j.turn * 0.35 + turn).limit_length(j.most * MOST)
		j.speed = Vector3.ZERO
	_hold = HOLD
	_going = true


## Once a frame (EnemyModel). `held`: stopped by the hit. `reeling`: a stagger has it.
func step(delta: float, held: bool, reeling: bool) -> void:
	if not reel.is_empty():
		_reel_k = move_toward(_reel_k, 1.0 if reeling and on else 0.0, delta * 6.0)
		if not held:
			_t += delta
	if not _going:
		return
	_hold -= delta
	var over := held or _hold > 0.0
	var rest := not over
	for j in _j:
		if over:
			j.turn = j.turn.lerp(j.to, 1.0 - exp(-SNAP * delta))
			continue
		var left := minf(delta, 0.1)
		while left > 0.0:
			var dt := minf(left, 1.0 / 120.0)
			left -= dt
			j.speed += (-j.turn * SPRING_K - j.speed * SPRING_C) * dt
			j.turn += j.speed * dt
		if j.turn.length() > 0.002 or j.speed.length() > 0.02:
			rest = false
	if rest:
		_going = false
		for j in _j:
			j.turn = Vector3.ZERO
			j.speed = Vector3.ZERO


func _turn_of(j: Joint) -> Quaternion:
	var v := j.turn
	if _reel_k > 0.0 and j.roll > 0.0:
		var a := _t * REEL_RATE
		v += Vector3(0.45 + 0.6 * cos(a), 0.0, sin(a)) * j.roll * _reel_k * _reel_k
	return Quaternion(v.normalized(), v.length()) if v.length() > 0.0005 else Quaternion.IDENTITY


func _process_modification_with_delta(_delta: float) -> void:
	if not _going and _reel_k <= 0.0:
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
