extends SceneTree
## Opal and what it unlocks (scripts/Important/unlocks.gd, the hub's opal pool):
##   list:    every keystone in the tree is either there from the start or sold, one free in each branch
##   saves:   save 1 is all open in the editor; 2 and 3 start with one keystone a branch and no cursed items; an older save
##            without opal keeps everything it had
##   first:   a new save's first run has no tree and no status on any item
##   grow:    each section bought joins the tree, a status with its gem and bonuses; any mix is whole, with no two nodes on top of
##            each other; what it had keeps its skills; two statuses share a Fusion; points grow with the sections, 13 to 63 by level 10
##   parts:   a new save drops one basic part per slot; the others are sold past their gate, or come with a class or a status
##   trees:   a new save's trees never roll a locked keystone and never miss one, whatever the class; all of them turn up
##            once bought; the next run is sure to roll one just bought, once
##   opal:    each floor pays, more the first time; the sandbox and developer runs pay nothing; it is kept on disk
##   pool:    in the real hub, by its buttons: one door, then more as gates open; a click picks, the button pays; save 1 has it all
##   classes: a new save has the Guardian; the others are sold once their missions are met; class screen, practice, the first run's end
##   missions: a real run: kills, chests and combos open gates; what was bought is in the first chest; mastery, an order, its package;
##            part of a floor pays
##   floor:   clearing a real floor pays
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_unlock_test.gd
## OPAL_PART=1 (the lists and rolls), 2 (pool), 3 (classes), 4 (missions, floor) runs one part, so that they can run side by side.
## Under xvfb (the same with --rendering-driver opengl3 --resolution 2560x1440) it saves pictures to QA_OUT (default /tmp/opal).
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_opal_test_%d" % OS.get_process_id()
var U: Script
var D: Script
var T: Script
var _g
var _fail := false
var _started := false
var _missions_done := false
var _classes_done := false       # (a script error would end that part early, unseen)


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
	D = load("res://scripts/Items/item_db.gd")
	T = load("res://scripts/Important/skill_tree.gd")
	SaveSlots.dir = DIR
	if _part(1):
		_list()
		_saves()
		_first()
		_grow()
		_parts()
		_trees()
		_opal()
	if _part(2):
		await _pool()
	if _part(3):
		await _classes()
		_check("the class checks all ran", _classes_done)
	if _part(4):
		await _missions()
		_check("the mission checks all ran", _missions_done)
		await _floor()
	for i in 3:
		if not DirAccess.dir_exists_absolute(SaveSlots.folder(i + 1)):
			continue
		for f in DirAccess.get_files_at(SaveSlots.folder(i + 1)):
			DirAccess.remove_absolute(SaveSlots.folder(i + 1) + "/" + f)
		DirAccess.remove_absolute(SaveSlots.folder(i + 1))
	DirAccess.remove_absolute(DIR)
	print("OPAL DONE ", "FAIL" if _fail else "PASS")
	quit(1 if _fail else 0)


func _part(n: int) -> bool:
	return not OS.has_environment("OPAL_PART") or OS.get_environment("OPAL_PART") == str(n)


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
	_check("52 keystones are sold", U.sold_keys().size() == 52)


func _saves() -> void:
	_g.open_slot(1)
	_check("save 1 has everything in the editor", _g.all_open() and _g.cursed_unlocked)
	SaveSlots.write(2, {"version": 1, "best_floor": 4, "best_level": 8, "runs": 9, "wins": {"guardian": 1}, "met": ["toad_boss"], "class": "grappler"})
	_g.open_slot(2)
	var d := SaveSlots.read(2)
	_check("an older save keeps what it had", int(d.best_floor) == 4 and int(d.runs) == 9 and int(d.wins.guardian) == 1 and d.met == ["toad_boss"], str(d))
	_check("... with its tree and classes, cursed items and most keystones locked", not _g.all_open() and not _g.cursed_unlocked and _g.tree_open()
			and U.class_open(_g.progress, "grappler") == false and U.locked_keys(_g.progress).size() in range(38, 52), str(U.locked_keys(_g.progress).size()))
	var old := {"runs": 3.0, "bosses": {"guardian": {"sentry_boss": 1.0}}, "unlocks": ["jump", "crit", "head:maul", "boots:wind"]}
	U.bring_up(old)
	_check("a save from before the missions keeps its menus and class", ["skills", "moves", "statuses", "weapons", "gear", "grappler", "pyre"].all(func(g): return U.has(old, g))
			and not U.has(old, "guardian_gear"), str(old.unlocks))
	_g.sandbox = true
	_check("the sandbox has everything on any save", _g.all_open() and _g.cursed_unlocked)
	_g.sandbox = false


