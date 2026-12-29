extends SceneTree
## Opal and what it unlocks (scripts/Important/unlocks.gd, the hub's opal pool):
##   list:    every keystone in the tree is either there from the start or sold, one free in each branch
##   saves:   save 1 is all open in the editor; 2 and 3 start with one keystone a branch and no cursed items; an older save
##            without opal keeps everything it had
##   first:   a new save's first run has no tree and no status on any item; the tree opens when a run ends or a floor 2 boss dies
##   grow:    each section bought joins the tree, a status with its gem and bonuses; any mix is whole, with no two nodes on top of
##            each other; what it had keeps its skills; two statuses share a Fusion; points grow with the sections, 13 to 63 by level 10
##   parts:   a new save drops one basic part per slot; the others are sold, or come with a class or a status
##   trees:   a new save's trees never roll a locked keystone and never miss one, whatever the class; all of them turn up
##            once bought; the next run is sure to roll one just bought, once
##   opal:    each floor pays, more the first time; the sandbox and developer runs pay nothing; it is kept on disk
##   pool:    in the real hub, by its buttons: five doors, a click picks, the button pays; too dear does nothing; save 1 has it all
##   classes: a new save has the Guardian; floor 2 bosses open the others in turn; class screen, practice, leaving the sandbox
##   floor:   clearing a real floor pays
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_unlock_test.gd
## Under xvfb (the same with --rendering-driver opengl3 --resolution 2560x1440) it saves pictures to QA_OUT (default /tmp/opal).
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_opal_test_%d" % OS.get_process_id()
var U: Script
var D: Script
var T: Script
var _g
var _fail := false
var _started := false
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
	_list()
	_saves()
	_first()
	_grow()
	_parts()
	_trees()
	_opal()
	await _pool()
	await _classes()
	_check("the class checks all ran", _classes_done)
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
	_check("52 keystones and the cursed items are sold", U.wares().size() == 53, "%d opal in all" % sum)


