extends SceneTree
## Not a pass/fail test: elite and status looks (EnemyLooks) on real enemies standing in a row, as test dummies.
## QA_ENEMY: spawn key (default toad). QA_LOOKS: comma-separated looks, one enemy each (default every trait): a trait id,
## burn, poison, chill, frozen, shock, siphon, exposed, none; join several on one enemy with + and give a level after a colon
## (poison:3, chill:4, shielded:1 = hits left, hp:0.3 = health left). QA_OUT: file prefix (default /tmp/looks).
## QA_DIST: metres away (default by size). QA_MOVE=1: the enemies slide sideways (Swift's afterimage).
## QA_PERKS=toxic_flare,...: those skills on (Fusions change how two statuses look together).
## QA_LIGHT=1: a lamp on each. Prints the frame time too, to compare looks with none.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 -s tools/qa/looks_shot.gd
const TRAITS := ["swift", "bulwark", "volatile", "splitting", "vampiric", "frenzied", "shielded"]
const FIRST := 150
const SHOTS := [178, 190]
var _f := 0
var _t := 0
var _es: Array = []
var _side := Vector3.ZERO


func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d


func _process(delta: float) -> bool:
	_f += 1
	RenderingServer.render_loop_enabled = _f >= FIRST
	var game = root.get_node_or_null("Game")
	if _f == 3:
		seed(5)
		game.start_sandbox()
		game.god = true
	if _f == 90:
		for id in _env("QA_PERKS", "").split(",", false):
			game.dev_perks[id] = true
		_spawn()
	if _f > 140:
		for it in _es:
			_apply(it[0], it[1])
			if _env("QA_MOVE", "") != "":
				it[0].global_position += _side * 4.0 * delta * (1.0 if _f % 60 < 30 else -1.0)
	if _f == SHOTS[0] + 1:
		_t = Time.get_ticks_usec()
	if _f == SHOTS[1]:
		print("%s: %.1f ms a frame" % [_env("QA_LOOKS", "traits"), (Time.get_ticks_usec() - _t) / 1000.0 / (SHOTS[1] - SHOTS[0] - 1)])
	if _f in SHOTS:
		root.get_texture().get_image().save_png("%s_%d.png" % [_env("QA_OUT", "/tmp/looks"), _f])
	if _f > SHOTS[-1]:
		quit()
	return false


func _spawn() -> void:
	var dun = get_first_node_in_group("Dungeon")
	var p = get_first_node_in_group("Player")
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()
	var kind := _env("QA_ENEMY", "toad")
	var looks := _env("QA_LOOKS", ",".join(TRAITS)).split(",")
	var scene: PackedScene = dun.ENEMY_SCENES[kind]
	var cam: Camera3D = p.camera
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_side = fwd.cross(Vector3.UP).normalized()
	var gap := 0.0
	var dist := 0.0
	for i in looks.size():
		var e = scene.instantiate()
		if gap == 0.0:
			gap = maxf(e.body_radius * 2.0 + 0.75, 1.5)
			dist = float(_env("QA_DIST", str(maxf(e.body_height * 1.9, gap * looks.size() * 0.62))))
		dun.entities.add_child(e)
		dun.register_enemy(e, false)
		e.global_position = p.global_position + fwd * dist + _side * (i - (looks.size() - 1) * 0.5) * gap + Vector3.UP * (0.2 + e.hover_height)
		var traits: Array = []
		for w in looks[i].split("+"):
			if w.get_slice(":", 0) in TRAITS:
				traits.append(w.get_slice(":", 0))
		if not traits.is_empty():
			e.make_elite(traits)
		e.make_dummy()
		if _env("QA_LIGHT", "") != "":
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.93, 0.85)
			l.light_energy = 1.6
			l.omni_range = 5.0
			dun.entities.add_child(l)
			l.global_position = e.global_position - fwd * 2.2 + Vector3.UP * 2.6
		_es.append([e, looks[i]])
	cam.rotation.x = -0.03


## Holds each look at its level.
func _apply(e, looks: String) -> void:
	var s = e.status
	for w in looks.split("+"):
		var id := w.get_slice(":", 0)
		var k := float(w.get_slice(":", 1)) if ":" in w else -1.0
		match id:
			"burn":
				s.burn_dps = e.health_component.MaxHealth * (0.1 if k < 0.0 else k)
				s.burn_t = 3.0
				s._burn_age = 4.0
			"poison":
				s.poison_stacks = 10 if k < 0.0 else int(k)
				s.poison_t = 6.0
			"chill":
				s.chill_build = 4 if k < 0.0 else int(k)
				s.chill_t = 3.0
			"frozen":
				s.freeze_t = 0.8
			"shock":
				s.charge_t = 4.0
			"siphon":
				s.siphon_t = 4.0
				s.siphon_dps = 1.0
			"exposed":
				e.expose(2.0, true)
			"shielded":
				if k >= 0.0:
					e.shield_hits = int(k)
			"hp":
				e.health_component.health = e.health_component.MaxHealth * k