## Every status anything rolled carries, over many items of every kind and rarity.
func _rolled() -> Dictionary:
	var seen := {}
	for cls: String in ["guardian", "arcanist"]:
		_g.player_class = cls
		for i in 1500:
			var it: Dictionary = D.roll_part(1 + i % 6, 4.0)
			var opts: Array = D.reforge_options(it, 0) if not it.affixes.is_empty() else []
			var copy := it.duplicate(true)
			copy.affixes.append_array(opts)
			for th: String in D.item_roles(copy):
				seen[th] = true
			if it.has("prop"):
				seen[D.LEGENDARY_PROPS[it.prop].theme] = true
			if it.kind == "gem":
				seen["gem"] = true
	return seen


func _first() -> void:
	SaveSlots.write(3, SaveSlots.fresh())
	_g.open_slot(3)
	_check("a new save has no tree and no status", not _g.tree_open() and _g.open_statuses().is_empty())
	var seen := _rolled()
	_check("no item has a status, and there are no gems", seen.is_empty(), str(seen))
	_check("a sure legendary is Epic without them", int(D.roll_legendary(6).rarity) == 3)
	_g.player_class = "guardian"
	_g.new_run()
	_check("points still bank", _g.points_at(2) == 1, str(_g.points_at(2)))
	_check("only the skill tree can be seen, and it isn't for sale yet", U.GATES.keys().filter(func(g): return U.shown(_g.progress, g)) == ["skills"]
			and U.ready_gates(_g.progress).is_empty())
	_g.progress = SaveSlots.fresh()


func _grow() -> void:
	var total := func() -> int:
		var n := 0
		for lv in range(2, 11):
			n += _g.points_at(lv)
		return n
	var all: Array = T.SECTIONS
	var bad: Array = []
	var close := 999.0
	var far := 0
	for s in 330:                                       # every size, in all sorts of mixes
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var k := s % 12
		var mine: Array = T._shuffled(all, rng).slice(0, k)
		_g.progress["unlocks"] = mine.duplicate()
		if s < 12 and total.call() != 13 + roundi(k * 50.0 / 11.0) and absi(total.call() - (13 + roundi(k * 50.0 / 11.0))) > 1:
			bad.append([k, "points", total.call()])
		_g.player_class = ["guardian", "grappler", "arcanist"][s / 12 % 3]
		_g.new_tree(s)
		var t = _g.tree
		var want: Array = mine + [_g.player_class]
		var got: Array = t.clusters.keys()
		want.sort()
		got.sort()
		if want != got:
			bad.append([k, s, got])
		var ids: Array = t.nodes.keys()
		for id: String in ids:
			if t.nodes[id].kind != "start" and t.path_to(id, {}).is_empty():
				bad.append([k, s, id])
		for i in ids.size():
			for j in range(i + 1, ids.size()):
				close = minf(close, t.nodes[ids[i]].pos.distance_to(t.nodes[ids[j]].pos))
		var sts: int = mine.filter(func(m): return T.STATUS.has(m)).size()
		if t.fusions.size() != sts / 2:
			bad.append([k, s, "fusions", t.fusions.size()])
		for c: String in t.clusters:
			far = maxi(far, t.path_to(t.clusters[c][-1], {}).size())
		if k < 11:                                       # one more: what was there keeps its skills, and the first Fusion stays
			var more: Array = all.filter(func(m): return not m in mine).slice(0, 1)
			var big = T.new(s, _g.player_class, U.locked_keys(_g.progress), [], mine + more + [_g.player_class], t.sockets)
			for c: String in t.clusters:
				if t.clusters[c].any(func(id): return not big.nodes.has(id) or big.nodes[id].name != t.nodes[id].name):
					bad.append([k, s, c, "changed"])
			if t.fusions.any(func(f): return not big.nodes.has(f)):
				bad.append([k, s, "lost a Fusion"])
	_check("a tree of any sections is whole, and grows without changing them", bad.is_empty(), str(bad.slice(0, 4)))
	_check("no node lies on another", close > 9.0, "%.1f" % close)
	_check("no keystone is out of a run's reach", far <= 14, str(far))
	_g.progress["unlocks"] = []
	_check("13 points by level 10 with your class alone", total.call() == 13, str(total.call()))
	_g.progress["unlocks"] = all.duplicate()
	_check("63 with it all", total.call() == 63, str(total.call()))
	_g.progress["unlocks"] += ["grappler", "arcanist"]
	_g.new_tree(1)
	_check("everything bought and every class: the full map", _g.tree.classic)
	_g.progress["unlocks"] = ["charge"]
	var seen := _rolled()
	seen.erase("gem")
	_check("with Shock, items have Shock alone", seen.keys() == ["charge"], str(seen))
	_g.progress["unlocks"] = ["skills"]
	_g.progress["opal"] = 400
	_check("a status waits for its gate", U.price(_g.progress, "crit") == 0 and not _g.buy_unlock("crit"))
	var paid: Array = []
	for id: String in ["statuses", "crit", "blood", "poison", "moves", "slide", "jump"]:
		paid.append(U.price(_g.progress, id))
		_g.buy_unlock(id)
	_check("then any order, each dearer", paid == [3, 5, 8, 12, 2, 4, 8], str(paid))
	_check("the first comes with the gate", U.has(_g.progress, "burn") and U.has(_g.progress, "dash") and _g.open_sections().size() == 7)
	_g.progress = SaveSlots.fresh()


