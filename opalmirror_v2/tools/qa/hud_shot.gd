extends SceneTree
## Not a pass/fail test: the HUD in its different states on floor 2, each saved to QA_OUT (default /tmp/hud):
## calm, combo (a string, a blood shield, a level waiting), late (opal chest lost, silver time, many flask charges),
## boss (its bar part drained), exposed, fallen (bar gold), cleared. QA_CLASS picks the class.
var _f := 0
var _boss


func _shot(id: String) -> void:
	var out := OS.get_environment("QA_OUT") if OS.get_environment("QA_OUT") != "" else "/tmp/hud"
	DirAccess.make_dir_recursive_absolute(out)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, id])
	print("saved ", id)


func _face(at: Vector3) -> void:
	var pl = get_first_node_in_group("Player")
	var to: Vector3 = at - (pl.global_position + Vector3.UP * 0.6)
	pl.get_node("Head").rotation.y = atan2(-to.x, -to.z)
	pl.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.dev_floor = 2
		game.start_run_as(OS.get_environment("QA_CLASS") if OS.get_environment("QA_CLASS") != "" else "guardian")
		game.god = true
	if _f < 60:
		return false
	var hud = get_first_node_in_group("HUD")
	var dg = get_first_node_in_group("Dungeon")
	if _f == 60:
		hud._close_skills()
		game.skill_points = 0
	match _f:
		230:
			_shot("calm")
			paused = true                        # (the states below are set by hand)
			hud._message.hide()
			hud.set_health(92, 133)
			hud._on_coins(1145)
			hud.set_blood(12.0, 30.0)
			hud.combo_string_start()
			get_first_node_in_group("Player").melee.alive = true     # (lit, as while it is going)
			hud.combo_hit(1, "Forehand", [], false, 1.12, 2, "")
			hud.combo_hit(3, "Passing cut", ["Dash", "Counter"], false, 1.3, 1, "dash", 1.3)
			hud.combo_hit(5, "Fall reap", ["Jump"], false, 1.5, 0, "")
			hud.milestone(10, 1)
			hud.combo_hit(7, "Hamstring", ["Slide"], true, 1.68, 1, "", 1.25)
			hud.combo_score(1234.0)
			game.add_xp(game.xp_need() + 25)
		245:
			_shot("combo")
			game.floor_hurt = true
			game.perks["winter_heart"] = true
			hud.set_blood(25.0, 30.0)
			hud.set_health(31, 133)
			hud._vitals.set_flask(5, 8, game.equipped.get("flask"), "Shift")
			hud.set_clear_timer(dg._par * 1.2, dg._par, 1.5)
			hud.flash_clear_bonus(30.0)
		260:
			_shot("late")
			game.floor_hurt = false
			game.perks.erase("winter_heart")
			paused = false
			_boss = dg._boss_enemy
			var pl = get_first_node_in_group("Player")
			var away: Vector3 = Vector3(dg.ruin.spaces[dg.ruin.exit].center) - _boss.global_position
			away.y = 0.0
			pl.global_position = _boss.global_position + (away.normalized() if away.length() > 0.5 else Vector3.BACK) * 9.0 + Vector3.UP * 1.1
			_face(_boss.global_position + Vector3.UP * 1.5)
		330:
			_boss.health_component.health *= 0.7
		342:
			_shot("boss")
			_boss.expose(3.0)
		350:
			_shot("exposed")                     # still red: only its fall turns the bar
			_boss.expose_fallen(3.0)
		358:
			_shot("fallen")
			hud.set_mirror(0, true, "", false)
			hud.set_clear_timer(63.0, dg._par, 1.5, "gold")
			paused = true
		361:
			_shot("cleared")
			quit(0)
	return false
