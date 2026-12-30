extends SceneTree
## A chest's choice (Drayton, Dec 21 2026): what each chest offers, and that taking one thing works.
## Usage: godot --headless --path . -s tools/qa/chest_test.gd
##   counts:  floor and vault 2 items; bronze 2, silver 3, gold 4, one more if opal; always XP and a draught last
##   rarity:  silver at least Uncommon, gold at least Rare, opal gold has a legendary, opal silver an epic
##   kinds:   the items on offer are different kinds
##   boots:   the first floor chest of a run offers boots
##   screen:  opening pauses and shows every option; Esc and B don't close it; a key and Enter take one
##   look:    the inventory and the skill tree open over it, by key and button, and close back to the same option
##   equip:   the item is worn and the old one goes to the bag, or to the floor if the bag is full
##   pad:     A on an option goes to the Take button, and A there takes it
##   xp, draught: they bank XP, fill the flask, or heal when it is full; no use for one, it can't be taken
## Prints one PASS/FAIL line per check.
const KINDS := {"floor": 2, "vault": 2, "bronze": 2, "silver": 3, "gold": 4, "opal_bronze": 3, "opal_silver": 4, "opal_gold": 5}
var _f := 0
var _g
var _p
var _hud
var _c
var _seq := 0
var _wait := 0
var _fail := false


func _check(name: String, ok: bool, info: String = "") -> void:
	print("CHEST %s %s %s" % ["PASS" if ok else "FAIL", name, info])
	_fail = _fail or not ok


func _chest(kind: String):
	var c = load("res://scenes/world/chest.tscn").instantiate()
	c.vault = kind == "vault"
	c.opal = kind.begins_with("opal_")
	c.tier = "" if kind in ["floor", "vault"] else kind.trim_prefix("opal_")
	_p.get_parent().add_child(c)
	c.global_position = _p.global_position + Vector3(0, -0.9, -1.6)
	return c


func _physics_process(_d: float) -> bool:
	_f += 1
	_g = root.get_node_or_null("Game")
	if _g: _g.tree_rules = true
	if _g == null:
		return false
	if _f == 3:
		_g.start_run_as("guardian")
	if _f == 60:
		_p = get_first_node_in_group("Player")
		_hud = get_first_node_in_group("HUD")
		_g.god = true
		_rolls()
	return false


func _rolls() -> void:
	_g.boots_given = false
	var first = _chest("floor")
	first.roll_options()
	_check("the first chest offers boots", first.options.any(func(o): return o.type == "item" and o.item.kind == "boots") and _g.boots_given)
	first.free()
	_flask_headline()
	for kind in KINDS:
		var why := ""
		for trial in 25:
			var c = _chest(kind)
			c.roll_options()
			var items: Array = c.options.filter(func(o): return o.type == "item").map(func(o): return o.item)
			var tail: Array = c.options.slice(-2).map(func(o): return o.type)
			var low: int = items.map(func(i): return int(i.rarity)).min()
			var top: int = items.map(func(i): return int(i.rarity)).max()
			var ks := {}
			for i in items:
				ks[i.kind] = true
			if items.size() != KINDS[kind] or tail != ["xp", "draught"]:
				why = "%d items, then %s" % [items.size(), tail]
			elif low < {"silver": 1, "gold": 2}.get(c.tier, 0):
				why = "lowest rarity %d" % low
			elif c.opal and top < c.OPAL_MIN_RARITY[c.tier]:
				why = "best rarity %d" % top
			elif ks.size() != items.size():
				why = "the same kind twice"
			elif c.options[-2].xp <= 0:
				why = "no XP"
			c.free()
			if why != "":
				break
		_check("%s offers %d items, XP and a draught" % [kind, KINDS[kind]], why == "", why)


