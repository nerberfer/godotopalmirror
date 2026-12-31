extends SceneTree
## The opal pool's chests, one a slot, each roll a new named part (scripts/Important/opal_chests.gd, notes/progression.md):
##   list:   every named part is there from the start or in one chest; each slot has two or more from the start
##   price:  a chest's rolls climb from the first price to the last, whatever its size; an empty one sells nothing
##   rolls:  never a part twice, none of another slot; the odds shown are the odds rolled
##   saves:  a new one sees three chests, then all; a class's chest needs the class; what the old pool sold is paid back once
##   run:    a first run leaves one roll and the pool waits for it; what was won is in the next run's first chests, once
##   pool:   in the real hub, by its buttons: a roll is paid and kept before the reel turns, the reel stops on it, a click lands it
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/opal_chest_test.gd
## Under xvfb (the same with --rendering-driver opengl3 --resolution 2560x1440) it saves pictures to QA_OUT (default /tmp/opal_chests).
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
var DIR := "user://saves_opal_chest_test_%d" % OS.get_process_id()
var U: Script
var C: Script
var P: Script
var _g
var _fail := false
var _started := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("CHESTS %s %s %s" % ["PASS" if ok else "FAIL", name, info])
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
	var out := OS.get_environment("QA_OUT") if OS.has_environment("QA_OUT") else "/tmp/opal_chests"
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = true
	await _wait(3)
	root.get_texture().get_image().save_png("%s/%s.png" % [out, what])
	RenderingServer.render_loop_enabled = false


func _run() -> void:
	U = load("res://scripts/Important/unlocks.gd")
	C = load("res://scripts/Important/opal_chests.gd")
	P = load("res://scripts/Items/part_fx.gd")
	SaveSlots.dir = DIR
	if DisplayServer.get_name() != "headless":
		RenderingServer.render_loop_enabled = false
	_list()
	_rolls()
	_saves()
	_strips()
	await _pool()
	await _first_run()
	var ended := _done == 5
	_check("every part of this test ran", ended, str(_done))
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + f)
	DirAccess.remove_absolute(DIR)
	quit(1 if _fail else 0)


var _done := 0


func _list() -> void:
	var all: Array = C.START.duplicate()
	for s: String in C.SLOTS:
		all += C.all_of(s)
		var n: int = C.START.filter(func(id): return P.PARTS[id][0] == s).size()
		_check("%s start with some" % s, n >= (2 if C.SLOTS[s][1] == "" else 1), str(n))
		var costs: Array = []
		var save := {"named": []}
		while C.price(save, s) > 0:
			costs.append(C.price(save, s))
			save.named.append(C.left(save, s)[0])
		var up := range(1, costs.size()).all(func(i): return costs[i] >= costs[i - 1])
		_check("%s cost more as it empties" % s, up and costs[0] == C.PRICE[0] and costs.back() == C.PRICE[1] and costs.size() == C.all_of(s).size(), str(costs))
	all.sort()
	var parts: Array = P.PARTS.keys()
	parts.sort()
	_check("every part is in one place", all == parts, "%d of %d" % [all.size(), parts.size()])
	_done += 1


func _rolls() -> void:
	var ids: Array = C.all_of("boots")
	var odds: Dictionary = C.odds(ids)
	var got := {}
	for i in 20000:
		var r: int = P.PARTS[C.roll(ids)][2]
		got[r] = got.get(r, 0) + 1
	_check("odds as shown", odds.keys().all(func(r): return absf(got.get(r, 0) / 20000.0 - odds[r]) < 0.015), "%s %s" % [odds, got])
	var save := {"opal": 100000}
	var classes := ["guardian", "grappler", "arcanist"]
	for s: String in C.SLOTS:
		while C.buy(save, s, classes) != "":
			pass
	for s: String in C.SLOTS:                         # (the later ones, closed to a new save until three are open)
		while C.buy(save, s, classes) != "":
			pass
	var once := {}
	for id: String in save.named:
		once[id] = true
	_check("never one twice, and all in the end", once.size() == save.named.size() and P.PARTS.keys().all(func(id): return U.named_open(save, id)), str(save.named.size()))
	_check("empty chests sell nothing", C.cheapest(save, classes) == 0 and C.buy(save, "gem", classes) == "")
	_check("not without the opal", C.buy({"opal": 2}, "head", classes) == "" and C.buy({"opal": 3}, "head", classes) != "")
	_done += 1


