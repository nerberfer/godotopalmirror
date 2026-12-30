extends SceneTree
## Bakes the enemy menu's portraits (practice_screen.gd) into assets/ui/portraits, from each enemy's own scene in its idle pose:
##   xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/qa/portraits.gd
## Run it after changing an enemy's looks, then --import, and commit the pictures with their .import files.

const SIZE := 240                # smooth on a 1440p screen (the menu shows them 36 units wide)
const WIDE := 288                # the first look, to find where its edges are
const EDGE := 1.08


func _initialize() -> void:
	await process_frame
	var game := root.get_node("Game")
	var practice: GDScript = load("res://scripts/World/practice.gd")
	var all: Array = [practice.DUMMY]
	for r: Array in practice.roster():
		all += r[1] + r[2]
	game.progress = {"killed": all}
	game.practice = {"foe": "", "head": "sword"}
	var s = load("res://scripts/UI/practice_screen.gd").new()
	root.add_child(s)
	s.visible = true
	s._stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/portraits"))
	for id: String in all:
		var cam: Camera3D = s._cam
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 64.0
		s._stage.size = Vector2i(WIDE, WIDE)
		s._stand(id)
		for i in 10:
			await process_frame
		var edges: Rect2 = s._stage.get_texture().get_image().get_used_rect()
		var tall := 2.0 * cam.near * tan(deg_to_rad(32.0))           # then only that part of the view
		var off := edges.get_center() / WIDE - Vector2.ONE * 0.5
		cam.set_frustum(tall * maxf(edges.size.x, edges.size.y) / WIDE * EDGE, Vector2(off.x, -off.y) * tall, cam.near, cam.far)
		s._stage.size = Vector2i(SIZE, SIZE)
		for i in 4:
			await process_frame
		var img: Image = s._stage.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.save_png("res://assets/ui/portraits/%s.png" % id)
		print(id, " ", img.get_used_rect())
	quit()
