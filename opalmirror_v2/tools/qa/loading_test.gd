extends SceneTree
## Loading as the game does it (the other tests build everything at once): the title screen is in use before its hall stands and a save
## picked early opens once it does; every way into a place is under the loading screen, paused and off the clock, and
## comes out running with everything in it; the boss bar never shows without a boss.
## Usage: godot --headless --path . -s tools/qa/loading_test.gd        prints each load's time and its longest frame
var _g
var _started := false
var _fail := false
var _last := 0
var _longest := 0
var _stray := false


func _process(_d: float) -> bool:
	var now := Time.get_ticks_msec()
	_longest = maxi(_longest, now - _last)
	_last = now
	for n in root.find_children("*", "BossBar", true, false):
		_stray = _stray or n.is_visible_in_tree() and n.boss == null
	if not _started and root.get_node_or_null("Game") != null:
		_g = root.get_node("Game")
		_started = true
		_run()
	return false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("LOADING %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_g.loading.forced = true
	await _wait(1)
	var t := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/main_menu.tscn")
	await _wait(3)
	var menu = current_scene
	var used := 0
	_longest = 0
	while menu.world == null:
		used += 1
		await process_frame
	_check("the menu runs while the game is read", used > 20, "%d frames, longest %d ms" % [used, _longest])
	menu._pick(1)
	_check("a save picked early waits", menu._gone < 0.0 and _g.slot == 0)
	while not menu._built:
		await process_frame
	_check("then it opens", menu._gone >= 0.0 and _g.slot == 1 and _g.hub, "%d ms" % (Time.get_ticks_msec() - t))
	while is_instance_valid(menu):
		await process_frame
	var place := get_first_node_in_group("Dungeon")
	_check("you are in the hall", current_scene.is_ancestor_of(place) and not get_first_node_in_group("Player").held and get_first_node_in_group("Hub").figures.size() == 9)
	for way: String in ["start_run", "next_floor", "replay_floor", "go_hub", "go_practice", "restart_run", "start_sandbox"]:
		t = Time.get_ticks_msec()
		_longest = 0
		_g.call(way)
		var was: float = _g.run_time
		_check("%s: covered at once" % way, _g.loading.up and _g.loading.visible and paused)
		while _g.loading.up:
			if _g.run_time > was + 0.02:
				_check("%s: no clock runs" % way, false, str(_g.run_time))
				break
			await process_frame
		var said: String = _g.loading._where.text
		_check("%s: says where to" % way, said == {"start_run": "Floor 1", "next_floor": "Floor 2", "replay_floor": "Floor 2", "go_hub": "The hub", "start_sandbox": "Test floor"}.get(way, "Combat practice"), said)
		place = get_first_node_in_group("Dungeon")
		var pl = get_first_node_in_group("Player")
		_check("%s: stands" % way, place.standing and not paused and pl.global_position.y > pl.safe_min_y, "%d ms, longest frame %d ms, %d enemies" % [Time.get_ticks_msec() - t, _longest, get_nodes_in_group("Enemy").size()])
		await create_timer(0.6).timeout
		_check("%s: the screen is gone" % way, not _g.loading.visible and pl.alive and pl.is_on_floor())
	_check("no boss bar without a boss", not _stray)
	print("LOADING %s" % ["FAILED" if _fail else "ALL PASS"])
	quit(1 if _fail else 0)
