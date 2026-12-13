class_name RuinPot
extends Node3D
## A clay pot in the ruins (made by RuinProps; models from tools/kit/pottery_build.py). It never
## blocks the player: walking, dashing or sliding into it, a swing or a spell bursts it into
## its fracture pieces (pot_<shape>_frags.glb), physics bodies that fly apart, tumble against
## the floor and walls, and freeze where they come to rest. The pieces collide only with the
## world and each other (layer 9, "debris"), never with the player or enemies. Jars and urns
## may spill what the old breakables did (Prop.spill).
##
## In group "Strikeable" like the old breakables: struck() and smash_radius() are what the
## player's swing, slide and dash smash (Player._smash_ahead) and spells (Spells.smash_along,
## smash_near) call.

const DEBRIS_LAYER := 256          # physics layer 9: thrown pieces
const SETTLE := 3.5                # seconds before every piece is frozen where it lies
const CONTACT := 0.42              # the player's body radius, for walking into a pot
const CLAY := Color(0.55, 0.36, 0.28)

static var _frags := {}            # frags piece -> [[Mesh, Transform3D local]]

var piece := ""                    # the intact (or worn) model
var frags := ""
var radius := 0.15
var height := 0.3
var loot := false
var broken := false
var mat: Material
var _mesh: MeshInstance3D
var _bodies: Array = []
var _t := 0.0
var _player: Node3D


static func make(mesh: Mesh, frags_piece: String, material: Material, r: float, h: float, spills: bool) -> RuinPot:
	var p := RuinPot.new()
	p.frags = frags_piece
	p.mat = material
	p.radius = r
	p.height = h
	p.loot = spills
	p._mesh = MeshInstance3D.new()
	p._mesh.mesh = mesh
	p._mesh.material_override = material
	p.add_child(p._mesh)
	p.add_to_group("Strikeable")
	return p


func smash_radius() -> float:
	return radius


func struck() -> void:
	shatter(Vector3.ZERO)


func _physics_process(delta: float) -> void:
	if broken:
		_settle(delta)
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("Player") as Node3D
		if _player == null:
			return
	# walking into it: no collider stops you, so the pot breaks as you reach it
	var p: Vector3 = _player.global_position
	var feet := p.y - 1.0
	if feet > global_position.y + height or feet < global_position.y - 0.6:
		return
	var d := Vector2(p.x - global_position.x, p.z - global_position.z)
	if d.length() < radius + CONTACT:
		var v: Vector3 = _player.get("velocity") if _player.get("velocity") != null else Vector3.ZERO
		if Vector2(v.x, v.z).length() > 0.3:
			shatter(v)


## Burst into pieces, flung out from the middle and along push (the mover's velocity).
func shatter(push: Vector3) -> void:
	if broken or not is_inside_tree():
		return
	broken = true
	remove_from_group("Strikeable")
	_mesh.visible = false
	var parent := get_parent()
	var mid := global_position + Vector3.UP * height * 0.45
	var flat_push := Vector3(push.x, 0.0, push.z)
	if flat_push.length() > 6.0:
		flat_push = flat_push.normalized() * 6.0
	for e in _pieces(frags):
		var body := RigidBody3D.new()
		body.collision_layer = DEBRIS_LAYER
		body.collision_mask = 1 | DEBRIS_LAYER
		body.mass = 0.15
		body.continuous_cd = true
		var mi := MeshInstance3D.new()
		mi.mesh = e[0]
		mi.material_override = mat
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		cs.shape = (e[0] as Mesh).create_convex_shape(true, true)
		body.add_child(cs)
		parent.add_child(body)
		body.global_transform = global_transform * (e[1] as Transform3D)
		var out: Vector3 = body.global_position - mid
		out.y = maxf(out.y, 0.0)
		out = out.normalized() if out.length() > 0.01 else Vector3.UP
		body.linear_velocity = out * randf_range(0.7, 1.5) + flat_push * 0.4 + Vector3.UP * randf_range(0.5, 1.3)
		body.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 6.0
		_bodies.append(body)
	FX.burst(parent, mid, CLAY, 10, 2.2)
	var sfx := get_node_or_null("/root/Sfx")       # (not named: QA scripts run before autoloads)
	if sfx:
		sfx.play_at("breakable_smash", mid)
	if loot:
		# (loaded here, not named: Prop preloads the pickups, which reach Player, and a
		# hard reference would drag that chain into anything that names RuinPot)
		load("res://scripts/World/prop.gd").spill(parent, global_position)


## Freeze each piece once it has stopped (or SETTLE has passed): it becomes a plain mesh
## where it lies, with no body left to simulate.
func _settle(delta: float) -> void:
	_t += delta
	var left := false
	for body: RigidBody3D in _bodies:
		if not is_instance_valid(body):
			continue
		if _t > SETTLE or (_t > 0.6 and body.sleeping):
			var mi := body.get_child(0) as MeshInstance3D
			var xf := mi.global_transform
			body.remove_child(mi)
			get_parent().add_child(mi)
			mi.global_transform = xf
			body.queue_free()
		else:
			left = true
	if not left:
		_bodies.clear()
		set_physics_process(false)


static func _pieces(name: String) -> Array:
	if not _frags.has(name):
		var out := []
		var root: Node = (load("res://assets/models/props/%s.glb" % name) as PackedScene).instantiate()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var xf := Transform3D.IDENTITY
			var n: Node = m
			while n != root and n is Node3D:       # the piece's place in the pot
				xf = (n as Node3D).transform * xf
				n = n.get_parent()
			out.append([m.mesh, xf])
		root.free()
		_frags[name] = out
	return _frags[name]
