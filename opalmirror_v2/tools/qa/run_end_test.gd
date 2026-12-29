extends SceneTree
## The end of a run (Drayton, Dec 22 2026): the last floor's chest, the symbol, the mirror and the run log.
## Usage: godot --headless --path . -s tools/qa/run_end_test.gd
##   chest:   floor 6's clear chest shows the symbol of the learned path instead of loot, and wakes the mirror
##   symbol:  one mark per learned node plus the start, all joined; a click finishes the drawing, the next closes it
##   log:     the mirror ends the run and logs it once as won; a death is logged with its floor; leaving on floor 1 isn't
##   screen:  the log opens on the newest run, and Esc closes it
## Under xvfb (--rendering-driver opengl3 --resolution 2560x1440) it also saves pictures to QA_OUT (default /tmp/run_end).
## Prints one PASS/FAIL line per check. The log it writes is its own (user://runs_end_test.json).
const RunLog := preload("res://scripts/Important/run_log.gd")
var _g
var _fail := false
var _started := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("RUNEND %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _secs(t: float) -> void:
	await create_timer(t).timeout


func _save(what: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var out := OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/tmp/run_end"
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(3)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, what])


func _learn(tree_seed: int, keys: Array) -> void:
	_g.new_tree(tree_seed)
	_g.at_mirror = true
	_g.skill_points = 63
	for key: String in keys:
		for id: String in _g.tree.clusters[key]:
			_g.take_skill(id)
	_g.at_mirror = false


