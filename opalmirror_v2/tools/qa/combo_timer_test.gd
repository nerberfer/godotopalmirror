extends SceneTree
## The combo timer (Drayton, Dec 28 2026; Game.combo_timer): hits fill it and make it longer, misses and mistimed clicks add nothing and cost
## nothing, losing health or running out ends the combo, and the multiplier tops out.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/combo_timer_test.gd
var _p
var _m
var _e
var _hud
var _hold := true                 # the dummy is kept in reach
var _overs := 0
var _over_was := 0.0
var _bad := false
var _shots := ""


func _initialize() -> void:
	_run()


func _run() -> void:
	await _frames(3)
	var game = root.get_node("Game")
	game.player_class = "guardian"
	game.start_sandbox()
	await _frames(50)
	_p = get_first_node_in_group("Player")
	_m = _p.melee
	_hud = get_first_node_in_group("HUD")
	game.god = true
	if _shots == "":
		var ground := StaticBody3D.new()              # open ground: a wall beside you makes swings glance off
		var box := CollisionShape3D.new()
		box.shape = BoxShape3D.new()
		box.shape.size = Vector3(40, 1, 40)
		ground.add_child(box)
		_p.get_parent().add_child(ground)
		ground.global_position = _p.global_position + Vector3.UP * 80.0
		_p.global_position = ground.global_position + Vector3.UP * 1.6
	for n in get_nodes_in_group("Enemy"):
		n.queue_free()
	await _frames(5)
	get_first_node_in_group("Dungeon").sandbox_spawn("geodeback", [])
	await _frames(25)
	_e = get_first_node_in_group("Enemy")
	_e.make_dummy()

	_check("nothing running at rest", not _m.running() and not _m.alive)
	await _combo(3)
	_check("3 hits: 3 combo, a 6.5 s timer", _m.combo == 3 and _m.running() and is_equal_approx(_m.timer_full(), 6.5) and _m.time_left > 6.0, "%d, %.1f" % [_m.combo, _m.time_left])
	var streak: int = _m.streak
	while _m.beat_in() > -_m.CLICK_LATE - 0.05:
		await _frames(1)
	_m.press()                                           # late: a miss restart
	await _frames(3)
	_check("a late click doesn't end it", _m.running() and _m.alive and _m.combo == 3 and _m.streak == streak and _overs == 0)
	while not (_m._sloppy and _m._contact_known and _m.phase in ["active", "follow"]):
		await _frames(1)
	await _frames(1)
	_check("...and that swing adds nothing, hits at x1, but fills the timer", _m.combo == 3 and _m.streak == streak and is_equal_approx(_m._run_mult(), 1.0) and _m.time_left > 6.0,
			"%d combo, x%.2f, %.1f s" % [_m.combo, _m._run_mult(), _m.time_left])
	await _still()
	_check("back at rest: still running", _m.running() and _m.combo == 3 and _m.live_count() == 3, "%.1f s" % _m.time_left)
	var guess: float = _m.next_blow(_e)
	_m.string_damage = 70.0                           # (the dummy loses no health, so its hits score nothing)
	_m.press()
	while not (_m._contact_known and _m.phase in ["active", "follow"]):
		await _frames(1)
	await _frames(1)
	_check("a swing from rest goes on at the multiplier", _m.combo == 4 and _m._run_mult() > 1.25 and guess > 0.0, "%d combo, x%.2f" % [_m.combo, _m._run_mult()])
	await _still()
	_check("the run's best combo is this one, its last hit counted", game.best_links == 4
			and is_equal_approx(game.best_links_damage, 70.0), "x%d, %.1f damage" % [game.best_links, game.best_links_damage])
	streak = _m.streak
	_hold = false
	_e.global_position += Vector3(0, 0, 200)
	_m.press()
	await _still()
	_check("a swing at air costs nothing", _m.running() and _m.combo == 4 and _m.streak == streak)
	var left: float = _m.time_left
	await _frames(60)
	_check("the timer runs down a second a second", absf(left - _m.time_left - 1.0) < 0.05)
	while _m.time_left > 0.3:
		await _frames(1)
	_check("not lost before it is out", _m.running() and _overs == 0)
	await _frames(25)
	_check("out: the combo is over, once", not _m.running() and not _m.alive and _m.combo == 0 and _m.streak == 0 and _overs == 1, "overs %d" % _overs)

	_hold = true
	_overs = 0
	await _frames(30)
	await _combo(3)
	game.god = false
	_p.health_component.god = false
	var Atk = load("res://scripts/Components/attack.gd")
	var fall = Atk.new(5.0, null)
	fall.fall = true
	_p.on_damage(fall)
	_check("a fall doesn't end it", _m.running())
	var kept := [_m.combo, _m.streak]
	Input.action_press("block")                      # out of the swing, and too late for a perfect block
	await _frames(40)
	var hp: float = _p.health_component.health
	_p.health_component.clear_invuln()
	_p.health_component.damage(Atk.new(8.0, _e))
	await _frames(20)
	_check("a normal block lets damage through and keeps the combo", _p.health_component.health < hp and _p.blocking
			and _m.running() and [_m.combo, _m.streak] == kept and _overs == 0, "%.1f of %.1f health, %d combo" % [_p.health_component.health, hp, _m.combo])
	_p.guard = 1.0
	_p.health_component.clear_invuln()
	_p.health_component.damage(Atk.new(8.0, _e))
	await _frames(3)
	_check("a broken guard ends it", not _m.running() and _overs == 1)
	Input.action_release("block")
	await _frames(100)
	_overs = 0
	await _combo(3)
	_p.on_damage(Atk.new(5.0, _e))
	await _frames(2)
	_check("a hit ends it", not _m.running() and _m.streak == 0 and _overs == 1)
	await _still()
	_overs = 0
	await _combo(2)
	_check("and a new one starts from nothing", _m.combo == 2 and _m.running(), "%d" % _m.combo)

	_m.combo = 40
	_m.flawless_count = 0                            # (each makes it longer: flawless_test.gd)
	_m.streak = 60
	_check("the timer stops at 15 s, the multiplier at x4", is_equal_approx(_m.timer_full(), 15.0) and is_equal_approx(_m._climb(), 4.0), "%.1f, x%.2f" % [_m.timer_full(), _m._climb()])
	game.floor_num = 3
	_check("+50% health from floor 3", is_equal_approx(game.combo_health_mult(), 1.5))
	game.floor_num = 1
	_check("none on floor 1", is_equal_approx(game.combo_health_mult(), 1.0))
	await _through_the_mirror(game)
	game.combo_timer = false
	await _frames(3)
	_check("switched off: the old rules", not _m.running() and is_equal_approx(_m._eased(6.0), 6.0))
	quit(1 if _bad else 0)


