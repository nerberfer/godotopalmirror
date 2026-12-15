extends Node3D
class_name Offhand3D
## The 3D hands and off-hand gear, drawn in Weapon3D's own lit world so they share its light and lens.
##   - the right hand: the class's glove closed round the weapon's grip (a child of Weapon3D.pivot, so it
##     follows every swing)
##   - the Guardian's shield: face + rim + emblem models stacked for the equipped parts, the left gauntlet on
##     its grip; posed by the viewmodel between carry, block and bash
##   - the Grappler's launcher arm (left), its hook hidden while it's out
## The Arcanist's staff stays a sprite, so there is no 3D left hand for it.
## Models: tools/models/hands_rig.py (assets/models/hands), tools/models/shield_rig.py (assets/models/shield).

const HANDS := "res://assets/models/hands/hand_%s_%s.glb"
const SHIELD := "res://assets/models/shield/shield_%s_%s.glb"
const HAND_YAW := -35.0                       # the right fist turned on the grip, knuckles toward the blade
const HAND_Y := {"sickle": 0.2}               # where the hand sits along the haft (pivot units), per head
# shield poses: Euler degrees (relative to the world, which Weapon3D's camera looks down -Z in), depth
const CARRY_ROT := Vector3(14, 240, -14)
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

var w3d: Weapon3D
var _cls := ""
var _hand_r: Node3D
var _shield_root: Node3D           # posed each frame
var _shield_parts: Node3D          # the stacked part models (rebuilt on equip)
var _shield_mats: Array[StandardMaterial3D] = []
var _arm_root: Node3D
var _hook: Node3D
var has_shield := false
var has_arm := false


func _ready() -> void:
	_shield_root = Node3D.new()
	add_child(_shield_root)
	_arm_root = Node3D.new()
	add_child(_arm_root)


## Swap in the class's hands (does nothing if the class hasn't changed).
func set_class(cls: String) -> void:
	if cls == _cls:
		return
	_cls = cls
	if _hand_r:
		_hand_r.queue_free()
	_hand_r = _load(HANDS % [cls, "r"])
	if _hand_r:
		w3d.pivot.add_child(_hand_r)
	_build_left()


## The right hand on the grip for this head (call after Weapon3D.assemble).
func fit_hand(head_type: String) -> void:
	if not _hand_r:
		return
	_hand_r.position = Vector3(0, float(HAND_Y.get(head_type, 0.0)), 0)
	_hand_r.rotation_degrees = Vector3(0, HAND_YAW - w3d.head_turn, 0)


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
	var hl := _load(HANDS % [_cls, "l"])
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
func pose_arm(screen_px: Vector2, punch: float, hook_out: bool) -> void:
	if not has_arm or not w3d.cam:
		return
	_arm_root.position = w3d.cam.project_position(screen_px, ARM_DEPTH + 0.25 * punch)
	_arm_root.basis = w3d.cam.global_basis * Basis.from_euler(ARM_ROT * (PI / 180.0)) * ARM_BASIS
	if _hook:
		_hook.visible = not hook_out


func set_arm_visible(on: bool) -> void:
	_arm_root.visible = on


func _build_left() -> void:
	for c in _arm_root.get_children():
		c.queue_free()
	_hook = null
	has_arm = _cls == "grappler"
	_arm_root.visible = has_arm
	if has_arm:
		var arm := _load(HANDS % [_cls, "l"])
		if arm:
			_arm_root.add_child(arm)
			_hook = arm.find_child("Hook", true, false)


func _q(deg: Vector3) -> Quaternion:
	return Quaternion.from_euler(deg * (PI / 180.0))


func _load(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("Offhand3D: missing " + path)
		return null
	var n := (load(path) as PackedScene).instantiate() as Node3D
	_prep(n, null)
	return n


## Crisp texels; rusted parts look it; shield materials kept for the flash.
func _prep(n: Node, item) -> void:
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
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.albedo_color = mat.albedo_color * tint
			mi.set_surface_override_material(s, mat)
			# the flash lights the shield's own surfaces (not its outline, nor parts that already glow)
			if item != null and not mat.emission_enabled and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				mat.emission = Color(0.85, 0.9, 1.0)
				_shield_mats.append(mat)
