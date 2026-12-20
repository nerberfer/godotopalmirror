class_name RuinPot
extends Node3D
## A clay pot in the ruins (made by RuinProps; models from tools/kit/pottery_build.py). It never
## blocks the player: walking, dashing or sliding into it, a swing or a spell breaks it into
## its 3-4 fracture pieces (pot_<shape>_frags.glb), which fall open, land on the pot's own
## floor, then fade out over FADE seconds and are deleted (Noah: no litter left behind).
## The pieces are animated here, not by the physics engine (Noah, 2026-12-14: physics bodies
## with convex hulls built at each break dragged the frame rate down): each has a velocity,
## gravity and a spin, and only the floor plane under the pot to land on (a pot's floor is
## level: the props check sees to it). Nothing collides with anything, and the pieces cast
## no shadows. Their push toward the nearest wall is turned back into the room (inward), so
## they don't slide into it. Jars and urns may spill what the old breakables did (Prop.spill).
##
## In group "Strikeable" like the old breakables: struck() and smash_radius() are what the
## player's swing, slide and dash smash (Player._smash_ahead) and spells (Spells.smash_along,
## smash_near) call.

const GRAVITY := 9.8
const FADE_AFTER := 1.2            # seconds of tumbling before the pieces start to fade
const FADE := 2.5                  # seconds to fade from solid to gone (then deleted)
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
var _bodies: Array = []            # [MeshInstance3D, velocity, angular velocity (axis * rad/s), corners (local)]
var inward := Vector3.ZERO         # into the room from the nearest wall (RuinProps), if known
var _t := 0.0
var _fade_mat: StandardMaterial3D  # the pieces' own copy of the clay, whose alpha fades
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


## Break into pieces that fall open, pushed out from the middle and along push (the mover's
## velocity).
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
	_fade_mat = (mat as StandardMaterial3D).duplicate() if mat is StandardMaterial3D else StandardMaterial3D.new()
	for e in _pieces(frags):
		var mi := MeshInstance3D.new()
		mi.mesh = e[0]
		mi.material_override = _fade_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.global_transform = global_transform * (e[1] as Transform3D)
		var out: Vector3 = mi.global_position - mid
		out.y = 0.0
		out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		var v := out * randf_range(0.5, 1.1) + flat_push * 0.35 + Vector3.UP * randf_range(0.2, 0.7)
		if inward != Vector3.ZERO and v.dot(inward) < 0.0:
			v -= inward * v.dot(inward) * 1.6          # (turned back off the wall)
		# it tips over away from the middle, with a little twist
		var w := out.cross(Vector3.DOWN).normalized() * randf_range(2.0, 4.0) + Vector3.UP * randf_range(-1.5, 1.5)
		var aabb: AABB = (e[0] as Mesh).get_aabb()
		var corners: Array[Vector3] = []
		for k in 8:
			corners.append(aabb.get_endpoint(k))
		_bodies.append([mi, v, w, corners])
	FX.debris(parent, mid, CLAY, 10, 2.2)
	var sfx := get_node_or_null("/root/Sfx")       # (not named: QA scripts run before autoloads)
	if sfx:
		sfx.play_at("breakable_smash", mid)
	if loot:
		# (loaded here, not named: Prop preloads the pickups, which reach Player, and a
		# hard reference would drag that chain into anything that names RuinPot)
		load("res://scripts/World/prop.gd").spill(parent, global_position)


## Move the pieces: fall, land on the floor plane (a little bounce, then friction), and once
## they've tumbled a moment fade them all out together and delete them.
func _settle(delta: float) -> void:
	_t += delta
	var floor_y := global_position.y
	for pc in _bodies:
		var mi: MeshInstance3D = pc[0]
		var v: Vector3 = pc[1]
		var w: Vector3 = pc[2]
		v.y -= GRAVITY * delta
		var xf := mi.global_transform
		xf.origin += v * delta
		if w.length() > 0.001:
			xf.basis = Basis(w.normalized(), w.length() * delta) * xf.basis
		# the lowest corner on the floor
		var low := INF
		for c: Vector3 in pc[3]:
			low = minf(low, (xf * c).y)
		if low < floor_y:
			xf.origin.y += floor_y - low
			if v.y < 0.0:
				v.y = -v.y * 0.2 if v.y < -1.0 else 0.0
			v.x *= 1.0 - minf(6.0 * delta, 1.0)
			v.z *= 1.0 - minf(6.0 * delta, 1.0)
			w *= 1.0 - minf(5.0 * delta, 1.0)
		xf.basis = xf.basis.orthonormalized()
		mi.global_transform = xf
		pc[1] = v
		pc[2] = w
	if _t < FADE_AFTER:
		return
	var k := clampf((_t - FADE_AFTER) / FADE, 0.0, 1.0)
	if _fade_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		_fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var col := _fade_mat.albedo_color
	col.a = 1.0 - k * k * (3.0 - 2.0 * k)
	_fade_mat.albedo_color = col
	if k >= 1.0:
		for pc in _bodies:
			if is_instance_valid(pc[0]):
				(pc[0] as Node).queue_free()
		_bodies.clear()
		set_physics_process(false)      # (the pot itself stays, hidden: the room's detail list holds it)


## Load the pieces of these pots, and the loot spill, now (while the level is built): the
## first break of each shape, and the first spill, stalled a frame (about 0.8 s) loading them.
static func prewarm(names: Array) -> void:
	for n in names:
		_pieces(String(n))
	load("res://scripts/World/prop.gd")       # (the loot spill: it preloads every pickup)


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
