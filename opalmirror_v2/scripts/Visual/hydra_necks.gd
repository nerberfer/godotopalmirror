extends SkeletonModifier3D
class_name HydraNecks
## Poses the Thorn Hydra's three necks (bones "N<h>_0".."N<h>_13", hydra_rig.py), its jaws, its petals and its heart, on
## top of the model's clips. The fight (HydraBoss, AbHydra) only says where each head is and which way it looks, in the
## world, so a hit's recoil or the bulb turning never moves a head off the spot it bites; the neck finds its own way
## there: out of the mound upward, round, and into the back of the head, stretching as far as it has to. The middle of a
## neck trails behind its head, which is what gives a sweep its whip.
## When it dies the necks fall on their own and are drawn back in toward the mound (the enemy node is gone by then).

const NECKS := 3
const N := 14
const SEG := 0.5
const SAMPLES := 26
const REACH := 14.0
const CLEAR := 1.15              # m a neck's line keeps from your eyes: one lying across the camera blacked out the whole view

## Where each head's hinge is and where its mouth points, world.
var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var aim: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD]
var jaw: Array[float] = [0.0, 0.0, 0.0]           # 0 shut .. 1 gaping
var roll: Array[float] = [0.0, 0.0, 0.0]          # the head's tilt about its own line, radians
var head: Array[float] = [1.0, 1.0, 1.0]          # the head's size: 0 cut off, growing back to 1
var low: Array[float] = [0.0, 0.0, 0.0]           # 1: the neck runs out flat along the floor (a low sweep)
var taut: Array[float] = [0.0, 0.0, 0.0]          # 1: pulled tight over a crest near the mound (the vine to ride)
var petals := 0.0                                 # 0 shut .. 1 wide open
var heart := 1.0                                  # the heart's size (it beats)
var floor_y := 0.0
var dying := false

var _bone: Array = []                             # [h][k]
var _up_b: Array[int] = []
var _lo_b: Array[int] = []
var _cap_b: Array[int] = []
var _petal_b: Array = []
var _heart_b := -1
var _pts: Array = []                              # [h]: the neck's points as drawn, world
var _fall: Array[float] = [0.0, 0.0, 0.0]
var _t := 0.0


func _ready() -> void:
	active = true


func _find(sk: Skeleton3D) -> void:
	for h in NECKS:
		var chain: Array[int] = []
		for k in N:
			chain.append(sk.find_bone("N%d_%d" % [h, k]))
		_bone.append(chain)
		_up_b.append(sk.find_bone("N%dU" % h))
		_lo_b.append(sk.find_bone("N%dL" % h))
		_cap_b.append(sk.find_bone("C%d" % h))
		_pts.append(PackedVector3Array())
	for i in 5:
		_petal_b.append([sk.find_bone("P%d_0" % i), sk.find_bone("P%d_1" % i)])
	_heart_b = sk.find_bone("Heart")


## A neck's points in the world, root to head (empty until it has been drawn once).
func points(h: int) -> PackedVector3Array:
	return _pts[h] if h < _pts.size() else PackedVector3Array()


## Where it is rooted in the mound, world.
func root_of(h: int) -> Vector3:
	var sk := get_skeleton()
	if sk == null or _bone.is_empty():
		return Vector3.ZERO
	return sk.global_transform * sk.get_bone_global_pose(_bone[h][0]).origin


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bone.is_empty():
		_find(sk)
	_t += delta
	if dying:
		_die(delta)
	for h in NECKS:
		_pose(sk, h, delta)
	_pose_petals(sk)


