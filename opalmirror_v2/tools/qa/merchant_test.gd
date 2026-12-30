extends SceneTree
## The merchant (Drayton, Dec 22 2026: the mirror trader).
## Usage: godot --headless --path . -s tools/qa/merchant_test.gd
##   shut far away; opens as you come near, turns to face you, and wraps up again when you leave
##   the wares are put away while the cloak covers them
##   the prompt is on the name tag, only in range; interact opens the shop; he bows only after a purchase
## With a display (xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 -s tools/qa/merchant_test.gd)
## and QA_OUT=<folder> it saves pictures on the way. QA_THEME=1: the rooms of that LevelTheme.
## QA_SEED and QA_CLASS change what he stocks.
var _p
var _m
var _hud
var _spot: Vector3
var _dir: Vector3
var _fail := false
var _f := 0


func _check(name: String, ok: bool, info: String = "") -> void:
	print("MERCHANT %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _physics_process(_d: float) -> bool:
	_f += 1
	var g = root.get_node_or_null("Game")
	if g: g.tree_rules = true
	if g == null:
		return false
	if _f == 3:
		seed(7)
		g.set_meta("ruin_seed", 7)
		if OS.get_environment("QA_THEME") != "":
			g.sandbox_theme = int(OS.get_environment("QA_THEME"))
		g.start_sandbox()
	if _f == 60:
		_run(g)
	if _f > 60 and _p and is_instance_valid(_m) and _dist > 0.0:
		_p.global_position = _spot + _dir * _dist + Vector3.UP * 1.0
		_p.velocity = Vector3.ZERO
		var to: Vector3 = _m.global_position + Vector3.UP * 1.45 - _p.camera.global_position
		(_p.get_node("Head") as Node3D).rotation.y = atan2(-to.x, -to.z)
		_p.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	return false


var _dist := 0.0


## One bonus replaced: you pay when you see the three, the rest of the item stays, and you can keep the old one.
func _reforge(g, s) -> void:
	var DB = load("res://scripts/Items/item_db.gd")
	g.floor_num = 5
	for slot in ["head", "gem", "armor", "boots"]:
		g.equipped[slot] = DB.make_item(slot, DB.table_for(slot).keys()[1], 4 if slot == "head" else 3, 5)
	g.equipped.haft = DB.make_item("haft", "bone", 0, 5)
	var it: Dictionary = g.equipped.head
	it.affixes[2] = {"id": "c_variety", "v": 8.0}          # (the longest line there is)
	var offer: Dictionary = s._offers.filter(func(o): return o.type == "reforge")[0]
	var price: int = offer.price
	g.coins = 200
	s._fill()
	s._buy(s._offers.find(offer))
	await process_frame
	_check("reforge lists what you wear that has a bonus", s.step == "item" and s.rows.size() == 4, "%d rows" % s.rows.size())
	await _shot("8_reforge_item")
	s.rows[0].button.pressed.emit()
	await process_frame
	_check("then its bonuses and the property", s.step == "line" and s.rows.size() == 4 and g.coins == 200)
	await _shot("9_reforge_bonus")
	var before: Dictionary = it.duplicate(true)
	s.rows[2].button.pressed.emit()
	await process_frame
	var had: Array = before.affixes.map(func(a): return a.id)
	var picks: Array = s._deal.picks
	_check("you pay and see three new ones", s.step == "pick" and picks.size() == 3 and g.coins == 200 - price and picks.all(func(p): return not p.id in had), str(picks))
	_check("the item waits for your choice, and the price has gone up", it == before and offer.price > price)
	await _shot("10_reforge_pick")
	s.rows[1].button.pressed.emit()
	await process_frame
	_check("only that bonus changes", it.affixes[1] == picks[1] and it.affixes[0] == before.affixes[0] and it.affixes[2] == before.affixes[2] and it.prop == before.prop and s.step == "wares")
	before = it.duplicate(true)
	s._go("line", {"offer": offer, "item": it})
	s.rows[0].button.pressed.emit()
	_check("a legendary's property can be replaced too", s._deal.picks.size() == 3 and not it.prop in s._deal.picks)
	await process_frame
	await _shot("11_reforge_property")
	s.back()
	_check("or keep the old one", it == before and s.step == "wares")
	g.coins = 0
	s._buy(s._offers.find(offer))
	_check("no coins, no reforge", s.step == "wares" and s._note.text == "Not enough coins")
	# every kind, rarity and floor: the options fit the item and differ from what's on it
	var bad := 0
	for i in 3000:
		var kind: String = ["head", "haft", "gem", "armor", "boots", "face", "flask"][i % 7]
		var x: Dictionary = DB.make_item(kind, DB.table_for(kind).keys()[0], 1 + randi() % 4, 1 + randi() % 6)
		for l in DB.reforge_lines(x):
			var o: Array = DB.reforge_options(x, l)
			bad += int(o.is_empty())
			if l != DB.PROP_LINE:
				for a in o:
					var slots: Array = DB.COMBO_AFFIXES[a.id].slots if DB.COMBO_AFFIXES.has(a.id) else DB.AFFIX_SLOTS.get(a.id, [kind])
					bad += int(x.affixes.any(func(b): return b.id == a.id) or not kind in slots)
	_check("what comes up always fits the item", bad == 0, "%d bad" % bad)


func _wait(t: float) -> void:
	await create_timer(t, false, true).timeout


func _shot(name: String) -> void:
	var out := OS.get_environment("QA_OUT")
	if out == "":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))


