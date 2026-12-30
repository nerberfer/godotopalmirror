extends SceneTree
## A floor boss beaten without taking a hit drops a legendary (Dungeon._boss_reward; Drayton, Dec 29 2026).
##   godot --headless --path . --fixed-fps 60 -s tools/qa/boss_reward_test.gd [-- only=clean]
##   clean: hurt earlier on the floor, then a fall during the fight: still one legendary, with a property, on the pit's floor
##   hit:   health lost to the boss once the fight is on: nothing
##   last:  the last boss, on its island, where the run ends: nothing
const CASES := [["clean", 2], ["clean", 4], ["hit", 2], ["last", 6]]

var _f := 0
var _t := 0
var _wait := 0
var _k := -1
var _fails := 0
var _checks := 0
var _boss = null                    # (untyped: game classes named here would compile before Game exists)
var _cases: Array = []


func _check(what: String, ok: bool, info: String = "") -> void:
	_checks += 1
	_fails += 0 if ok else 1
	print("  %s  %s %s: %s %s" % ["ok  " if ok else "FAIL", _cases[_k][0], _cases[_k][1], what, info])


func _next(game) -> bool:
	_k += 1
	_t = 0
	_wait = 0
	_boss = null
	if _k >= _cases.size():
		print("BOSS REWARD " + ("ALL PASS" if _fails == 0 and _checks > 0 else "%d FAILED of %d" % [_fails, _checks]))
		quit(1 if _fails or _checks == 0 else 0)
		return true
	game.dev_floor = _cases[_k][1]
	game.start_run_as("guardian")
	return false


func _hurt(p, fall: bool) -> void:
	var a = load("res://scripts/Components/attack.gd").new(1.0, null, 0.0)
	a.fall = fall
	p.health_component.clear_invuln()
	p.health_component.damage(a)


func _legendaries() -> Array:
	var out: Array = []
	for n in get_first_node_in_group("Dungeon").entities.get_children():
		if "item" in n and n.item is Dictionary and int(n.item.get("rarity", 0)) == 4:
			out.append(n)
	return out


func _physics_process(_d: float) -> bool:
	_f += 1
	var game = root.get_node_or_null("Game")
	if game: game.tree_rules = true
	if game == null or _f < 3:
		return false
	_t += 1
	if _k < 0:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("only="):
				_cases = CASES.filter(func(c): return c[0] == a.trim_prefix("only="))
		if _cases.is_empty():
			_cases = CASES
		return _next(game)
	var dg = get_first_node_in_group("Dungeon")
	var hud = get_first_node_in_group("HUD")
	var p = get_first_node_in_group("Player")
	if dg == null or hud == null or p == null or _t < 40:
		return false
	if paused:                                         # the level-up screen a developer run opens on
		game.skill_points = 0
		hud._close_skills()
	var kind: String = _cases[_k][0]
	if kind == "last" and not game.island:
		game.next_floor()
		_t = 0
		return false
	if _t == 60:
		_boss = dg._boss_enemy
		_hurt(p, false)                                  # before the fight: only the opal chest cares
		if kind != "last":
			_check("a hit before the fight doesn't count", game.floor_hurt and not dg._boss_hurt)
	if _t == 62:                                         # enemies hidden under the floor wait for you to walk in: up they come
		for r in dg.find_children("*", "Node3D", true, false):
			if "sprung" in r and r.kind == "buried":
				r.spring()
	if _t > 62 and _t < 90 and _f % 10 == 0:             # the pit opens once every wave is dead
		for e in get_nodes_in_group("Enemy"):
			if e != _boss and not e.is_dead:
				e._born_t = INF
				e.elite_traits = []
				e.health_component._invuln = 0.0
				e.health_component.damage(load("res://scripts/Components/attack.gd").new(1.0e9, null, 0.0))
	if _t == 89 and dg._pit_sealed and _wait < 900:
		_wait += 1
		_t -= 1
	if _t == 90:
		p.global_position = _boss.global_position + Vector3(4.0, 1.2, 0.0)
		p.velocity = Vector3.ZERO
		_boss._born_t = INF
		_boss.on_damage(load("res://scripts/Components/attack.gd").new(1.0, p, 0.0))
	if _t == 100:
		if kind != "last":
			_check("the gates are shut", dg._pit_shut, "sealed %s, %d others, in pit %s, %s" % [dg._pit_sealed, dg._others_alive(), dg._in_pit(p.global_position), _boss.state_machine.current_state.name])
		if kind == "clean":
			_check("the boss hasn't touched you yet", not dg._boss_hurt)
		_hurt(p, kind != "hit")
		if kind != "last":
			_check("only a hit counts, not a fall", dg._boss_hurt == (kind == "hit"))
		_boss.health_component.health = 0.0
		_boss.on_death()
		var got := _legendaries()
		_check("legendaries dropped", got.size() == (1 if kind == "clean" else 0), str(got.size()))
		if got.size() == 1:
			var it: Dictionary = got[0].item
			_check("it has a property", it.get("prop", "") != "", "%s %s" % [it.kind, it.get("prop", "")])
			_check("it lies on the pit's floor", dg._in_pit(got[0].global_position, false) and absf(got[0].global_position.y - _boss.floor_point().y) < 1.0)
	if _t == 110:                                        # (the clear chest is still finding its way to face)
		return _next(game)
	return false
