extends SceneTree
## Enemies that ask for the hook, with real input: each is put into the attack a pull tears it out of (Enemy.hook_open), hooked and
## held, wherever the hook lands. It must come out of it, Exposed and dragged your way, and the grapple strike must land on it. A tap
## still flies you in, and an enemy that is only winding up is pulled without losing its attack.
## QA_SHOT=<folder> (with xvfb-run and --rendering-driver opengl3): a picture before, at the catch, and after. QA_LOG=1 prints each.
## godot --headless --path . --fixed-fps 60 -s tools/qa/grapple_catch_test.gd
const AT := Vector3(0, 100, 0)
const CASES := [["dune_burrower", "Burrow"], ["toad_leaper", "Hop"], ["sand_scarab", "Dive"], ["geodeback", "ShellSpin"],
		["opalbuster", "Charge"], ["crystal_wisp", ""]]
var _failed := false
var _game = null
var _p = null
var _m = null
var _hits: Array = []


func _initialize() -> void:
	_run()


func _check(label: String, ok: bool, more: String = "") -> void:
	print("CATCH ", "PASS " if ok else "FAIL ", label, " ", more)
	_failed = _failed or not ok


func _shot(what: String) -> void:
	var out := OS.get_environment("QA_SHOT")
	if out != "":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(out)
		root.get_texture().get_image().save_png("%s/%s.png" % [out, what])
		await physics_frame                      # (a key pressed right after drawing is never "just pressed")


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _aim(at: Vector3) -> void:
	var to: Vector3 = at - _p.camera.global_position
	_p.head.rotation.y = atan2(-to.x, -to.z)
	_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _spawn(kind: String, far: float):
	for e in get_nodes_in_group("Enemy"):
		e.free()
	Input.action_release("block")
	Input.action_release("attack")
	_p.release_grapple_for_strike()
	_m.cancel()
	_m.lose_combo()
	_p.global_position = AT
	_p.velocity = Vector3.ZERO
	_p.hook_charges = 1
	_hits.clear()
	var e = load("res://scenes/enemies/%s.tscn" % kind).instantiate()
	get_first_node_in_group("Dungeon").add_child(e)
	e.global_position = AT + Vector3(0, -0.95, -far)
	await _ticks(20)
	e.global_position = AT + Vector3(0, e.global_position.y - AT.y, -far)
	return e


func _run() -> void:
	await _ticks(3)
	_game = root.get_node("Game")
	_game.player_class = "grappler"
	_game.start_sandbox()
	await _ticks(50)
	_p = get_first_node_in_group("Player")
	_m = _p.melee
	_m.landed.connect(func(hit): _hits.append(hit.move))
	_game.god = true
	_game.stats.damage = 1.0
	var b := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	var c := CollisionShape3D.new()
	c.shape = box
	b.add_child(c)
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.mesh.size = box.size
	b.add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	b.add_child(sun)
	root.add_child(b)
	b.global_position = AT + Vector3.DOWN * 1.5
	for k: Array in CASES:
		var e = await _spawn(k[0], 11.0)
		e.health_component.set_max(1.0e6, 1.0e6)
		var ab = null
		if k[1] != "":
			ab = e.state_machine.get_node(k[1])
			e.state_machine.transition_to(k[1])
		var t := 0
		while t < 300 and not (e.hook_open() and (k[1] != "Burrow" or e.distance_to_player() < 8.0)):
			await physics_frame
			_aim(e.hook_point())
			t += 1
		if t >= 300:
			_check("%s opens to the hook" % k[0], false)
			continue
		await _ticks(6)
		_aim(e.hook_point())
		_p._update_grapple(0.0)
		_check("%s: the crosshair says so" % k[0], _p._aims_catch() or not e.hook_open())
		await _shot(k[0] + "_1")
		Input.action_press("block")
		var from: float = e.distance_to_player()
		var was: float = _p.health_component.health
		var caught := -1
		for i in 40:
			await physics_frame
			_aim(e.center())
			if _p._hook_state == "hold" and caught < 0:
				caught = i
				await _shot(k[0] + "_2")
				break
		await _ticks(14 if k[0] != "geodeback" else 62)
		var out: bool = caught >= 0 and e.state_machine.current_state != ab and e.exposed() and not e.unstoppable and not e.is_under()
		_aim(e.center())
		await _shot(k[0] + "_3")
		_check("%s: torn out of it, Exposed" % k[0], out, "hooked after %d frames, %s" % [caught, e.state_machine.current_state.name])
		for i in 90:
			await physics_frame
			_aim(e.center())
			if i == 16:
				Input.action_release("block")
			if _hits.is_empty() and i % 2 == 0 and e.distance_to_player() < 4.5:
				Input.action_press("attack")
			else:
				Input.action_release("attack")
			if i == 40:
				_check("%s: %.1f m off, now %.1f" % [k[0], from, e.distance_to_player()], e.distance_to_player() < 5.0, "y %.1f" % (e.global_position.y - AT.y))
		_check("%s: the grapple strike lands" % k[0], not _hits.is_empty() and _hits[0] == "grapple", str(_hits))
		_check("%s: it goes on after that" % k[0], not e.is_dead and absf(e.global_position.y - AT.y) < 4.0)
	# a tap flies you to it all the same; a wind-up isn't cut
	var e = await _spawn("toad_leaper", 9.0)
	e.state_machine.transition_to("Hop")
	await _ticks(10)
	_check("a wind-up is not open to it", not e.hook_open())
	_aim(e.center())
	Input.action_press("block")
	await _ticks(30)
	Input.action_release("block")
	_check("pulled in its wind-up, it still leaps", e.state_machine.current_state.name == "Hop", e.state_machine.current_state.name)
	quit(1 if _failed else 0)
