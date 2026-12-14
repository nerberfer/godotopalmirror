extends Node3D
# Preview renderer: Sandstone-ish room, torch light, fog, 480x270.
const OUT := "/tmp/opal_shots/"
var cam: Camera3D
var room := []
var env: Environment

func _tri(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex; m.albedo_color = tint
	m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE / 1.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST; m.roughness = 0.95
	return m

func _region(r: Rect2i) -> Texture2D:
	var img := Image.load_from_file("res://tileset_atlas.png")
	return ImageTexture.create_from_image(img.get_region(r))

func _ready():
	DirAccess.make_dir_recursive_absolute(OUT)
	var we := WorldEnvironment.new(); env = Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.01, 0.008, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.5); env.ambient_light_energy = 0.8
	env.fog_enabled = true; env.fog_light_color = Color(0.05, 0.04, 0.09); env.fog_density = 0.045
	we.environment = env; add_child(we)
	var floor_m := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(14, 0.2, 14)
	floor_m.mesh = pm; floor_m.position.y = -0.1; floor_m.material_override = _tri(_region(Rect2i(64, 0, 64, 64)), Color(1, 0.92, 0.8)); add_child(floor_m); room.append(floor_m)
	var wall := MeshInstance3D.new(); var wm := BoxMesh.new(); wm.size = Vector3(14, 6, 0.5)
	wall.mesh = wm; wall.position = Vector3(0, 3, -3.2); wall.material_override = _tri(_region(Rect2i(0, 0, 64, 64)), Color(1, 0.92, 0.8)); add_child(wall); room.append(wall)
	var torch := OmniLight3D.new(); torch.light_color = Color(1.0, 0.62, 0.3); torch.light_energy = 2.2
	torch.omni_range = 9; torch.position = Vector3(-1.2, 2.2, 1.8); torch.shadow_enabled = true; add_child(torch); room.append(torch)
	var fill := OmniLight3D.new(); fill.light_color = Color(0.6, 0.55, 0.9); fill.light_energy = 0.6
	fill.omni_range = 8; fill.position = Vector3(2.5, 1.5, 2.5); add_child(fill); room.append(fill)
	cam = Camera3D.new(); cam.fov = 75; add_child(cam)
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://jobs.json"))
	for job in jobs:
		var scn: Node3D = (load("res://models/%s.glb" % job.model) as PackedScene).instantiate()
		add_child(scn)
		scn.position = Vector3(job.get("x", 0.0), 0, 0)
		scn.rotation_degrees.y = job.get("yaw", 0.0)
		var ap: AnimationPlayer = scn.find_children("*", "AnimationPlayer", true, false)[0] if scn.find_children("*", "AnimationPlayer", true, false).size() else null
		var others := []
		for extra in job.get("extra", []):
			var e: Node3D = (load("res://models/%s.glb" % extra.model) as PackedScene).instantiate()
			add_child(e); e.position = Vector3(extra.x, 0, extra.get("z", 0.0)); e.rotation_degrees.y = extra.get("yaw", 0.0)
			others.append(e)
			var eap = e.find_children("*", "AnimationPlayer", true, false)
			if eap.size(): eap[0].play(extra.anim); eap[0].seek(extra.get("t", 0.0), true); eap[0].pause()
		var studio: bool = job.get("studio", false)
		for r in room: r.visible = not studio
		env.background_color = Color(0.725, 0.682, 0.604) if studio else Color(0.01, 0.008, 0.015)
		env.ambient_light_color = Color(1, 1, 1) if studio else Color(0.42, 0.36, 0.5)
		env.ambient_light_energy = 1.0 if studio else 0.8
		env.fog_enabled = not studio
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL if studio else Camera3D.PROJECTION_PERSPECTIVE
		cam.size = job.get("ortho", 3.0)
		cam.position = Vector3(job.cam[0], job.cam[1], job.cam[2])
		cam.look_at(Vector3(job.look[0], job.look[1], job.look[2]))
		var frames: Array = job.get("frames", [[job.get("anim", ""), job.get("t", 0.0), job.name]])
		for f in frames:
			if ap and f[0] != "":
				ap.play(f[0]); ap.seek(f[1], true); ap.pause()
			if f.size() > 3: scn.rotation_degrees.y = f[3]
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OUT + f[2] + ".png")
		scn.queue_free()
		for e in others: e.queue_free()
		await get_tree().process_frame
	get_tree().quit()
