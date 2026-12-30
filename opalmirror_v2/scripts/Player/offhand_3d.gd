extends Node3D
class_name Offhand3D
## The 3D hands and off-hand gear, drawn in Weapon3D's own lit world so they share its light and lens.
##   - the right hand: the class's glove closed round the weapon's grip (a child of Weapon3D.pivot, so it
##     follows every swing)
##   - the Guardian's shield: face + rim + emblem models stacked for the equipped parts, the left gauntlet on
##     its grip; posed by the viewmodel between carry, block and bash
##   - the Grappler's launcher arm (left), its hook hidden while it's out
##   - the Arcanist's staff in the left hand (the Scholar glove), the equipped staff gem set under its head and a
##     glow at its head in the selected spell's colour that flares on a cast
## Models: tools/models/hands_rig.py (assets/models/hands), tools/models/shield_rig.py (assets/models/shield),
## tools/models/arcanist_rig.py (the Arcanist's hands and assets/models/staff).

const HANDS := "res://assets/models/hands/hand_%s_%s.glb"
const SHIELD := "res://assets/models/shield/shield_%s_%s.glb"
const STAFF := "res://assets/models/staff/staff_%s.glb"
const HAND_Y := {"sickle": 0.2}               # where the hand sits along the haft (pivot units), per head
## How much bigger the hands are drawn than modelled, so every hand is the size of the Grappler's launcher fist on
## screen whatever it holds. The sickle is held larger than the other weapons (Viewmodel.HEAD_REST), its hand with it.
const HAND_SIZE := 1.35
const HAND_SIZE_HEAD := {"sickle": 1.05}
const HAND_SIZE_SHIELD := 1.17
const HAND_SIZE_STAFF := 1.27
const ARM_R := Vector3(-0.18, -0.42, -1.0)     # the right forearm's direction in its model (hands_rig ARM_D, mirrored)
const HAND_YAW := -35.0                       # the right fist turned on the grip, knuckles toward the blade
const ARM_N := Vector3(0.072, -0.782, -0.619)   # the forearm on a straight wrist, in the right fist's terms
## A true hammer grip, per head: the fist turned on the haft so its knuckles face the way the edge cuts (the
## blade in line with the forearm). The pick's head is turned on the haft (Weapon3D.HEAD_TURN), so the same yaw
## puts its fist where the others' is. Heads not listed keep the older turn on the haft (HAND_YAW).
const GRIP_YAW := {"pick": 55.0, "hatchet": 55.0, "maul": 55.0, "sickle": 55.0, "spear": 90.0}
# shield poses: Euler degrees (relative to the world, which Weapon3D's camera looks down -Z in), depth
const CARRY_ROT := Vector3(0, 210, 20)
const BLOCK_ROT := Vector3(-6, 188, 4)
const BASH_ROT := Vector3(-16, 196, -10)
const CARRY_DEPTH := 1.3
const BLOCK_DEPTH := 1.2
const BASH_PUSH := 0.3
# the left gauntlet on the shield's grip bar (shield_rig GRIP_Y / GRIP_Z): back of the hand to you
const GRIP := Vector3(0, 0.049, -0.004)
const GRIP_BASIS := Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0))
const GRIP_ROLL := -35.0
# the grappler's launcher arm: palm down, hook forward, tipped so the forearm comes up from below
const ARM_BASIS := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
const ARM_ROT := Vector3(38, -8, -12)
const ARM_DEPTH := 1.1
# the grab: while the hook is out the left hand rolls thumb-up about the forearm and closes on the rope like a
# hilt, the rope leaving past the thumb toward the target (Drayton, Dec 18 2026; palm-up, 70, looked unnatural)
const ARM_AXIS := Vector3(0.18, -0.42, -1.0)    # the forearm in the launcher model (hands_rig ARM_D)
const ARM_WRIST := Vector3(0.03, -0.006, -0.04) # ... through the wrist
const SUPINATE := 35.0                          # how far it rolls (deg)
const GRAB_IN := 6.0                            # the turn and grab take ~1/6 s
const GRAB_OUT := 3.5                           # letting go is slower
# the fingers curl and open through the glove's "grip" animation (bones at every knuckle; Drayton, Dec 18 2026:
# the hand used to swap from an open mesh to a fist in one frame)
const CURL_IN := 6.5                            # closing on the rope takes ~0.15 s, eased
const CURL_OUT := 4.0                           # opening is a little slower
# at ease: while the grapple isn't in use the arm sits lower and loose, a closed fist turned toward thumb-up, instead of held up and aimed
const RELAX_ROT := Vector3(0, -12, 0)            # added to ARM_ROT when fully relaxed (deg): turned a little toward the middle
const RELAX_TWIST := 30.0                        # at ease the fist rolls this far toward thumb-up about the forearm (deg)
const SWAY_ROLL := 0.5                          # deg of roll per px of walk bob (the arm rocks with the step)
const SWAY_PITCH := 0.6
# the Arcanist's staff, held upright in the left hand (camera space: X right, Y up, Z toward you): it leans in toward
# the middle and away, the back of the hand toward the left, the forearm running back down to the bottom-left corner
const STAFF_BASIS := Basis(Vector3(-0.938, 0.257, 0.232), Vector3(0.188, 0.941, -0.282), Vector3(-0.291, -0.221, -0.931))
const STAFF_DEPTH := 1.4
const STAFF_CAST := Vector3(-18.0, 0.0, -10.0)   # a cast pushes the head forward and in (deg about X, Y, Z)
const STAFF_PUSH := 0.25                         # ... and the staff out into the scene (m)

