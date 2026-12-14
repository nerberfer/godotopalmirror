extends Node3D
# Renders the burrower inside a real ruin floor (new generator, Sandstone Halls).
const OUT := "/tmp/om/shots/"
var cam: Camera3D

func _ready():
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(1152, 648)
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://_om_preview/jobs.json"))
	var cfg: Dictionary = jobs[0]
	Game.sandbox = true
	Game.sandbox_ruin = true
	Game.ruin_rooms = int(cfg.get("rooms", 5))
	Game.sandbox_theme = 0
	Game.set_meta("ruin_seed", int(cfg.get("seed", 7)))
	Game.set_meta("fog_off", not bool(cfg.get("fog", false)))      # the knee-deep ground fog (off by default)
	var d: Node = (load("res://scenes/dungeon.tscn") as PackedScene).instantiate()
	add_child(d)
	for i in 90:
		await get_tree().physics_frame
	for e in get_tree().get_nodes_in_group("Enemy") + get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	for c in d.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var bright: float = float(cfg.get("bright", 1.0))       # 1.0: the game's own light (the head lamp does the rest)
	for we in d.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = we.environment
		env.ambient_light_energy *= bright
		env.tonemap_exposure *= sqrt(bright)
	# a mid-sized room, a clear spot on its floor (big enough for the worm), and a camera direction with a clear view
	var space := get_world_3d().direct_space_state
	var rooms: Array = []
	for sp in d.ruin.spaces:
		if sp.purpose != "passage" and float(sp.radius) > 6.0:
			rooms.append(sp)
	rooms.sort_custom(func(x, y): return absf(float(x.radius) - 11.0) < absf(float(y.radius) - 11.0))
	seed(int(cfg.get("seed", 7)))
	var ground := Vector3.INF
	var yaw := 0.0
	var offs := Vector3(cfg.cam[0], cfg.cam[1], cfg.cam[2])
	for sp in rooms:
		for k in 6:
			var g: Vector3 = d._clear_spot(sp.center, float(sp.radius) * 0.35, sp.center.y + 1.5, 1.8)
			if g == Vector3.INF:
				continue
			for ai in 12:
				var a := ai * TAU / 12.0
				var ok := true
				for probe in [offs, offs * 0.5, Vector3(-3, 1.0, 0), Vector3(2, 1.0, 0), Vector3(0, 1.0, -2.5), Vector3(0, 3.2, 0)]:
					var p: Vector3 = g + probe.rotated(Vector3.UP, a)
					var q := PhysicsRayQueryParameters3D.create(g + Vector3.UP * 1.2, p, 1)
					if not space.intersect_ray(q).is_empty():
						ok = false
						break
				if ok:      # and nothing between the camera and the worm's whole footprint
					var cp: Vector3 = g + offs.rotated(Vector3.UP, a)
					for tgt in [Vector3(-3.2, 0.4, 0.4), Vector3(1.6, 0.4, 0.4), Vector3(-1, 0.4, 2.5), Vector3(0.5, 0.4, 2.0), Vector3(-1, 2.6, 0), Vector3(2.8, 1.2, 0), Vector3(-2.8, 1.2, 0), Vector3(2.2, 1.2, 2.2), Vector3(-2.2, 1.2, 2.2)]:
						var q2 := PhysicsRayQueryParameters3D.create(cp, g + tgt.rotated(Vector3.UP, a), 1)
						if not space.intersect_ray(q2).is_empty():
							ok = false
							break
				if ok:
					ground = g; yaw = a
					break
			if ground != Vector3.INF:
				break
		if ground != Vector3.INF:
			print("room radius ", sp.radius, " ground ", ground, " yaw ", rad_to_deg(yaw))
			break
	var scn: Node3D = (load("res://_om_preview/" + String(cfg.get("model", "dune_burrower")) + ".glb") as PackedScene).instantiate()
	add_child(scn)
	scn.global_position = ground + Vector3.UP * float(cfg.get("lift", 0.0))     # flying enemies hover
	var base_pos := scn.global_position
	var player = get_tree().get_first_node_in_group("Player")
	if player:
		player.global_position = ground + Vector3(0, 1.1, 30)
		player.process_mode = Node.PROCESS_MODE_DISABLED
	cam = Camera3D.new(); cam.fov = float(cfg.get("fov", 75.0)); add_child(cam); cam.current = true
	# the game lights enemies with the player's head lamp (player.tscn: Head/Camera3D/SpotLight3D); copy it onto this camera
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(0.845465, 0.654641, 0.369617)
	lamp.spot_range = 8.06742
	lamp.spot_angle = 58.572
	lamp.position = Vector3(0, -0.277168, 0.0940579)
	cam.add_child(lamp)
	var ap: AnimationPlayer = scn.find_children("*", "AnimationPlayer", true, false)[0]
	for job in jobs:
		cam.global_position = ground + Vector3(job.cam[0], job.cam[1], job.cam[2]).rotated(Vector3.UP, yaw)
		cam.look_at(ground + Vector3(job.look[0], job.look[1], job.look[2]).rotated(Vector3.UP, yaw))
		for f in job.frames:
			ap.play(f[0]); ap.seek(f[1], true); ap.pause()
			scn.rotation_degrees.y = f[3] + rad_to_deg(yaw)
			if f.size() > 6:      # optional travel: [dx, dy, dz] from the model's spot, in the view's frame
				scn.global_position = base_pos + Vector3(f[4], f[5], f[6]).rotated(Vector3.UP, yaw)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OUT + f[2] + ".png")
	get_tree().quit()
