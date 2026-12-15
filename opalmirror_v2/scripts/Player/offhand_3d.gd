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
const ARM_R := Vector3(-0.18, -0.42, -1.0)     # the right forearm's direction in its model (hands_rig ARM_D, mirrored)
const HAND_YAW := -35.0                       # the right fist turned on the grip, knuckles toward the blade
const FLEX := Vector2(-70.0, 70.0)            # how far the right wrist bends (deg), across the palm / back
const DEV := Vector2(-40.0, 35.0)             # ... and toward the thumb / little finger
const ARM_N := Vector3(-0.267, -0.676, -0.687)   # the forearm at rest (toward ELBOW), in the right hand's terms
const TWIST := Vector2(-80.0, 80.0)           # how far the forearm rolls from its resting roll (deg)
const ELBOW_CROSS := Vector3(0.45, -0.75, -1.0) # ... and where it comes to with the hand across to the left
const ACROSS := 0.9                            # how far left of rest (m) the hand is fully across
const ELBOW := Vector3(0.6, -0.7, -0.4)         # where the right forearm runs back to (camera space, off-screen)
## A true hammer grip, per head: the fist turned on the haft so its knuckles face the way the edge cuts (the
## blade in line with the forearm), and the forearm and elbow that go with it at rest. The pick's head is turned on
## the haft (Weapon3D.HEAD_TURN), so the same yaw puts its fist where the others' is. Heads not listed keep the
## older grip above (their swings were tuned on it).
const GRIP_FIX := {
	"pick": {"yaw": 55.0, "arm": Vector3(0.072, -0.782, -0.619), "elbow": Vector3(1.1, -0.8, -0.95)},
	"hatchet": {"yaw": 55.0, "arm": Vector3(0.072, -0.782, -0.619), "elbow": Vector3(1.1, -0.8, -0.95)},
	"maul": {"yaw": 55.0, "arm": Vector3(0.072, -0.782, -0.619), "elbow": Vector3(1.1, -0.8, -0.95)},
}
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
# the grab: while the hook is out the left hand supinates (rolls palm-up about the forearm) and closes on the rope
const ARM_AXIS := Vector3(0.18, -0.42, -1.0)    # the forearm in the launcher model (hands_rig ARM_D)
const ARM_WRIST := Vector3(0.03, -0.006, -0.04) # ... through the wrist
const SUPINATE := 70.0                          # how far it rolls (deg)
const GRAB_IN := 6.0                            # the turn and grab take ~1/6 s
const GRAB_OUT := 3.5                           # letting go is slower
const GRAB_CLOSE := 0.5                         # the hand closes on the rope half-way through the turn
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

var w3d: Weapon3D
var _cls := ""
var _hand_r: Node3D
var _hand_y := 0.0
var _forearm: Node3D               # the right forearm, bent at the wrist toward ELBOW (a two-bone skeleton)
var _forearm_rest := Transform3D.IDENTITY
var _fore_skel: Skeleton3D         # bones: the elbow end, the middle, the wrist end (the mesh blended along them)
var _fore_b0 := Basis.IDENTITY     # the forearm's frame at rest (camera space): the elbow end only swings from it
var _has_fore_b0 := false
static var _skinned := {}          # path -> the forearm mesh with its twist weights (built once)
var _shield_root: Node3D           # posed each frame
var _shield_parts: Node3D          # the stacked part models (rebuilt on equip)
var _shield_mats: Array[StandardMaterial3D] = []
var _arm_root: Node3D
var _hook: Node3D
var _eye: Node3D                   # RopeEye: where the world rope takes over (the end of the wrap)
var _hook_eye: Node3D              # HookEye: the docked hook's cable eye
var _wrap: Node3D                  # RopeWrap: the rope round the open hand into the palm, as the hook fires
var _arm: Node3D                   # the launcher model (turned by the grab)
var _glove: Node3D                 # Glove: the open hand; GloveGrip: closed round the rope
var _glove_grip: Node3D
var _rope_grip: Node3D             # RopeGrip: the rope through the closed hand
var _eye_grip: Node3D              # RopeEyeGrip: where the world rope takes over from RopeGrip
var grab := 0.0                    # 0 open .. 1 turned and closed on the rope
var has_shield := false
var has_arm := false
var has_staff := false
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
	_has_fore_b0 = false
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
	var g: Dictionary = GRIP_FIX.get(head_type, {})
	_yaw = float(g.get("yaw", HAND_YAW))
	_arm_n = g.get("arm", ARM_N)
	_elbow = g.get("elbow", ELBOW)
	_n0 = Basis(Quaternion(ARM_R.normalized(), _arm_n.normalized()))
	_has_h0 = false


