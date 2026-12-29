extends SceneTree
## The full-screen menus: pause, settings (opened by its own button), controls, the merchant, a death, the end of a
## run and Settings from the title screen, as the player opens them. Saves one picture each to QA_OUT (default
## /tmp/menus) and checks that Settings fills the screen, that the HUD hides behind the menus and comes back, and
## that a buy goes through.
## Usage: xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 2560x1440 -s tools/qa/menu_shot.gd
##   QA_ONLY=pause,shop: only those pictures. Also runs headless (checks only).
var _g
var _hud
var _started := false
var _fail := false


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("MENUS %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _shot(what: String) -> void:
	var only := OS.get_environment("QA_ONLY")
	if DisplayServer.get_name() == "headless" or (only != "" and not only.split(",").has(what)):
		return
	var out := OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/tmp/menus"
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(3)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, what])


func _fade(menu) -> void:
	await _wait(2)
	if menu._tw:
		menu._tw.custom_step(5.0)


func _run() -> void:
	await _wait(3)
	_g.start_run_as("guardian")
	await _wait(60)
	_hud = get_first_node_in_group("HUD")
	_g.god = true
	_g.dev_run = true                                  # (never touches the saved best run)
	var best := [_g.best_floor, _g.best_level]
	_g.run_time = 754.0
	_hud._open_pause()
	await _fade(_hud._pause_panel)
	_check("pausing hides the HUD", paused and _hud._pause_panel.visible and not _hud._hud_root.visible)
	await _shot("pause")
	_hud._pause_panel.list.rows[2].button.pressed.emit()
	await _wait(2)
	var full: Vector2 = root.get_visible_rect().size
	_check("Settings fills the screen in the pause menu's place", _hud._settings.visible and not _hud._pause_panel.visible
			and _hud._settings.get_global_rect() == Rect2(Vector2.ZERO, full), str(_hud._settings.get_global_rect()))
	await _shot("settings")
	_hud._settings._show_controls(true)
	await _shot("controls")
	_hud._settings._show_controls(false)
	_hud._settings.close()
	await _wait(2)
	_check("closing it goes back to the pause menu", _hud._pause_panel.visible and not _hud._settings.visible and paused)
	_hud._close_pause()
	await _wait(2)
	_check("resuming brings the HUD back", not paused and _hud._hud_root.visible)

	var pl = get_first_node_in_group("Player")
	var m = load("res://scripts/World/merchant.gd").new()
	pl.get_parent().add_child(m)
	var f: Vector3 = -pl.get_node("Head").global_transform.basis.z
	m.global_position = pl.global_position + Vector3(f.x, 0, f.z).normalized() * 2.6 - Vector3.UP * 0.9
	var hit: Dictionary = pl.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			m.global_position + Vector3.UP * 2.0, m.global_position + Vector3.DOWN * 3.0, 1))
	if hit:
		m.global_position = hit.position
	_g.coins = int(m.offers[1].price) + 5
	await _wait(5)
	_hud.show_shop(m.offers)
	await _fade(_hud._shop_panel)
	var shop = _hud._shop_panel
	_check("the merchant opens on the first ware", shop.rows.size() == 5 and shop.info.text != "" and not _hud._hud_root.visible)
	await _shot("shop")
	var bag: int = _g.bag_count()
	shop.rows[1].button.pressed.emit()
	_check("a click buys", _g.bag_count() == bag + 1 and _g.coins == 5 and shop.rows.size() == 4 and m.offers.size() == 4)
	shop.rows[0].button.pressed.emit()
	_check("too few coins says so", shop._note.text == "Not enough coins" and shop.rows.size() == 4)
	await _shot("shop_poor")
	shop._leave.rows[0].button.pressed.emit()
	await _wait(2)
	_check("Leave goes back to the game", not paused and _hud._hud_root.visible and not shop.visible)
	m.queue_free()

	_g.new_tree(7)
	_g.at_mirror = true
	_g.skill_points = 63
	for key: String in ["guardian", _g.tree.sockets[0], _g.tree.move_spots[2]]:
		for id: String in _g.tree.clusters[key]:
			_g.take_skill(id)
	_g.at_mirror = false
	_g.kills = 41
	_g.coins = 87
	_g.floor_num = 4
	_g.level = 8
	_g.best_floor = 5
	_g.best_level = 10
	_g.best_links = 26
	_g.best_links_damage = 1234.0
	_g.combo_place = 4
	pl.health_component.last_hit_by = "Sand Sentry"
	_hud.show_death()
	await _wait(2)
	_hud._death_panel.finish()
	_check("a death shows the end screen, with the path's symbol", _hud._death_panel.visible and _hud._death_panel.values["Level"] == "8"
			and _hud._death_panel._symbol.data.nodes.size() == _g.skills.size() + 1 and _hud._death_panel._symbol.progress == 1.0)
	await _shot("death")
	_hud._death_panel.visible = false
	_g.floor_num = 6
	_g.run_time = 2531.0
	_g.combo_place = 1
	_hud.show_victory()
	await _wait(2)
	_hud._death_panel.finish()
	await _shot("victory")

	_g.run_live = false
	_g.best_floor = best[0]
	_g.best_level = best[1]
	_g.to_menu()
	await _wait(20)
	await _shot("title")
	current_scene._settings.open()
	await _wait(2)
	_check("Settings fills the title screen too", current_scene._settings.get_global_rect().size == full and not current_scene._home.visible)
	await _shot("title_settings")
	current_scene._settings.close()
	_check("...and closes back to it", current_scene._home.visible)
	quit(1 if _fail else 0)