# the hand on a ledge (pose_climb)
const CLIMB := "res://assets/models/hands/hand_%s_climb.glb"
const CLIMB_DEPTH := Vector2(1.15, 1.7)          # m into the viewmodel's world, near .. far
const CLIMB_TURN := -8.0                         # deg the fingers point in toward the middle

const Looks := preload("res://scripts/Player/weapon_looks.gd")
const STAFF_WEARS := 0.34          # m from the staff's tip that its statuses reach (WeaponLooks)
const HOOK_WEARS := 0.17           # ... and from the hook, over the launcher

var w3d: Weapon3D
var looks: Looks                   # what the off-hand's own gem and scrolls apply, worn on it
var _climb: Node3D
var _climb_cls := ""
var _climb_fore: Node3D
var _cls := ""
var _hand_r: Node3D
var _hand_y := 0.0
var _hand_k := HAND_SIZE
var _forearm: Node3D               # the right forearm, bent at the wrist toward ELBOW (a two-bone skeleton)
var _forearm_rest := Transform3D.IDENTITY
var _fore_skel: Skeleton3D         # bones: the elbow end, the middle, the wrist end (the mesh blended along them)
var _swivel := []                  # where the elbow swung to round the shoulder-wrist line last frame (ArmRig.solve)
static var _skinned := {}          # path -> the forearm mesh with its twist weights (built once)
var _shield_root: Node3D           # posed each frame
var _shield_parts: Node3D          # the stacked part models (rebuilt on equip)
var _shield_mats: Array[StandardMaterial3D] = []
var _arm_root: Node3D
var _hook: Node3D                  # the docked hook shown: the equipped hook's model
var _hooks := {}                   # hook type -> its docked model (Hook_<type> in the launcher model)
var _eye: Node3D                   # RopeEye: where the world rope starts while the hand is open (the hook's eye)
var _hook_eye: Node3D              # HookEye: the docked hook's cable eye
var _arm: Node3D                   # the launcher model (turned by the grab)
var _grip_anim: AnimationPlayer    # the glove's "grip" animation: 0 open .. 1 a fist
var _eye_grip: Node3D              # RopeEyeGrip: inside the top of the fist, where the world rope comes out
var grab := 0.0                    # 0 .. 1 turned thumb-up while the hook is out
var curl := 0.0                    # 0 open .. 1 closed (on the rope, or a loose fist at ease)
var has_shield := false
var has_arm := false
var has_staff := false
var staff_charge := 0.0            # 0..1: the next spell is free or doubled (SkillLooks)
var _staff_root: Node3D
var _staff_model: Node3D
var _staff_glow: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _head_mats: Array = []                        # the staff head's glowing parts, recoloured to the selected spell
var _head_c := Color(-1, 0, 0)


func _ready() -> void:
	_shield_root = Node3D.new()
	add_child(_shield_root)
	_arm_root = Node3D.new()
	add_child(_arm_root)
	_staff_root = Node3D.new()
	add_child(_staff_root)


