extends SceneTree
## The full map (M) stays on screen however much of a floor is explored: lays out seeded floors of
## every size, all revealed, and checks the sheet, its frame and the "M to close" line fit the screen.
## QA_SEEDS=4 floors per size. QA_OUT=path saves the map of the tallest floor (needs xvfb, without --headless).
## Usage: godot --headless --path . -s tools/qa/map_fit_test.gd
var _f := 0
var _map
var _worst: RuinGraph
var _shrunk := 0
var _bad := 0
var _n := 0


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.player_class = "guardian"
		game.sandbox_ruin = true
		game.start_sandbox()
		game.god = true
	if _f == 60:
		_check()
	if _f == 75:
		if OS.get_environment("QA_OUT") != "":
			root.get_texture().get_image().save_png(OS.get_environment("QA_OUT"))
		var ok := _bad == 0 and _shrunk > 0       # (no floor too big for scale 1 = nothing was tested)
		print("%s map_fit_test: %d floors, %d drawn below scale 1, %d off screen" % ["PASS" if ok else "FAIL", _n, _shrunk, _bad])
		quit(0 if ok else 1)
	return false


func _check() -> void:
	var hud = get_first_node_in_group("HUD")
	_map = hud._minimap
	_map.toggle_big()
	var seeds := int(OS.get_environment("QA_SEEDS")) if OS.get_environment("QA_SEEDS") != "" else 4
	var tallest := 0.0
	for rooms in range(6, 15):
		for sd in seeds:
			var g := RuinGraph.new()
			g.boss_exit = true
			g.generate(rooms, 1000 + sd)
			_map.setup_ruin(g, null, true)
			var span: Vector2 = _map._explored().size
			var k: float = _map._full_scale(span)
			# the frame reaches 3 px outside the sheet, the "M to close" line 16 px below it
			var r: Rect2 = _map.get_global_transform() * _map._full_panel().grow_individual(3, 3, 3, 16)
			_n += 1
			if k < 1.0:
				_shrunk += 1
			if not root.get_visible_rect().encloses(r):
				_bad += 1
				print("OFF SCREEN: %d rooms, seed %d: %s in %s" % [rooms, 1000 + sd, r, root.get_visible_rect()])
			if span.y > tallest:
				tallest = span.y
				_worst = g
	print("tallest floor %d m" % int(tallest * _map.M_PER_PX))
	_map.setup_ruin(_worst, null, true)
