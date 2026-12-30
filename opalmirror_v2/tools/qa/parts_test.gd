extends SceneTree
## The parts (PartFX, notes/parts.md): every one builds, reads and is on when worn; the same part is the same in every run; rarity odds;
## one doesn't come twice; both gems hit and make their Fusion; no levels; the new effects (Great Weight, Updraft, Crescendo, Reprisal).
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/parts_test.gd
var _f := 0
var _started := false
var _bad := 0
var _n := 0
var game
var DB
var FX


func _process(_d: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game and not _started and _f > 3:
		_started = true
		_run()
	return false


func _check(what: String, ok: bool, more = "") -> void:
	_n += 1
	if not ok:
		_bad += 1
	print("  %s %s %s" % ["ok  " if ok else "FAIL", what, "" if ok else more])


func _wear(parts: Dictionary) -> void:
	game.equipped = DB.starting_kit(game.player_class)
	for s in DB.SLOT_DEFS:
		if not game.equipped.has(s):
			game.equipped[s] = null
	for s in parts:
		game.equipped[s] = parts[s] if parts[s] is Dictionary else FX.make(parts[s], 1)
	game.recalc()


func _run() -> void:
	DB = load("res://scripts/Items/item_db.gd")
	FX = load("res://scripts/Items/part_fx.gd")
	game.player_class = "guardian"
	game.new_run()
	var wrong: Array = []
	var off: Array = []
	var odd: Array = []
	for id: String in FX.PARTS:
		var it: Dictionary = FX.make(id, 3)
		if not DB.table_for(it.kind).has(it.type) or FX.row(id)[0] == "" or FX.row(id)[1] == "" or not DB.tooltip_bb(it, game.equipped, game.boons).contains(FX.row(id)[0]):
			wrong.append(id)
		if DB.icon(it) == null:
			odd.append(id)
		var slot: String = DB.SLOT_DEFS.keys().filter(func(s): return DB.slot_accepts(s, it) or DB.SLOT_DEFS[s].kind == it.kind)[0]
		_wear({slot: it})
		if not (game.perk(id) or game.has_prop(id)):
			off.append(id)
	_check("%d parts have a base type, a name and a text" % FX.PARTS.size(), wrong.is_empty(), wrong)
	_check("... a picture", odd.is_empty(), odd)
	_check("... and are on when worn", off.is_empty(), off)
	_check("the same part is the same on any floor and in any run", FX.make("domino", 1).merged({"ilvl": 0}, true) == FX.make("domino", 6).merged({"ilvl": 0}, true))
	for boon: String in FX.CURSED:
		var c: Dictionary = FX.cursed(boon, 3)
		if not c.curse.price in load("res://scripts/Items/curses.gd").PRICES or not DB.table_for(c.kind).has(c.type) or not c.curse.price in load("res://scripts/Items/curses.gd").prices_for(c, boon):
			wrong.append(boon)
	_check("the cursed parts all fit", wrong.is_empty(), wrong)

	var rar := [0, 0, 0, 0, 0]
	for i in 3000:
		rar[DB.roll_part(1).rarity] += 1
	_check("stronger is rarer", rar[1] > rar[2] and rar[2] > rar[3] and rar[3] > rar[4] and rar[4] > 0, rar)
	game.new_run()
	var seen := {}
	var twice: Array = []
	for i in 60:
		var it: Dictionary = DB.roll_part(3)
		var k: String = FX.key(it)
		if seen.has(k):
			twice.append(k)
		seen[k] = true
		game.note_part(it)
	_check("a part you've had doesn't come again", twice.is_empty(), twice)
	_check("a sure legendary is one", DB.roll_legendary(1).rarity == 4)

	game.new_run()
	_wear({"gem": FX.plain("gem", "ruby", 1)})
	var one: float = game.stats.burn
	_check("one gem makes no Fusion", FX.fusions(game.equipped).is_empty())
	_wear({"gem": FX.plain("gem", "ruby", 1), "sgem": FX.plain("gem", "sapphire", 1)})
	_check("both gems are on your hits", game.stats.burn > 0.0 and game.stats.slow > 0.0 and is_equal_approx(game.stats.burn, one), [game.stats.burn, game.stats.slow])
	var fs: Array = FX.fusions(game.equipped)
	_check("... and make their Fusion", fs.size() == 1 and game.perk(load("res://scripts/Important/skill_tree.gd").perk_id(fs[0][0])), fs)
	var all := 0
	var gems: Array = DB.GEMS.keys()
	for i in gems.size():
		for k in range(i + 1, gems.size()):
			all += FX.fusions({"gem": FX.plain("gem", gems[i], 1), "sgem": FX.plain("gem", gems[k], 1)}).size()
	_check("every pair of gems has one", all == gems.size() * (gems.size() - 1) / 2, all)
	_wear({})
	game.add_xp(500)
	_check("no XP, no levels, no tree", game.xp == 0 and game.level == 1 and not game.tree_open() and not game.can_learn())
	var was: float = game.stats.damage
	game.mirror_gain()
	_check("the mirror makes you stronger", is_equal_approx(game.stats.damage, was * game.FLOOR_DAMAGE))
	_check("no reforge at the merchant", game.roll_shop().all(func(o): return o.type != "reforge"))

	game.start_sandbox()
	var p
	for i in 120:
		await physics_frame
		p = get_first_node_in_group("Player")
	game.god = true
	for e in get_nodes_in_group("Enemy"):
		e.queue_free()
	await physics_frame
	_wear({})
	var pace: float = load("res://scripts/Player/reflections.gd").pace()
	var hit: float = load("res://scripts/Player/reflections.gd").damage_mult()
	_wear({"haft": "great_weight"})
	_check("Great Weight: slower and heavier", load("res://scripts/Player/reflections.gd").pace() < pace and load("res://scripts/Player/reflections.gd").damage_mult() > hit)
	get_first_node_in_group("Dungeon").sandbox_spawn("dummy", [])
	for i in 5:
		await physics_frame
	var e = get_first_node_in_group("Enemy")
	e.health_component.set_max(1000000.0, 1000000.0)
	e.global_position = p.global_position + p._look_flat() * 1.7 + Vector3.DOWN * 0.9
	_wear({"gem": FX.plain("gem", "ruby", 1), "pommel": "crescendo", "armor": "reprisal", "haft": "updraft"})
	p.skill_fx.on_milestone(p.melee)
	_check("Crescendo: a milestone burns those near", e.status.burning())
	p.global_position += Vector3.UP * 1.2
	p.velocity.y = -2.0
	await physics_frame
	p.skill_fx.on_step(p.melee, [e], 10.0, false)
	_check("Updraft: a hit in the air bounces you up", p.velocity.y > 5.0, p.velocity.y)
	var chest = load("res://scripts/World/chest.gd").new()
	for tier: String in ["", "bronze", "silver", "gold"]:
		chest.tier = tier
		chest.opal = tier == "gold"
		chest.roll_options()
		var items: Array = chest.options.filter(func(o): return o.type == "item")
		_check("a %s chest: %d parts and a draught, no XP" % [tier if tier != "" else "floor", items.size()], items.size() >= (2 if tier == "" else 3)
				and chest.options.size() == items.size() + 1 and (tier != "gold" or items.any(func(o): return o.item.rarity == 4)), chest.options)
	# one chest never offers the same part twice (Drayton, Dec 30 2026), on a new save's few parts and late in a run too
	var had_was: Dictionary = game.had.duplicate()
	var same := {}
	for left: String in ["all", "new save", "few"]:
		game.had = {}
		for id: String in FX.PARTS:
			if left == "few" or left == "new save" and not load("res://scripts/Important/unlocks.gd").named_open({}, id):
				game.had[id] = true
		for tier in ["", "bronze", "silver", "gold"]:
			for k in 150:
				chest.tier = tier
				chest.opal = k % 2 == 1 and tier != ""
				chest.roll_options()
				var inside := {}
				for o in chest.options:
					if o.type == "item":
						var key: String = FX.key(o.item)
						if inside.has(key):
							same["%s, %s" % [tier, left]] = int(same.get("%s, %s" % [tier, left], 0)) + 1
						inside[key] = true
		for k in 150:
			var stock := {}
			for o in game.roll_shop():
				if o.type == "part":
					if stock.has(FX.key(o.item)):
						same["merchant, " + left] = int(same.get("merchant, " + left, 0)) + 1
					stock[FX.key(o.item)] = true
	game.had = had_was
	_check("no chest or merchant offers the same part twice", same.is_empty(), same)
	chest.free()
	game.run_live = false
	var kit: Array = []
	for f in [2, 6]:
		game.sandbox = false
		game.new_run()
		game._dev_setup(f)
		kit.append([game.boons.damage, game.boons.max_health])      # (what the mirrors gave; the rolled gear differs)
	_check("a developer run on floor 6 is stronger than on floor 2", kit[1][0] > kit[0][0] and kit[1][1] > kit[0][1], kit)
	print("PARTS TEST %d checks, %d failed" % [_n, _bad])
	quit(1 if _bad else 0)