## Swap in the class's hands (does nothing if the class hasn't changed).
func set_class(cls: String) -> void:
	if cls == _cls:
		return
	_cls = cls
	if _hand_r:
		_hand_r.queue_free()
	_hand_r = _load(HANDS % [cls, "r"], true)
	_forearm = null
	_fore_skel = null
	if _hand_r:
		add_child(_hand_r)
		_forearm = _hand_r.find_child("Forearm", true, false) as Node3D
		if _forearm:
			_forearm_rest = _forearm.transform
			_forearm = _twist_forearm(_forearm as MeshInstance3D, HANDS % [cls, "r"])
	_build_left()
	build_staff(Game.equipped)


## The right hand on the grip for this head (call after Weapon3D.assemble).
func fit_hand(head_type: String) -> void:
	if not _hand_r:
		return
	_hand_y = float(HAND_Y.get(head_type, 0.0))
	_hand_k = float(HAND_SIZE_HEAD.get(head_type, HAND_SIZE))
	_yaw = float(GRIP_YAW.get(head_type, HAND_YAW))
	_swivel.clear()


## The right arm is a jointed rig (ArmRig): every frame it is posed from joint angles, an authored swing's own or
## the ones that hold the weapon where its pose puts it, so it only ever moves the way an arm can.
var flex := 0.0          # this frame's wrist bend and forearm roll, deg (read by tests)
var dev := 0.0
var twist := 0.0
var track_w := 0.0       # 1 while the arm is posed (read by tests)
var track_bend := 0.0    # how far the wrist bends, deg (read by tests)
var _yaw := HAND_YAW
var _n0 := Basis(Quaternion(ARM_R.normalized(), ARM_N.normalized()))   # the forearm model -> on a straight wrist


## The arm for the weapon as it is posed now (its pivot: the 2D-driven pose, walk bob and all): the joints that
## hold it, found each frame (ArmRig.solve), and the weapon left in the fist where the arm can really put it.
func pose_hand(_at_rest: bool) -> void:
	if not _hand_r or not w3d.cam:
		return
	pose_rig(pose_q())


## The joints that hold the weapon where it is posed now (camera space).
func pose_q() -> Array:
	var P := w3d.pivot.transform
	var yawb := Basis(Vector3.UP, deg_to_rad(_yaw - w3d.head_turn))
	return ArmRig.solve(P * Vector3(0, _hand_y, 0), P.basis.orthonormalized() * yawb, _swivel)


## The arm posed from its joints (ArmRig: an authored swing, or a blend through the joints between swings and
## rest), and the weapon in its fist. Used instead of pose_hand while it drives the arm.
func pose_rig(q: Array, size_k: float = 1.0) -> void:
	if not w3d or not w3d.cam:
		return
	var pz := ArmRig.pose(q)
	var s := w3d.pivot.basis.get_scale().x * size_k    # size_k: undoes the 2D pose's swell under an authored swing
	var yawb := weapon_turn(q)
	var H: Basis = pz.hand
	var Pb := (H * yawb.inverse()).scaled(Vector3.ONE * s)
	w3d.pivot.transform = Transform3D(Pb, (pz.grip as Vector3) - Pb * Vector3(0, _hand_y, 0))
	ArmRig.keep_swivel(q, _swivel)
	track_w = 1.0
	track_bend = Vector2(float(q[5]), float(q[6])).length()
	flex = float(q[5])
	dev = float(q[6])
	twist = float(q[4])
	if not _hand_r:
		return
	var par := w3d.pivot.get_parent() as Node3D
	var M := par.global_transform if par else Transform3D.IDENTITY
	var Mb := M.basis.orthonormalized()
	var hs := s * _hand_k
	_hand_r.global_transform = Transform3D((Mb * H).scaled(Vector3.ONE * hs), M * (pz.grip as Vector3))
	if _forearm:
		# the forearm model as it sits on a straight wrist, carried by the forearm's two ends: the wrist end
		# rolled with the hand (twist), the elbow end not (fore); laid along the rig's forearm
		var B0 := ArmRig.FIX * _n0 * _forearm_rest.basis
		var Bt := Mb * (pz.twist as Basis) * B0
		var Be := Mb * (pz.fore as Basis) * B0
		var d := (Mb * ((pz.elbow as Vector3) - (pz.wrist as Vector3))).normalized()
		var lay := Basis(Quaternion((Bt * ARM_R).normalized(), d))
		Bt = lay * Bt
		Be = lay * Be
		var wrist := M * ((pz.grip as Vector3) + H * (_forearm_rest.origin * hs))
		_forearm.global_transform = Transform3D(Bt.scaled(Vector3.ONE * hs), wrist)
		if _fore_skel:
			_twist(Bt, Be)


