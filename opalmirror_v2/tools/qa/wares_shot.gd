extends SceneTree
## Every item as the model the merchant hangs in his cloak (scripts/World/ware_model.gd), on one sheet.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 -s tools/qa/wares_shot.gd   (QA_OUT=<file.png>)
## QA_YAW: degrees to turn them all. Headless it only checks that every item an offer can hold has a model.
const COLS := 13
const KINDS := ["head", "haft", "gem", "armor", "boots", "face", "rim", "emblem", "hook", "chain", "glove", "staff", "scroll", "flask"]
var _f := 0
var _bad := 0


func _process(_d: float) -> bool:
	_f += 1
	if _f == 2:
		_build()
	if _f == 6:
		if DisplayServer.get_name() != "headless":
			var out := OS.get_environment("QA_OUT")
			root.get_viewport().get_texture().get_image().save_png(out if out != "" else "user://wares.png")
		print("WARES ", "FAILED" if _bad else "ALL PASS")
		quit(1 if _bad else 0)
	return false


func _build() -> void:
	var wm = load("res://scripts/World/ware_model.gd")
	var db = load("res://scripts/Items/item_db.gd")
	var all := [["potion", ""]]
	for k in KINDS:
		for t in db.table_for(k):
			all.append([k, t])
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.36, 0.14, 0.1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.68, 0.62)
	env.environment.ambient_light_energy = 0.6
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.1
	w.add_child(sun)
	var rows := ceili(all.size() / float(COLS))
	for i in all.size():
		var it: Node3D = wm.build(all[i][0], all[i][1])
		w.add_child(it)
		var meshes := it.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty():
			_bad += 1
			print("WARES FAIL no model: ", all[i])
		it.position = Vector3((i % COLS - (COLS - 1) / 2.0) * 0.42, ((rows - 1) / 2.0 - i / COLS) * 0.72 + 0.3, 0)
		it.rotation_degrees.y = float(OS.get_environment("QA_YAW"))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = rows * 0.72 + 0.1
	cam.position = Vector3(0, 0, 4)
	w.add_child(cam)
	cam.make_current()
