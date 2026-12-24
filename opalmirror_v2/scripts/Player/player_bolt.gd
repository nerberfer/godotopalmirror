extends Area3D
class_name PlayerBolt
## A spell projectile fired by the player (Firebolt, Frost Shards). Flies straight,
## hits the first enemy (or wall) it touches, then calls back into Spells.

var velocity := Vector3.ZERO
var damage := 10.0
var kind := ""              # scroll type that fired it
var splash := 0.0           # burst radius on impact (0 = none)
var color := Color.WHITE
var crit := false
var spell_string := 0
var beat := 1.0
var caster: Player
var _life := 2.5
var _done := false


static func fire(parent: Node, from: Vector3, vel: Vector3, dmg: float, k: String, col: Color, radius: float = 0.18) -> PlayerBolt:
	var b := PlayerBolt.new()
	b.velocity = vel
	b.damage = dmg
	b.kind = k
	b.color = col
	b.collision_layer = 0
	b.collision_mask = 1 | 4            # world + enemies
	b.monitoring = true
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	cs.shape = sph
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius * 1.2
	sm.height = radius * 2.4
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col.lightened(0.4)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.2
	light.omni_range = 3.0
	b.add_child(light)
	parent.add_child(b)
	b.global_position = from
	b.body_entered.connect(b._on_body_entered)
	return b


func _physics_process(delta: float) -> void:
	if _done:
		return
	var from := global_position
	global_position += velocity * delta
	RuinFog.stir(global_position, velocity, 0.5, 8.0)      # (cuts a lane through the ground fog)
	# fast bolts move ~0.5 m per physics step, which can skip clean over a barrel's small
	# collider, so check the whole stretch travelled this step for breakables (KAN-11)
	Spells.smash_along(get_tree(), from, global_position, 0.25)
	if _hit_part(from):
		return
	_life -= delta
	if _life <= 0.0:
		_finish()


## A body drawn away from its own spot (Enemy.parts: the Thorn Hydra's heads) has no collider there: did this step meet it?
func _hit_part(from: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or e.collision_layer == 0:
			continue
		for at in e.parts:
			if Geometry3D.get_closest_point_to_segment(at, from, global_position).distance_to(at) <= Enemy.PART_RADIUS + 0.15:
				e.struck_at = at
				_on_body_entered(e)
				if is_instance_valid(e):
					e.struck_at = Vector3.INF
				return true
	return false


func _on_body_entered(body: Node3D) -> void:
	if _done or body is Player:
		return
	_done = true
	if body.has_method("rune_hit"):
		body.call("rune_hit")            # vault rune (Arcanist)
	var e := body as Enemy
	var met := e != null and e.struck_at == Vector3.INF and not e.parts.is_empty()
	if met:                              # its own body's collider: the part of it this bolt is nearest, not where you look
		var best := e.parts[0]
		for at in e.parts:
			if at.distance_to(global_position) < best.distance_to(global_position):
				best = at
		e.struck_at = best
	Spells.bolt_hit(self, e)
	if met and is_instance_valid(e):
		e.struck_at = Vector3.INF
	_finish()


func _finish() -> void:
	_done = true
	queue_free()