## How the fist is turned on the haft with these joints.
func weapon_turn(q: Array) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(_yaw - w3d.head_turn + ArmRig.turn(q)))


## A real forearm turns the hand by twisting along its length: the elbow end hardly rolls and the wrist end takes
## the whole turn. The forearm mesh is weighted from an elbow bone to a wrist bone along its length; the wrist bone
## goes with the hand, and the elbow bone only swings from the resting forearm (none of the hand's roll).
func _twist_forearm(mi: MeshInstance3D, path: String) -> Node3D:
	if mi == null or mi.mesh == null:
		return mi
	var a := ARM_R.normalized()
	if not _skinned.has(path):
		var src := mi.mesh
		var length := 0.0
		for i in src.get_surface_count():
			for v: Vector3 in src.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				length = maxf(length, v.dot(a))
		var m := ArrayMesh.new()
		for i in src.get_surface_count():
			var arr := src.surface_get_arrays(i)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones := PackedInt32Array()
			var weights := PackedFloat32Array()
			bones.resize(verts.size() * 4)
			weights.resize(verts.size() * 4)
			for j in verts.size():
				var k := clampf(verts[j].dot(a) / maxf(length, 0.001), 0.0, 1.0)   # 0 at the wrist, 1 at the elbow
				# how much of the hand's roll this ring takes, spread over three bones (elbow, middle at half the
				# roll, wrist) so the arm doesn't pinch where it twists
				var f := pow(1.0 - k, 1.5) * 2.0
				bones[j * 4] = 2 if f >= 1.0 else 1
				bones[j * 4 + 1] = 1 if f >= 1.0 else 0
				weights[j * 4] = f - 1.0 if f >= 1.0 else f
				weights[j * 4 + 1] = 2.0 - f if f >= 1.0 else 1.0 - f
			arr[Mesh.ARRAY_BONES] = bones
			arr[Mesh.ARRAY_WEIGHTS] = weights
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			m.surface_set_material(i, src.surface_get_material(i))
		_skinned[path] = m
	var skel := Skeleton3D.new()
	skel.name = "ForearmRig"
	var skin := Skin.new()
	for b in ["elbow", "middle", "wrist"]:
		skel.add_bone(b)
		skin.add_named_bind(b, Transform3D.IDENTITY)
	var parent := mi.get_parent()
	parent.add_child(skel)
	skel.transform = mi.transform
	var overrides := []
	for i in mi.mesh.get_surface_count():
		overrides.append(mi.get_surface_override_material(i))
	parent.remove_child(mi)
	skel.add_child(mi)
	mi.transform = Transform3D.IDENTITY
	mi.mesh = _skinned[path]
	for i in overrides.size():
		mi.set_surface_override_material(i, overrides[i])
	mi.skin = skin
	mi.skeleton = NodePath("..")
	_fore_skel = skel
	return skel


## The forearm's two ends this frame: B (the wrist end, carrying the hand's roll; the forearm node's frame) and
## E (the elbow end, the same forearm without that roll). The middle takes half.
func _twist(B: Basis, E: Basis) -> void:
	var r := (B.inverse() * E).get_rotation_quaternion()
	_fore_skel.set_bone_pose_rotation(0, r)
	_fore_skel.set_bone_pose_rotation(1, Quaternion.IDENTITY.slerp(r, 0.5))


## Rebuild the shield from the equipped face / rim / emblem / gem (no face = no shield).
func build_shield(equipped: Dictionary) -> void:
	if _shield_parts:
		_shield_parts.queue_free()
		_shield_parts = null
	_shield_mats.clear()
	var face = equipped.get("face")
	has_shield = face != null and _cls == "guardian"
	_shield_root.visible = has_shield
	if not has_shield:
		return
	_shield_parts = Node3D.new()
	_shield_root.add_child(_shield_parts)
	for slot in ["face", "rim", "emblem"]:
		var it = equipped.get(slot)
		if it == null:
			continue
		var n := _load(SHIELD % [slot, it.type])
		if n:
			_shield_parts.add_child(n)
			_prep(n, it)
	var g = equipped.get("sgem")
	if g != null and ItemDB.GEMS.has(g.type):
		var gem := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.016
		sm.height = 0.024
		sm.radial_segments = 8
		sm.rings = 3
		var mat := StandardMaterial3D.new()
		var c: Color = ItemDB.GEMS[g.type].color
		mat.albedo_color = c
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = 0.6
		sm.material = mat
		gem.mesh = sm
		gem.position = Vector3(0, 0.026, 0.1)      # on the emblem's boss
		_shield_parts.add_child(gem)
	var on: Array = []
	for n in _shield_parts.get_children():
		on += _meshes(n).filter(func(mi): return mi.name != "Fittings")
	_dress("shield", _shield_parts, on, Vector4.ZERO)
	var hl := _load(HANDS % [_cls, "l"], true)
	if hl:
		_shield_parts.add_child(hl)
		hl.position = GRIP
		hl.basis = (GRIP_BASIS * Basis(Vector3.UP, deg_to_rad(GRIP_ROLL))).scaled(Vector3.ONE * HAND_SIZE_SHIELD)


