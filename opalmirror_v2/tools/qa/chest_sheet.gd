extends SceneTree
## The seven chests side by side on the ruin's floor, at the world view's pixel size (960x540), with the game's
## outline. QA_ONE=gold: that chest alone, up close. QA_OPEN=1: lids up. QA_YAW=35 turns them.
## Usage: xvfb-run -a godot --path . --resolution 960x540 -s tools/qa/chest_sheet.gd -- /tmp/chests.png
const KEYS := ["floor", "bronze", "silver", "gold", "opal_bronze", "opal_silver", "opal_gold"]
var _f := 0


func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.035, 0.03, 0.045)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.52, 0.62)
	env.environment.ambient_light_energy = 0.55
	w.add_child(env)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 10)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = load("res://assets/textures/ruin/floor_Ground103.png")
	fm.uv1_triplanar = true
	fm.uv1_world_triplanar = true
	fm.uv1_scale = Vector3.ONE / 4.0
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	fl.material_override = fm
	w.add_child(fl)
	var one := OS.get_environment("QA_ONE")
	var open := OS.get_environment("QA_OPEN") != ""
	for i in KEYS.size():
		if one != "" and KEYS[i] != one:
			continue
		var m: Node3D = (load("res://assets/models/props/chest_%s.glb" % KEYS[i]) as PackedScene).instantiate()
		w.add_child(m)
		Outline.apply(m)
		if one == "":
			# the clear chests in columns, bronze to gold, the opal ones in front; the floor chest at the left
			m.position = Vector3(-2.85, 0, 0.0) if i == 0 else Vector3(-1.2 + ((i - 1) % 3) * 1.65, 0, -0.95 if i < 4 else 0.9)
		m.rotation_degrees.y = float(OS.get_environment("QA_YAW")) if OS.get_environment("QA_YAW") != "" else 22.0
		var lid := m.find_child("Lid", true, false) as Node3D
		if open:
			lid.rotation_degrees.x = -112.0
			var gl := OmniLight3D.new()
			gl.position = Vector3(0, 0.9, 0.25)
			gl.omni_range = 3.0
			gl.light_energy = 1.2
			gl.light_color = Color(1.0, 0.85, 0.5) if i < 4 else Color(0.62, 0.9, 1.0)
			m.add_child(gl)
	var key := OmniLight3D.new()                       # a torch up on the left, the lantern by the camera
	key.position = Vector3(-2.5, 2.8, 2.2)
	key.omni_range = 11.0
	key.light_energy = 3.0
	key.light_color = Color(1.0, 0.8, 0.58)
	key.shadow_enabled = true
	w.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.5, 1.8, 4.0)
	fill.omni_range = 9.0
	fill.light_energy = 1.3
	fill.light_color = Color(1.0, 0.93, 0.85)
	w.add_child(fill)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 50.0
	cam.look_at_from_position(Vector3(0, 1.35, 1.75) if one != "" else Vector3(-0.1, 2.35, 4.4), Vector3(0, 0.4, 0) if one != "" else Vector3(-0.1, 0.2, 0.0))
	cam.current = true


func _process(_d: float) -> bool:
	_f += 1
	if _f == 12:
		var a := OS.get_cmdline_user_args()
		root.get_texture().get_image().save_png(a[0] if a.size() > 0 else "/tmp/chests.png")
		quit()
	return false
