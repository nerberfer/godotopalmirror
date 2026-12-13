## Render a row of props on a stone floor under torchlight, at the game's pixel size.
##   PROPS="bone_long_s_a,bone_rib_a" PROP_TEX=bone godot --path . -s tools/qa/prop_sheet.gd -- <out.png> [near]
## Props come from assets/models/props/<name>.glb; PROP_TEX picks assets/textures/props/<tex>.png.
extends SceneTree

const DIR := "res://assets/models/props/"

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/props.png"
	var near := args.size() > 1 and args[1] == "near"
	var names := OS.get_environment("PROPS").split(",", false)
	var tex := OS.get_environment("PROP_TEX")
	var root := Node3D.new()
	get_root().add_child(root)
	var vp := get_root()
	vp.size = Vector2i(960, 540)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.02, 0.02, 0.025)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.25, 0.24, 0.28)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	# floor in the ruin's stone
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 8)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = load("res://assets/textures/ruin/floor_Ground103.png")
	fm.uv1_triplanar = true
	fm.uv1_world_triplanar = true
	fm.uv1_scale = Vector3.ONE / 4.0
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	fl.material_override = fm
	root.add_child(fl)
	var mat := StandardMaterial3D.new()
	if tex != "":
		mat.albedo_texture = load("res://assets/textures/props/%s.png" % tex)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	if tex == "clay":
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED     # (pots are thin walls: their breaks show both sides)
	# lay them out in rows, spaced by size
	var x := -1.3 if near else -4.5
	var z := 0.0
	var row_w := 2.6 if near else 9.0
	for n in names:
		var ps := load(DIR + n + ".glb") as PackedScene
		if ps == null:
			push_error("missing " + n)
			continue
		var inst := ps.instantiate() as Node3D
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = mat
		var w := _width(inst)
		if x + w > row_w * 0.5:
			x = -row_w * 0.5
			z += 0.32 if near else 0.55
		inst.position = Vector3(x + w * 0.5, 0, z)
		root.add_child(inst)
		x += w + 0.25
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = 2.2
	light.omni_range = 9.0
	light.position = Vector3(-1.5, 2.3, -1.2)
	light.shadow_enabled = true
	root.add_child(light)
	var cam := Camera3D.new()
	cam.fov = 75
	root.add_child(cam)
	await process_frame
	# near: crouched-ish and close; far: standing eye height, a few metres off
	var eye := Vector3(0, 0.75, z * 0.5 + 0.95) if near else Vector3(0, 2.1, z * 0.5 + 2.8)
	cam.look_at_from_position(eye, Vector3(0, 0, z * 0.5))
	cam.make_current()
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	print("PROPS saved ", out)
	quit()


func _width(n: Node3D) -> float:
	var aabb := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	return aabb.size.x
