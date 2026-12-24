class_name HubHalo
extends Node3D
## What a boss's figure in the hub gets for being beaten with more than one class (Drayton, Dec 23 2026: "there should be some
## special effect instead of just the text"): two classes, a ring of light behind it in their two colours, each one's sign on
## it, and a spark of each circling the figure; all of them, a fuller ring in the opal's colours and an opal sheen on the figure.

const WIDE := 2.0
## class -> [its light, its sign (hub_signs.gdshaderinc)]
const SIGNS := {"guardian": [Color(1.0, 0.36, 0.26), 1], "grappler": [Color(0.55, 0.92, 0.32), 2], "arcanist": [Color(0.72, 0.48, 1.0), 3]}

var _sparks: Array[CPUParticles3D] = []
var _t := 0.0


## `classes` in ItemDB's order, `y` the figure's middle over the floor.
func setup(classes: Array, figure: Node3D, y: float) -> void:
	position.y = y
	_t = global_position.x * 3.0
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/hub_halo.gdshader")
	m.set_shader_parameter("many", classes.size())
	m.set_shader_parameter("seed", fposmod(_t, 1.0))
	for k in classes.size():
		var s: Array = SIGNS.get(classes[k], [Color.WHITE, 0])
		m.set_shader_parameter("sign_" + "abc"[k], s[1])
		m.set_shader_parameter("col_" + "abc"[k], s[0])
		_spark(s[0])
	var disc := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * WIDE
	disc.mesh = quad
	disc.material_override = m
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	disc.position = Vector3(0, 0.22, -0.72)
	if classes.size() < ItemDB.CLASSES.size():
		return
	var sheen := ShaderMaterial.new()
	sheen.shader = preload("res://shaders/world/hub_sheen.gdshader")
	for mi: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if mi.name == Outline.NODE_NAME:
			continue
		for s in mi.mesh.get_surface_count():
			var own := mi.get_active_material(s) as BaseMaterial3D
			if mi.get_surface_override_material(s) != null or own == null or own.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue                                   # (its baked outline, hidden)
			own = own.duplicate()
			own.next_pass = sheen
			mi.set_surface_override_material(s, own)


func _spark(c: Color) -> void:
	var p := CPUParticles3D.new()
	FX.shape(p, FX.PUFF, 0.045)
	p.amount = 26
	p.lifetime = 1.1
	p.local_coords = false
	p.gravity = Vector3.ZERO
	p.spread = 180.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.05
	p.color = c.lightened(0.25)
	add_child(p)
	_sparks.append(p)


func _process(delta: float) -> void:
	_t += delta
	for k in _sparks.size():
		var a := _t * 1.5 + TAU * k / _sparks.size()
		_sparks[k].position = Vector3(cos(a) * 0.78, sin(a * 2.0 + k) * 0.22 - 0.1, sin(a) * 0.62)
