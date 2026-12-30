extends SceneTree
## Levels only at the mirror (Drayton, Dec 14 2026).
## Usage: godot --headless --path . -s tools/qa/mirror_level_test.gd
##   bank:    XP picked up during a floor banks: no level, no skill point, nothing to spend
##   mirror:  stepping through applies the banked levels (+4 max health and +8 heal each, damage, level + 1 points); the
##            next floor opens paused on the level-up screen, where points can be spent
##   stay:    the screen stays up (button, Esc, skills key) until every point is spent, or the tree has nothing left
##   bag:     the inventory opens over the screen and closes back to it
##   final:   the island's mirror applies the banked XP before the victory screen
## Prints one PASS/FAIL line per check.
var _f := 0
var _game = null
var _old_player = null
var _results: Array = []
var _max_before := 0.0


func _check(name: String, ok: bool, info: String = "") -> void:
	_results.append("%s %s %s" % ["PASS" if ok else "FAIL", name, info])


## A node next to what's learned: one point.
func _press(hud, action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	hud._unhandled_input(ev)


func _first() -> String:
	for id in _game.tree.nodes:
		if _game.tree.open(id, _game.skills):
			return id
	return ""


func _physics_process(_delta: float) -> bool:
	_f += 1
	_game = root.get_node_or_null("Game")
	if _game: _game.tree_rules = true
	if _game == null:
		return false
	if _f == 3:
		_game.start_run_as("guardian")
		return false
	if _f < 60:
		return false
	if _f == 60:
		_check("a shard is worth 2 XP and level 2 needs 40", _game.SHARD_XP == 2 and _game.xp_need(1) == 30 and _game.xp_need(2) == 40)
		_game.add_xp(80)                                 # 30 + 40: two levels' worth
		_check("XP banks during the floor", _game.level == 1 and _game.skill_points == 0 and _game.pending_levels() == 2,
				"level %d, points %d, pending %d" % [_game.level, _game.skill_points, _game.pending_levels()])
		_check("the XP ring starts over for level 4", absf(_ring() - 0.2) < 0.01, "ring %.2f" % _ring())      # 10 left of 50
		var hud = get_first_node_in_group("HUD")
		hud._process(0.0)
		var lit: float = hud._gold_t
		hud._process(2.0)
		_check("...with one gold flash", lit > 1.0 and hud._gold_t == 0.0 and hud._vitals._gold == 0.0)
		_game.add_xp(15)
		_check("...and fills toward it", _game.xp_toward() == 25 and absf(_ring() - 0.5) < 0.01, "%d XP, ring %.2f" % [_game.xp_toward(), _ring()])
		_game.xp -= 15
		_game.skill_points = 1
		_check("points can't be spent mid-floor", _game.take_skill(_first()) == "Spend skill points at the mirror")
		_game.skill_points = 0
		_game.health = 50.0
		_max_before = float(_game.stats.max_health)
		_old_player = get_first_node_in_group("Player")
		_game.next_floor()
		return false
	if _old_player != null:
		var p = get_first_node_in_group("Player")
		if p == null or p == _old_player or _f < 75:
			return false
		_old_player = null
		return false
	if _f < 140:
		return false
	var hud = get_first_node_in_group("HUD")
	_check("the mirror applies the banked levels", _game.level == 3 and _game.skill_points == 7 and _game.floor_num == 2,
			"level %d, points %d, floor %d" % [_game.level, _game.skill_points, _game.floor_num])
	_check("each level adds max health and heals", is_equal_approx(float(_game.stats.max_health), _max_before + 8.0)
			and is_equal_approx(float(_game.health), 74.0), "max %.0f, health %.1f" % [_game.stats.max_health, _game.health])
	_check("the next floor opens paused on the level-up screen", paused and hud._skill_panel.visible and _game.at_mirror
			and hud._skill_panel.close.text == "Spend all points", "paused %s, panel %s" % [paused, hud._skill_panel.visible])
	_check("points can be spent there", _game.take_skill(_first()) == "" and _game.skill_points == 6)
	for key in ["quit", "skills"]:
		_press(hud, key)
	hud._skill_panel.close.pressed.emit()
	_check("it stays up while points are left", paused and hud._skill_panel.visible and _game.at_mirror)
	# the inventory opens over it, by key and button, and closing it goes back to the tree
	for how in ["inventory", "quit", "skills"]:
		if how == "quit":
			hud._skill_panel.gear.pressed.emit()
		else:
			_press(hud, "inventory")
		var up: bool = hud._inventory.visible and hud._skill_panel.visible and paused
		_press(hud, how)
		_check("the inventory opens over the tree and closes back to it (%s)" % how, up and not hud._inventory.visible
				and hud._skill_panel.visible and paused and _game.at_mirror and hud._menu_open)
	while _game.skill_points > 1:
		hud._on_skill_picked(_first())
	hud._skill_panel.close.pressed.emit()
	_check("...down to the last one", paused and hud._skill_panel.visible)
	hud._on_skill_picked(_first())
	_check("the button says Continue once they're spent", _game.skill_points == 0 and hud._skill_panel.close.text == "Continue")
	hud._skill_panel.close.pressed.emit()
	_check("Continue starts the floor", not paused and not hud._skill_panel.visible and not _game.at_mirror and not _game.level_screen)
	_press(hud, "inventory")
	var alone: bool = hud._inventory.visible and paused
	_press(hud, "inventory")
	_check("without the tree the inventory closes to the game", alone and not hud._inventory.visible and not paused and not hud._menu_open)
	_game.skill_points = 1
	_check("no spending between mirrors, and K closes with a point left", _game.take_skill(_first()) == "Spend skill points at the mirror" and not _game.must_spend())
	# nothing left on the tree to learn: you can leave with points over, and the next mirror doesn't stop you for them
	var learned: Dictionary = _game.skills.duplicate()
	for id in _game.tree.nodes:
		_game.skills[id] = true
	_game.at_mirror = true
	_check("a full tree lets you leave with points over", not _game.must_spend() and not _game.can_learn())
	_game.at_mirror = false
	_game.skills = learned
	_game.skill_points = 0
	# the final mirror (Codex review, Dec 2026): the run ends there, but its banked XP still levels you before
	# the victory screen shows and records the level
	_game.floor_num = LevelTheme.LAST_FLOOR
	_game.island = true                              # (floor 6's own mirror leads there: boss_island_test)
	var lv0: int = _game.level
	_game.add_xp(_game.xp_need())
	_game.next_floor()
	_check("the final mirror applies the banked levels", _game.level == lv0 + 1 and _game.best_level >= lv0 + 1
			and hud._death_panel.values["Level"] == str(lv0 + 1) and not _game.level_screen,
			"level %d -> %d, best %d, '%s'" % [lv0, _game.level, _game.best_level, hud._death_panel.values["Level"]])
	_check("the run ends after the floor 6 boss", LevelTheme.LAST_FLOOR == 6 and _game.floor_num == 6 and paused
			and hud._death_panel.visible and LevelTheme.boss_for("amethyst", LevelTheme.LAST_FLOOR) != "")
	var failed := false
	for r in _results:
		print("MIRROR ", r)
		if String(r).begins_with("FAIL"):
			failed = true
	quit(1 if failed else 0)
	return true


## How full the HUD's XP ring is.
func _ring() -> float:
	return float(get_first_node_in_group("HUD")._vitals._mat.get_shader_parameter("xp"))