## kind -> its types among many drops.
func _drops(cls: String) -> Dictionary:
	_g.player_class = cls
	var out := {}
	for i in 1500:
		var it: Dictionary = D.roll_part(1 + i % 6, 1.0)
		out.get_or_add(it.kind, {})[it.type] = true
	return out


func _parts() -> void:
	_g.progress = SaveSlots.fresh()
	var got := _drops("guardian")
	_check("a new save drops one basic part a slot", got.size() == 8 and got.values().all(func(t): return t.size() == 1), str(got))
	var kit: Dictionary = D.starting_kit("guardian")
	_check("... the kinds you start with", ["head", "haft", "face", "armor", "flask"].all(func(k): return got[k].has(kit[k].type)))
	_g.progress["opal"] = 100
	_g.progress["unlocks"] = ["weapons", "gear"]
	var paid: Array = []
	for id: String in ["head:maul", "haft:iron", "head:spear", "boots:wind"]:
		paid.append(U.price(_g.progress, id))
		_g.buy_unlock(id)
	_check("each page has its own prices, rising", paid == [2, 3, 4, 2], str(paid))
	got = _drops("guardian")
	_check("what you bought drops", got.head.size() == 3 and got.haft.size() == 2 and got.boots.size() == 2 and got.face.size() == 1, str(got))
	_check("a locked class's parts aren't sold", U.price(_g.progress, "hook:harpoon") == 0 and U.price(_g.progress, "scroll:firebolt") == 0 and U.price(_g.progress, "head:pick") == 0)
	_g.progress["unlocks"].append("grappler")
	got = _drops("grappler")
	_check("a new class brings its weapon and its basic parts", got.head.has("sickle") and got.haft.has("bone") and got.hook.keys() == ["claw"], str(got))
	_g.progress["unlocks"].append("grappler_gear")
	_check("... and its others are for sale past their gate", U.price(_g.progress, "hook:harpoon") == 2)
	_g.progress["unlocks"].append("arcanist")
	_check("a scroll of a status comes with it", _drops("arcanist").scroll.keys() == ["spark"])
	_g.progress["unlocks"].append("chill")
	_check("... Frost Shards with Chill", _drops("arcanist").scroll.size() == 2)
	var n := 0
	for page: String in U.PAGES:
		n += U.parts(page).size()
	_check("45 parts are listed", n == 45, str(n))
	_g.progress = SaveSlots.fresh()


func _trees() -> void:
	_g.open_slot(3)
	_g.progress["unlocks"] = T.SECTIONS.duplicate()
	var locked: Array = U.locked_keys(_g.progress)
	var bad: Array = []
	for cls: String in T.CLASSES:
		_g.player_class = cls
		for s in 60:
			_g.new_tree(s)
			var keys := _keys_of(_g.tree)
			if keys.size() != 10 or keys.any(func(k): return k in locked):
				bad.append([cls, s])
	_g.progress["unlocks"] = []
	_check("trees never roll a locked keystone", bad.is_empty(), str(bad.slice(0, 3)))
	_check("a locked status's keystones aren't sold", U.price(_g.progress, "searing_crescendo") == 0)
	_g.progress["unlocks"] = ["skills", "statuses", "burn"]
	_g.progress["opal"] = 2
	_check("the weakest first: no other can be bought", not _g.buy_unlock("conflagration") and U.next_key(_g.progress, "burn") == "searing_crescendo")
	_check("a keystone is bought once, for its price", _g.buy_unlock("searing_crescendo") and int(_g.progress.opal) == 0 and not _g.buy_unlock("searing_crescendo"))
	_check("not without the opal, nor what isn't sold", not _g.buy_unlock("white_heat") and not _g.buy_unlock("ash_walker") and not _g.buy_unlock("nonsense"))
	var sure := 0
	for s in 30:
		_g.new_tree(s)
		sure += int("Searing Crescendo" in _keys_of(_g.tree))
	_check("the next run is sure to roll it", sure == 30, str(sure))
	_g._begun()
	sure = 0
	for s in 30:
		_g.new_tree(s)
		sure += int("Searing Crescendo" in _keys_of(_g.tree))
	_check("later ones may", sure > 2 and sure < 25, str(sure))
	_check("kept on disk", U.has(SaveSlots.read(3), "searing_crescendo") and not SaveSlots.read(3).has("new_keys"))
	for st: String in T.SECTIONS:
		if not st in _g.progress.unlocks:
			_g.progress.unlocks.append(st)
	_g.progress["opal"] = 10000
	_g.progress["bosses"] = {"grappler": {"sentry_boss": 1, "toad_boss": 1}, "guardian": {"sentry_boss": 1}}
	_g.progress["tally"] = {"kills": 60}
	for id: String in ["moves", "weapons", "head:maul", "head:sickle", "head:spear", "grappler", "arcanist", U.CURSED]:
		_g.buy_unlock(id)
	for branch: String in U.KEYS:
		while U.next_key(_g.progress, branch) != "" and _g.buy_unlock(U.next_key(_g.progress, branch)):
			pass
	_check("every branch was bought in order", U.locked_keys(_g.progress).is_empty(), str(U.locked_keys(_g.progress)))
	_g._begun()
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
	_check("floor 1 pays 2, and 5 more the first time", _g.earn_opal() == 7 and _g.earn_opal() == 2)
	_g._save_progress()
	_g.progress = SaveSlots.read(3)                    # (numbers come back from a file as floats)
	_check("... also after loading the save", _g.earn_opal() == 2 and int(_g.progress.opal) == 11, str(_g.progress.get("opal")))
	_g.floor_num = 6
	_check("floor 6 pays 30 + 5", _g.earn_opal() == 35)
	_g.island = true
	_check("the last boss pays 50", _g.earn_opal() == 50 and _g.opal_run == 96, str(_g.opal_run))
	_g.island = false
	for flag: String in ["sandbox", "dev_run"]:
		_g.set(flag, true)
		_check("nothing in the %s" % flag, _g.earn_opal() == 0)
		_g.set(flag, false)
	_check("what was earned is on disk at once", int(SaveSlots.read(3).opal) == 96)