## Each frame, after Weapon3D.pose. The right fist is locked on the grip, and the weapon may only
## be held in ways a real arm can: measured from the resting grip (`at_rest` keeps that up to date),
## the forearm rolls at most TWIST and the wrist bends at most FLEX (across the palm / back of the
## hand) and DEV (toward the thumb / little finger). A swing pose past that is pulled back to the
## nearest one the arm can make, so the weapon never spins in or with the hand. The forearm (its own
## node, pivoting at the wrist) always runs back toward the elbow (ELBOW, off-screen bottom right).
var flex := 0.0          # this frame's wrist bend and forearm roll, deg (after limits; read by tests)
var dev := 0.0
var twist := 0.0
var raw := Vector3.ZERO  # the same before the limits (flex, dev, twist)
var track_w := 0.0       # an authored swing (Viewmodel.set_combo_track) is in charge by this much: its
var track_bend := 0.0    # how far the wrist bends off the hand's natural line to reach that elbow (deg; tests)
var track_elbow := Vector3.ZERO   # weapon pose is kept as is (it was made for a real arm) and the forearm aims here
var _yaw := HAND_YAW
var _arm_n := ARM_N
var _elbow := ELBOW
var _n0 := Basis(Quaternion(ARM_R.normalized(), ARM_N.normalized()))   # the model's forearm -> rest
var _h0 := Basis.IDENTITY          # the resting hand (camera space)
var _has_h0 := false
var _wrist0 := Vector3.ZERO
## Where the right forearm runs back to at rest for this weapon (camera space).
func elbow_now() -> Vector3:
	return _elbow


