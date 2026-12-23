extends SceneTree
## On a boss floor the clear chest's clock runs while the pit is sealed, stops when the last enemy outside it dies,
## and the chest keeps the tier of that time however long the boss fight takes. QA_TIMERSHOT=path (under xvfb-run)
## saves the screen while the clock stands still.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/boss_timer_test.gd
var _f := 0
var _fails := 0
var _step := "sealed"
var _wait := 0
var _at := 0.0
var _boss = null


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _kill(e) -> void:
	e.health_component._invuln = 0.0
	e.health_component.damage(Attack.new(1.0e9, null, 0.0))


func _process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null:
		return false
	if _f == 3:
		game.dev_floor = 2
		game.start_run_as("guardian")
		game.god = true
	if _f < 150:
		return false
	var dg = get_first_node_in_group("Dungeon")
	var hud = get_first_node_in_group("HUD")
	var bar = hud._floor_bar
	if hud._skill_panel.visible:
		hud._close_skills()                    # (a dev run past floor 1 opens on the level-up screen, paused)
	if _f < 210:
		return false
	match _step:
		"sealed":
			_boss = dg._boss_enemy
			if _boss == null:
				_check(false, "floor 2 has a boss")
				return _end()
			_check(dg._pit_sealed and dg._clear_t > 0.0 and not bar.stopped, "the clock runs while the pit is sealed (%.1f s)" % dg._clear_t)
			dg._clear_t = dg._par * 1.5 - 1.0      # silver, a second short of bronze
			_step = "clearing"
		"clearing":
			# (a Splitting elite leaves copies: keep at it)
			for e in get_nodes_in_group("Enemy"):
				if e != _boss and not e.is_dead:
					_kill(e)
			if not dg._pit_sealed:
				_at = dg._clear_t
				_check(dg._others_alive() == 0 and not _boss.is_dead, "the pit opens with only the boss left")
				_check(bar.stopped and is_equal_approx(bar.t, _at), "the clock stops with it (%.1f s)" % _at)
				_step = "stopped"
		"stopped":
			_wait += 1
			if _wait == 40:
				var shot := OS.get_environment("QA_TIMERSHOT")
				if shot != "":
					root.get_texture().get_image().save_png(shot)
			if _wait == 120:
				_check(is_equal_approx(dg._clear_t, _at) and is_equal_approx(bar.t, _at), "and stands still in the boss fight")
				_kill(_boss)
			if _wait > 120 and dg._cleared:
				_check(is_equal_approx(dg._clear_t, _at) and bar.tier == "silver", "the chest keeps that time's tier (%s)" % bar.tier)
				return _end()
			if _wait > 1200:
				_check(false, "the floor clears once the boss is dead")
				return _end()
	return false


func _end() -> bool:
	print("PASS" if _fails == 0 else "FAILED")
	quit(0 if _fails == 0 else 1)
	return true