func _run() -> void:
	await _wait(3)
	_check("tests write their own log", RunLog.path == "user://runs_qa.json")
	RunLog.path = "user://runs_end_test.json"          # (another test may be running beside this one)
	DirAccess.remove_absolute(RunLog.path)

	_g.start_run_as("arcanist")
	await _wait(30)
	_g.to_menu()
	await _wait(10)
	_check("a run left on floor 1 isn't logged", RunLog.runs().is_empty())

	_g.start_run_as("grappler")                       # a real run that dies on floor 3
	await _wait(30)
	_g.floor_num = 3
	_learn(11, ["grappler", "jump"])
	_g.run_time = 754.0
	_g.note_string(50.0, 4)                           # a hit scores, then counts
	_g.note_string(50.0, 5)
	_g.note_string(80.0, 5)
	_g.note_string(400.0, 2)                          # a shorter combo that dealt more isn't the best one
	var p = get_first_node_in_group("Player")
	p.health_component._invuln = 0.0
	p.health_component.damage(Attack.new(1.0e6, null, 0.0))
	await _wait(5)
	var runs: Array = RunLog.runs()
	_check("a death is logged once, with its floor", runs.size() == 1 and runs[0].end == "died" and int(runs[0].floor) == 3
			and runs[0]["class"] == "grappler" and not runs[0].dev, str(runs.size()))
	_check("its best combo is the longest, with that combo's damage", int(runs[0].best_links) == 5 and int(runs[0].best_links_damage) == 80
			and int(runs[0].best_string) == 400)
	var end = get_first_node_in_group("HUD")._death_panel
	for i in 300:                                     # (it opens a moment after the death)
		if end.visible:
			break
		await process_frame
	_check("the end screen shows both, and no place with no other run", end.values["Best combo"] == "x5"
			and end.values["Combo damage"] == "80 damage" and end.values["Combo place"] == "", str(end.values))
	_check("a combo's place goes by count, then damage", RunLog.combo_place(6, 1.0) == 1 and RunLog.combo_place(5, 90.0) == 1
			and RunLog.combo_place(5, 70.0) == 2 and RunLog.combo_place(4, 999.0) == 2 and RunLog.combo_place(0, 0.0) == 0)
	var log_screen = load("res://scripts/UI/run_log_screen.gd")   # (a preload here would compile before the Game autoload exists)
	_check("places read right", log_screen.ordinal(2) == "2nd" and log_screen.ordinal(11) == "11th" and log_screen.ordinal(23) == "23rd"
			and log_screen.ordinal(112) == "112th")
	_g.to_menu()
	await _wait(10)

	_g.dev_floor = 6
	_g.start_run_as("guardian")
	await _wait(60)
	_g.next_floor()                                   # (floor 6 left uncleared: its mirror leads to the last boss's island)
	await _wait(120)
	_g.god = true
	var hud = get_first_node_in_group("HUD")
	if hud._skill_panel.visible:
		hud._close_skills()
	_learn(7, ["guardian", _g.tree.sockets[0], _g.tree.move_spots[2]])
	var dg = get_first_node_in_group("Dungeon")
	for i in 600:                                     # (Splitting copies and the boss's phases take a few goes)
		if dg._cleared:
			break
		for e in get_nodes_in_group("Enemy"):
			if not e.is_dead:
				e.health_component._invuln = 0.0
				e.health_component.damage(Attack.new(1.0e9, null, 0.0))
		await physics_frame
	await _secs(0.5)
	var chest = null
	for c in get_nodes_in_group("Chest"):
		if c.tier != "":
			chest = c
	_check("floor 6 is cleared, its chest is the last one and the mirror sleeps", dg._cleared and chest != null and chest.last
			and dg._portal != null and not dg._portal.awake)
	_check("the boss is noted", _g.bosses.size() == 1, str(_g.bosses))
	if chest == null:
		quit(1)
		return
	p = get_first_node_in_group("Player")
	p.global_position = chest.global_position + chest.global_transform.basis.z * 2.2 + Vector3.UP
	p.velocity = Vector3.ZERO
	await _secs(0.4)
	await _save("asleep")
	hud.show_symbol(chest)
	var scr = hud._symbol_screen
	_check("the chest opens on the symbol, with no loot to choose, and wakes the mirror", scr.visible and paused and chest.opened
			and chest.options.is_empty() and not hud._chest_screen.visible and dg._portal.awake)
	var d: Dictionary = scr.symbol.data
	_check("the symbol has every learned node and the start, all joined", d.nodes.size() == _g.skills.size() + 1
			and scr.symbol._depth.min() == 0 and d.links.size() >= _g.skills.size(), "%d nodes, %d links" % [d.nodes.size(), d.links.size()])
	await _secs(2.4)
	await _save("symbol_drawing")
	scr._on_go()
	_check("a click finishes the drawing", scr.visible and scr.symbol.progress == 1.0)
	await _save("symbol")
	scr._on_go()
	_check("another goes back to the game", not scr.visible and not paused and not hud._menu_open)
	await _secs(1.0)
	await _save("awake")
	_g.run_time = 2531.0
	_g.best_links = 3
	_g.best_links_damage = 60.0
	dg._on_exit_entered()
	await _wait(5)
	runs = RunLog.runs()
	_check("the mirror ends the run and logs it as won", hud._death_panel.visible and runs.size() == 2 and runs[0].end == "won"
			and int(runs[0].floor) == 6 and runs[0].dev and runs[0].symbol.nodes.size() == d.nodes.size() and not runs[0].gear.is_empty()
			and runs[0].floors.is_empty() and runs[0].bosses.size() == 1, str(runs.size()))
	_check("a shorter combo is second best", hud._death_panel.values["Combo place"] == "2nd best", str(hud._death_panel.values))
	await _save("end")
	hud._run_log.open()
	await _wait(3)
	var log_ = hud._run_log
	_check("the log opens on the newest run", log_.visible and log_._rows.size() == 2 and log_._sel == 0)
	await _save("log")
	log_._select(1)
	await _save("log_died")
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(3)
	_check("Esc closes the log and leaves the end screen", not log_.visible and hud._death_panel.visible)
	_g.to_menu()
	await _wait(10)
	_check("going to the menu logs nothing more", RunLog.runs().size() == 2)
	await _secs(0.5)
	await _save("menu")
	_g.go_hub()
	await _wait(30)
	hud = get_first_node_in_group("HUD")
	hud.show_run_log()
	await _wait(3)
	log_ = hud._run_log
	_check("the hub's book opens the log too", log_.visible and log_._rows.size() == 2)
	var move := InputEventMouseMotion.new()
	move.position = root.get_final_transform() * log_._gear.get_child(0).get_global_rect().get_center()
	move.global_position = move.position
	Input.parse_input_event(move)
	await _wait(3)
	_check("hovering a part shows its text", root.gui_get_hovered_control() == log_._gear.get_child(0)
			and not log_._tip._text.text.is_empty())           # (it hides again at once: the real cursor never moved)
	await _save("menu_log")
	DirAccess.remove_absolute(RunLog.path)
	quit(1 if _fail else 0)