func pose_hand(at_rest: bool) -> void:
	if not _hand_r or not w3d.cam:
		return
	var P := w3d.pivot.global_transform
	var s := P.basis.get_scale().x
	var yawb := Basis(Vector3.UP, deg_to_rad(_yaw - w3d.head_turn))
	var H := P.basis.orthonormalized() * yawb
	var grip := P * Vector3(0, _hand_y, 0)
	if at_rest or not _has_h0:
		_h0 = H
		_wrist0 = grip
		_has_h0 = true
	var a := _arm_n.normalized()
	var wrist := grip + H * (_forearm_rest.origin * s) if _forearm else grip
	# the resting forearm frame, swung to aim from this wrist at the elbow
	var d0 := _h0 * a
	# reaching across to the left (a backhand wind-up), the elbow comes forward in front of the body,
	# so the forearm runs across the bottom of the view and the hand can turn the edge round
	var across := clampf((_wrist0.x - wrist.x) / ACROSS, 0.0, 1.0)
	var dh := (_elbow.lerp(ELBOW_CROSS, across * across * (3.0 - 2.0 * across)) - wrist).normalized()
	var F0 := Basis(Quaternion(d0, dh)) * _h0
	# the pose as forearm roll (about its axis) then wrist bend (no twist): q = roll * bend
	var q := (F0.inverse() * H).get_rotation_quaternion()
	var qi := q.inverse()
	var pr := a * Vector3(qi.x, qi.y, qi.z).dot(a)
	var tq := Quaternion(pr.x, pr.y, pr.z, qi.w)
	tq = Quaternion.IDENTITY if tq.length_squared() < 1e-8 else tq.normalized()
	var bend := (qi * tq.inverse()).inverse()
	var roll := tq.inverse()
	var tau := wrapf(2.0 * atan2(Vector3(roll.x, roll.y, roll.z).dot(a), roll.w), -PI, PI)
	var v := bend.inverse() * a                          # the forearm, seen from the hand
	var ya := atan2(a.x, a.z)
	var ea := asin(clampf(a.y, -1.0, 1.0))
	raw = Vector3(rad_to_deg(wrapf(atan2(v.x, v.z) - ya, -PI, PI)), rad_to_deg(asin(clampf(v.y, -1.0, 1.0)) - ea), rad_to_deg(tau))
	flex = clampf(raw.x, FLEX.x, FLEX.y)
	dev = clampf(raw.y, DEV.x, DEV.y)
	twist = clampf(raw.z, TWIST.x, TWIST.y)
	var yv := ya + deg_to_rad(flex)
	var ev := ea + deg_to_rad(dev)
	var v2 := Vector3(sin(yv) * cos(ev), sin(ev), cos(yv) * cos(ev))
	var F := F0 * Basis(a, deg_to_rad(twist))
	var H2 := F * Basis(Quaternion(v2, a))
	if track_w > 0.0:
		# the authored pose, its forearm swung from the hand's own line to the elbow it was made with
		var Ht := Basis(H2.get_rotation_quaternion().slerp(H.get_rotation_quaternion(), track_w))
		# the forearm always runs from that hand to the (blended) elbow: blending the forearm on its own
		# would bend the wrist mid-blend. At no blend this is the same forearm the pose gives.
		var el := _elbow.lerp(ELBOW_CROSS, across * across * (3.0 - 2.0 * across)).lerp(track_elbow, track_w)
		var wr := grip + Ht * (_forearm_rest.origin * s) if _forearm else grip
		# part way through a blend the two arms' elbows don't suit the in-between hand: let the elbow
		# swing toward the hand's own forearm line so the wrist stays straight
		var mid := 4.0 * track_w * (1.0 - track_w)
		el = el.lerp(wr + (Ht * a).normalized() * el.distance_to(wr), mid)
		track_bend = rad_to_deg((Ht * a).normalized().angle_to((el - wr).normalized()))
		F = Basis(Quaternion((Ht * a).normalized(), (el - wr).normalized())) * Ht
		H2 = Ht
	# the weapon follows the hand it's held in
	w3d.pivot.basis = (H2 * yawb.inverse()).scaled(Vector3.ONE * s)
	_hand_r.global_transform = Transform3D(H2.scaled(Vector3.ONE * s), grip)
	if _forearm:
		wrist = grip + H2 * (_forearm_rest.origin * s)
		var B := F * _n0 * _forearm_rest.basis
		_forearm.global_transform = Transform3D(B.scaled(Vector3.ONE * s), wrist)
		if _fore_skel:
			var B1 := B.orthonormalized()
			if at_rest or not _has_fore_b0:
				_fore_b0 = B1
				_has_fore_b0 = true
			var fa := ARM_R.normalized()
			_twist(B1, Basis(Quaternion((_fore_b0 * fa).normalized(), (B1 * fa).normalized())) * _fore_b0)


## The arm posed from its joints (ArmRig: an authored swing, or a blend through the joints between swings and
## rest), and the weapon in its fist. Used instead of pose_hand while it drives the arm.
func pose_rig(q: Array) -> void:
	if not w3d or not w3d.cam:
		return
	var pz := ArmRig.pose(q)
	var s := w3d.pivot.basis.get_scale().x
	var yawb := Basis(Vector3.UP, deg_to_rad(_yaw - w3d.head_turn))
	var H: Basis = pz.hand
	w3d.pivot.transform = Transform3D((H * yawb.inverse()).scaled(Vector3.ONE * s), pz.grip)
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
	_hand_r.global_transform = Transform3D((Mb * H).scaled(Vector3.ONE * s), M * (pz.grip as Vector3))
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
		var wrist := M * ((pz.grip as Vector3) + H * (_forearm_rest.origin * s))
		_forearm.global_transform = Transform3D(Bt.scaled(Vector3.ONE * s), wrist)
		if _fore_skel:
			_twist(Bt, Be)
			_fore_b0 = Be       # a blend back out to the old posing carries on from here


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
	var hl := _load(HANDS % [_cls, "l"], true)
	if hl:
		_shield_parts.add_child(hl)
		hl.position = GRIP
		hl.basis = GRIP_BASIS * Basis(Vector3.UP, deg_to_rad(GRIP_ROLL))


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
		# roll palm-up about the forearm, through the wrist
		var b := Basis(ARM_AXIS.normalized(), deg_to_rad(SUPINATE * gk + RELAX_TWIST * rk * (1.0 - gk)))
		_arm.transform = Transform3D(b, ARM_WRIST - b * ARM_WRIST)
	# closed on the rope, or a loose fist at ease; open only while aimed and ready
	var closed := grab >= GRAB_CLOSE or (relax > 0.5 and not hook_out)
	if _hook:
		_hook.visible = not hook_out
	if _glove and _glove_grip:
		_glove.visible = not closed
		_glove_grip.visible = closed
	if _wrap:
		_wrap.visible = hook_out and not closed
	if _rope_grip:
		_rope_grip.visible = hook_out and closed