func _saves() -> void:
	var s := {"opal": 50}
	_check("a new save sees three", C.shown(s, ["guardian"]) == ["head", "boots", "gem"])
	_check("the others can't be opened yet", C.buy(s, "haft", ["guardian"]) == "")
	for slot in ["head", "boots", "gem"]:
		C.buy(s, slot, ["guardian"])
	_check("then all but other classes'", C.shown(s, ["guardian"]) == ["head", "boots", "gem", "haft", "pommel", "armor", "face"], str(C.shown(s, ["guardian"])))
	_check("a class brings its own", "chain" in C.shown(s, ["guardian", "grappler"]))
	var old := {"path": 1, "opal": 4, "unlocks": ["skills", "moves", "dash", "statuses", "burn", "jump", "chill", "grappler", "searing_crescendo", "weapons", "head:hatchet", "head:maul"]}
	var back: int = U.refund(old)                      # 2 + 2 + 3 + 4 + 5 + 2 + 3 + 3
	_check("the old pool's opal comes back", back == 24 and old.opal == 28, str(back))
	_check("once, and the class stays", U.refund(old) == 0 and old.opal == 28 and U.has(old, "grappler"))
	_done += 1


## The reel's cards: all the chest holds, close by never the same twice, the winner where it stops.
func _strips() -> void:
	var gone: Array = []
	var twins: Array = []
	for slot: String in C.SLOTS:
		for k in 60:
			var ids: Array = C.all_of(slot)
			ids.shuffle()
			ids.resize(randi_range(1, ids.size()))
			var won: String = C.roll(ids)
			var on: Array = C.strip(ids, won, 30, 36)
			if on.size() != 36 or on[30] != won or not ids.all(func(id): return id in on.slice(0, 31)) or not on.all(func(id): return id in ids):
				gone.append([slot, ids, on])
			if ids.size() > 2 and range(1, 36).any(func(i): return on[i] == on[i - 1]):
				twins.append([slot, ids.size(), on])
	_check("a reel shows everything the chest holds", gone.is_empty(), str(gone.slice(0, 1)))
	_check("... and never one part on two cards in a row", twins.is_empty(), "%d %s" % [twins.size(), twins.slice(0, 1)])
	var bare := {"unlocks": [], "bosses": {"guardian": {"toad_boss": 1}}, "wins": {}}
	_check("cursed items wait for a completed run", not U.ready(bare, U.CURSED) and U.missions(bare, U.CURSED).size() == 1)
	bare.wins["guardian"] = 1
	_check("... and are then on sale for 25", U.ready(bare, U.CURSED) and U.price(bare, U.CURSED) == 25)


