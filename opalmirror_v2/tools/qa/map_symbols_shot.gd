extends SceneTree
## Pictures of the map with one of each symbol on it (real rooms, stand-in things): the corner view with the way on off its
## edge, and the full map. Usage: QA_OUT=<folder> xvfb-run -a godot --path . --rendering-driver opengl3
## --resolution 1920x1080 -s tools/qa/map_symbols_shot.gd
class Thing extends Node3D:
	var opened := false
	var used := false
	var awake := true
	var elite_traits: Array = []

var _f := 0


func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		var g = root.get_node("Game")
		g.player_class = "guardian"
		g.sandbox_ruin = true
		g.start_sandbox()
		g.god = true
	if _f == 60:
		_run()
	return false


func _thing(group: String, at: Vector3) -> Thing:
	var n := Thing.new()
	current_scene.add_child(n)
	n.global_position = at
	if group != "":
		n.add_to_group(group)
	return n


func _run() -> void:
	var out := OS.get_environment("QA_OUT")
	var map = get_first_node_in_group("HUD")._minimap
	var p = get_first_node_in_group("Player")
	for grp in ["Enemy", "Chest", "Workbench", "Merchant"]:
		for n in get_nodes_in_group(grp):
			n.remove_from_group(grp)
	var g := RuinGraph.new()
	g.boss_exit = true
	g.generate(7, 1002)
	map.setup_ruin(g, null, true)
	map.set_goal(g.exit)
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var rooms: Array = range(g.spaces.size()).filter(func(i): return i != g.exit)
	rooms.sort_custom(func(a, b): return g.spaces[a].center.distance_to(g.spaces[g.exit].center) > g.spaces[b].center.distance_to(g.spaces[g.exit].center))
	var home: Dictionary = g.spaces[rooms[1]]
	p.global_position = home.center
	var r: float = home.radius * 0.6
	for q: Array in [["Chest", -0.8, -0.6], ["Workbench", 0.8, -0.7], ["Merchant", -0.8, 0.8], ["Enemy", 0.7, 0.6], ["Enemy", 0.95, 0.3], ["Enemy", 0.4, 0.95]]:
		_thing(q[0], home.center + Vector3(q[1], 0, q[2]) * r)
	_thing("Enemy", home.center + Vector3(1.0, 0, 0.85) * r).elite_traits = ["x"]
	for i in rooms.slice(2):
		for k in 3:
			_thing("Enemy", g.spaces[i].center + Vector3.RIGHT.rotated(Vector3.UP, k * 2.1 + i) * g.spaces[i].radius * 0.5)
	await _shot(out + "/corner_boss.png")
	map.toggle_big()
	await _shot(out + "/full.png")
	map.toggle_big()
	map.portal = _thing("", g.spaces[g.exit].center)
	await _shot(out + "/corner_mirror.png")
	quit()


func _shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
