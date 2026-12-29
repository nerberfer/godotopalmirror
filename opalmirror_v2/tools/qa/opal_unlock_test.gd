extends SceneTree
## Opal and what it unlocks (scripts/Important/unlocks.gd, the hub's opal pool):
##   list:    every keystone in the tree is either there from the start or sold, two free in each branch
##   saves:   save 1 is all open in the editor; 2 and 3 start with two keystones a branch and no cursed items; an older save
##            without opal keeps everything it had
##   trees:   a new save's trees never roll a locked keystone and never miss one, whatever the class; all of them turn up
##            once bought; the next run is sure to roll one just bought, once
##   opal:    each floor pays, more the first time; the sandbox and developer runs pay nothing; it is kept on disk
##   pool:    in the real hub, by its buttons: the first click asks, the second pays; too dear does nothing; save 1 has it all
##   floor:   clearing a real floor pays
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_unlock_test.gd
## Under xvfb (the same with --rendering-driver opengl3 --resolution 2560x1440) it saves pictures to QA_OUT (default /tmp/opal).
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_opal_test_%d" % OS.get_process_id()
var U: Script
var T: Script
var _g
var _fail := false
var _started := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("OPAL %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _process(_d: float) -> bool:
	_g = root.get_node_or_null("Game")
	if _g != null and not _started:
		_started = true
		_run()
	return false


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _shot(what: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var out := OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/tmp/opal"
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = true         # (drawn only for the pictures: needs --fixed-fps)
	await _wait(5)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, what])
	RenderingServer.render_loop_enabled = false


func _keys_of(tree) -> Array:
	return tree.nodes.values().filter(func(n): return n.kind == "key" and n.region != "combo").map(func(n): return n.name)


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	await _wait(3)
	U = load("res://scripts/Important/unlocks.gd")
	T = load("res://scripts/Important/skill_tree.gd")
	SaveSlots.dir = DIR
	_list()
	_saves()
	_trees()
	_opal()
	await _pool()
	await _floor()
	for i in 3:
		for f in DirAccess.get_files_at(SaveSlots.folder(i + 1)):
			DirAccess.remove_absolute(SaveSlots.folder(i + 1) + "/" + f)
		DirAccess.remove_absolute(SaveSlots.folder(i + 1))
	DirAccess.remove_absolute(DIR)
	print("OPAL DONE ", "FAIL" if _fail else "PASS")
	quit(1 if _fail else 0)


func _list() -> void:
	var bad: Array = []
	for from: Dictionary in [T.STATUS, T.CLASSES, T.MOVES]:
		for branch: String in from:
			var real: Array = from[branch]["keys"].map(func(w): return w[0])
			var ours: Array = U.KEYS.get(branch, []).duplicate()
			real.sort()
			ours.sort()
			if real != ours or ours.size() - U.FREE > U.PRICES.size():
				bad.append(branch)
	_check("every keystone is free or sold, by its own name", bad.is_empty() and U.KEYS.size() == 12, str(bad))
	var sum := 0
	for p in U.wares().values():
		sum += p
	_check("40 keystones and the cursed items are sold", U.wares().size() == 41, "%d opal in all" % sum)


func _saves() -> void:
	_g.open_slot(1)
	_check("save 1 has everything in the editor", _g.all_open() and _g.cursed_unlocked)
	SaveSlots.write(2, {"version": 1, "best_floor": 4, "best_level": 8, "runs": 9, "wins": {"guardian": 1}, "met": ["toad_boss"], "class": "grappler"})
	_g.open_slot(2)
	var d := SaveSlots.read(2)
	_check("an older save keeps what it had", int(d.best_floor) == 4 and int(d.runs) == 9 and int(d.wins.guardian) == 1 and d.met == ["toad_boss"], str(d))
	_check("... and starts with cursed items and 40 keystones locked", not _g.all_open() and not _g.cursed_unlocked and U.locked_keys(_g.progress).size() == 40)
	_g.sandbox = true
	_check("the sandbox has everything on any save", _g.all_open() and _g.cursed_unlocked)
	_g.sandbox = false


func _trees() -> void:
	_g.open_slot(3)
	var locked: Array = U.locked_keys(_g.progress)
	var bad: Array = []
	for cls: String in T.CLASSES:
		_g.player_class = cls
		for s in 60:
			_g.new_tree(s)
			var keys := _keys_of(_g.tree)
			if keys.size() != 12 or keys.any(func(k): return k in locked):
				bad.append([cls, s])
	_check("a new save's trees are whole, with no locked keystone", bad.is_empty(), str(bad.slice(0, 3)))
	_g.progress["opal"] = 5
	_check("a keystone is bought once, for its price", _g.buy_unlock("searing_crescendo") and int(_g.progress.opal) == 0 and not _g.buy_unlock("searing_crescendo"))
	_check("not without the opal, nor what isn't sold", not _g.buy_unlock("white_heat") and not _g.buy_unlock("pyre") and not _g.buy_unlock("nonsense"))
	var sure := 0
	for s in 30:
		_g.new_tree(s)
		sure += int("Searing Crescendo" in _keys_of(_g.tree))
	_check("the next run is sure to roll it", sure == 30, str(sure))
	_g._rolled_new_keys()
	sure = 0
	for s in 30:
		_g.new_tree(s)
		sure += int("Searing Crescendo" in _keys_of(_g.tree))
	_check("later ones may", sure > 2 and sure < 25, str(sure))
	_check("kept on disk", U.has(SaveSlots.read(3), "searing_crescendo") and not SaveSlots.read(3).has("new_keys"))
	_g.progress["opal"] = 10000
	for id: String in U.wares():
		_g.buy_unlock(id)
	_g._rolled_new_keys()
	var seen := {}
	_g.player_class = "guardian"
	for s in 300:
		_g.new_tree(s)
		for k in _keys_of(_g.tree):
			seen[k] = true
	_check("with everything bought, all of them turn up", seen.size() == 64 and _g.cursed_unlocked, str(seen.size()))


