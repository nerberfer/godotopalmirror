extends SceneTree
## Not a pass/fail test: the skill tree's skills at their moment, out in the world (SkillMoments, and the looks they give an
## enemy), one row each and a column per moment in time. QA_SHOW: which (default all, below), QA_AT: seconds after it
## happens (default 0.1,0.25,0.5), QA_OUT the file.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 -s tools/qa/skill_moments_shot.gd
const ALL := "earthshaker,skyfall,searing_crescendo,sanguine_crescendo,avalanche,sweeping_slide,conflagration,contagion,undertow," \
		+ "executioner,flashpoint,brittle_bones,retribution,meat_hook,chain_gang,absolute_zero,bottomless,capacitor,overcharge," \
		+ "standing_ovation,steady_hands,white_heat"
const EVERY := 60
const LOOK_DOWN := {"earthshaker": -0.42, "searing_crescendo": -0.3, "sanguine_crescendo": -0.3, "sweeping_slide": -0.3, "undertow": -0.2}
var _f := 0
var _sheet: Image
var _show: PackedStringArray
var _at: PackedStringArray
var _toads: Array = []


func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if _f == 3:
		seed(5)
		game.player_class = "grappler"
		game.start_sandbox()
		game.god = true
	if _f == 60:
		_show = _env("QA_SHOW", ALL).split(",")
		_at = _env("QA_AT", "0.1,0.25,0.5").split(",")
		_sheet = Image.create(640 * _at.size(), 360 * _show.size(), false, Image.FORMAT_RGB8)
		for n in get_nodes_in_group("Enemy"):
			n.free()
	var i := (_f - 100) / EVERY
	var k := (_f - 100) % EVERY
	var want := -1
	for c in _at.size():
		if _f >= 100 and k == 10 + roundi(float(_at[c]) * 60.0):
			want = c
	RenderingServer.render_loop_enabled = want >= 0 or _f < 5 or k + 1 in Array(_at).map(func(a): return 10 + roundi(float(a) * 60.0))
	if _f < 100:
		return false
	if i >= _show.size():
		_sheet.save_png(_env("QA_OUT", "/tmp/skill_moments.png"))
		quit()
		return false
	var p = get_first_node_in_group("Player")
	if k == 0:
		game.dev_perks = {_show[i]: true}
		_stage(p)
		p.camera.rotation.x = LOOK_DOWN.get(_show[i], 0.0)
	if k == 10:
		_go(_show[i], p, _toads[0], _toads[1])
	if want >= 0:
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img = img.get_region(Rect2i(160, 90, 960, 540)) if OS.get_environment("QA_ZOOM") != "" else img
		img.resize(640, 360, Image.INTERPOLATE_NEAREST)
		_sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * want, 360 * i))
	return false


func _stage(p) -> void:
	for e in _toads:
		if is_instance_valid(e):
			e.free()
	_toads.clear()
	var dun = get_first_node_in_group("Dungeon")
	var fwd: Vector3 = p._look_flat()
	var side := fwd.cross(Vector3.UP)
	for c in ([[3.6, -1.4], [3.6, 1.4]] if _show[(_f - 100) / EVERY] in ["chain_gang", "overcharge", "conflagration", "capacitor", "firestorm", "superconductor", "galvanic", "blood_circuit"] else [[3.0, -0.7], [4.6, 1.5]]):
		var e = dun.ENEMY_SCENES["toad"].instantiate()
		dun.entities.add_child(e)
		dun.register_enemy(e, false)
		e.global_position = p.global_position + fwd * c[0] + side * c[1] + Vector3.UP * 0.1
		e.make_dummy()
		_toads.append(e)


func _go(id: String, p, a, b) -> void:
	var M: Script = p.skill_fx.Moments
	root.get_node("Game").dev_perks = {id: true}
	var par: Node3D = p.get_parent()
	var feet: Vector3 = p.global_position + Vector3.DOWN * (p.FEET - 0.05)
	var at: Vector3 = p.skill_fx._cut_at(a)
	match id:
		"earthshaker": M.crack(par, feet, 3.0)
		"skyfall": M.crack(par, a.floor_point(), 4.0)
		"searing_crescendo": M.ring(par, feet, 4.0, M.FIRE)
		"sanguine_crescendo": M.ring(par, feet, 4.0, M.BLOOD)
		"avalanche": M.ring(par, a.floor_point(), 4.0, M.ICE)
		"sweeping_slide": M.sweep(par, feet, p._look_flat(), 2.8, 60.0)
		"conflagration": M.crawl(par, a.floor_point(), b.floor_point())
		"contagion": M.glob(par, a.center(), b.center())
		"undertow": M.drag(par, a.floor_point(), feet)
		"executioner": M.execute(par, at, a.body_height)
		"flashpoint": M.burst_cut(par, at, M.FIRE)
		"brittle_bones": M.burst_cut(par, at, M.ICE)
		"retribution": M.shockwave(par, p.global_position + p.fwd_point(0.8), a.center())
		"meat_hook":
			M.stick(a, p.viewmodel.hook_model(), p.global_position, 4.0)
		"chain_gang": M.chain(par, a, b, 0.7)
		"absolute_zero":
			a.apply_chill(0.3, 5.0)
			a.status.freeze_chilled()
		"bottomless":
			a.status.add_poison(10, 0.1)
			b.status.add_poison(24, 0.1)
		"capacitor":
			a.status.add_charge()
			b.status.add_charge()
			b.status.stored = 999.0
		"overcharge":
			var S: Script = a.status.get_script()
			for j in 2:
				S.arc(null if j == 0 else a, a if j == 0 else b, 0.1, p, {}, S.C_CHARGE, j * 4)
		"firestorm", "superconductor", "galvanic", "blood_circuit":        # Fusions, each through its own trigger
			a.apply_burn(20.0, 5.0)
			if id != "firestorm":
				a.status.burn_t = 0.0
			b.status.add_charge()
			if id == "superconductor":
				b.apply_chill(0.3, 4.0)
			if id == "galvanic":
				b.status.add_poison(3, 0.1)
			a.status.get_script().arc(a, b, 1.0, p, {})
		"toxic_flare", "boiling_blood", "melting_point":
			a.apply_burn(60.0, 5.0)
			a.status._burn_age = 4.0
			if id == "toxic_flare":
				a.status.add_poison(8, 0.1)
			if id == "boiling_blood":
				a.status.add_siphon(1.0)
		"lightning_rod": a.expose(2.0)
		"weak_point":
			a.status.add_poison(6, 0.1)
			a.expose(2.0)
		"leech":
			a.status.add_poison(10, 0.1)
			a.status.add_siphon(1.0)
		"open_vein":
			a.expose(3.0)
			a.status.add_siphon(1.0)
		"winter_heart", "steam_burst", "faultline", "numbing_venom":
			a.apply_burn(20.0, 5.0)
			if id != "steam_burst":
				a.status.burn_t = 0.0
			if id == "numbing_venom":
				a.status.add_poison(8, 0.1)
			for j in 2 if id == "numbing_venom" else 5:
				a.apply_chill(0.3, 4.0)
		"standing_ovation": get_first_node_in_group("HUD").milestone(20, 2)
		"steady_hands": get_first_node_in_group("HUD").beat_held()
		"white_heat":
			a.apply_burn(50.0, 5.0)
			p.melee.streak = 8
			p.melee._spell_time = 5.0
