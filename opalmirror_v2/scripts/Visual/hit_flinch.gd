extends SkeletonModifier3D
## A hit snaps the part it landed on. EnemyModel adds one when its `flinch` is set (bone name -> the most degrees a
## Solid hit turns it) and calls `strike` for each blow. The bones nearest the contact take most of it, each turned the
## way the blow pushes that spot about its joint. The snap is over in two frames, holds through the hit-stop and springs
## back once, on top of whatever clip is playing: the clip, its timing and what an attack hits are untouched.

const REACH := 0.75               # m from the contact at which a bone takes about a third
const SNAP := 70.0                # per s: how fast it goes over
const HOLD := 0.05                # s it stays over at the least (the hit-stop is usually longer)
const SPRING_K := 190.0           # then back: one small overshoot, no shaking
const SPRING_C := 19.0
const MOST := 1.6                 # times a Solid hit
const BUSY := 0.5                 # while an attack winds up, so its pose still reads

static var on := true             # F1: off = as before, to compare

var parts := {}                   # bone name -> degrees
var jaw := ""                     # a bone that drops open with the blow...
var jaw_deg := 0.0                # ... this far
var held := false                 # stopped by the hit (EnemyModel, each frame)
var _b: Array = []                # [bone, degrees, turn now, its speed, turn it goes to] (turns: axis x radians, model space)
var _hold := 0.0
var _going := false


func _find() -> void:
	var sk := get_skeleton()
	for nm in parts:
		var i := sk.find_bone(nm)
		if i >= 0:
			_b.append([i, float(parts[nm]), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
	if jaw != "" and sk.find_bone(jaw) >= 0:
		_b.append([sk.find_bone(jaw), 0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])


## `at`: where the blow landed, `blow`: the way it pushes (both world), `strength`: 1 for a Solid hit.
func strike(at: Vector3, blow: Vector3, strength: float, busy: bool) -> void:
	var sk := get_skeleton()
	if not on or sk == null or blow.length() < 0.01:
		return
	if _b.is_empty():
		_find()
	var inv := sk.global_transform.affine_inverse()
	var c := inv * at
	var f := (inv.basis * blow).normalized()
	var per_m := sk.global_basis.get_scale().x
	var s := minf(strength, MOST) * (BUSY if busy else 1.0)
	var near := 0.0
	var ws: Array[float] = []
	for p in _b:
		var d := (c - sk.get_bone_global_pose(p[0]).origin).length() * per_m
		ws.append(exp(-d * d / (REACH * REACH)))
		near = maxf(near, ws[-1])
	for i in _b.size():
		var p: Array = _b[i]
		var turn: Vector3
		if p[1] <= 0.0:                                    # the jaw: always open, whatever was hit
			turn = Vector3.RIGHT * deg_to_rad(jaw_deg) * s
		else:
			var r: Vector3 = (c - sk.get_bone_global_pose(p[0]).origin)
			r = (r + Vector3.UP * 0.4 * r.length()).normalized()      # a blow straight at the joint still throws it back
			var axis := r.cross(f)
			turn = axis.limit_length(1.0) * deg_to_rad(p[1]) * s * lerpf(0.25, 1.0, ws[i] / maxf(near, 0.0001))
		p[4] = ((p[2] as Vector3) * 0.35 + turn).limit_length(deg_to_rad(maxf(p[1], jaw_deg)) * MOST)
		p[3] = Vector3.ZERO
	_hold = HOLD
	_going = true


func _process_modification_with_delta(delta: float) -> void:
	if not _going or delta <= 0.0:
		return
	var sk := get_skeleton()
	_hold -= delta
	var over := held or _hold > 0.0
	var rest := true
	for p in _b:
		if over:
			p[2] = (p[2] as Vector3).lerp(p[4], 1.0 - exp(-SNAP * delta))
		else:
			var left := minf(delta, 0.1)
			while left > 0.0:
				var dt := minf(left, 1.0 / 120.0)
				left -= dt
				p[3] += (-(p[2] as Vector3) * SPRING_K - (p[3] as Vector3) * SPRING_C) * dt
				p[2] += (p[3] as Vector3) * dt
		var v: Vector3 = p[2]
		if v.length() > 0.002 or (p[3] as Vector3).length() > 0.02:
			rest = false
		if v.length() < 0.0005:
			continue
		var b: int = p[0]
		var up := sk.get_bone_parent(b)
		var pb := sk.get_bone_global_pose(up).basis.orthonormalized() if up >= 0 else Basis.IDENTITY
		sk.set_bone_pose_rotation(b, Quaternion((pb.inverse() * v).normalized(), v.length()) * sk.get_bone_pose_rotation(b))
	if rest and not over:
		_going = false
