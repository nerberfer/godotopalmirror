extends SceneTree
## Items in the world as 3D models: the healing draught, part drops, and the flask in your hand.
## Usage: godot --headless --path . -s tools/qa/loot_shot.gd
##   every kind of drop builds a model; a draught fills the flask; the flask shows while it's raised and hides the weapon; it drains;
##   its liquid sloshes as it comes up, settles, and stands lower with a dose gone
## With a display (xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 -s tools/qa/loot_shot.gd) and
## QA_OUT=<folder> it saves pictures. QA_CLASS=<class>: whose hands and drops.
const FLASKS := ["tonic", "deep", "draught", "quick"]
var _f := 0
var _p
var _bad := false
var _g


func _check(name: String, ok: bool, info := "") -> void:
	print("LOOT %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_bad = _bad or not ok


func _physics_process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		seed(7)
		_g = root.get_node("Game")
		_g.set_meta("ruin_seed", 7)
		if OS.get_environment("QA_CLASS") != "":
			_g.player_class = OS.get_environment("QA_CLASS")
		_g.start_sandbox()
	if _f == 40:
		_run()
	return false


func _shot(name: String) -> void:
	var out := OS.get_environment("QA_OUT")
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))


func _run() -> void:
	var db = load("res://scripts/Items/item_db.gd")
	_p = get_first_node_in_group("Player")
	_g.god = true
	for n in get_nodes_in_group("Enemy"):
		n.queue_free()
	var fwd: Vector3 = -(_p.get_node("Head") as Node3D).global_transform.basis.z
	var side := fwd.cross(Vector3.UP)
	var floor_at: Vector3 = _p.global_position - Vector3.UP
	var made := []
	var slow := 0.0
	var kinds: Array = db.drop_kinds().keys()
	for i in kinds.size():
		var d = load("res://scenes/pickups/part_drop.tscn").instantiate()
		d.item = db.make_item(kinds[i], db.table_for(kinds[i]).keys()[i % 4], i % 5, 1)
		var t := Time.get_ticks_usec()
		_p.get_parent().add_child(d)
		t = Time.get_ticks_usec() - t
		slow = maxf(slow, t / 1000.0)
		print("LOOT   %s built in %.1f ms" % [kinds[i], t / 1000.0])
		d.global_position = floor_at + fwd * (3.2 + 0.9 * (i % 2)) + side * (i - kinds.size() / 2.0) * 0.8
		made.append(d)
	_check("every drop has a model", made.all(func(d): return not d.icon.find_children("*", "MeshInstance3D", true, false).is_empty()), "slowest %.1f ms" % slow)
	_g.potions = 1
	var pot = load("res://scenes/pickups/potion.tscn").instantiate()
	pot.pop = false
	var t0 := Time.get_ticks_usec()
	_p.get_parent().add_child(pot)
	print("LOOT draught built in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	pot.magnet_range = 0.0
	pot.global_position = floor_at + fwd * 2.3 + Vector3.UP * 0.5
	await _wait(0.4)
	await _shot("drops")
	pot._on_body_entered(_p)
	_check("a draught fills the flask", _g.potions == 2)
	for d in made:
		d.queue_free()
	var vm = _p.viewmodel
	for ty in FLASKS:
		_g.equipped["flask"] = db.make_item("flask", ty, 0, 1)
		_g.recalc()
		_g.potions = 2
		_p._flask_up = true
		await _wait(0.12)
		var lean: float = vm._flask._lean.length()
		await _shot("raising_" + ty)
		await _wait(2.0 if ty == "tonic" else 0.5)
		if ty == "tonic":
			_check("the liquid sloshes, then settles", lean > 0.02 and vm._flask._lean.length() < 0.02, "%.3f > %.3f" % [lean, vm._flask._lean.length()])
			var level := func() -> float: return vm._flask._flask.find_child("Liquid", true, false).get_surface_override_material(0).get_shader_parameter("level")
			var two: float = level.call()
			_g.potions = 1
			await _wait(0.1)
			_check("a dose gone, it stands lower", level.call() < two - 0.01, "%.3f > %.3f" % [two, level.call()])
			_g.potions = 2
		_check("%s: raised, the weapon away" % ty, vm._flask.visible and vm._flask.get_child_count() > 0 and not vm._w3d.pivot.visible)
		await _shot("held_" + ty)
		if ty == "tonic":
			for u in [0.18, 0.5]:
				_g.stats.flask_drink = 1000.0                   # (so it stands still)
				_p._drink_t = 1000.0 * (1.0 - u)
				await process_frame
				await process_frame
				await _shot("swig_%d" % int(u * 100))
			_check("the cork is out for a swig", not vm._flask._cork.visible)
			_p._drink_t = 0.0
			_g.potions = 0
			await _wait(0.2)
			await _shot("empty")
	_p._flask_up = false
	await _wait(0.5)
	_check("put away, the weapon back", not vm._flask.visible and vm._w3d.pivot.visible)
	await _shot("away")
	print("LOOT ", "FAILED" if _bad else "ALL PASS")
	quit(1 if _bad else 0)


func _wait(t: float) -> void:
	await create_timer(t, false, true).timeout