func _opal() -> void:
	_g.progress = SaveSlots.fresh()
	_g.opal_run = 0
	_g.floor_num = 1
	_check("floor 1 pays 1, and 5 more the first time", _g.earn_opal() == 6 and _g.earn_opal() == 1)
	_g._save_progress()
	_g.progress = SaveSlots.read(3)                    # (numbers come back from a file as floats)
	_check("... also after loading the save", _g.earn_opal() == 1 and int(_g.progress.opal) == 8, str(_g.progress.get("opal")))
	_g.floor_num = 6
	_check("floor 6 pays 30 + 5", _g.earn_opal() == 35)
	_g.island = true
	_check("the last boss pays 50", _g.earn_opal() == 50 and _g.opal_run == 93, str(_g.opal_run))
	_g.island = false
	for flag: String in ["sandbox", "dev_run"]:
		_g.set(flag, true)
		_check("nothing in the %s" % flag, _g.earn_opal() == 0)
		_g.set(flag, false)
	_check("what was earned is on disk at once", int(SaveSlots.read(3).opal) == 93)


func _pool() -> void:
	_g.progress["opal"] = 20
	_g.go_hub()
	await _wait(50)
	var hub = get_first_node_in_group("Hub")
	var hud = get_first_node_in_group("HUD")
	_check("the pool stands in the hub", hub.pool != null and hub.pool.title == "Opal Pool")
	var p = get_first_node_in_group("Player")
	var at: Vector3 = hub.pool.global_position
	p.global_position = at - at.normalized() * 2.4 + Vector3.UP * 1.2
	p.get_node("Head").rotation.y = atan2(-at.x, -at.z)
	for i in 20:
		await physics_frame
	_check("you can use it from its edge", hub.pool.inside)
	await _shot("hub_pool")
	hub.pool.used.emit()
	await _wait(3)
	var s = hud._opal_screen
	_check("it opens over a paused game", s.visible and paused)
	s.branches["burn"].pressed.emit()
	await _wait(2)
	await _shot("burn")
	s.cards["conflagration"].pressed.emit()
	await _wait(1)
	_check("too dear: nothing happens", s._asking == "" and int(_g.progress.opal) == 20)
	s.cards["white_heat"].pressed.emit()
	await _wait(1)
	_check("the first click only asks", int(_g.progress.opal) == 20 and s._asking == "white_heat")
	await _shot("asking")
	s.cards["white_heat"].pressed.emit()
	await _wait(1)
	_check("the second pays", int(_g.progress.opal) == 8 and U.has(_g.progress, "white_heat") and not s.cards.has("white_heat"))
	var tall := 0.0
	for branch: String in s.branches:
		s.branches[branch].pressed.emit()
		await _wait(2)
		tall = maxf(tall, s._list.position.y + s._list.size.y)
		for c in s._list.get_children():
			for l: Label in c.find_children("*", "Label", true, false):
				if l.position.y + l.get_minimum_size().y > s.CARD_H + 2.0:
					_check("%s fits its card" % l.text, false, str(l.get_minimum_size()))
	_check("every branch fits the screen", tall <= s.SIZE.y - 12.0, str(tall))
	await _shot("cursed")
	s.branches["chill"].pressed.emit()
	await _shot("chill")
	s.close()
	await _wait(2)
	_check("closing it goes back to the hub", not paused)
	_g.open_slot(1)
	hud.show_opal_pool()
	await _wait(2)
	_check("save 1: nothing left to buy", s.cards.is_empty())
	await _shot("save_1")
	s.close()


func _floor() -> void:
	_g.open_slot(3)
	var had := int(_g.progress.get("opal", 0))
	_g.start_run_as("guardian")
	await _wait(60)
	var d = get_first_node_in_group("Dungeon")
	_check("a real run on this save is locked", not _g.dev_run and not _g.all_open())
	d._full_clear()
	await _wait(3)
	_check("clearing a floor pays", int(SaveSlots.read(3).opal) == had + 1, "%d, then %d" % [had, int(SaveSlots.read(3).opal)])
	await _shot("floor_clear")
	var hud = get_first_node_in_group("HUD")
	hud.show_death()
	hud._death_panel.finish()
	_check("the end screen says so", hud._death_panel.values.get("Opal", "") == "+1")
	await _shot("death")
	_g.slot = 0
	paused = false