func _pool() -> void:
	_g.open_slot(3)
	_g.progress = SaveSlots.fresh()
	_g.progress["path"] = 1
	_g.progress["runs"] = 3
	_g.progress["opal"] = 27
	_g.progress["tally"] = {"kills": 23, "chests": 8}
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
	_check("it starts with one door", s.doors.keys() == ["tree"] and s.page == "")
	await _shot("pool_new")
	s.doors["tree"].pressed.emit()
	await _wait(2)
	_check("... and one thing on it", s.medals.keys() == ["skills"])
	s.buy_btn.pressed.emit()
	await _wait(2)
	_check("then the tree's own menu, still short", s.medals.keys() == ["moves", "statuses", "combo", "wild", "guardian"], str(s.medals.keys()))
	await _shot("pool_tree_new")
	s.pick("combo")
	_check("a mission first", s.buy_btn == null)
	await _shot("pool_mission")
	s.back_out()
	_check("more doors, and two locked ones at most", s.doors.keys() == ["tree", "class", "weapons", "gear", "cursed"], str(s.doors.keys()))
	await _shot("pool")
	s.show_page("tree")
	s.pick("statuses")
	s.buy_btn.pressed.emit()
	await _wait(2)
	_check("Burn comes with the statuses", s.picked == "burn" and s.medals.burn.mine and int(_g.progress.opal) == 22, str(_g.progress.opal))
	s.medals["burn"].pressed.emit()
	await _wait(2)
	s.medals["chill"].pressed.emit()
	await _wait(2)
	_check("a click only picks", s.picked == "chill" and int(_g.progress.opal) == 22)
	await _shot("pool_section")
	s.buy_btn.pressed.emit()
	await _wait(1)
	_check("the button pays, and the next is dearer", int(_g.progress.opal) == 17 and s.medals.chill.mine and s._price("blood") == 8)
	s.medals["burn"].pressed.emit()
	s.keys["conflagration"].pressed.emit()
	_check("the strongest keystone isn't sold yet", s.buy_btn == null and int(_g.progress.opal) == 17)
	await _shot("pool_keystone")
	s.keys["searing_crescendo"].pressed.emit()
	s.buy_btn.pressed.emit()
	await _wait(1)
	_check("the weakest is", int(_g.progress.opal) == 15 and U.has(_g.progress, "searing_crescendo") and s._price("white_heat") == 5)
	s.show_page("weapons")
	_check("the weapons show how far they are", s.medals.keys() == ["weapons"] and s.buy_btn == null)
	await _shot("pool_weapons_locked")
	s.show_page("class")
	s.tabs["grappler"].pressed.emit()
	await _wait(2)
	_check("so does the Grappler", s.medals.keys() == ["grappler"] and s.buy_btn == null)
	await _shot("pool_grappler_locked")
	_g.progress["tally"]["kills"] = 60
	s.show_page("weapons")
	s.buy_btn.pressed.emit()
	await _wait(1)
	_check("a gate opens its page on what it brought", s.picked == "head:hatchet" and s.medals.size() == 10 and int(_g.progress.opal) == 12, str(s.medals.size()))
	_g.progress["unlocks"] += ["grappler", "arcanist", "guardian_gear", "grappler_gear", "arcanist_gear", "gear", "moves", "dash"]
	var over: Array = []
	for door: String in s.DOORS:
		for cls: String in (T.CLASSES.keys() if door == "class" else ["guardian"]):
			s.cls = cls
			s.show_page(door)
			for id: String in s.medals:
				s.pick(id)
				for k: String in [""] + s.keys.keys():
					s.pick_key(k)
					for l: Label in s._side.find_children("*", "Label", false, false):
						if l.position.y + l.get_minimum_size().y > s.SIZE.y - s.TOP - 16.0 - (25.0 if s.buy_btn else 0.0):
							over.append([id, k])
			await _wait(1)
			await _shot("pool_" + (cls if door == "class" else door))
	_check("every text fits its panel", over.is_empty(), str(over.slice(0, 6)))
	s.show_page("weapons")
	s.pick("head:maul")
	s.buy_btn.pressed.emit()
	_check("a part is bought", int(_g.progress.opal) == 9 and D.type_open("head", "maul"), str(_g.progress.opal))
	s.back_out()
	_check("back leads to the doors", s.visible and s.page == "")
	s.close()
	await _wait(2)
	_check("then it tells of the tree", hud._unlock_popup != null and hud._unlock_popup.visible and hud._unlock_popup.showing == "tree")
	hud._unlock_popup.on_btn.pressed.emit()
	await _wait(2)
	_check("closing it goes back to the hub", not paused)
	hud._close_skills()
	_g.open_slot(1)
	hud.show_opal_pool()
	await _wait(2)
	for door: String in s.DOORS:
		s.show_page(door)
		_check("save 1: nothing left to buy (%s)" % door, s.medals.values().all(func(m): return m.mine) and s.buy_btn == null)
	s.show_page("tree")
	await _wait(2)
	await _shot("save_1")
	s.close()