func set_arm_visible(on: bool) -> void:
	_arm_root.visible = on


func _build_left() -> void:
	for c in _arm_root.get_children():
		c.queue_free()
	_hook = null
	_eye = null
	_hook_eye = null
	_wrap = null
	_arm = null
	_glove = null
	_glove_grip = null
	_rope_grip = null
	_eye_grip = null
	grab = 0.0
	has_arm = _cls == "grappler"
	_arm_root.visible = has_arm
	if has_arm:
		var arm := _load(HANDS % [_cls, "l"], true)
		if arm:
			_arm_root.add_child(arm)
			_arm = arm
			_glove = arm.find_child("Glove", true, false)
			_glove_grip = arm.find_child("GloveGrip", true, false)
			_rope_grip = arm.find_child("RopeGrip", true, false)
			_eye_grip = arm.find_child("RopeEyeGrip", true, false)
			for n in [_glove_grip, _rope_grip]:
				if n:
					n.visible = false
			_hook = arm.find_child("Hook", true, false)
			_eye = arm.find_child("RopeEye", true, false)
			_hook_eye = arm.find_child("HookEye", true, false)
			_wrap = arm.find_child("RopeWrap", true, false)
			if _wrap:
				_wrap.visible = false


## Where the rope leaves the launcher, as a fraction of the screen (x, y in 0..1); null without the arm.
func rope_eye_frac():
	if not (has_arm and _arm_root.visible and _eye and w3d.cam):
		return null
	var e := _eye_grip if _eye_grip and _rope_grip and _rope_grip.visible else _eye
	return w3d.cam.unproject_position(e.global_position) / Vector2(w3d.size)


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


## Place the staff. screen_px: where the left fist sits; cast: 0..1 through a cast thrust; pulse: the glow's
## resting size (it breathes); color: the selected spell's colour.
func pose_staff(screen_px: Vector2, cast: float, pulse: float, color: Color) -> void:
	if not has_staff or not w3d.cam:
		return
	_staff_root.position = w3d.cam.project_position(screen_px, STAFF_DEPTH + STAFF_PUSH * cast)
	_staff_root.basis = w3d.cam.global_basis * Basis.from_euler(STAFF_CAST * cast * (PI / 180.0)) * STAFF_BASIS
	if _staff_glow:
		_staff_glow.scale = Vector3.ONE * (pulse + 1.0 * cast)
		_glow_mat.albedo_color = Color(color.r, color.g, color.b, 0.55 + 0.45 * cast)
	if color != _head_c:
		_head_c = color
		for e in _head_mats:
			e.mat.albedo_color = color
			e.mat.emission = color * e.k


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
	_prep(n, null, smooth)
	return n


## Crisp texels (or filtered, for the hands); rusted parts look it; shield materials kept for the flash.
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
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if smooth \
					else BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.albedo_color = mat.albedo_color * tint
			mi.set_surface_override_material(s, mat)
			# the flash lights the shield's own surfaces (not its outline, nor parts that already glow)
			if item != null and not mat.emission_enabled and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				mat.emission = Color(0.85, 0.9, 1.0)
				_shield_mats.append(mat)
