extends SceneTree
## The F1 menu (SandboxUI): it fits the 480x270 UI, footer included; the right tabs; a developer run goes to a test floor (pit, test
## room, movement range, theme) and back to its own floor with its gear, and starts a floor again as another class or with bare gear; "In the boss pit" shows only for a boss; Music sets both switches; the old test hub's choices show only there.
## Usage: godot --headless --path . -s tools/qa/f1_menu_test.gd
var _f := 0
var _phase := 0
var _wait := 0
var _game = null
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _menu():
	var hud = get_first_node_in_group("HUD")
	return hud.get("_sandbox_ui") if hud else null


func _button(page: Node, text: String) -> Button:
	for b in page.find_children("*", "Button", true, false):
		if b.text == text:
			return b
	return null


func _next() -> void:
	_phase += 1
	_wait = _f + 20


func _process(_d: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game == null or _f < 3 or _f < _wait:
		return false
	if _phase == 0:
		_game.start_sandbox()
		_next()
		return false
	var m = _menu()
	if m == null:
		return false
	match _phase:
		1:
			m.open()
			_next()
		2:
			_check(m._pages.keys() == ["Items", "Enemies", "Player", "World", "Compare"], "five tabs")
			for t in m._pages:
				m._show_tab(t)
			_fits(m)
			var boss := -1
			for i in m.ENEMIES.size():
				if m._is_boss(i):
					boss = i
			m._pick_enemy(0)
			_check(not m._pit_btn.visible, "no pit button for a normal enemy")
			m._pick_enemy(boss)
			_check(m._pit_btn.visible, "a pit button for a boss")
			var p: Node = m._pages["Compare"]
			_button(p, "Ambience only").pressed.emit()
			_check(not _game.music_v2 and not _game.combo_groove, "Ambience only turns both kinds of music off")
			_button(p, "Combo beat").pressed.emit()
			_check(not _game.music_v2 and _game.combo_groove, "Combo beat is the classic music")
			_button(p, "Music").pressed.emit()
			_check(_game.music_v2, "Music switches back")
			p = m._pages["Player"]
			_button(p, "Drop to 40%").pressed.emit()
			var hc = get_first_node_in_group("Player").health_component
			_check(is_equal_approx(hc.health, hc.MaxHealth * 0.4), "Drop to 40% lowers health")
			var lv: int = _game.level
			_button(p, "+5 mirrors").pressed.emit()
			_check(_game.level == lv + 5, "+5 mirrors")
			_check(_button(m._pages["World"], "Mix") == null, "no old hub choices on a new floor")
			_button(m._pages["World"], "Old test hub").toggled.emit(true)
			_next()
		3:
			_check(not _game.sandbox_ruin and _button(m._pages["World"], "Mix") != null, "the old test hub shows its choices")
			_game.sandbox_ruin = true
			_game.dev_start = true
			_game.start_run_as("guardian")
			_next()
		4:
			m.open()
			_next()
		5:
			_check(not _game.sandbox and m._pages.has("World") and m._pit_btn != null, "a developer run has the World tab and the pit button")
			_fits(m)
			m._opal.button_pressed = false
			_check(_game.floor_hurt, "the opal chest can be lost")
			m._opal.button_pressed = true
			_check(not _game.floor_hurt, "and restored")
			_check(get_first_node_in_group("Dungeon").ruin_builder.heights, "a floor has the new look")
			_check(_button(m._pages["Player"], "New") == null and _button(m._pages["Player"], "Old") == null, "no look switch")
			_phase = 6
			_dev()
	return false


func _settle() -> void:
	for i in 60:
		await physics_frame


func _press(tab: String, text: String) -> void:
	var m = _menu()
	m.open()
	m._show_tab(tab)
	await process_frame
	var b := _button(m._pages[tab], text)
	_check(b != null, "%s has %s" % [tab, text])
	if b == null:
		return
	if b.toggle_mode:
		b.button_pressed = true
	else:
		b.pressed.emit()
	await _settle()


func _player() -> Node3D:
	return get_first_node_in_group("Player")


func _dev() -> void:
	_game.dev_floor = 3
	_game.dev_start = true
	_game.start_run_as("guardian")
	await _settle()
	var FX_ = load("res://scripts/Items/part_fx.gd")
	_menu().open()
	_menu()._pick_slot("head")
	_menu()._part_btns["still_life"].pressed.emit()
	_check(FX_.of(_game.equipped.head) == "still_life" and _menu()._part_btns["still_life"].button_pressed
			and not _menu()._type_btns[_game.equipped.head.type].button_pressed, "a named part goes on, and only its chip is lit")
	_menu().close()
	for go: Array in [["Movement range", ""], ["Boss pit", ""], [load("res://scripts/World/test_rooms.gd").SETS.grotto[0].name, ""]]:
		await _press("World", go[0])
		_check(_game.sandbox and _game.dev_run and _game.floor_num == 3 and FX_.of(_game.equipped.head) == "still_life", "%s: on a test floor, gear and floor kept" % go[0])
		if go[0] == "Movement range":
			_check(get_first_node_in_group("Dungeon")._range_spawn.distance_to(_player().global_position) < 8.0, "in the range")
		elif go[0] == "Boss pit":
			var d = get_first_node_in_group("Dungeon")
			var c: Vector3 = d.ruin.spaces[d.ruin.exit].center
			_check(Vector2(_player().global_position.x - c.x, _player().global_position.z - c.z).length() < d.ruin.spaces[d.ruin.exit].radius, "in the pit")
		else:
			_check(_player().global_position.x < -1500.0, "in the test room")
		await _press("World", "Back to floor 3")
		_check(not _game.sandbox and _game.dev_run and _game.run_live and _game.floor_num == 3 and FX_.of(_game.equipped.head) == "still_life", "and back to floor 3")
	await _press("World", "Amethyst")
	_check(_game.sandbox and String(get_first_node_in_group("Dungeon").theme.id) == "amethyst", "a test floor of another theme")
	_game.health = 1.0
	_game.restart_run()
	await _settle()
	_check(_game.sandbox and FX_.of(_game.equipped.head) == "still_life" and _game.health > 50.0, "dying there costs nothing you had on")
	await _press("World", "Back to floor 3")
	await _press("Player", "Grappler")
	_check(_game.player_class == "grappler" and _game.floor_num == 3 and not _game.sandbox and _game.equipped.chain != null and not _game.equipped.head.get("rusted", false), "another class, geared for the floor")
	await _press("Player", "Starting gear")
	_check(_game.floor_num == 3 and _game.equipped.head.get("rusted", false) and _game.equipped.armor == null, "a new run's gear on the same floor")
	_menu()._enemy = _menu().ENEMIES.find_custom(func(e): return e[0] == "toad_boss")
	_menu()._fight_in_pit()
	await _settle()
	_check(_game.sandbox and get_nodes_in_group("Enemy").any(func(e): return e.scene_file_path.contains("toad_boss")), "a boss in its pit")
	_menu()._enemy = _menu().ENEMIES.find_custom(func(e): return e[0] == "wisp_boss")
	_menu()._fight_as_run()
	await _settle()
	_check(_game.sandbox and _game.island and _game.boss_fight.boss == "wisp_boss" and not _game.equipped.head.get("rusted", false), "a last boss on its island, with average gear")
	print("PASS" if _fails == 0 else "%d FAILED" % _fails)
	quit(1 if _fails else 0)


## (Measured against the panel, since a headless window isn't 16:9.)
func _fits(m) -> void:
	var panel: Control = m.find_children("*", "PanelContainer", true, false)[0]
	var b := _button(m, "Close")
	_check(panel.size.y <= 270.0 and panel.get_global_rect().encloses(b.get_global_rect()), "the panel, footer included, fits in 270 px (%d)" % panel.size.y)