func _classes() -> void:
	_g.go_hub()                                        # (an open save's hub, held as an Arcanist)
	_g.player_class = "arcanist"
	SaveSlots.write(2, SaveSlots.fresh())
	_g.slot = 0
	_g.open_slot(2)
	_check("a new save has the Guardian only, whoever you last were", _g.open_classes() == ["guardian"] and _g.player_class == "guardian")
	_g.progress = {"bosses": {"arcanist": {"toad_boss": 1.0}}, "wins": {"grappler": 1.0}}
	U.bring_up(_g.progress)
	_check("a class with a boss or a win stays open", _g.open_classes().size() == 3)
	_g.progress = {"class": "arcanist"}
	_g.enter_hub()
	_check("a locked class kept in a save gives way to the Guardian", _g.player_class == "guardian" and _g.equipped.face != null)
	_g.progress = SaveSlots.fresh()
	_g.go_hub()
	await _wait(50)
	var hud = get_first_node_in_group("HUD")
	hud._class_screen.open()
	await _wait(2)
	var cards: Dictionary = hud._class_screen.cards
	_check("the mirror offers only the Guardian", not cards.guardian.disabled and cards.grappler.disabled and cards.arcanist.disabled)
	for id: String in cards:
		var l: Label = cards[id].get_meta("lock")
		_check("%s's lock line fits" % id, l.position.y + l.get_minimum_size().y < 170.0)
	hud._class_screen.pick("arcanist")
	_check("a locked card does nothing", hud._class_screen.visible and _g.hub and _g.player_class == "guardian")
	await _shot("classes_new")
	hud._class_screen.close()
	var page = load("res://scripts/UI/practice_page.gd").new()      # (what practice's two menus share)
	hud.add_child(page)
	page.build("")
	page.kit_rows(Vector2.ZERO)
	page.cls = "guardian"
	page.cls_btn.pressed.emit()
	_check("nor does practice offer the others", page.cls == "guardian")
	page.free()
	_g.dev_run = true
	_g.boss_beaten("sentry_boss")
	_g.dev_run = false
	_check("a developer run opens nothing", _g.open_classes().size() == 1)
	_g.boss_beaten("toad_boss")
	_check("nor does a boss of a later floor", _g.open_classes().size() == 1)
	_g.boss_beaten("sentry_boss")
	_check("the boss alone doesn't open the Grappler", _g.open_classes().size() == 1 and U.missions(_g.progress, "grappler").map(func(m): return m.have) == [1, 0, 0])
	hud._class_screen.open()
	await _wait(1)
	_check("its card says what is left", cards.grappler.get_meta("lock").text.contains("0/2") and not cards.grappler.get_meta("lock").text.contains("boss"), cards.grappler.get_meta("lock").text)
	for id: String in ["grappler", "arcanist"]:
		var l: Label = cards[id].get_meta("lock")
		_check("%s's lock lines fit" % id, l.position.y + l.get_minimum_size().y < 170.0)
	await _shot("classes_missions")
	hud._class_screen.close()
	_g.progress["unlocks"] = ["skills", "moves", "dash", "statuses", "burn", "jump", "crit"]
	_g.progress["opal"] = 60
	_check("with 2 statuses and 2 movements it is for sale", U.price(_g.progress, "grappler") == 10 and _g.buy_unlock("grappler") and _g.open_classes().size() == 2)
	hud._class_screen.open()
	_check("its card opens", not cards.grappler.disabled and cards.arcanist.disabled)
	await _shot("classes_grappler")
	hud._class_screen.close()
	_g.player_class = "grappler"
	_g.boss_beaten("burrower_boss")
	_check("the Arcanist asks for more", not U.ready(_g.progress, "arcanist") and U.missions(_g.progress, "arcanist").map(func(m): return m.have) == [1, 2, 0])
	_g.progress["unlocks"] += ["blood", "head:maul", "head:hatchet", "boots:wind", "armor:chain"]
	_check("... and is then sold, kept on disk", _g.buy_unlock("arcanist") and U.class_open(SaveSlots.read(2), "arcanist"))
	_g.progress = SaveSlots.fresh()
	_g.sandbox = true
	_g.player_class = "arcanist"                       # (as the F1 menu does)
	_g.go_hub()
	_check("the sandbox's class stays there", _g.player_class == "guardian")
	await _wait(50)
	_g.open_slot(1)
	_check("save 1 has all three", _g.open_classes().size() == 3)
	# a run ends: the tree opens, and shows itself once in the hub
	_g.open_slot(2)
	_g.progress = SaveSlots.fresh()
	_g.start_run_as("guardian")
	await _wait(60)
	hud = get_first_node_in_group("HUD")
	_g.mirror_from = 1
	_g.level = 2
	_check("the first run has no tree", not _g.tree_open())
	hud.show_skills() if _g.tree_open() else hud._say_levels()
	await _shot("first_level")
	_g.on_player_died()
	_check("dying puts it on sale", not _g.tree_open() and U.ready(_g.progress, "skills"))
	_check("a first run leaves 2 opal, and something to buy", int(_g.progress.opal) == 2 and _g.opal_run == 2 and _g.pool_due() and SaveSlots.read(2).pool_due)
	hud.show_death()
	hud._death_panel.finish()
	_check("the end screen shows it and offers only the hub", hud._death_panel.values.Opal == "+2" and not hud._death_panel.again.visible)
	await _shot("first_end")
	hud._death_panel.pool.pressed.emit()
	await _wait(2)
	_check("the pool opens there too", hud._opal_screen.visible and hud._opal_screen.doors.size() == 1)
	hud._opal_screen.show_page("tree")
	await _shot("end_pool")
	var saved: Dictionary = _g.progress.duplicate(true)
	hud._opal_screen.buy_btn.pressed.emit()
	hud._opal_screen.back_out()
	hud._opal_screen.back_out()
	await _wait(1)
	_check("bought there, you can go again at once", not hud._opal_screen.visible and hud._death_panel.visible and hud._death_panel.again.visible and paused and _g.tree_open())
	await _shot("end_bought")
	_g.progress = saved
	_g.restart_run()                                   # (without buying: to the hub)
	await _wait(60)
	hud = get_first_node_in_group("HUD")
	_check("not buying leads to the hub, which says the pool is next", _g.hub and hud._unlock_popup.visible and hud._unlock_popup.showing == "pool")
	await _wait(40)
	await _shot("popup_pool")
	hud._unlock_popup.on_btn.pressed.emit()
	await _wait(2)
	var pool = hud._opal_screen
	_check("which opens", pool.visible and paused and not pool._back_btn.visible)
	await _shot("first_pool")
	pool.back_out()
	_check("and stays", pool.visible)
	pool.close()
	await _wait(2)
	hud.show_classes()
	_check("the mirror leads to it too", pool.visible and not hud._class_screen.visible)
	_g.go_hub()                                        # (left and come back)
	await _wait(60)
	hud = get_first_node_in_group("HUD")
	pool = hud._opal_screen
	_check("it is still due", hud._unlock_popup.visible and hud._unlock_popup.showing == "pool")
	hud._unlock_popup.on_btn.pressed.emit()
	pool.show_page("tree")
	_check("the skill tree is all there is, for 2 opal", pool.medals.keys() == ["skills"] and pool.buy_btn != null and pool._price("skills") == 2)
	pool.buy_btn.pressed.emit()
	pool.back_out()
	_check("one unlock and you can go", int(_g.progress.opal) == 0 and not _g.pool_due() and pool._back_btn.visible)
	pool.back_out()
	await _wait(2)
	_check("the tree is announced", hud._unlock_popup.visible and hud._unlock_popup.showing == "tree")
	hud._unlock_popup.on_btn.pressed.emit()
	await _wait(2)
	hud.show_classes()
	_check("the mirror is open again", not pool.visible and hud._practice_ask.visible or hud._class_screen.visible)
	_g.start_run_as("guardian")
	_g._log_run("died")
	_check("only the first run does this", not _g.pool_due() and int(_g.progress.opal) == 0)
	_g.progress = SaveSlots.fresh()                    # the tree alone, bought at the end of a run
	_g.progress["unlocks"] = ["skills"]
	_g.progress["tree_new"] = true
	_g.go_hub()
	await _wait(50)
	hud = get_first_node_in_group("HUD")
	_check("the hub says so, once", hud._unlock_popup.visible and hud._unlock_popup.showing == "tree" and paused and not _g.progress.has("tree_new"))
	await _wait(40)
	await _shot("popup_tree")
	hud._unlock_popup.see_btn.pressed.emit()
	await _wait(3)
	_check("its button shows the tree", hud._skill_panel.visible and paused)
	var view = hud._skill_panel.view
	view._step = 0
	view._apply_zoom()
	view._clamp()
	var fits := func() -> bool:                         # all that is unlocked in view, and nothing else to point at
		return _g.tree.nodes.keys().all(func(id):
			var px: Vector2 = view.to_px(_g.tree.nodes[id].pos)
			return Rect2(Vector2.ZERO, view.size).has_point(px))
	view._end_grow()
	_check("only your class's skills are there, all in view", fits.call() and _g.tree.clusters.keys() == ["guardian"])
	var small: float = view.zoom
	await _shot("tree_new_whole")
	hud._close_skills()
	_check("nothing new: it doesn't come up again", _g.tree_growth().is_empty())
	_g.progress["opal"] = 12
	hud.show_opal_pool()
	_g.buy_unlock("statuses")
	hud._opal_screen.close()
	await _wait(3)
	_check("leaving the pool with a status, it grows into the tree", hud._skill_panel.visible and paused and not view._grow.is_empty()
			and _g.tree.clusters.burn.all(func(id): return view._grow.has(id)) and _g.tree_growth().is_empty())
	await _wait(70)
	await _shot("tree_grows")
	await _wait(110)
	_check("... and is all there", view._grow.is_empty() and fits.call(), "%.2f, then %.2f" % [small, view.zoom])
	await _shot("tree_one")
	hud._close_skills()
	var burn: String = _g.tree.nodes[_g.tree.clusters.burn[-1]].name
	_g.buy_unlock("chill")
	_check("a second one joins the first with their Fusion", _g.tree.nodes[_g.tree.clusters.burn[-1]].name == burn and _g.tree.fusions.size() == 1)
	hud._show_growth()
	await _wait(185)
	await _shot("tree_two")
	view._zoom_by(1, view.size * 0.5)
	_check("the wheel always zooms", view._step > 0 and view.zoom > view._fit(view._bounds()))
	hud._close_skills()
	_g.go_hub()
	await _wait(50)
	hud = get_first_node_in_group("HUD")
	_check("no popup without news", hud._unlock_popup == null and not paused)
	_g.progress = SaveSlots.fresh()
	_g.progress["unlocks"] = ["skills", "grappler"]    # (both bought at the end of a run)
	_g.progress["tree_new"] = true
	_g.progress["classes_new"] = ["grappler"]
	_g.go_hub()
	await _wait(90)
	hud = get_first_node_in_group("HUD")
	var pop = hud._unlock_popup
	_check("a new class is announced first", pop != null and pop.showing == "grappler")
	await _shot("popup_class")
	pop.on_btn.pressed.emit()
	_check("... then the tree", pop.visible and pop.showing == "tree")
	pop.on_btn.pressed.emit()
	_check("Continue goes back to the hub", not pop.visible and not paused and _g.take_news().is_empty())
	_g.progress["tree_new"] = true                     # it opened this run: at the next mirror, before the level screen
	_g.start_run_as("guardian")
	_g.level = 2
	_g.skill_points = 1
	_g.level_screen = true
	await _wait(90)
	hud = get_first_node_in_group("HUD")
	_check("mid-run it comes before the level screen", hud._unlock_popup != null and hud._unlock_popup.visible and not hud._skill_panel.visible)
	hud._unlock_popup.on_btn.pressed.emit()
	await _wait(2)
	_check("... which follows", hud._skill_panel.visible and paused)
	hud._close_skills()
	_classes_done = true


