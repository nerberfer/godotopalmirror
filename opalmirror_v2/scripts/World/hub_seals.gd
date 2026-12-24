class_name HubSeals
extends Node3D
## Three round sockets in the front of a boss's pedestal in the hub, one a class: each fills with that class's symbol once it has
## beaten the boss (Drayton, Dec 23 2026, picked these over flames, pennants and the ring of light they replaced). With every
## class, a band of opal runs round the pedestal and an opal sheen over the figure.

const APART := 0.345
const FRONT := 0.44              # how far out the pedestal's face is
const HEIGHT := 0.485
const RADIUS := 0.165
const SIGNS := "res://assets/textures/hub/class_signs.png"      # side by side, in ItemDB.CLASSES' order (tools/hub/class_signs.py)
const LIGHT := {"guardian": Color(1.0, 0.36, 0.22), "grappler": Color(0.5, 0.95, 0.3), "arcanist": Color(0.7, 0.45, 1.0)}


## `won`: the classes that have beaten it.
func setup(won: Array, figure: Node3D) -> void:
	var k := 0
	for id: String in ItemDB.CLASSES:
		_socket(id, k, id in won)
		k += 1
	if won.size() == ItemDB.CLASSES.size():
		_opal(figure)


func _socket(id: String, k: int, filled: bool) -> void:
	var many := ItemDB.CLASSES.size()
	var at := Vector3((k - (many - 1) * 0.5) * APART, HEIGHT, FRONT)
	var glow: Color = LIGHT.get(id, Color.WHITE)
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color(0.62, 0.45, 0.2) if filled else Color(0.2, 0.17, 0.17)
	rim.metallic = 0.3 if filled else 0.0
	rim.roughness = 0.6
	_disc(at, RADIUS, 0.05, rim)
	var well := StandardMaterial3D.new()
	well.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	well.albedo_color = glow.darkened(0.82) if filled else Color(0.07, 0.05, 0.06)
	_disc(at + Vector3.BACK * 0.003, RADIUS * 0.85, 0.052, well)
	if not filled:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = load(SIGNS)
	m.uv1_scale = Vector3(1.0 / many, 1, 1)
	m.uv1_offset = Vector3(float(k) / many, 0, 0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var sign_ := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * RADIUS * 1.5
	sign_.mesh = quad
	sign_.material_override = m
	add_child(sign_)
	sign_.position = at + Vector3.BACK * 0.034
	_lamp(at + Vector3.BACK * 0.25, glow, 0.8, 0.8)


func _disc(at: Vector3, r: float, deep: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = deep
	c.radial_segments = 12
	mi.mesh = c
	mi.material_override = m
	add_child(mi)
	mi.position = at
	mi.rotation.x = PI * 0.5


func _opal(figure: Node3D) -> void:
	var band := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.15, 0.045, 0.9)
	band.mesh = box
	var bm := ShaderMaterial.new()
	bm.shader = preload("res://shaders/world/hub_opal_band.gdshader")
	band.material_override = bm
	add_child(band)
	band.position.y = 0.745
	_lamp(Vector3(0, 0.75, 0.9), Color(0.75, 0.9, 1.0), 1.0, 1.8)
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


func _lamp(at: Vector3, c: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	add_child(l)
	l.position = at
