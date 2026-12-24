extends SceneTree
## Not a pass/fail test: the weapon's looks in motion (WeaponLooks). For each look it films the weapon at rest, then through a few
## swings, and saves every frame (look_000.png ...), a strip of the rest and one of the swings.
## QA_LOOKS: statuses joined with +, or Fusion names, comma-separated (default every status). QA_PIPS (default 4). QA_HEAD
## (default hatchet). QA_CLASS=guardian|arcanist|grappler films its off-hand instead (it blocks, casts or fires for the swings). QA_REST and QA_SWING: frames of each (default 24 and 32, at 30 a second). QA_OUT: folder (default /tmp/film).
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 30 -s tools/qa/weapon_looks_film.gd
const FIRST := 60
const SETTLE := 16                 # frames a look runs before it is filmed: particles need a moment
const BREAK := 45                  # frames between looks for the last combo to end (a weapon isn't rebuilt during one)
const BOX := Rect2i(0, 0, 1280, 720)
const COLS := 8
var _f := 0
var _i := 0
var _t := 0
var _looks: PackedStringArray
var _frames: Array = []


func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d


func _strip(from: int, to: int, path: String) -> void:
	var n := to - from
	var w := BOX.size.x / 2
	var h := BOX.size.y / 2
	var out := Image.create(w * COLS, h * ceili(float(n) / COLS), false, Image.FORMAT_RGB8)
	for i in n:
		var img: Image = _frames[from + i].duplicate()
		img.resize(w, h, Image.INTERPOLATE_NEAREST)
		out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(i % COLS * w, i / COLS * h))
	out.save_png(path)


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if _f == 3:
		seed(5)
		game.player_class = _env("QA_CLASS", "grappler")
		game.start_sandbox()
		game.god = true
	if _f == 40:
		for n in get_nodes_in_group("HUD"):
			n.visible = false
		game.equipped.head.type = _env("QA_HEAD", "hatchet")
		game.equipped.haft.type = "wood"
		_looks = _env("QA_LOOKS", "burn,poison,chill,charge,crit,blood").split(",")
		DirAccess.make_dir_recursive_absolute(_env("QA_OUT", "/tmp/film"))
	if _f == 50:
		for n in root.find_children("*", "", true, false):     # the weapon only: many times faster
			if n.get_script() != null and String(n.get_script().resource_path).ends_with("world_view.gd"):
				n.get_child(0).disable_3d = true
		RenderingServer.set_default_clear_color(Color(0.13, 0.10, 0.12))
	RenderingServer.render_loop_enabled = _f >= FIRST - 2 and _t >= 0
	if _f < FIRST:
		return false
	if _t < 0:
		_t += 1
		return false
	var rest := int(_env("QA_REST", "24"))
	var swing := int(_env("QA_SWING", "32"))
	var out := _env("QA_OUT", "/tmp/film")
	if _t == 0:
		_frames.clear()
		var row := _looks[_i]
		game.dev_looks = {}
		game.dev_off_looks = {}
		game.dev_perks = {}
		var T: Script = game.tree.get_script()
		for key: String in T.FUSIONS:
			if T.perk_id(T.FUSIONS[key][0]) == row:
				game.dev_perks[row] = true
				row = key
		for st in row.split("+"):
			(game.dev_looks if _env("QA_CLASS", "") == "" else game.dev_off_looks)[st] = int(_env("QA_PIPS", "4"))
		game.recalc()
	elif _t > SETTLE:
		var img := root.get_texture().get_image().get_region(BOX)
		img.convert(Image.FORMAT_RGB8)
		_frames.append(img)
		img.save_png("%s/%s_%03d.png" % [out, _looks[_i], _frames.size() - 1])
	if _t >= SETTLE + rest:
		if (_t - SETTLE - rest) % 14 == 0:
			Input.action_press("attack")
		elif (_t - SETTLE - rest) % 14 == 2:
			Input.action_release("attack")
	if _env("QA_CLASS", "") != "":
		Input.action_release("attack")
		if _t >= SETTLE + rest and _t < SETTLE + rest + 20:
			Input.action_press("block")
		else:
			Input.action_release("block")
	_t += 1
	if _frames.size() >= rest + swing:
		_strip(0, rest, "%s/%s_rest.png" % [out, _looks[_i]])
		_strip(rest, rest + swing, "%s/%s_swing.png" % [out, _looks[_i]])
		Input.action_release("attack")
		_i += 1
		_t = -BREAK
		if _i >= _looks.size():
			quit()
	return false
