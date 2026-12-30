extends SceneTree
## The workbench (Drayton, Dec 23 2026; since Dec 24 any item of a kind gives to any other, whichever is stronger).
## Usage: godot --headless --path . -s tools/qa/workbench_test.gd
##   every move between two items keeps the rules (kind, strength, rarity limits, no bonus twice, one added gem effect)
##   one bench on every floor from the third, in the exit room or by it, never in a boss's pit, and you can walk to it from a doorway
##   the screen: pick, look, make; stepping back changes nothing; the old item is gone; the bench works once
## Env: QA_FLOORS="2,3,4,5,6"  QA_SEEDS=4. With a display (xvfb-run -a godot --path . --rendering-driver opengl3
## --resolution 1920x1080 -s tools/qa/workbench_test.gd) and QA_OUT=<folder> it saves pictures.
var _f := 0
var _bad := 0
var _g
var _d: Node


func _check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		_bad += 1
	print("WORKBENCH %s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _process(_dt: float) -> bool:
	_f += 1
	if _f == 3:
		_g = root.get_node("Game")
		_g.tree_rules = true
		_run()
	return false


func _run() -> void:
	_rules()
	var last: Node = null
	var floors := (OS.get_environment("QA_FLOORS") if OS.get_environment("QA_FLOORS") != "" else "2,3,4,5,6").split(",")
	var seeds := int(OS.get_environment("QA_SEEDS")) if OS.get_environment("QA_SEEDS") != "" else 4
	for s in seeds:
		for fl in floors:
			if last:
				last.queue_free()
				await process_frame
				await process_frame
			last = await _floor(int(fl), 6000 + s)
	if int(floors[floors.size() - 1]) >= 3:
		await _screen()
	print("WORKBENCH ", "FAILED" if _bad else "ALL PASS")
	quit(1 if _bad else 0)


func _rules() -> void:
	seed(3)
	var DB = load("res://scripts/Items/item_db.gd")
	var wrong := {}
	var done := 0
	for i in 20000:
		var kind: String = ["head", "haft", "gem", "armor", "boots", "face"][i % 6]
		var types: Array = DB.table_for(kind).keys()
		var a: Dictionary = DB.make_item(kind, types.pick_random(), randi() % 4, 1 + randi() % 6)
		var b: Dictionary = DB.make_item(kind, types.pick_random(), randi() % 5, 1 + randi() % 6)
		for m in DB.transfer_moves(a):
			if kind == "gem" and i % 4 == 0 and not DB.transfer_lines(a, m, b).is_empty() and b.type != "ruby":      # (one with an added effect already)
				var r: Dictionary = DB.make_item("gem", "ruby", 0, 1)
				for l in DB.transfer_lines(r, DB.GEM_LINE, b).slice(0, 1):
					DB.transfer_apply(r, DB.GEM_LINE, b, l)
			for l in DB.transfer_lines(a, m, b):
				done += 1
				var x: Dictionary = b.duplicate(true)
				DB.transfer_apply(a, m, x, l)
				var ids: Array = x.affixes.map(func(q): return q.id)
				for id in ids:
					if ids.count(id) > 1:
						wrong["twice"] = id
					if int(x.rarity) < int(DB.AFFIX_RARE.get(id, {}).get("min_rarity", 0)):
						wrong["too rare"] = id
				if x.rarity != b.rarity or x.ilvl != b.ilvl or x.get("prop", "") != b.get("prop", "") or x.affixes.size() != maxi(b.affixes.size(), 1):
					wrong["item"] = [a, b]
				if DB.gem_types(x).size() > 2 or (kind == "gem" and m == DB.GEM_LINE and not a.type in DB.gem_types(x)):
					wrong["gem"] = [a, b]
				if (x.type != b.type or not DB.item_roles(a).keys().any(func(t): return DB.item_roles(x).has(t))):
					wrong["status"] = [a, b]
	_check("every move keeps the rules", wrong.is_empty() and done > 1000, "%d moves %s" % [done, wrong])
	_gem_effects(DB)


## An added effect works in the weapon and in every off-hand, as strong as the gem it is on.
func _gem_effects(DB) -> void:
	var topaz := {"kind": "gem", "type": "topaz", "rarity": 1, "ilvl": 1, "affixes": [{"id": "c_shock", "v": 30.0}]}
	var mala := {"kind": "gem", "type": "malachite", "rarity": 2, "ilvl": 3, "affixes": [{"id": "c_mend", "v": 4.0}]}
	DB.transfer_apply(topaz, DB.GEM_LINE, mala, 0)
	var eq: Dictionary = DB.starting_kit("guardian")
	eq.gem = mala
	var st: Dictionary = DB.compute_stats(eq, {})
	_check("a malachite with a topaz's effect poisons and shocks", mala.type == "malachite" and st.poison > 0.0 and absf(st.charge - 0.25 * 1.22) < 0.001)
	_check("and both are among its statuses", DB.item_themes(mala).keys().size() == 2 and DB.item_status_lines(mala, "sgem").size() == 2 and DB.item_status_lines(mala).size() == 2, DB.affix_text(mala.affixes[0]))
	var tip: String = DB.tooltip_bb(mala, eq, {}, true, true)
	_check("its tooltip names both", "Hits poison" in tip and "Hits shock" in tip)
	for c: Array in [["guardian", "sgems"], ["grappler", "hgems"], ["arcanist", "mgems"]]:
		eq = DB.starting_kit(c[0])
		eq.sgem = mala
		_check("both work in the off-hand: " + c[0], DB.compute_stats(eq, {})[c[1]] == ["malachite", "topaz"])


func _floor(fl: int, seed_: int) -> Node:
	seed(seed_)
	_g.sandbox = false
	_g.new_run()
	_g.floor_num = fl
	_g.dev_run = true
	_g.god = true
	_g.set_meta("ruin_seed", seed_)
	var inst: Node = load("res://scenes/game_root.tscn").instantiate()
	_d = inst.get_node("WorldView/WorldViewport/Dungeon")
	root.add_child(inst)
	current_scene = inst
	for i in 25:
		await process_frame
	var name := "floor %d seed %d" % [fl, seed_]
	var benches := get_nodes_in_group("Workbench").filter(func(b): return inst.is_ancestor_of(b))
	if fl < 3:
		_check(name, benches.is_empty(), "no bench yet")
		return inst
	if benches.size() != 1 or _d.ruin == null:
		_check(name, false, "%d benches" % benches.size())
		return inst
	var b: Node3D = benches[0]
	var room := -1
	for i in _d.ruin.spaces.size():
		if Geometry2D.is_point_in_polygon(Vector2(b.global_position.x, b.global_position.z), _d.ruin.spaces[i].poly):
			room = i
	var steps := _steps(room)
	var stand: Vector3 = b.global_position + b.global_transform.basis.z * 1.3
	var walk: bool = room >= 0 and _d._walks_out(stand, _d.ruin.spaces[room])
	_check(name, room >= 0 and steps <= 2 and (_d._boss == "" or room != _d.ruin.exit) and walk, "%s, %d rooms from the exit%s, %s" % [
			_d.ruin.spaces[room].kind, steps, " (boss)" if _d._boss != "" else "", "walks to a doorway" if walk else "cut off"])
	return inst


func _steps(room: int) -> int:
	var far := {_d.ruin.exit: 0}
	var line: Array = [_d.ruin.exit]
	for i in line:
		for l in _d.ruin.links:
			if i in [l.a, l.b]:
				var to: int = l.b if l.a == i else l.a
				if not far.has(to):
					far[to] = far[i] + 1
					line.append(to)
	return far.get(room, 99)


func _screen() -> void:
	var hud = get_first_node_in_group("HUD")
	var b: Node3D = get_nodes_in_group("Workbench").filter(func(n): return current_scene.is_ancestor_of(n))[0]
	var p = _d.player
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	for i in _g.bag.size():
		_g.bag[i] = null
	for s in ["armor", "boots", "face", "rim", "emblem", "haft"]:
		_g.equipped[s] = null
	var old := {"kind": "head", "type": "hatchet", "rarity": 1, "ilvl": 1, "affixes": [{"id": "c_fin_ignite", "v": 40.0}]}
	var better := {"kind": "head", "type": "maul", "rarity": 3, "ilvl": 5, "affixes": [{"id": "c_finisher", "v": 25.0}, {"id": "c_beat", "v": 9.0}, {"id": "c_dash", "v": 22.0}]}
	var gem := {"kind": "gem", "type": "malachite", "rarity": 1, "ilvl": 1, "affixes": []}
	var ruby := {"kind": "gem", "type": "ruby", "rarity": 2, "ilvl": 4, "affixes": [{"id": "c_shock", "v": 30.0}]}
	_g.equipped.head = old
	_g.equipped.haft = {"kind": "haft", "type": "wood", "rarity": 0, "ilvl": 1, "affixes": []}
	_g.equipped.gem = gem
	_g.bag[2] = better
	_g.bag[4] = ruby
	_g.recalc()
	p.set_physics_process(false)
	p.velocity = Vector3.ZERO
	var out: Vector3 = b.global_transform.basis.z
	for shot: Array in [["1_far", 3.6, 0.9], ["2_near", 1.7, 0.0]]:
		p.global_position = b.global_position + out * shot[1] + b.global_transform.basis.x * shot[2] + Vector3.UP * 1.05
		var to: Vector3 = b.global_position + Vector3.UP * 0.95 - p.camera.global_position
		(p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
		p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
		for i in 20:
			await physics_frame
		await _shot(shot[0])
	_check("the prompt is on its name", "Combine items" in b._tag.text)
	await process_frame
	Input.action_press("interact")
	for i in 60:
		await process_frame
		if paused:
			break
	Input.action_release("interact")
	var s = hud._bench_panel
	_check("interact opens it", s.visible and paused)
	if s._tw:
		s._tw.custom_step(5.0)
	var cell := func(it) -> Button: return s.cells.filter(func(c): return is_same(c.item, it))[0].button
	await _shot("3_open")
	_check("all you have is there; what can't be combined is dim and says why", s.cells.size() == 6 and s._usable(better) and s._usable(ruby) and not s._usable(old) and not s._usable(gem) and "No other weapon head" in s._why(old), s._why(old))
	cell.call(old).pressed.emit()
	_check("a dim item can't be picked", s.item == null)
	var pick := func(from, m) -> Button: return s.picks.filter(func(q): return is_same(q.old, from) and q.move == m)[0].button
	cell.call(better).pressed.emit()
	_check("the better head goes first, with every effect it could get", is_same(s.item, better) and s.picks.size() == 1 and is_same(s.picks[0].old, old) and not s.make.visible)
	await _shot("4_item")
	pick.call(old, 0).pressed.emit()
	_check("then the effect", is_same(s.old, old) and s.lines.size() == 3 and s.make.visible)
	s.lines[1].button.pressed.emit()
	await _shot("5_ready")
	_check("the result is shown, nothing changed yet", s.finished().affixes[1].id == "c_fin_ignite" and is_same(_g.equipped.head, old) and better.affixes[1].id == "c_beat")
	s.back()
	_check("Esc takes the last choice back first", s.old == null and is_same(s.item, better) and s.visible)
	s.back()
	_check("then the item", s.item == null and s.visible)
	cell.call(ruby).pressed.emit()
	pick.call(gem, -2).pressed.emit()
	var both: Dictionary = s.finished()
	_check("a gem gains the effect and stays what it is", both.type == "ruby" and both.affixes[0].id == "g_malachite" and ruby.affixes[0].id == "c_shock")
	await _shot("6_gem")
	var many: Array = []
	for t in ["topaz", "sapphire", "emerald"]:
		many.append({"kind": "gem", "type": t, "rarity": 1, "ilvl": 1, "affixes": [{"id": "c_shock", "v": 45.0}]})
		_g.bag[8 + many.size()] = many[-1]
	var top := {"kind": "gem", "type": "amethyst", "rarity": 4, "ilvl": 6, "prop": "prism", "affixes": [{"id": "c_weak", "v": 60.0}, {"id": "c_encore_mend", "v": 6.0}, {"id": "g_ruby", "v": 1.0, "rarity": 4, "ilvl": 6}]}
	_g.bag[13] = top
	s.open()
	s._tw.custom_step(5.0)
	cell.call(top).pressed.emit()
	pick.call(many[0], -2).pressed.emit()
	_check("a second gem effect takes the first one's place", s.line == 2 and s.finished().type == "amethyst")
	await _shot("7_full")
	for i in [9, 10, 11, 13]:
		_g.bag[i] = null
	s.open()
	s._tw.custom_step(5.0)
	cell.call(better).pressed.emit()
	pick.call(old, 0).pressed.emit()
	s.lines[1].button.pressed.emit()
	s.make.pressed.emit()
	await process_frame
	var a: Dictionary = better.affixes[1]
	_check("the better head is worn with the status, as strong as its level allows", is_same(_g.equipped.head, better) and a.id == "c_fin_ignite" and absf(a.v - 40.0 * 1.32) < 0.01, str(a))
	_check("the old one is gone, the rest stays", not _g.owned().any(func(e): return is_same(e[1], old)) and _g.bag_count() == 1 and is_same(_g.equipped.gem, gem))
	_check("back in the game, the bench used", not s.visible and not paused and b.used and not b._tag.visible)
	for i in 4:
		await process_frame
	await _shot("8_made")
	for i in 90:
		await process_frame
	await _shot("9_after")


func _shot(name: String) -> void:
	var out := OS.get_environment("QA_OUT")
	if out == "":
		return
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
