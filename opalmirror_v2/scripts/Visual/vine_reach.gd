extends SkeletonModifier3D
class_name VineReach
## Stretches one whip vine of the Vine Lasher (bones "<prefix>0".."<prefix>9", the last one carrying the lesser
## trap) from its root out to `target` (world), on top of the animation: the Latch's lunge (AbVineLatch). The vine
## runs nearly straight with a little arch, every segment but the head stretched along its length, so it reaches
## much further than it is long. Blend it in and out with `influence` (SkeletonModifier3D's own).

## Bone name prefix of the chain, e.g. "W0_".
@export var prefix := "W0_"
## World point the head's hinge reaches for.
var target := Vector3.ZERO
## Metres the middle of the vine arches up (at 6 m or more; less when shorter).
var arch := 0.35

var _bones: Array[int] = []
var _rest: Array[Basis] = []     # each bone's global rest basis
var _bind := Vector3.FORWARD     # the chain's bind direction, skeleton space
var _seg := 0.5


func _ready() -> void:
	active = true
	influence = 0.0


func _find() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var k := 0
	while true:
		var b := sk.find_bone("%s%d" % [prefix, k])
		if b < 0:
			break
		_bones.append(b)
		_rest.append(sk.get_bone_global_rest(b).basis)
		k += 1
	if _bones.size() >= 2:
		var a := sk.get_bone_global_rest(_bones[0]).origin
		var b := sk.get_bone_global_rest(_bones[1]).origin
		_seg = maxf(a.distance_to(b), 0.01)
		_bind = (b - a) / _seg


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or influence <= 0.001:
		return
	if _bones.is_empty():
		_find()
	var n := _bones.size()
	if n < 2:
		return
	var root := sk.get_bone_global_pose(_bones[0]).origin
	var to := sk.global_transform.affine_inverse() * target
	var span := to - root
	var dist := maxf(span.length(), 0.3)
	var dir := span / dist
	var up := Vector3.UP - dir * dir.dot(Vector3.UP)
	up = up.normalized() if up.length() > 0.05 else Vector3.BACK
	var pts: Array[Vector3] = []
	for k in n:
		var f := float(k) / float(n - 1)
		pts.append(root + span * f + up * arch * sin(PI * f) * minf(dist / 6.0, 1.0))
	for k in n:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1] if k < n - 1 else pts[k] + (pts[k] - pts[k - 1])
		var fwd := (b - a).normalized()
		var turn := Basis(Quaternion(_bind, fwd))
		var stretch := Basis.IDENTITY
		if k < n - 1:
			# scale along the bind direction only, before turning: the segment lengthens without thickening
			var s := (b - a).length() / _seg - 1.0
			stretch = Basis(Vector3.RIGHT + _bind * s * _bind.x, Vector3.UP + _bind * s * _bind.y,
					Vector3.BACK + _bind * s * _bind.z)
		sk.set_bone_global_pose(_bones[k], Transform3D(turn * stretch * _rest[k], a))