## A card's one number for a flask is every dose together: a Deep Flagon's smaller doses don't read as a downgrade.
func _flask_headline() -> void:
	var db = load("res://scripts/Items/item_db.gd")
	var had = _g.equipped.get("flask")
	_g.equipped["flask"] = db.make_item("flask", "tonic", 0, 1)
	_g.recalc()
	var after: Dictionary = _g.equipped.duplicate()
	after["flask"] = db.make_item("flask", "deep", 0, 1)
	var lines: Array = db.compare_lines(_g.stats, db.compute_stats(after, _g.boons))
	_check("a flask card compares the full flask", lines[0].begins_with("Full flask heals  120% > ") and lines[0].contains("150%") and lines[0].contains(db.sign_bb(true).strip_edges()), lines[0])
	_check("a slower drink is a loss", lines.any(func(l): return l.begins_with("Drink time") and l.contains(db.sign_bb(false).strip_edges())), str(lines))
	_g.equipped["flask"] = had
	_g.recalc()


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_hud._unhandled_input(ev)


## The choice is up again, on option `sel`, with the game paused and nothing over it.
func _back(scr, sel: int) -> bool:
	return paused and scr.visible and not scr.aside and scr._sel == sel and _hud._menu_open \
			and not _hud._inventory.visible and not _hud._skill_panel.visible and not _c.opened


func _key(code: Key) -> void:
	for on in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = on
		Input.parse_input_event(k)