## Place the shield. screen_px: its centre on screen (viewport pixels); block: 0 carried .. 1 raised;
## bash: 0..1 through a bash; flash: 0..1 glow (perfect block / bash).
func pose_shield(screen_px: Vector2, block: float, bash: float, flash: float) -> void:
	if not has_shield or not w3d.cam:
		return
	var depth := lerpf(CARRY_DEPTH, BLOCK_DEPTH, block) + BASH_PUSH * bash
	_shield_root.position = w3d.cam.project_position(screen_px, depth)
	var q := _q(CARRY_ROT).slerp(_q(BLOCK_ROT), block).slerp(_q(BASH_ROT), bash)
	_shield_root.basis = Basis(q)
	var e := clampf(flash, 0.0, 1.0)
	for m in _shield_mats:
		m.emission_energy_multiplier = 0.9 * e
		m.emission_enabled = e > 0.01


## The grappler's launcher arm. screen_px: where the fist sits; punch: 0..1 as the hook fires;
## hook_out: hide the docked hook while it's flying.
func pose_arm(screen_px: Vector2, punch: float, hook_out: bool, sway := Vector2.ZERO, relax := 0.0) -> void:
	if not has_arm or not w3d.cam:
		return
	var dt := get_process_delta_time()
	grab = move_toward(grab, 1.0 if hook_out else 0.0, dt * (GRAB_IN if hook_out else GRAB_OUT))
	var gk := grab * grab * (3.0 - 2.0 * grab)
	_arm_root.position = w3d.cam.project_position(screen_px, ARM_DEPTH + 0.25 * punch)
	var loose := 1.0 + relax                    # at ease the arm swings more with the step
	var rock := Basis.from_euler(Vector3(sway.y * SWAY_PITCH, 0.0, -sway.x * SWAY_ROLL) * loose * (PI / 180.0))
	var rk := relax * relax * (3.0 - 2.0 * relax)
	_arm_root.basis = w3d.cam.global_basis * rock * Basis.from_euler((ARM_ROT + RELAX_ROT * rk) * (PI / 180.0)) * ARM_BASIS
	if _arm:
		# roll thumb-up about the forearm, through the wrist
		var b := Basis(ARM_AXIS.normalized(), deg_to_rad(SUPINATE * gk + RELAX_TWIST * rk * (1.0 - gk)))
		_arm.transform = Transform3D(b, ARM_WRIST - b * ARM_WRIST)
	# closed on the rope, or a loose fist at ease; open only while aimed and ready
	var closed := hook_out or relax > 0.5
	curl = move_toward(curl, 1.0 if closed else 0.0, dt * (CURL_IN if closed else CURL_OUT))
	if _grip_anim:
		_grip_anim.seek(curl * curl * (3.0 - 2.0 * curl), true)
	if _hook:
		_hook.visible = not hook_out


## Turns what the off-hand holds about the fist (deg, as you see it) and brings it nearer (m): HandActs' share, after
## it has been posed.
func turn_off_hand(deg: Vector3, near: float) -> void:
	if not w3d.cam or (deg == Vector3.ZERO and near == 0.0):
		return
	var cb := w3d.cam.global_basis.orthonormalized()
	var t := cb * Basis.from_euler(deg * (PI / 180.0)) * cb.inverse()
	for r: Node3D in [_shield_root, _arm_root, _staff_root]:
		r.basis = t * r.basis
		r.position += (w3d.cam.position - r.position).normalized() * near


func set_arm_visible(on: bool) -> void:
	_arm_root.visible = on


