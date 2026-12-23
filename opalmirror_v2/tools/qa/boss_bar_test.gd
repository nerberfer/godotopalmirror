extends SceneTree
## The boss bar (HUD.show_boss, EnemyWander.exit) comes up in a real run however the fight starts: every floor boss, once
## noticing you in its pit and once struck from close up while it still waits (a grapple or a jump down onto it: the
## Unblinking Sentry answers that with a gust, without ever chasing you).
##   godot --headless --path . --fixed-fps 60 -s tools/qa/boss_bar_test.gd [-- only=sentry_boss]
const GUARDED := ["sentry_boss", "puffer_boss", "wisp_boss", "geodeback_boss"]      # steel from the start: they keep most of a blow off
const FLOOR := {"sandstone": 2, "grotto": 4, "amethyst": 6}

var _f := 0
var _t := 0
var _k := -1
var _fails := 0
var _cases: Array = []             # [environment, boss, struck first]
var _boss = null                    # (untyped, like the loads below: game classes named here would compile before Game exists)
var _theme = null
var _why := ""


func _list() -> void:
	_theme = load("res://scripts/World/level_theme.gd")
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=")
	for env: String in _theme.BOSSES:
		for b: String in _theme.BOSSES[env]:
			if only == "" or only == b:
				_cases.append([env, b, false])
				_cases.append([env, b, true])


func _next(game) -> bool:
	_k += 1
	_t = 0
	_boss = null
	if _k >= _cases.size():
		if _cases.is_empty():
			_fails += 1
		print("BOSS BAR " + ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
		quit(1 if _fails else 0)
		return true
	var c: Array = _cases[_k]
	var sd := 1
	while _theme.boss_for(c[0], FLOOR[c[0]], sd) != c[1]:
		sd += 1
	game.set_meta("ruin_seed", sd)
	game.dev_floor = FLOOR[c[0]]
	game.start_run_as("grappler")
	game.god = true
	return false


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game == null or _f < 3:
		return false
	_t += 1
	if _k < 0:
		_list()
		return _next(game)
	var dg = get_first_node_in_group("Dungeon")
	var hud = get_first_node_in_group("HUD")
	var p = get_first_node_in_group("Player")
	if dg == null or hud == null or p == null or _t < 40:
		return false
	if paused:                                         # the level-up screen a developer run opens on
		game.skill_points = 0
		hud._close_skills()
	var c: Array = _cases[_k]
	if c[1] in _theme.ISLAND_BOSSES and not game.island:      # the last floor's bosses wait beyond its mirror
		game.next_floor()
		_t = 0
		return false
	if _t == 60:
		_boss = dg._boss_enemy
		if _boss == null:
			_fails += 1
			print("  FAIL  %s: not on its floor" % c[1])
			return _next(game)
		if hud._boss_bar.visible:
			_fails += 1
			print("  FAIL  %s: the bar is up before the fight" % c[1])
		p.global_position = _boss.global_position + Vector3(3.0, 1.2, 0.0)
		p.velocity = Vector3.ZERO
		if c[2]:
			_boss._born_t = INF
			_boss.on_damage(load("res://scripts/Components/attack.gd").new(1.0, p, 0.0))
			_why = String(_boss.state_machine.current_state.name)
	if _t == (320 if game.island and not c[2] else 160):      # (there he lets you look round first: Dungeon.ISLAND_WAIT)
		var up: bool = hud._boss_bar.is_visible_in_tree() and hud._boss_bar.boss == _boss and hud._boss_bar.modulate.a > 0.9 and hud._floor_bar.modulate.a == 0.0
		var steel: bool = hud._boss_bar._guard > 0.5
		if steel != (c[1] in GUARDED):
			_fails += 1
			print("  FAIL  %s: the bar is %s (%.2f kept off)" % [c[1], "steel" if steel else "blood", _boss.guarded()])
		hud._boss_bar.boss = null                      # over: the floor bar comes back
		hud._boss_bar._process(2.0)
		up = up and not hud._boss_bar.visible and hud._floor_bar.modulate.a == 1.0
		if not up:
			_fails += 1
		print("  %s  %s, %s" % ["ok   " if up else "FAIL ", c[1], "struck while it waited (-> %s)" % _why if c[2] else "it noticed you"])
		return _next(game)
	return false
