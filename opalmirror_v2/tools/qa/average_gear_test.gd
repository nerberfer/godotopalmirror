extends SceneTree
## F1 Enemies, a boss, "With average gear" (Game.fight_boss, RunBuild): for every boss (and the three classes in turn) the
## gear is found, not Rusted, the levels are the floor's, every point is spent, on a status the gear causes if it causes one, the boss has its floor's
## health, and trying again brings the same build. Prints each build.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/average_gear_test.gd
var _game = null
var _RB
var _DB
var _fails := 0
var _f := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("  FAIL  " + what)


func _physics_process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		_game = root.get_node("Game")
		_game.tree_rules = true
		_run()
	return false


func _boss():
	for n in get_nodes_in_group("Enemy"):
		if n.boss and not n.is_dead:
			return n
	return null


func _kit() -> String:
	return var_to_str([_game.equipped, _game.skills.keys(), _game.level])


func _run() -> void:
	_RB = load("res://scripts/Important/run_build.gd")
	_DB = load("res://scripts/Items/item_db.gd")
	var LT = load("res://scripts/World/level_theme.gd")
	_game.start_sandbox()
	var classes: Array = ["guardian", "grappler", "arcanist"]
	var k := 0
	for env: String in LT.BOSSES:
		for b: String in LT.BOSSES[env]:
			_game.player_class = classes[k % 3]
			k += 1
			var t := Time.get_ticks_msec()
			_game.fight_boss(b, 1000 + k)
			t = Time.get_ticks_msec() - t
			var fl: int = {"sandstone": 2, "grotto": 4, "amethyst": 6}[env]
			var on: Array = _RB.leaning()
			var spent := {}
			for id in _game.skills:
				var reg: String = _game.tree.nodes[id].region
				spent[reg] = int(spent.get(reg, 0)) + 1
			var rar := []
			for s in _game.equipped:
				if _game.equipped[s] != null:
					rar.append("%s %s" % [s, "rusted" if _game.equipped[s].get("rusted", false) else _DB.RARITIES[int(_game.equipped[s].rarity)].name])
			print("%-15s %-9s floor %d level %d, %d ms, causes %s, moves %s\n    skills %s\n    %s\n    %d health, %.1f damage, %d doses" % [b, _game.player_class, _game.floor_num, _game.level, t, on, _RB.favourite_moves(), spent, ", ".join(rar),
					_game.stats.max_health, _game.stats.damage, _game.potions])
			_check(_game.floor_num == fl, "on its floor")
			_check(_game.level == 1 + roundi((fl if env == "amethyst" else fl - 1) * 1.8), "the floor's level (%d)" % _game.level)
			_check(_game.skill_points == 0, "every point spent (%d left)" % _game.skill_points)
			_check(on.is_empty() or fl == 2 or int(spent.get(on[0], 0)) > 0, "skills in the status the gear causes most")
			_check(not _game.equipped["head"].get("rusted", false) or fl == 2, "a found weapon")
			_check(_game.health == _game.stats.max_health, "you start at full health")
			var was := _kit()
			for i in 150:
				await physics_frame
			var e = _boss()
			_check(e != null, "%s is there" % b)
			if e:
				_check(is_equal_approx(e.health_component.MaxHealth, e.max_health * _game.enemy_health_mult() * e._combo_health()) and _game.enemy_health_mult() > 1.1, "as strong as on its floor (%.0f)" % e.health_component.MaxHealth)
				print("    boss: %.0f health, a hit is %.0f before armor" % [e.health_component.MaxHealth, e.attack_damage])
			_check(get_first_node_in_group("Player").health_component.MaxHealth == _game.stats.max_health, "your health is the build's")
			if k in [1, 8]:
				_game.restart_run()
				_check(_kit() == was, "trying again: the same build")
				for i in 150:
					await physics_frame
				_check(_boss() != null, "... and the same boss")
	_game.start_sandbox()
	_check(_game.level == 1 and _game.floor_num == 1 and _game.boss_fight.is_empty(), "Starting gear: back to a plain sandbox")
	print("AVERAGE GEAR " + ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