func _build_left() -> void:
	for c in _arm_root.get_children():
		c.queue_free()
	_hook = null
	_hooks = {}
	_eye = null
	_hook_eye = null
	_arm = null
	_grip_anim = null
	_eye_grip = null
	grab = 0.0
	curl = 1.0
	has_arm = _cls == "grappler"
	_arm_root.visible = has_arm
	if has_arm:
		var arm := _load(HANDS % [_cls, "l"], true)
		if arm:
			_arm_root.add_child(arm)
			_arm = arm
			_eye_grip = arm.find_child("RopeEyeGrip", true, false)
			var aps := arm.find_children("*", "AnimationPlayer", true, false)
			if aps.size() > 0:
				_grip_anim = aps[0]
				_grip_anim.play("grip")
				_grip_anim.pause()
				_grip_anim.seek(curl, true)
			for n in arm.find_children("Hook_*", "", true, false):
				_hooks[String(n.name).trim_prefix("Hook_")] = n
			var h = Game.equipped.get("hook")
			show_hook(h.type if h != null else "claw")
			_eye = arm.find_child("RopeEye", true, false)
			_hook_eye = arm.find_child("HookEye", true, false)


## Where the rope leaves the launcher, as a fraction of the screen (x, y in 0..1); null without the arm.
func rope_eye_frac():
	if not (has_arm and _arm_root.visible and _eye and w3d.cam):
		return null
	# open hand: the rope leaves the launcher where the hook sat, moving into the fist as it closes
	var p := _eye.global_position
	if _eye_grip:
		p = p.lerp(_eye_grip.global_position, smoothstep(0.0, 1.0, curl))
	return w3d.cam.unproject_position(p) / Vector2(w3d.size)


## Show the docked model for this hook type (ItemDB.HOOKS id; the claw if it has none).
func show_hook(hook_type: String) -> void:
	var want: Node3D = _hooks.get(hook_type, _hooks.get("claw"))
	for n in _hooks.values():
		if n != want:
			(n as Node3D).visible = false
	if want and want != _hook:
		want.visible = _hook.visible if _hook else true
	_hook = want
	if _hook is MeshInstance3D and _arm:
		Looks.strip(_arm)
		for mi in _meshes(_arm, true):
			Looks.strip(mi)
		var at := (_hook as MeshInstance3D).mesh.get_aabb().get_center()
		_dress("hook", _arm, [_hook] + _meshes(_arm).filter(func(mi): return mi.name == "Fist"), Vector4(at.x, at.y, at.z, HOOK_WEARS))


## The docked hook's MeshInstance3D (with its materials) and where its eye sits in it (for the hook flying in the world).
func hook_model() -> Array:
	if not (_hook and _hook_eye):
		return []
	var mi := _hook as MeshInstance3D
	if mi == null:
		mi = _hook.find_child("*", true, false) as MeshInstance3D
	if mi == null:
		return []
	return [mi, _hook_eye.position - mi.position]