## The curve a neck takes: an S out of the mound and into the back of the head, evenly spaced.
func _curve(h: int, root: Vector3) -> PackedVector3Array:
	var to := at[h]
	var span := to - root
	var flat := Vector3(span.x, 0.0, span.z)
	var d := span.length()
	var out := flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
	var fwd := aim[h].normalized()
	# leaves the mound upward (flat along the floor for a low sweep), comes into the head from behind
	var rise := lerpf(1.0, 0.25, low[h])
	var t0 := (Vector3.UP * rise + out * lerpf(0.1, 0.9, low[h])).normalized() * (1.8 + 0.75 * d)
	var t1 := fwd * (1.4 + 0.6 * d)
	var raw := PackedVector3Array()
	var top := maxf(root.y, floor_y) + 3.5
	for i in SAMPLES + 1:
		var u := float(i) / SAMPLES
		var u2 := u * u
		var u3 := u2 * u
		var p := root * (2.0 * u3 - 3.0 * u2 + 1.0) + t0 * (u3 - 2.0 * u2 + u) + to * (3.0 * u2 - 2.0 * u3) + t1 * (u3 - u2)
		if taut[h] > 0.0:
			# up over a crest near the mound, then straight down to the jaws in the floor
			var crest := Vector3(root.x, top, root.z) + out * 2.2
			var a := root.lerp(crest, minf(u / 0.32, 1.0))
			var b := crest.lerp(to, clampf((u - 0.32) / 0.68, 0.0, 1.0))
			var k := smoothstep(0.2, 0.44, u)
			p = p.lerp(a.lerp(b, k), taut[h])
		p.y = maxf(p.y, floor_y + 0.12)
		raw.append(p)
	var total := 0.0
	for i in SAMPLES:
		total += raw[i].distance_to(raw[i + 1])
	var out_p := PackedVector3Array()
	var step := total / (N - 1)
	var i := 0
	var gone := 0.0
	for k in N:
		var want := step * k
		while i < SAMPLES - 1 and gone + raw[i].distance_to(raw[i + 1]) < want:
			gone += raw[i].distance_to(raw[i + 1])
			i += 1
		var l := maxf(raw[i].distance_to(raw[i + 1]), 0.0001)
		out_p.append(raw[i].lerp(raw[i + 1], clampf((want - gone) / l, 0.0, 1.0)))
	return out_p


func _pose(sk: Skeleton3D, h: int, delta: float) -> void:
	var bones: Array[int] = _bone[h]
	var root := sk.global_transform * sk.get_bone_global_pose(bones[0]).origin
	var want := _curve(h, root)
	var pts: PackedVector3Array = _pts[h]
	if pts.size() != N:
		pts = want
	else:
		for k in N:
			var u := float(k) / (N - 1)
			var rate := lerpf(60.0, 19.0, sin(PI * u))              # the middle trails
			pts[k] = want[k] if k == 0 or k == N - 1 else pts[k].lerp(want[k], 1.0 - exp(-rate * delta))
	_keep_clear(pts)
	_pts[h] = pts
	var inv := sk.global_transform.affine_inverse()
	var loc := PackedVector3Array()
	for p in pts:
		loc.append(inv * p)
	# the frames, carried back down from the head so the neck never twists
	var fwd := (inv.basis * aim[h]).normalized()
	var up := (inv.basis * Vector3.UP).normalized()
	up = (up - fwd * up.dot(fwd))
	up = up.normalized() if up.length() > 0.05 else Vector3.FORWARD
	up = up.rotated(fwd, roll[h])
	var frames: Array[Basis] = []
	frames.resize(N)
	frames[N - 1] = Basis(up.cross(fwd), up, fwd)
	for k in range(N - 2, -1, -1):
		var f := loc[k + 1] - loc[k]
		var l := maxf(f.length(), 0.001)
		f /= l
		up = up - f * up.dot(f)
		up = up.normalized() if up.length() > 0.01 else frames[k + 1].y
		frames[k] = Basis(up.cross(f), up, f * (l / SEG))
	for k in N:
		sk.set_bone_global_pose(bones[k], Transform3D(frames[k], loc[k]))
	var s := maxf(head[h], 0.001)
	var gape := jaw[h]
	sk.set_bone_pose_scale(_up_b[h], Vector3.ONE * s)
	sk.set_bone_pose_scale(_lo_b[h], Vector3.ONE * s)
	sk.set_bone_pose_rotation(_up_b[h], Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(8.0, -34.0, gape))))
	sk.set_bone_pose_rotation(_lo_b[h], Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(-8.0, 34.0, gape))))
	sk.set_bone_pose_scale(_cap_b[h], Vector3.ONE * clampf(1.2 - 1.6 * head[h], 0.001, 1.0))


