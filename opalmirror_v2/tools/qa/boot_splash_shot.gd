extends SceneTree
## Makes assets/ui/boot_splash.png, what the window shows while the game itself starts: the title screen as it first comes up, without its
## saves, the loading mirror empty. Run it again when the title or the loading mirror changes.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 -s tools/qa/boot_splash_shot.gd
var _started := false


func _process(_d: float) -> bool:
	if not _started and root.get_node_or_null("Game") != null:
		_started = true
		_run()
	return false


func _run() -> void:
	root.get_node("Game").loading.forced = true
	await process_frame
	change_scene_to_file("res://scenes/main_menu.tscn")
	await process_frame
	await process_frame
	current_scene._saves.visible = false
	current_scene.set_process(false)
	for m: ShaderMaterial in current_scene._title_mats:
		m.set_shader_parameter("sheen", 0.0)
	current_scene._wait.get_child(0).material.set_shader_parameter("fill", 0.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("res://assets/ui/boot_splash.png")
	quit()
