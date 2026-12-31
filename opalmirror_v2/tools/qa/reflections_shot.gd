extends SceneTree
## Not a pass/fail test: Reflections as you see them, a row a set and a column a moment after the strike lands.
## QA_SHOW="loosed_edge;loosed_edge,full_moon" (sets; "wake" lays a trail instead), QA_AT seconds, QA_GEM=burn, QA_PITCH degrees, QA_OUT the file.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 -s tools/qa/reflections_shot.gd
const ALL := "loosed_edge;full_moon;loosed_edge,full_moon;mirror_twin;loosed_edge,mirror_twin;domino;wake"
const EVERY := 170
var _f := 0
var _sheet: Image
var _show: PackedStringArray
var _at: PackedStringArray
var _foes: Array = []
var _hit := -1


func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	# only the frames before a picture are drawn (needs --fixed-fps; the game has no GPU particles)
	RenderingServer.render_loop_enabled = _f < 5 or _hit > 0 and Array(_at).any(func(a): return absi(_hit + roundi(float(a) * 60.0) - _f - 1) <= 1)
	if _f == 3:
		seed(5)
		game.player_class = "guardian"
		game.start_sandbox()
		game.god = true
	if _f < 160:
		if _f == 60:
			_show = _env("QA_SHOW", ALL).split(";")
			_at = _env("QA_AT", "0.05,0.15,0.3,0.5").split(",")
			_sheet = Image.create(640 * _at.size(), 360 * _show.size(), false, Image.FORMAT_RGB8)
			for n in get_nodes_in_group("Enemy"):
				n.free()
		return false
	var i := (_f - 160) / EVERY
	var k := (_f - 160) % EVERY
	if i >= _show.size():
		_sheet.save_png(_env("QA_OUT", "/tmp/reflections.png"))
		quit()
		return false
	var p = get_first_node_in_group("Player")
	var m = p.melee
	if k == 0:
		_hit = -1
		game.dev_reflections = {}
		for id in _show[i].split(","):
			game.dev_reflections[id] = true
		if _env("QA_GEM", "") != "":
			game.stats[_env("QA_GEM", "")] = 1.0
		_stage(p, _show[i].contains("domino"))
	if _show[i].contains("wake") and k == 60:
		p.camera.rotation.x = -0.3
		var c: Vector3 = _foes[0].global_position
		for n in 8:                                  # as if you had just run round the first one
			var a := Vector3(sin(n * 0.5), 0, cos(n * 0.5)) * 1.8
			var b := Vector3(sin(n * 0.5 + 0.5), 0, cos(n * 0.5 + 0.5)) * 1.8
			p.reflections._piece(c + a, c + b)
	elif k == 60 and not _show[i].contains("wake"):
		p.camera.rotation.x = deg_to_rad(float(_env("QA_PITCH", "-4.6")))
	if k == 62 and not _show[i].contains("wake"):
		m._end_now()
		m._perfect_next = true
		if _show[i].contains("refrain"):             # as if you had just struck out of this move (QA_MOVE: dash, air, slide)
			p.reflections._refrain = {"move": _env("QA_MOVE", "dash"), "mult": 1.0, "across": Vector3.UP, "left": 3}
		m._start_step()
	if k == EVERY - 1 and _hit < 0:
		print("no hit: ", _show[i])
	if k > 62 and _hit < 0 and (m._step_hit or _show[i].contains("wake")):
		_hit = _f
	if _hit > 0:
		for c in _at.size():
			if _f == _hit + roundi(float(_at[c]) * 60.0):
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				img.resize(640, 360, Image.INTERPOLATE_NEAREST)
				_sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * c, 360 * i))
	return false


func _stage(p, kill: bool) -> void:
	for e in _foes:
		if is_instance_valid(e):
			e.free()
	_foes.clear()
	var dun = get_first_node_in_group("Dungeon")
	var fwd: Vector3 = p._look_flat()
	var side := fwd.cross(Vector3.UP)
	for c in [[2.2, 0.0], [6.0, 0.6], [5.0, -2.4]]:
		var e = dun.ENEMY_SCENES["toad"].instantiate()
		dun.entities.add_child(e)
		dun.register_enemy(e, false)
		e.global_position = p.global_position + fwd * c[0] + side * c[1] + Vector3.DOWN * 0.9
		if kill and _foes.is_empty():
			e.health_component.health = 1.0
			e.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			e.make_dummy()
		_foes.append(e)
