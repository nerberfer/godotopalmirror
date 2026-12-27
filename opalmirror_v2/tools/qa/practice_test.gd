extends SceneTree
## Combat practice (scripts/World/practice.gd): what the menu lets you fight, and every fight in it.
##   known:   only what this save has killed (or cleared the floors of); a kill in a run is kept, one in practice isn't
##   fights:  each enemy, three at once, and each boss stands in its place, comes for you, and its death ends the fight
##   you:     class, weapon and gear are what you picked; trying again is the same fight; nothing is logged
## Usage: godot --headless --path . -s tools/qa/practice_test.gd      PRACTICE_PART=1 or 2: only half of the fights
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_practice_test_%d" % OS.get_process_id()
var _g
var _fail := false
var _started := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("PRACTICE %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _place():
	return get_first_node_in_group("Practice")


func _kill() -> void:
	for i in 40:                                       # (some come back up, or are shut in a shell for a while)
		for e in get_nodes_in_group("Enemy"):
			if not e.is_dead:
				e.health_component.damage(Attack.new(1.0e9, null, 0.0))
				if not e.is_dead:
					e.health_component.health = 0.5
		await _ticks(4)
		if _place() == null or _place().won:
			return


func _run() -> void:
	await _ticks(3)
	SaveSlots.dir = DIR
	_g.open_slot(1)
	_g.player_class = "guardian"
	_g.go_hub()
	await _ticks(20)
	var P: Script = load("res://scripts/World/practice.gd")
	_check("a new save can only fight the dummy", P.known("dummy") and not P.roster().any(func(r): return (r[1] + r[2]).any(func(f): return P.known(f))))
	_g.start_run_as("guardian")
	await _ticks(30)
	var d = get_first_node_in_group("Dungeon")
	var e = d.ENEMY_SCENES["burrower"].instantiate()
	d.entities.add_child(e)
	d.register_enemy(e, false)
	await _ticks(2)
	e.health_component.damage(Attack.new(1.0e9, null, 0.0))
	await _ticks(2)
	_check("a kill in a run is kept", SaveSlots.read(1).get("killed", []) == ["burrower"] and P.known("burrower") and not P.known("scarab"))
	_g.best_floor = 3
	_check("cleared floors open their ordinary enemies", P.known("scarab") and P.known("sentry") and not P.known("toad") and not P.known("scarab_boss"))
	_g.best_floor = 0
	_g.go_hub()
	await _ticks(20)
	_g.go_practice()
	await _ticks(20)
	_check("a new save arrives on the first mission", _place().challenge != null and _place().challenge.def.id == "beat" and _place().foes.size() == 1)
	_g.practice_leave()
	await _ticks(20)
	var hud = get_first_node_in_group("HUD")
	_check("the arena, nobody in it", _place() != null and _place().time < 0.0 and not _g.hub and get_nodes_in_group("Enemy").is_empty())
	_place().board.used.emit()
	var early = hud._practice_screen
	early.pick("burrower")
	_check("before the lessons only the dummy is there to hit", early.locked() and early.fight_btn.text == "Lessons")
	early.pick("dummy")
	_check("which always is", not early.locked() and early.fight_btn.text == "Fight" and not early.fight_btn.disabled)
	early.pick("burrower")
	early.fight_btn.pressed.emit()
	_check("the button leads to them", hud._lesson_screen.visible and not early.visible and paused)
	hud._lesson_screen.close()
	_g.progress.challenges = {}
	for c: Dictionary in load("res://scripts/World/challenge.gd").LIST:
		if c.get("cls", "guardian") == "guardian":
			_g.progress.challenges[c.id] = 1
	_place().board.used.emit()
	var s = hud._practice_screen
	_check("the enemies' station opens the menu", s.visible and paused and s.foe == "burrower" and s.tiles.size() == 19)
	s.pick("scarab")
	_check("one you haven't killed can't be picked", s.fight_btn.disabled)
	s.close()
	_check("closing it goes back", not paused and not hud._menu_open)

	var part := OS.get_environment("PRACTICE_PART")
	var all: Array = []
	for r: Array in P.roster():
		all.append_array(r[1] + r[2])
	for i in all.size():
		if part != "" and i % 2 != int(part) - 1:
			continue
		var foe: String = all[i]
		var many := 1 if foe.ends_with("_boss") else 3
		_g.practice_fight(foe, many, false, "arcanist", "maul")
		await _ticks(12)
		var place = _place()
		var there: Array = place.foes.duplicate() if place else []
		var p = get_first_node_in_group("Player")
		_g.god = true
		p.health_component.set("god", true)
		var ok: bool = there.size() == many and there.all(func(x): return is_instance_valid(x) and x.global_position.y > -0.5 and x.global_position.y < 4.0) \
				and _g.island == (foe in LevelTheme.ISLAND_BOSSES)
		var woke := false
		for k in 360:
			await physics_frame
			p.health_component.health = p.health_component.MaxHealth
			woke = there.any(func(x): return is_instance_valid(x) and x.state_machine.current_state != null and x.state_machine.current_state.name != &"EnemyWander")
			if woke:
				break
		await _kill()
		_check("%s: stands there, comes for you, falls" % foe, ok and woke and _place() != null and _place().won, "%d of %d, awake %s, over %s" % [there.size(), many, woke, _place() != null and _place().won])
	_check("your class and weapon", _g.player_class == "arcanist" and _g.equipped.head.type == "maul" and _g.equipped.head.get("rusted", false) and _g.floor_num == 1)
	_check("no kill in practice is kept, and no run", SaveSlots.read(1).get("killed", []) == ["burrower"] and SaveSlots.read(1).get("bosses", {}).is_empty() and int(SaveSlots.read(1).runs) == 0)

	_g.practice_fight("hydra_boss", 1, true, "grappler", "spear")
	await _ticks(12)
	var kit := str(_g.equipped)
	_check("typical gear", _g.floor_num == 4 and _g.level > 3 and _g.equipped.head.type == "spear" and not _g.equipped.head.get("rusted", false), "level %d" % _g.level)
	_g.restart_run()
	await _ticks(12)
	_check("trying again is the same fight", str(_g.equipped) == kit and _place().foes.size() == 1)
	_g.practice_fight("wisp_boss", 1, false)
	await _ticks(12)
	await _kill()
	await _ticks(240)
	var out: Array = _place().get_children().filter(func(n): return n.has_signal("entered"))
	_check("a mirror leads off the island", out.size() == 1)
	if out.size() == 1:
		out[0].entered.emit()
		await _ticks(12)
		_check("and back to the arena", not _g.island and _place() != null and _place().board != null and _g.practice.foe == "")
	_g.go_hub()
	await _ticks(20)
	_check("and the hub ends it", _g.practice.is_empty() and _g.hub and not _g.sandbox and _g.equipped.head.type == "sickle")
	_g.close_slot()
	for f in DirAccess.get_files_at(DIR + "/save_1"):
		DirAccess.remove_absolute(DIR + "/save_1/" + f)
	DirAccess.remove_absolute(DIR + "/save_1")
	DirAccess.remove_absolute(DIR)
	print("PRACTICE ", "FAILED" if _fail else "OK")
	quit(1 if _fail else 0)