func _shown() -> bool:
	return _m.find_child("Ware0", true, false).visible


func _run(g) -> void:
	_p = get_first_node_in_group("Player")
	_hud = get_first_node_in_group("HUD")
	g.god = true
	for n in get_nodes_in_group("Enemy"):
		n.queue_free()
	# the longest clear line from where you start
	var o: Vector3 = _p.global_position
	var sp = _p.get_world_3d().direct_space_state
	var best := 0.0
	for i in 32:
		var d := Vector3.BACK.rotated(Vector3.UP, TAU * i / 32.0)
		var hit = sp.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 16.0, 1))
		var far: float = 16.0 if hit.is_empty() else o.distance_to(hit.position)
		if far > best:
			best = far
			_dir = -d
	_spot = o - _dir * minf(best - 1.5, 11.5) - Vector3.UP * 1.0
	var cls := OS.get_environment("QA_CLASS")            # (whose off-hand parts he may stock)
	if cls != "":
		g.player_class = cls
	seed(int(OS.get_environment("QA_SEED")) if OS.get_environment("QA_SEED") != "" else 7)
	_m = load("res://scripts/World/merchant.gd").new()
	_dist = 11.5
	_p.get_parent().add_child(_m)
	_m.global_position = _spot
	_m.rotation.y = atan2(_dir.x, _dir.z) + 1.2
	await _wait(0.6)
	_check("shut from far away", not _m.open and _m._anim.current_animation == "wrapped", "%.1f m of room" % best)
	_check("the wares are put away", not _shown())
	_dist = 6.5
	await _wait(0.1)
	_check("opens as you come near", _m.open and _m._anim.current_animation == "open")
	await _wait(0.45)
	await _shot("1_opening")
	await _wait(2.6)
	_check("then stands open", _m._anim.current_animation == "idle" and _shown())
	var off := absf(angle_difference(_m.rotation.y, atan2(_dir.x, _dir.z)))
	_check("facing you", off < 0.31, "%.2f rad off" % off)
	_check("every ware hangs in the cloak", _m._wares.size() == 4 and _m._wares.all(func(w): return not w[1].find_children("*", "MeshInstance3D", true, false).is_empty()), str(_m._wares.map(func(w): return w[0].label)))
	_check("no prompt out of reach", not "Trade" in _m._tag.text)
	await _shot("2_open")
	_dist = 2.0
	await _wait(0.3)
	_check("the prompt is on his name", "Trade" in _m._tag.text and _hud._prompt.text == "")
	await _shot("3_trade")
	await process_frame                                # (pressed at the start of a frame, before he looks for it)
	Input.action_press("interact")
	for i in 60:
		await process_frame
		if paused:
			break
	Input.action_release("interact")
	_check("interact opens the shop", _hud._shop_panel.visible and paused)
	for i in 6:                                        # (paused: the timers stand still)
		await process_frame
	if _hud._shop_panel._tw:
		_hud._shop_panel._tw.custom_step(5.0)
	await _shot("6_shop")
	var had: int = _m.offers.size()
	g.coins = 9999
	_hud._shop_panel._buy(0)
	await process_frame
	await process_frame
	_check("what you buy leaves its hook", _m.offers.size() == had - 1 and not _m._wares[0][1].visible and _m._wares[1][1].visible)
	await _shot("7_bought")
	await _reforge(g, _hud._shop_panel)
	_m._wares[0][1].visible = true
	_hud._shop_on_close = Callable()
	_hud._close_shop()
	await process_frame
	_check("no bow for nothing", _m._anim.current_animation == "idle")
	g.coins = 50
	_m._on_shop_closed(60)
	_dist = 3.0
	await _wait(1.0)
	_check("bows after a purchase", _m._anim.current_animation == "bow")
	await _shot("4_bow")
	_dist = 11.0
	await _wait(0.4)
	_check("wraps up when you leave", not _m.open and _m._anim.current_animation == "close")
	await _wait(1.8)
	_check("and waits", _m._anim.current_animation == "wrapped" and not _shown())
	_dist = 7.8
	await _wait(0.2)
	await _shot("5_shut")
	print("MERCHANT ", "FAILED" if _fail else "ALL PASS")
	quit(1 if _fail else 0)