## A combo goes to the next floor whole, its timer full; one that is over doesn't, nor does any into a new run.
func _through_the_mirror(game) -> void:
	_m.lose_combo()
	await _still()
	await _frames(30)
	await _combo(3)
	_m._quality = 2.0
	_m.time_left = 1.0
	var had := [_m.combo, _m.streak, _m.string_damage, _m._climb(), _hud._combo_list.rows().size()]
	_e = null
	await _next_floor(game)
	var has := [_m.combo, _m.streak, _m.string_damage, _m._climb(), _hud._combo_list.rows().size()]
	_check("the combo goes through the mirror", _m.running() and _m.alive and has == had and _hud._str_hits == 3, "%s, %s" % [had, has])
	_check("...with a full timer", _m.time_left > _m.timer_full() - 0.5, "%.1f of %.1f s" % [_m.time_left, _m.timer_full()])
	_m.lose_combo()
	await _frames(3)
	await _next_floor(game)
	_check("a lost one doesn't", not _m.running() and _m.combo == 0 and _hud._combo_list.rows().is_empty())
	_m._add_count(4)
	game._keep_combo()
	game.new_run()
	_check("nor does one into a new run", game.take_kept("melee").is_empty() and game.take_kept("hud").is_empty())


func _next_floor(game) -> void:
	_hud = null
	game.next_floor()
	await _frames(12)
	_p = get_first_node_in_group("Player")
	_m = _p.melee
	_hud = get_first_node_in_group("HUD")
	_hud._close_skills()
	await _frames(3)
	var music = root.get_node("Sfx").director
	_check("the music has the combo", music.count == _m.combo and music.in_fight() == (_m.combo > 0), "%d, %s" % [music.count, music._sec])


func _still() -> void:
	for i in 400:
		await _frames(1)
		if _m.phase == "" and not _m.armed:
			return


## n timed hits on the dummy, up to just inside the last one's click window. True if it stayed lit from the first on.
func _combo(n: int) -> bool:
	_overs = 0
	var lit := true
	_m.press()
	for i in n:
		var guard := 0
		while not (_m.phase in ["active", "follow"] and _m._contact_known and _m.beat_in() <= -0.03):
			await _frames(1)
			lit = lit and (i == 0 or _m.alive)
			guard += 1
			if guard > 400:
				_check("hit %d of %d landed" % [i + 1, n], false, _m.phase)
				return false
		await _frames(1)
		if i < n - 1:
			_m.press()
			while _m.phase != "wind":
				await _frames(1)
				lit = lit and _m.alive
	return lit


func _rest() -> void:
	for i in 400:
		await _frames(1)
		if _m.phase == "" and not _m.armed and not _m.alive:
			break
	await _frames(20)
	_overs = 0


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		if _hud:
			_overs += 1 if _hud._style_panel._lost > _over_was else 0
			_over_was = _hud._style_panel._lost
		if _e and _hold:
			var fwd: Vector3 = -_p.get_node("Head").global_transform.basis.z
			fwd.y = 0.0
			_e.global_position = _p.global_position + fwd.normalized() * 2.0 + Vector3.DOWN * 0.95
			_e.velocity = Vector3.ZERO


func _check(what: String, ok: bool, more := "") -> void:
	_bad = _bad or not ok
	print("TIMER %s %s  %s" % ["PASS" if ok else "FAIL", what, more])


