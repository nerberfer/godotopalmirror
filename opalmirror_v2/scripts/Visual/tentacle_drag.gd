extends SkeletonModifier3D
class_name TentacleDrag
## Hanging chains (tentacles) that trail behind the model as it moves and turns, on top of its animation.
##
## Each chain is the bones named "<prefix><i>_<k>" (k = 0 at the root). Every frame the chain's root is tracked in
## the world; its sideways speed pushes a spring, and the spring's lag bends the chain the other way, more toward
## the tip. The springs differ a little per chain so they don't swing in step. EnemyModel adds one when its
## `drag_prefix` is set (the Spore Puffer: "T").

## Bone name prefix of the chains.
@export var prefix := "T"
## Degrees of bend (summed down the chain) per m/s of travel.
@export var gain := 13.0
## Most degrees of bend, summed down the chain.
@export var max_bend := 55.0
## Spring stiffness and damping (per second).
@export var stiffness := 22.0
@export var damping := 5.5
## Share of the bend at each joint, root to tip (padded with the last).
@export var weights: Array[float] = [0.08, 0.14, 0.2, 0.22, 0.2, 0.16]

var _chains: Array = []      # [{bones: [idx...], prev: Vector3, lag: Vector3, vel: Vector3, k: float}]
var _ready_chains := false


func _find_chains() -> void:
	_ready_chains = true
	var sk := get_skeleton()
	if sk == null:
		return
	var by: Dictionary = {}
	for b in sk.get_bone_count():
		var nm := sk.get_bone_name(b)
		if not nm.begins_with(prefix):
			continue
		var parts := nm.substr(prefix.length()).split("_")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		by.get_or_add(int(parts[0]), {})[int(parts[1])] = b
	var keys := by.keys()
	keys.sort()
	for i in keys:
		var d: Dictionary = by[i]
		var ks := d.keys()
		ks.sort()
		var bones: Array = []
		for k in ks:
			bones.append(d[k])
		_chains.append({"bones": bones, "prev": Vector3.INF, "lag": Vector3.ZERO, "vel": Vector3.ZERO,
				"k": 0.85 + 0.3 * fmod(float(i) * 0.618, 1.0)})


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or delta <= 0.0:
		return
	if not _ready_chains:
		_find_chains()
	var inv := sk.global_basis.inverse()
	for c in _chains:
		var bones: Array = c.bones
		if bones.is_empty():
			continue
		var root_w: Vector3 = sk.global_transform * sk.get_bone_global_pose(bones[0]).origin
		var v := Vector3.ZERO
		if c.prev != Vector3.INF:
			v = (root_w - c.prev) / delta
		c.prev = root_w
		if v.length() > 30.0:              # a teleport (spawn, knockback snap): don't fling the tentacles
			v = Vector3.ZERO
		var vl: Vector3 = inv * v
		vl.y = 0.0
		var target: Vector3 = -vl * gain
		if target.length() > max_bend:
			target = target.normalized() * max_bend
		var k: float = stiffness * c.k
		c.vel += ((target - c.lag) * k - c.vel * damping) * delta
		c.lag += c.vel * delta
		var lag: Vector3 = c.lag
		var amt := lag.length()
		if amt < 0.05:
			continue
		var axis_model := Vector3.DOWN.cross(lag / amt)   # turns a hanging chain's tip toward the lag
		for j in bones.size():
			var b: int = bones[j]
			var w: float = weights[min(j, weights.size() - 1)]
			var parent := sk.get_bone_parent(b)
			var pb := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
			var axis := (pb.inverse() * axis_model).normalized()
			var q := Quaternion(axis, deg_to_rad(amt * w))
			sk.set_bone_pose_rotation(b, q * sk.get_bone_pose_rotation(b))