## The left hand on a ledge you are hauling yourself up (Player's mantle). It lies on the real ledge: `lip` is a point on
## its edge in the world and `fwd` the way over it, seen through the player's camera `eye`; k: 0 away .. 1 there; through: 0 .. 1
## through the haul. The
## Guardian and the Arcanist have an open hand for it (hand_<class>_climb.glb, tools/models/hands_rig.py climb), the
## Grappler's own arm goes there.
func pose_climb(k: float, through: float, lip: Vector3, fwd: Vector3, eye: Camera3D) -> void:
	if _climb_cls != _cls:
		_climb_cls = _cls
		if _climb:
			_climb.queue_free()
		_climb = null if _cls == "grappler" else _load(CLIMB % _cls, true)
		if _climb:
			add_child(_climb)
			_climb_fore = _climb.find_child("Forearm", true, false) as Node3D
	var own := _cls == "grappler"
	if _climb:
		_climb.visible = k > 0.0
	if k <= 0.0 or not w3d.cam or (own and not _arm_root.visible) or (not own and not _climb):
		return
	# where the edge is on screen, kept in view to begin with: a low ledge would be under your chin
	var at := eye.global_transform.affine_inverse() * lip
	var lens := tan(deg_to_rad(eye.fov) * 0.5) / tan(deg_to_rad(Weapon3D.FOV) * 0.5)      # the viewmodel's lens is longer
	var far := maxf(-at.z, 0.25)
	var on := Vector2(at.x, at.y) / (far * tan(deg_to_rad(eye.fov) * 0.5))
	on = Vector2(clampf(on.x, -0.95, -0.3), clampf(on.y, lerpf(-0.6, -1.25, smoothstep(0.4, 0.95, through)), 0.45))
	var depth := clampf(far * lens, CLIMB_DEPTH.x, CLIMB_DEPTH.y)
	var half := depth * tan(deg_to_rad(Weapon3D.FOV) * 0.5)
	# hanging from it the heel is below the edge and the elbow under the hand; pushing off it the hand is flat
	var hang := smoothstep(-0.7, 0.1, on.y)
	var up := Vector3.UP
	var flat := Basis(up, fwd.cross(up), fwd).rotated(up, deg_to_rad(CLIMB_TURN))
	var b := eye.global_basis.orthonormalized().inverse() * flat
	b = Basis(b.y.normalized(), deg_to_rad(lerpf(8.0, 38.0, hang))) * b
	var elbow := Vector3(lerpf(-0.5, -0.32, hang), -0.8, lerpf(0.8, 0.5, hang)).normalized()
	var pos := Vector3(on.x * half, on.y * half, -depth) + b.z * 0.035 - b.x * 0.02
	pos += Vector3(-0.12, -0.42, 0.0) * (1.0 - k)
	var cam := w3d.cam.global_transform
	if own:
		# (one piece from the fingers to the elbow: the whole arm turns part of the way)
		var turn := Quaternion((b * ARM_AXIS).normalized(), elbow)
		b = Basis(Quaternion.IDENTITY.slerp(turn, 0.55)) * b
		_arm_root.global_transform = _arm_root.global_transform.interpolate_with(cam * Transform3D(b, pos), k)
		_arm.transform = _arm.transform.interpolate_with(Transform3D.IDENTITY, k)
		curl = lerpf(curl, 0.12, k)
		if _grip_anim:
			_grip_anim.seek(curl, true)
		return
	_climb.global_transform = cam * Transform3D(b, pos)
	if _climb_fore:
		_climb_fore.basis = Basis(Quaternion(ARM_AXIS.normalized(), (b.inverse() * elbow).normalized()))


## Rebuild the Arcanist's staff for the equipped staff and staff gem (no staff = nothing in the left hand).
func build_staff(equipped: Dictionary) -> void:
	if _staff_model:
		_staff_model.queue_free()
		_staff_model = null
	_staff_glow = null
	var st = equipped.get("staff")
	has_staff = st != null and _cls == "arcanist"
	_staff_root.visible = has_staff
	if not has_staff:
		return
	_staff_model = Node3D.new()
	_staff_root.add_child(_staff_model)
	var body := _load(STAFF % st.type, true)
	if body == null:
		has_staff = false
		return
	_prep(body, st, true)
	_head_mats = _spell_tinted(body)
	_head_c = Color(-1, 0, 0)
	_staff_model.add_child(body)
	var hand := _load(HANDS % [_cls, "l"], true)      # the left glove closed round the grip (staff origin)
	if hand:
		_staff_model.add_child(hand)
		hand.scale = Vector3.ONE * HAND_SIZE_STAFF
	var gem = equipped.get("sgem")
	var sock := body.find_child("GemSocket", true, false) as Node3D
	if gem != null and sock:
		var g := MeshInstance3D.new()
		var m := SphereMesh.new()
		m.radius = 0.009
		m.height = 0.012
		m.radial_segments = 8
		m.rings = 3
		var mat := StandardMaterial3D.new()
		var c: Color = ItemDB.GEMS[gem.type].color
		mat.albedo_color = c
		mat.roughness = 0.2
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = 0.5
		m.material = mat
		g.mesh = m
		g.position = sock.position
		g.basis = Basis(Quaternion(Vector3.UP, Vector3(sock.position.x, 0, sock.position.z).normalized()))
		body.add_child(g)
	var tip := body.find_child("Tip", true, false) as Node3D
	# a soft round glow facing the camera (like the old sprite tip), added over the head
	_staff_glow = MeshInstance3D.new()
	var sm := QuadMesh.new()
	sm.size = Vector2(0.16, 0.16)
	var g := GradientTexture2D.new()
	g.width = 32
	g.height = 32
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	g.gradient = grad
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glow_mat.albedo_texture = g
	_glow_mat.albedo_color = Color(0.8, 0.55, 1.0, 0.6)
	sm.material = _glow_mat
	_staff_glow.mesh = sm
	_staff_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_staff_glow.position = tip.position if tip else Vector3(0, 0.5, 0)
	body.add_child(_staff_glow)
	var wood := body.find_child("Body", true, false) as MeshInstance3D
	if wood:
		var at := wood.global_transform.affine_inverse() * _staff_glow.global_position
		_dress("staff", _staff_model, [wood], Vector4(at.x, at.y, at.z, STAFF_WEARS))