func _saves() -> void:
	_g.open_slot(1)
	_check("save 1 has everything in the editor", _g.all_open() and _g.cursed_unlocked)
	SaveSlots.write(2, {"version": 1, "best_floor": 4, "best_level": 8, "runs": 9, "wins": {"guardian": 1}, "met": ["toad_boss"], "class": "grappler"})
	_g.open_slot(2)
	var d := SaveSlots.read(2)
	_check("an older save keeps what it had", int(d.best_floor) == 4 and int(d.runs) == 9 and int(d.wins.guardian) == 1 and d.met == ["toad_boss"], str(d))
	_check("... and starts with cursed items and 52 keystones locked", not _g.all_open() and not _g.cursed_unlocked and U.locked_keys(_g.progress).size() == 52)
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
	_check("an older save with runs has the tree", U.tree_open({"runs": 2.0}))
	var seen := _rolled()
	_check("no item has a status, and there are no gems", seen.is_empty(), str(seen))
	_check("a sure legendary is Epic without them", int(D.roll_legendary(6).rarity) == 3)
	_g.player_class = "guardian"
	_g.new_run()
	_check("points still bank", _g.points_at(2) == 1, str(_g.points_at(2)))
	_g.boss_beaten("toad_boss")
	_check("a later boss doesn't open the tree", not _g.tree_open())
	_g.boss_beaten("sentry_boss")
	_check("a floor 2 boss does", _g.tree_open() and _g.tree_run)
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
	_g.progress["bosses"] = {"guardian": {"sentry_boss": 1}, "grappler": {"sentry_boss": 1}}
	_g.new_tree(1)
	_check("everything bought and every class: the full map", _g.tree.classic)
	_g.progress["bosses"] = {}
	_g.progress["unlocks"] = ["charge"]
	var seen := _rolled()
	seen.erase("gem")
	_check("with Shock, items have Shock alone", seen.keys() == ["charge"], str(seen))
	_g.progress["unlocks"] = []
	_g.progress["opal"] = 400
	var paid: Array = []
	for st: String in ["crit", "dash", "blood", "wild", "poison", "combo", "burn"]:
		paid.append(U.price(_g.progress, st))
		_g.buy_unlock(st)
	_check("the first section is cheap, each one after dearer", paid == U.SECTION_PRICES.slice(0, 7) and _g.open_sections().size() == 7, str(paid))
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
	var paid: Array = []
	for id: String in ["head:maul", "haft:iron", "head:spear", "boots:wind"]:
		paid.append(U.price(_g.progress, id))
		_g.buy_unlock(id)
	_check("each page has its own prices, rising", paid == [2, 3, 4, 2], str(paid))
	got = _drops("guardian")
	_check("what you bought drops", got.head.size() == 3 and got.haft.size() == 2 and got.boots.size() == 2 and got.face.size() == 1, str(got))
	_check("a locked class's parts aren't sold", U.price(_g.progress, "hook:harpoon") == 0 and U.price(_g.progress, "scroll:firebolt") == 0 and U.price(_g.progress, "head:pick") == 0)
	_g.progress["bosses"] = {"guardian": {"sentry_boss": 1}}
	got = _drops("grappler")
	_check("a new class brings its weapon and its basic parts", got.head.has("sickle") and got.haft.has("bone") and got.hook.keys() == ["claw"], str(got))
	_check("... and its others are for sale", U.price(_g.progress, "hook:harpoon") == 2)
	_g.progress["bosses"]["grappler"] = {"sentry_boss": 1}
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
	_g.progress["unlocks"] = ["burn"]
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
	for st: String in T.SECTIONS:
		if not st in _g.progress.unlocks:
			_g.progress.unlocks.append(st)
	_g.progress["opal"] = 10000
	_g.progress["bosses"] = {"grappler": {"sentry_boss": 1}, "guardian": {"sentry_boss": 1}}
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
	_check("it opens on five doors", s.doors.size() == 5 and s.page == "")
	await _shot("pool")
	s.doors["tree"].pressed.emit()
	await _wait(2)
	s.medals["burn"].pressed.emit()
	await _wait(2)
	_check("a click only picks", s.picked == "burn" and int(_g.progress.opal) == 20 and s.keys.size() == 5)
	await _shot("pool_section")
	s.pick_key("white_heat")
	_check("its keystones aren't sold before it is", s.buy_btn == null)
	s.pick("burn")
	s.buy_btn.pressed.emit()
	await _wait(1)
	_check("the button pays, and opens its keystones", int(_g.progress.opal) == 18 and s.medals.burn.mine and s._price("white_heat") == 10)
	s.medals["grappler"].pressed.emit()
	await _wait(1)
	_check("a locked class sells nothing", s.buy_btn == null)
	s.medals["burn"].pressed.emit()
	s.keys["conflagration"].pressed.emit()
	s.buy_btn.pressed.emit()
	await _wait(1)
	_check("too dear: nothing happens", int(_g.progress.opal) == 18)
	s.keys["white_heat"].pressed.emit()
	await _wait(2)
	await _shot("pool_keystone")
	s.buy_btn.pressed.emit()
	await _wait(1)
	_check("a keystone is paid for", int(_g.progress.opal) == 8 and U.has(_g.progress, "white_heat"))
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
	s.pick("head:hatchet")
	s.buy_btn.pressed.emit()
	_check("a part is bought", int(_g.progress.opal) == 6 and D.type_open("head", "hatchet"))
	s.back_out()
	_check("back leads to the doors", s.visible and s.page == "")
	s.close()
	await _wait(2)
	hud._close_skills()                               # (Burn has grown in)
	_check("closing it goes back to the hub", not paused)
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
	_check("the Guardian's floor 2 boss opens the Grappler", _g.open_classes() == ["guardian", "grappler"] and _g.classes_run == ["grappler"])
	_g.boss_beaten("scarab_boss")
	_check("... once", _g.classes_run == ["grappler"])
	hud.show_death()
	hud._death_panel.finish()
	_check("the end screen says so", hud._death_panel.values.get("Grappler", "") == "Unlocked")
	await _shot("death_class")
	hud._death_panel.visible = false
	paused = false
	hud._class_screen.open()
	_check("its card opens", not cards.grappler.disabled and cards.arcanist.disabled)
	await _shot("classes_grappler")
	hud._class_screen.close()
	_g.player_class = "grappler"
	_g.boss_beaten("burrower_boss")
	_check("the Grappler's opens the Arcanist, kept on disk", _g.open_classes().size() == 3 and U.class_open(SaveSlots.read(2), "arcanist"))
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
	_check("dying opens it", _g.tree_open() and _g.tree_run and SaveSlots.read(2).tree)
	_check("a first run leaves 2 opal, and something to buy", int(_g.progress.opal) == 2 and _g.opal_run == 2 and _g.pool_due() and SaveSlots.read(2).pool_due)
	hud.show_death()
	hud._death_panel.finish()
	_check("the end screen shows it and offers only the hub", hud._death_panel.values.Opal == "+2" and not hud._death_panel.again.visible)
	await _shot("first_end")
	_g.restart_run()                                   # (its key still works: to the hub)
	await _wait(60)
	hud = get_first_node_in_group("HUD")
	_check("trying again leads to the hub", _g.hub and hud._unlock_popup.visible and hud._unlock_popup.showing == "tree" and not hud._unlock_popup.see_btn.visible)
	hud._unlock_popup.on_btn.pressed.emit()
	_check("then it says the pool is next", hud._unlock_popup.visible and hud._unlock_popup.showing == "pool")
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
	for door: String in ["tree", "weapons", "gear", "class"]:
		pool.show_page(door)
		_check("there is something for 2 opal (%s)" % door, pool.buy_btn != null and pool._price(pool.picked) == 2)
	pool.pick("boots:wind") if pool.page == "gear" else pool.show_page("gear")
	pool.buy_btn.pressed.emit()
	pool.back_out()
	_check("one unlock and you can go", int(_g.progress.opal) == 0 and not _g.pool_due() and pool._back_btn.visible)
	pool.back_out()
	await _wait(2)
	hud.show_classes()
	_check("the mirror is open again", not pool.visible and hud._practice_ask.visible or hud._class_screen.visible)
	_g.start_run_as("guardian")
	_g._log_run("died")
	_check("only the first run does this", not _g.pool_due() and int(_g.progress.opal) == 0)
	_g.progress = SaveSlots.fresh()                    # the tree alone, as a floor 2 boss leaves it
	_g.progress["tree"] = true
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
	_g.buy_unlock("burn")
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
	_g.progress["bosses"] = {"guardian": {"sentry_boss": 1}}
	_g.go_hub()
	await _wait(50)
	hud = get_first_node_in_group("HUD")
	_check("no popup without news", hud._unlock_popup == null and not paused)
	_g.progress = SaveSlots.fresh()
	_g.boss_beaten("sentry_boss")                      # (the tree and a class at once)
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


func _floor() -> void:
	_g.open_slot(3)
	var had := int(_g.progress.get("opal", 0))
	_g.start_run_as("guardian")
	await _wait(60)
	var d = get_first_node_in_group("Dungeon")
	_check("a real run on this save is locked", not _g.dev_run and not _g.all_open())
	d._full_clear()
	await _wait(3)
	_check("clearing a floor pays", int(SaveSlots.read(3).opal) == had + 2, "%d, then %d" % [had, int(SaveSlots.read(3).opal)])
	await _shot("floor_clear")
	var hud = get_first_node_in_group("HUD")
	hud.show_death()
	hud._death_panel.finish()
	_check("the end screen says so", hud._death_panel.values.get("Opal", "") == "+2")
	await _shot("death")
	_g.slot = 0
	paused = false
