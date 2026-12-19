extends SceneTree
## Controller D-pad selection in menus (Gamepad._dpad): opens a menu, steps the selection
## and saves screenshots with the outline. QA_MENU=inventory|pause|settings|skills|classes, QA_STEPS
## e.g. "d,d,r" (u/d/l/r), QA_OUT=dir. Under xvfb: xvfb-run -a godot --path . --resolution
## 2560x1440 -s tools/qa/pad_menu_shot.gd
var _f := 0
var _hud
var _game
var _title

func _process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null: return false
	var menu := OS.get_environment("QA_MENU")
	if menu == "": menu = "inventory"
	var out := OS.get_environment("QA_OUT")
	if out == "": out = "/tmp/pad_menu"
	if _f == 3:
		if menu == "classes":
			_title = load("res://scenes/main_menu.tscn").instantiate()
			root.add_child(_title)
		else:
			_game.start_sandbox()
	if _f == 90:
		_hud = get_first_node_in_group("HUD")
		match menu:
			"inventory":
				_hud._menu_open = true
				_hud._inventory.open()
			"pause":
				_hud._open_pause()
			"settings":
				_hud._open_pause()
				_hud._settings.open()
			"skills":
				_hud.show_skills()
			"classes":              # the title screen's class picker
				_title._classes.visible = true
		_game.pad.active = true
	if _f == 95:
		DirAccess.make_dir_recursive_absolute(out)
		_game.pad._select_near()
		if OS.get_environment("QA_LIST") != "":
			for t in _game.pad._targets():
				print("  target ", t[0].get_class(), " ", t[0].name, " ", t[1])
	var steps := OS.get_environment("QA_STEPS").split(",", false)
	var i := (_f - 100) / 6
	if _f >= 100 and (_f - 100) % 6 == 0 and i <= steps.size():
		var c = _game.pad._sel_ctrl
		print("step %d: %s %s" % [i, c.get_class() + ":" + (c.text if "text" in c else c.name) if c else "none", _game.pad._sel_rect])
		root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, menu, i])
		if i < steps.size():
			_game.pad._dpad({"u": Vector2.UP, "d": Vector2.DOWN, "l": Vector2.LEFT, "r": Vector2.RIGHT}[steps[i]])
	if _f > 100 + 6 * (steps.size() + 1):
		quit()
	return false
