extends Node3D
## A Reflection waiting to be taken (notes/reflections.md): a shard of mirror over a worn plinth, its name on it, what it does once you
## stand by it. Interact takes it for the rest of the run. Rough: the art comes if the test works. No class_name: Dungeon preloads it.

const REACH := 2.0
const GLASS := Color(0.72, 0.88, 1.0)

var id := ""
var _inside := false
var _shard: MeshInstance3D
var _tags: Array = []
var _t := 0.0


func _ready() -> void:
	add_to_group("ReflectionStand")
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.30, 0.28, 0.31)
	stone.roughness = 1.0
	for part: Array in [[Vector3(0.72, 0.14, 0.72), 0.07], [Vector3(0.46, 0.62, 0.46), 0.45], [Vector3(0.62, 0.12, 0.62), 0.82]]:
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = stone
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position.y = part[1]
		add_child(mi)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = GLASS
	glass.metallic = 0.6
	glass.roughness = 0.15
	glass.emission_enabled = true
	glass.emission = GLASS * 0.45
	_shard = MeshInstance3D.new()
	_shard.mesh = _shard_mesh()
	_shard.material_override = glass
	add_child(_shard)
	var light := OmniLight3D.new()
	light.light_color = GLASS
	light.light_energy = 0.9
	light.omni_range = 3.5
	light.position = Vector3(0, 1.5, 0.4)
	add_child(light)
	for k in 2:
		var tag := ReadableLabel.new()
		tag.font_size = 12 if k == 0 else 10
		tag.color = GLASS if k == 0 else Color(0.9, 0.88, 0.94)
		tag.show_within = 18.0
		tag.full_size_at = 5.0
		tag.position.y = 2.2 - 0.26 * k
		add_child(tag)
		_tags.append(tag)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var near := SphereShape3D.new()
	near.radius = REACH
	area.add_child(_shape(near, 0.9))
	add_child(area)
	area.body_entered.connect(_on_body.bind(true))
	area.body_exited.connect(_on_body.bind(false))
	var body := StaticBody3D.new()                       # solid to you only, as chests are
	body.collision_layer = 64
	body.collision_mask = 0
	var solid := BoxShape3D.new()
	solid.size = Vector3(0.6, 0.9, 0.6)
	body.add_child(_shape(solid, 0.45))
	add_child(body)
	_name_it()


func _shape(shape: Shape3D, y: float) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = y
	return cs


func _on_body(b: Node3D, inside: bool) -> void:
	if b is Player:
		_inside = inside
		_name_it()


func _name_it() -> void:
	var d: Dictionary = Reflections.LIST[id]
	_tags[0].text = ("%s  %s" % [Game.key_name("interact"), d.name]) if _inside else d.name
	_tags[1].text = d.text if _inside else ""


func _process(delta: float) -> void:
	_t += delta
	_shard.position.y = 1.32 + 0.05 * sin(_t * 1.8)
	_shard.rotation.y = _t * 0.9
	if _inside and Game.interacted():
		take()


func take() -> void:
	var d: Dictionary = Reflections.LIST[id]
	Game.reflections[id] = true
	Sfx.play("part")
	FX.burst(get_parent(), global_position + Vector3.UP * 1.35, GLASS, 24, 3.5, 0.12, 0.0, 0.5)
	get_tree().call_group("HUD", "show_pickup", "%s: %s" % [d.name, d.text], GLASS)
	queue_free()


## A long broken splinter, faceted.
static func _shard_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var top := Vector3(0.04, 0.36, 0)
	var low := Vector3(-0.03, -0.3, 0)
	var rim := [Vector3(0.17, 0.06, 0), Vector3(0.03, 0.1, 0.05), Vector3(-0.15, -0.02, 0), Vector3(-0.02, 0.0, -0.05)]
	for i in 4:
		for v: Vector3 in [top, rim[(i + 1) % 4], rim[i], low, rim[i], rim[(i + 1) % 4]]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