## The screen, step by step (it runs while the game is paused, so from _process).
func _process(_d: float) -> bool:
	if _f < 62:
		return false
	if _wait > 0:
		_wait -= 1
		return false
	_seq += 1
	var scr = _hud._chest_screen
	match _seq:
		1:
			_c = _chest("opal_gold")
			_wait = 20
		2:
			_check("the prompt shows in reach", _hud._prompt.text.ends_with("Open"), _hud._prompt.text)
			Input.action_press("interact")
			_wait = 3
		3:
			Input.action_release("interact")
			scr._tw.custom_step(2.0)
			_check("Interact opens it: the game pauses and every option shows", paused and scr.visible and scr._rows.size() == 7, "%d rows" % scr._rows.size())
			_key(KEY_2)
			_wait = 3
		4:
			_check("the longest header keeps the screen's width", scr._root.size.x <= scr.SIZE.x, "%d" % scr._root.size.x)
			_check("the 2 key picks the second option", scr._sel == 1)
			var had: Array = _c.options.duplicate()
			_press("quit")
			_check("Esc and B don't close it", _back(scr, 1))
			for how in ["inventory", "quit"]:
				_press("inventory")
				var bag: bool = _hud._inventory.visible and not scr.visible and paused
				_press(how)
				_check("the inventory opens over it and closes back to it (%s)" % how, bag and _back(scr, 1))
			for how in ["skills", "quit", "button"]:
				_press("skills")
				var tree: bool = _hud._skill_panel.visible and not scr.visible and paused
				if how == "button":
					_hud._skill_panel.close.pressed.emit()
				else:
					_press(how)
				_check("so does the skill tree (%s)" % how, tree and _back(scr, 1))
			scr.tree.pressed.emit()
			_hud._skill_panel.gear.pressed.emit()
			var both: bool = _hud._skill_panel.visible and _hud._inventory.visible
			_press("quit")
			both = both and _hud._skill_panel.visible and not scr.visible and paused
			_press("quit")
			_check("the inventory from that tree closes to the tree, then the chest", both and _back(scr, 1))
			# what you change in there shows when you're back
			scr.gear.pressed.emit()
			var new: Dictionary = _c.options[1].item
			var was: Dictionary = _g.equipped.duplicate()
			# (a gem compares with an empty socket first, so fill both)
			for s in ["gem", "sgem"] if new.kind == "gem" else [_g.slot_for(new)]:
				_g.equipped[s] = load("res://scripts/Items/item_db.gd").make_item(new.kind, new.type, 0, 1)
			var into: String = _g.slot_for(new)
			_press("inventory")
			_check("the comparison follows a change of gear", _back(scr, 1) and is_same(scr._old_slot.item, _g.equipped[into]))
			_g.equipped = was
			_check("the offer stays as it was", _c.options == had)
			_wait = 3
		5:
			_key(KEY_1)
			_key(KEY_ENTER)
			_wait = 3
		6:
			var it: Dictionary = _c.options[0].item
			_check("Enter takes and equips it", _c.opened and _g.equipped.values().has(it) and not scr.visible and not paused and not _hud._menu_open, it.kind)
			# a full bag: what it replaces lies on the floor
			var c2 = _chest("gold")
			c2.open_lid()
			var i := 0
			while _g.equipped.get(_g.slot_for(c2.options[i].item)) == null or _g.is_rusted(_g.equipped[_g.slot_for(c2.options[i].item)]):
				c2.options[i].item = load("res://scripts/Items/item_db.gd").make_item("head", "sickle", 2, 1)
				_g.equipped["head"] = load("res://scripts/Items/item_db.gd").make_item("head", "maul", 1, 1)
			for b in _g.bag.size():
				_g.bag[b] = load("res://scripts/Items/item_db.gd").make_item("haft", "ash", 0, 1) if _g.bag[b] == null else _g.bag[b]
			var old: Dictionary = _g.equipped[_g.slot_for(c2.options[i].item)]
			var before := _drops(old)
			c2.take(i, true)
			_check("with a full bag the old part lies on the floor", before == 0 and _drops(old) == 1 and _g.equipped.values().has(c2.options[i].item))
			var c3 = _chest("floor")
			c3.open_lid()
			c3.take(0, false)
			_check("and so does a part you'd bag", _drops(c3.options[0].item) == 1)
			# XP and the draught
			var c4 = _chest("silver")
			c4.open_lid()
			var xp0: int = _g.xp
			c4.take(c4.options.size() - 2)
			_check("bonus XP is banked", _g.xp >= xp0 + int(c4.options[-2].xp), "+%d" % (_g.xp - xp0))
			_g.potions = 0
			var c5 = _chest("floor")
			c5.open_lid()
			c5.take(3)
			_check("a draught fills the flask", _g.potions == 1)
			_g.potions = _g.max_potions()
			_p.health_component.health = _p.health_component.MaxHealth
			var c6 = _chest("floor")
			c6.open_lid()
			c6.take(3)
			_check("no use for a draught: it stays", not c6.opened)
			_p.health_component.health = 20.0
			c6.take(3)
			_check("a full flask: it is drunk on the spot", c6.opened and (_p._regen_t > 0.0 or _p.health_component.health > 20.0) and _g.potions == _g.max_potions())
			# the controller
			_c = _chest("floor")
			_g.pad.active = true
			_hud.show_chest(_c)
			scr._tw.custom_step(2.0)
			_wait = 4
		7:
			_check("a controller starts on the first option", _g.pad._sel_ctrl == scr._rows[0])
			_g.pad._dpad(Vector2.RIGHT)
			_wait = 4
		8:
			_check("right previews the next one", _g.pad._sel_ctrl == scr._rows[1] and scr._sel == 1, "sel %d" % scr._sel)
			_g.pad._dpad(Vector2.UP)
			_g.pad._dpad(Vector2.UP)
			var top = _g.pad._sel_ctrl
			_g.pad._dpad(Vector2.RIGHT)
			_check("up from the options reaches the inventory button, and right of it the skill tree's", top == scr.gear and _g.pad._sel_ctrl == scr.tree, str(top))
			_check("the screen keeps its width", scr._root.size.x <= scr.SIZE.x, "%d" % scr._root.size.x)
			_g.pad.select_control(scr._rows[1])
			scr._rows[1].pressed.emit()
			_wait = 4
		9:
			_check("A goes on to its Take button", _g.pad._sel_ctrl == scr._take and scr._sel == 1)
			scr._take.pressed.emit()
			_check("A again takes it", _c.opened and _g.equipped.values().has(_c.options[1].item))
			quit(1 if _fail else 0)
			return true
	return false


func _drops(item: Dictionary) -> int:
	var n := 0
	for c in _p.get_parent().get_children():
		if c.get("item") is Dictionary and is_same(c.item, item):
			n += 1
	return n
