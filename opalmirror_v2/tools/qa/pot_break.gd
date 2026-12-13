## Break a row of pots on a stone floor and capture the burst: before, mid-air, settled.
##   godot --path . --fixed-fps 60 -s tools/qa/pot_break.gd -- <out_prefix>
## Writes <out_prefix>_0.png (intact), _1.png (0.12 s), _2.png (0.4 s), _3.png (settled),
## _4.png (close on the first pot's pieces).
## POTS=pot_jar_a,pot_urn_a picks the pots (default: one of each shape).
extends SceneTree

const DIR := "res://assets/models/props/"

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/pot_break"
	var names := OS.get_environment("POTS").split(",", false)
	if names.is_empty():
		names = PackedStringArray(["pot_jar_a", "pot_urn_a", "pot_flask_a", "pot_bowl_a", "pot_jar_b_worn"])
	var root := Node3D.new()
	get_root().add_child(root)
	var vp := get_root()
	vp.size = Vector2i(960, 540)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.02, 0.02, 0.025)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.3, 0.29, 0.33)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	# a floor and a back wall, both solid (layer 1, the world)
	for spec in [[Vector3(12, 0.2, 8), Vector3(0, -0.1, 0)], [Vector3(12, 3, 0.4), Vector3(0, 1.5, -1.6)]]:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = spec[0]
		cs.shape = bs
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		mi.mesh = bm
		var fm := StandardMaterial3D.new()
		fm.albedo_texture = load("res://assets/textures/ruin/floor_Ground103.png")
		fm.uv1_triplanar = true
		fm.uv1_world_triplanar = true
		fm.uv1_scale = Vector3.ONE / 4.0
		fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		mi.material_override = fm
		body.add_child(mi)
		body.position = spec[1]
		root.add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/props/clay.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	var pots: Array = []
	var x := -float(names.size() - 1) * 0.55
	for n in names:
		var ps := load(DIR + n + ".glb") as PackedScene
		var inst := ps.instantiate()
		var mesh: Mesh = (inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		inst.free()
		var shape := n.trim_suffix("_worn")
		var aabb := mesh.get_aabb()
		var pot := RuinPot.make(mesh, shape + "_frags", mat, maxf(aabb.size.x, aabb.size.z) * 0.5, aabb.size.y,
				shape.contains("jar") or shape.contains("urn"))
		root.add_child(pot)
		pot.position = Vector3(x, 0, 0)
		pots.append(pot)
		x += 1.1
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.48)
	light.light_energy = 2.4
	light.omni_range = 10.0
	light.position = Vector3(-1.2, 2.4, 1.0)
	light.shadow_enabled = true
	root.add_child(light)
	var cam := Camera3D.new()
	cam.fov = 70
	root.add_child(cam)
	await process_frame
	cam.look_at_from_position(Vector3(0, 1.25, 2.2), Vector3(0, 0.15, -0.3))
	cam.make_current()
	for i in 10:
		await physics_frame
	await _shot(vp, out + "_0.png")
	for p: RuinPot in pots:
		p.shatter(Vector3(0, 0, -2.5))      # pushed away from the camera, like being walked into
	for i in 7:
		await physics_frame
	await _shot(vp, out + "_1.png")
	for i in 17:
		await physics_frame
	await _shot(vp, out + "_2.png")
	for i in 240:
		await physics_frame
	await _shot(vp, out + "_3.png")
	# close up on where the first pot was: the settled pieces' broken edges
	var p0: Vector3 = (pots[0] as Node3D).global_position
	cam.look_at_from_position(p0 + Vector3(0.25, 0.75, 0.75), p0 + Vector3(0, 0.0, -0.1))
	await _shot(vp, out + "_4.png")
	print("POTBREAK saved ", out)
	quit()


func _shot(vp: Viewport, path: String) -> void:
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)