func _pool() -> void:
	_g.open_slot(3)
	_g.progress = SaveSlots.fresh()
	_g.progress["chests"] = 1
	_g.progress["path"] = 1
	_g.progress["runs"] = 1
	_g.progress["opal"] = 60
	_g.go_hub()
	await _wait(50)
	var hub = get_first_node_in_group("Hub")
	var hud = get_first_node_in_group("HUD")
	_check("the pool's light is up: there is opal for a chest", hub.can_open())
	hub.pool.used.emit()
	await _wait(3)
	var s = hud._opal_screen
	_check("it opens on three chests", s.visible and paused and s.shelf.visible and s.shelf.tiles.size() == 3)
	await _shot("1_new")
	s.shelf.tiles["boots"].pressed.emit()
	await _wait(1)
	_check("a click only picks", s.shelf.picked == "boots" and int(_g.progress.opal) == 60)
	s.shelf.buy_btn.pressed.emit()
	await _wait(1)
	_check("a roll is paid and kept before the reel turns", int(_g.progress.opal) == 57 and s.reel.spinning and SaveSlots.read(3).named == [s.reel.won], str(s.reel.won))
	_check("the reel holds only that chest", s.reel.strip.all(func(id): return P.PARTS[id][0] == "boots" and not id in C.START))
	_check("... every part of it, before it stops", C.all_of("boots").all(func(id): return id in s.reel.strip.slice(0, s.reel.WIN + 1)), str(s.reel.strip))
	_check("... and under the belt", s.reel._inside.get_child_count() == C.all_of("boots").size())
	await _wait(20)
	await _shot("2_spin_fast")
	await _wait(190)
	await _shot("3_spin_slow")
	var frames := 0
	while s.reel.spinning and frames < 600:
		frames += 1
		await process_frame
	var under := floori((s.reel.WIDE * 0.5 - s.reel._belt.position.x) / s.reel.STEP)
	_check("it stops on what was won", not s.reel.spinning and s.reel.strip[under] == s.reel.won and s.reel._prize.visible)
	await _shot("4_land")
	await _wait(70)
	await _shot("5_won")
	s.reel.again_btn.pressed.emit()
	await _wait(2)
	_check("another, dearer", s.reel.spinning and int(_g.progress.opal) == 57 - 5, str(_g.progress.opal))
	s.reel.skip()
	_check("a click lands it", not s.reel.spinning)
	s.reel.skip()
	_check("the same click doesn't close it", s.reel.visible)
	await _wait(60)
	s.back_out()
	_check("back leads to the chests", not s.reel.visible and s.visible)
	s._roll("gem")
	s.reel.skip()
	await _wait(60)
	s.reel.done_btn.pressed.emit()
	await _wait(2)
	_check("after three they are all there", s.shelf.tiles.size() == 7, str(s.shelf.tiles.keys()))
	_g.progress["opal"] = 9999
	for i in 9:
		s._roll("gem")
		s.reel.skip()
		await _wait(30)
		s.reel.done_btn.pressed.emit()
	_g.progress["unlocks"] = ["grappler", "arcanist"]
	_g.progress["named"].append("phantom")
	s.show_page("")
	s.shelf.pick("gem")
	await _wait(2)
	await _shot("6_later")
	var over: Array = []
	for slot: String in s.shelf.tiles:
		s.shelf.pick(slot)
		for id: String in [""] + s.shelf.parts.keys():
			s.shelf._point(id)
			for l: Label in s.shelf._side.find_children("*", "Label", true, false):
				if l.is_visible_in_tree() and l.position.y + l.get_minimum_size().y > s.shelf.SIDE.size.y - 27.0:
					over.append([slot, id, l.text])
	_check("every text fits its panel", over.is_empty(), str(over.slice(0, 6)))
	s.shelf.pick("gem")
	s.shelf._point(s.shelf.parts.keys().filter(func(id): return s.shelf._mine(id))[0])
	await _shot("7_pointed")
	for id: String in P.PARTS:                         # the longest texts under the reel
		if id in ["last_stand", "marked_prey", "blade_rush", "phantom", "domino"]:
			s.reel.spin(P.PARTS[id][0], id, C.all_of(P.PARTS[id][0]) if not id in C.START else [id], 12, true)
			s.reel.skip()
			await _wait(12 if id == "phantom" else 70)
			await _shot("8_" + id)
			s.reel._flash = 1.0
			s.reel._leave(false)
	s.show_page("class")
	await _wait(2)
	await _shot("9_classes")
	s.back_out()
	s.show_page("cursed")
	await _wait(2)
	await _shot("9_cursed")
	s.back_out()
	_check("a page leads back to the chests", s.shelf.visible)
	s.close()
	_g.open_slot(1)
	hud._menu_open = false
	hud.show_opal_pool()
	await _wait(2)
	var kept := str(_g.progress)
	s.shelf.buy_btn.pressed.emit()
	await _wait(2)
	_check("save 1 can try the reel for nothing", s.reel.spinning and str(_g.progress) == kept)
	s.reel.skip()
	await _wait(40)
	s.reel.done_btn.pressed.emit()
	s.close()
	paused = false
	_done += 1


func _first_run() -> void:
	_g.open_slot(2)
	_g.progress = SaveSlots.fresh()
	_g.progress["chests"] = 1
	_g.progress["path"] = 1
	_g.go_hub()
	await _wait(30)
	_check("nothing locked is found on a new save", not _g.named_open("phantom") and _g.named_open("double_dash"))
	U.first_run(_g.progress)
	_check("a first run leaves one roll, and it is due", int(_g.progress.opal) == C.PRICE[0] and _g.pool_due())
	var id: String = _g.open_opal_chest("boots")
	_check("after it you can go", id != "" and not _g.pool_due() and int(_g.progress.opal) == 0)
	_g.new_run()
	_g._begun()
	var first: Dictionary = _g.take_find(1.0)
	_check("it is in the next run's first chest", first.get("part", "") == id, str(first))
	_check("once", _g.take_find(1.0).is_empty() and _g.progress.fresh.is_empty())
	_g.progress["fresh"] = ["wrecking_ball"]
	_g._begun()
	_check("another class's waits for that class", _g.take_find(1.0).is_empty() and _g.progress.fresh == ["wrecking_ball"], str(_g.progress.fresh))
	_done += 1