## Bends a neck round the camera.
func _keep_clear(pts: PackedVector3Array) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	for i in 4:
		for k in N - 1:
			var on := Geometry3D.get_closest_point_to_segment(eye, pts[k], pts[k + 1])
			var off := on - eye
			var d := off.length()
			if d >= CLEAR:
				continue
			var push := (off / d if d > 0.01 else Vector3.UP) * (CLEAR - d)
			var w := clampf(pts[k].distance_to(on) / maxf(pts[k].distance_to(pts[k + 1]), 0.001), 0.0, 1.0)
			var most := maxf(w, 1.0 - w)
			if k > 0:
				pts[k] += push * (1.0 - w) / most
			if k + 1 < N - 1:
				pts[k + 1] += push * w / most
	for k in range(1, N - 1):
		pts[k].y = maxf(pts[k].y, floor_y + 0.12)


func _pose_petals(sk: Skeleton3D) -> void:
	for i in _petal_b.size():
		var a := i * TAU / 5.0
		var axis := Vector3.UP.cross(Vector3(sin(a), 0.0, cos(a)))
		var u := clampf(petals * 1.25 - 0.05 * ((i * 2) % 5), 0.0, 1.0)        # not all at once
		var br := 0.012 * sin(_t * 2.6 + i * 1.3)
		sk.set_bone_pose_rotation(_petal_b[i][0], Quaternion(axis, 1.12 * u + br))
		sk.set_bone_pose_rotation(_petal_b[i][1], Quaternion(axis, 0.75 * u * u - br))
	if _heart_b >= 0:
		sk.set_bone_pose_scale(_heart_b, Vector3.ONE * heart)


## The necks go slack: a last jerk, then they drop, and are hauled back in over the floor.
func die() -> void:
	if dying:
		return
	dying = true
	_t = 0.0
	for h in NECKS:
		_fall[h] = 1.5 + 0.8 * h
		taut[h] = 0.0


func _die(delta: float) -> void:
	for h in NECKS:
		var root := root_of(h)
		var t := _t - 0.12 * h
		if t < 0.35:
			aim[h] = aim[h].slerp(Vector3.UP, minf(delta * 5.0, 1.0)).normalized()
			at[h] += Vector3(sin(_t * 47.0 + h), cos(_t * 39.0), sin(_t * 41.0 + 2.0 * h)) * delta * 2.0
			jaw[h] = move_toward(jaw[h], 1.0, delta * 6.0)
			continue
		_fall[h] -= 12.0 * delta
		var y := at[h].y + _fall[h] * delta
		var ground := floor_y + 0.28
		if y < ground:
			if _fall[h] < -3.0:
				_fall[h] *= -0.22                                          # it bounces once, heavily
			else:
				_fall[h] = 0.0
			y = ground
		at[h].y = y
		var out := at[h] - root
		out.y = 0.0
		var dir := out.normalized() if out.length() > 0.05 else Vector3.BACK
		aim[h] = aim[h].slerp((dir + Vector3.DOWN * 0.15).normalized(), minf(delta * 4.0, 1.0)).normalized()
		jaw[h] = move_toward(jaw[h], 0.35, delta * 1.5)
		low[h] = move_toward(low[h], 1.0, delta * 1.6)
		roll[h] = move_toward(roll[h], 0.5 - 0.5 * h, delta)
		if t > 1.5:                                                    # dragged in
			var d := maxf(out.length() - delta * 6.5 * smoothstep(1.5, 2.2, t), 1.5)
			at[h] = Vector3(root.x, at[h].y, root.z) + dir * minf(d, out.length())