## Place the staff. screen_px: where the left fist sits; cast: 0..1 through a cast thrust; pulse: the glow's
## resting size (it breathes); color: the selected spell's colour.
func pose_staff(screen_px: Vector2, cast: float, pulse: float, color: Color) -> void:
	if not has_staff or not w3d.cam:
		return
	_staff_root.position = w3d.cam.project_position(screen_px, STAFF_DEPTH + STAFF_PUSH * cast)
	_staff_root.basis = w3d.cam.global_basis * Basis.from_euler(STAFF_CAST * cast * (PI / 180.0)) * STAFF_BASIS
	if _staff_glow:
		_staff_glow.scale = Vector3.ONE * (pulse * (1.0 + 1.1 * staff_charge) + 1.0 * cast)
		_glow_mat.albedo_color = Color(color.r, color.g, color.b, minf(0.55 + 0.45 * cast + 0.45 * staff_charge, 1.0))
	if color != _head_c:
		_head_c = color
		for e in _head_mats:
			e.mat.albedo_color = color
			e.mat.emission = color * e.k


## Puts the statuses the off-hand applies on it. They go with `root` when it is built again.
func _dress(kind: String, root: Node3D, on: Array, near: Vector4) -> void:
	if is_instance_valid(looks):
		looks.queue_free()
	looks = Looks.new()
	root.add_child(looks)
	looks.dress_off(kind, root, on, near, Looks.wanted(true))


## A model's own meshes, without outlines (or, with `hidden_too`, the hooks not docked as well).
func _meshes(n: Node, hidden_too := false) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(mi):
		return mi.name != Outline.NODE_NAME and mi.mesh is ArrayMesh and not mi.has_meta("status_look") and (hidden_too or mi.visible))


## The staff head's glowing parts (coal, cracks, orbs, crystals) are built in their own colours; the staffs carry no
## status of their own (Drayton), so in game they are drawn in grey and tinted with the selected spell's colour.
## Returns [{mat, k}]: k is the part's own emission strength.
func _spell_tinted(n: Node) -> Array:
	var out := []
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat == null or not mat.emission_enabled:
				continue
			var e := mat.emission
			var k := maxf(e.r, maxf(e.g, e.b))
			mat.albedo_texture = _grey(mat.albedo_texture)
			if mat.emission_texture:
				mat.emission_texture = _grey(mat.emission_texture)
			out.append({"mat": mat, "k": k})
	return out


## The texture's brightness alone, scaled so its brightest texel is white.
func _grey(t: Texture2D) -> Texture2D:
	if t == null:
		return null
	var img := t.get_image()
	if img == null:
		return t
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var top := 0.001
	for y in img.get_height():
		for x in img.get_width():
			top = maxf(top, img.get_pixel(x, y).get_luminance())
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var l := p.get_luminance() / top
			img.set_pixel(x, y, Color(l, l, l, p.a))
	return ImageTexture.create_from_image(img)


func _q(deg: Vector3) -> Quaternion:
	return Quaternion.from_euler(deg * (PI / 180.0))


## smooth: the hands' finely drawn textures are filtered (the shields keep crisp texels).
func _load(path: String, smooth := false) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("Offhand3D: missing " + path)
		return null
	var n := (load(path) as PackedScene).instantiate() as Node3D
	Outline.apply(n, ["*"] if path.begins_with(SHIELD.get_base_dir()) else [])   # shield rims had none
	_prep(n, null, smooth)
	return n


## Crisp texels (or filtered, for the hands and for materials named fine_*, such as the shield's inside, painted in
## the hands' style); rusted parts look it; shield materials kept for the flash.
func _prep(n: Node, item, smooth := false) -> void:
	var tint := Color.WHITE
	if item != null and item.get("rusted", false):
		tint = ItemDB.RUST_TINT
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if not (src is StandardMaterial3D):
				continue
			var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			var fine := smooth or String(src.resource_name).begins_with("fine_")
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if fine \
					else BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.albedo_color = mat.albedo_color * tint
			mi.set_surface_override_material(s, mat)
			# the flash lights the shield's own surfaces (not its outline, nor parts that already glow)
			if item != null and not mat.emission_enabled and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				mat.emission = Color(0.85, 0.9, 1.0)
				_shield_mats.append(mat)