## Missions, finds, orders and a run's part pay, in a real run.
func _missions() -> void:
	_g.open_slot(3)
	_g.progress = SaveSlots.fresh()
	_g.progress["path"] = 1
	_g.progress["runs"] = 2
	_g.progress["unlocks"] = ["skills"]
	_g.progress["opal"] = 30
	_g.progress["tally"] = {"kills": 59, "chests": 7, "combo": 4}
	_g.progress["mastery"] = {"head:pick": 199, "burn": 299}
	_g.buy_unlock("statuses")
	_g.buy_unlock("grappler_gear")
	_g.progress["fresh"].append("hook:harpoon")
	_g.start_run_as("guardian")
	await _wait(60)
	_check("what this class can't use waits", _g.finds == ["gem:ruby"] and _g.progress.fresh == ["hook:harpoon"], str([_g.finds, _g.progress.fresh]))
	var chest = load("res://scenes/pickups/chest.tscn") if ResourceLoader.exists("res://scenes/pickups/chest.tscn") else null
	var d = get_first_node_in_group("Dungeon")
	var c = chest.instantiate() if chest else d.CHEST_SCENE.instantiate()
	d.entities.add_child(c)
	c.open_lid()
	_check("the first chest holds the new gem", c.options.any(func(o): return o.type == "item" and o.item.kind == "gem" and o.item.type == "ruby") and _g.finds.is_empty())
	c.take(c.options.size() - 2)
	_check("a chest counts", U.ready(_g.progress, "gear"))
	var foe: Node = get_nodes_in_group("Enemy").filter(func(e): return not e.is_dead)[0]
	foe.status.add_burn(1.0, 3.0)
	foe.on_death()
	_check("a kill counts, and puts the weapons on sale", U.ready(_g.progress, "weapons"))
	_check("... and masters the head and the status", _g.orders() == ["head:pick", "gem:ruby"], str(_g.orders()))
	_g.note_string(100.0, 15)
	_check("a 15 combo opens Combo's", U.ready(_g.progress, "combo"))
	var moved: Array = _g.missions_moved()
	_check("the end of the run lists them first", moved.slice(0, 3).all(func(m): return m.ready and (m.moved or m.missions.is_empty())), str(moved.map(func(m): return m.gate)))
	_g.floor_share = 0.4
	_check("less than half a floor pays nothing", U.pay_part(_g.progress, 1, 0.4) == 0)
	_g.floor_num = 2
	_g.coins = 200
	var hud = get_first_node_in_group("HUD")
	var offers: Array = _g.roll_shop()
	hud.show_shop(offers, func(): pass)
	await _wait(2)
	await _shot("shop")
	var shop = hud._shop_panel
	var at := offers.find_custom(func(o): return o.type == "order")
	shop._pick(at)
	await _shot("shop_order")
	shop._buy(at)
	_check("he lists what is mastered", shop.step == "order" and shop.rows.size() == 2)
	await _wait(2)
	await _shot("shop_orders")
	shop.rows[1].button.pressed.emit()
	_check("an order is paid up front, once", _g.coins == 150 and _g.order.type == "ruby" and not offers.any(func(o): return o.type == "order") and shop.step == "wares")
	await _shot("shop_ordered")
	hud._close_shop()
	paused = false
	_g.next_floor()
	await _wait(60)
	var box = get_first_node_in_group("Package")
	var p = get_first_node_in_group("Player")
	_check("the package waits where the floor starts", box != null and _g.order.is_empty() and box.global_position.distance_to(p.global_position) < 9.0,
			"%.1f m" % box.global_position.distance_to(p.global_position) if box else "none")
	hud = get_first_node_in_group("HUD")
	if hud._unlock_popup and hud._unlock_popup.visible:
		hud._unlock_popup.on_btn.pressed.emit()
	hud._close_skills()
	paused = false
	await _wait(10)
	var to: Vector3 = box.global_position - p.global_position
	p.global_position = box.global_position - Vector3(to.x, 0, to.z).normalized() * 1.8 + Vector3.UP * 1.1
	p.rotation.y = atan2(-to.x, -to.z)
	p.get_node("Head").rotation.x = -0.5
	for i in 20:
		await physics_frame
	_check("you can open it", box._inside)
	await _shot("package")
	var had: int = _g.bag_count()
	box.open()
	_check("the ruby is yours", _g.bag_count() == had + 1 and _g.bag.any(func(it): return it != null and it.type == "ruby" and int(it.rarity) >= 1))
	await _wait(24)
	await _shot("package_open")
	_g.floor_share = 0.6
	var opal := int(_g.progress.opal)
	_g.on_player_died()
	_check("over half of floor 3 pays 3", _g.floor_num == 3 and int(_g.progress.opal) == opal + 3, str(int(_g.progress.opal) - opal))
	hud.show_death()
	hud._death_panel.finish()
	await _wait(2)
	await _shot("end_missions")
	hud._opal_screen.open()
	await _wait(2)
	await _shot("pool_after")
	hud._opal_screen.close()
	paused = false
	_missions_done = true


func _floor() -> void:
	_g.open_slot(3)
	var had := int(_g.progress.get("opal", 0))
	_g.start_run_as("guardian")
	await _wait(60)
	var d = get_first_node_in_group("Dungeon")
	_check("a real run on this save is locked", not _g.dev_run and not _g.all_open())
	d._full_clear()
	await _wait(3)
	_check("clearing a floor pays", int(SaveSlots.read(3).opal) == had + 7, "%d, then %d" % [had, int(SaveSlots.read(3).opal)])
	await _shot("floor_clear")
	var hud = get_first_node_in_group("HUD")
	hud.show_death()
	hud._death_panel.finish()
	_check("the end screen says so", hud._death_panel.values.get("Opal", "") == "+7")
	await _shot("death")
	_g.slot = 0
	paused = false
