class_name WaterPool
extends Node3D
## Standing water you wade through: you and walking enemies go slower while your feet are in it (RuinGrotto's stepping stones).
## Dashes and jumps are as strong as ever. (Untyped player: checks build floors without the game running.)

const WADE := 0.55               # of your running speed
const FOE := 0.35                # slower, for walking enemies

var poly := PackedVector2Array() # its outline (world xz), over everything in it: what stands out of the water isn't in it
var level := 0.0                 # the water's height


func setup(outline: PackedVector2Array, y: float) -> void:
	poly = outline
	level = y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in idx.size():
		var v := poly[idx[k]]
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(v.x, y, v.y))
	var top := MeshInstance3D.new()
	top.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.34, 0.36, 0.72)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.12
	m.metallic_specular = 0.6
	top.material_override = m
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top.top_level = true
	add_child(top)


func holds(feet: Vector3) -> bool:
	return feet.y < level - 0.05 and feet.y > level - 3.0 and Geometry2D.is_point_in_polygon(Vector2(feet.x, feet.z), poly)


func _physics_process(_delta: float) -> void:
	var p = get_tree().get_first_node_in_group("Player")
	if p != null:
		var in_it := holds(p.global_position + Vector3.DOWN * p.FEET)
		if in_it:
			p.wade = WADE
			set_meta("wet", true)
		elif has_meta("wet"):
			p.wade = 1.0
			remove_meta("wet")
	for e: Node3D in get_tree().get_nodes_in_group("Enemy"):
		if e.has_method("apply_slow") and not e.flying and holds(e.global_position + Vector3.UP * 0.1):
			e.apply_slow(FOE, 0.2)


func _exit_tree() -> void:
	var p = get_tree().get_first_node_in_group("Player")
	if p != null and has_meta("wet"):
		p.wade = 1.0
