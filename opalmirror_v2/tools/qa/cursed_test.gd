extends SceneTree
## Cursed items (Drayton, Dec 29 2026; scripts/Items/curses.gd): what rolls and pairs up, staying on until the next floor, one of each
## price, and every boon and price against the same thing without it.
## Usage: godot --headless --path . --fixed-fps 60 -s tools/qa/cursed_test.gd          Exits 1 on a failure.
var _f := 0
var _started := false
var _failed := false
var game
var p
var m
var DB
var C
var ES


func _check(name: String, ok: bool, info: String = "") -> void:
	print("CURSE %s %s %s" % ["PASS" if ok else "FAIL", name, info if not ok else ""])
	_failed = _failed or not ok


func _physics_process(_delta: float) -> bool:
	_f += 1
	game = root.get_node_or_null("Game")
	if game: game.tree_rules = true
	if game != null and not _started and _f >= 3:
		_started = true
		_run()
	return false


func _run() -> void:
	DB = load("res://scripts/Items/item_db.gd")
	C = load("res://scripts/Items/curses.gd")
	ES = load("res://scripts/Enemies/enemy_status.gd")
	game.player_class = "guardian"
	game.start_sandbox()
	for i in 200:
		await physics_frame
		p = get_first_node_in_group("Player")
		if i > 40 and p != null:
			break
	m = p.melee
	_clear()
	_floor()
	await _frames(20)
	_rolls()
	_binding()
	_stats()
	await _fight()
	print("CURSE ", "FAILED" if _failed else "ALL PASS")
	quit(1 if _failed else 0)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _clear() -> void:
	for n in get_nodes_in_group("Enemy"):
		n.remove_from_group("Enemy")
		n.queue_free()


func _floor() -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1600, 2, 1600)
	shape.shape = box
	slab.add_child(shape)
	p.get_parent().add_child(slab)
	slab.global_position = Vector3(0, 199, 0)
	p.global_position = Vector3(0, 201, 0)
	p.velocity = Vector3.ZERO


func _plain(kind: String, type: String, rarity: int = 3) -> Dictionary:
	return {"kind": kind, "type": type, "rarity": rarity, "affixes": [], "ilvl": 1}


const TYPES := {"head": "hatchet", "haft": "wood", "gem": "ruby", "armor": "leather", "boots": ""}

func _cursed(kind: String, boon: String, price: String) -> Dictionary:
	var type: String = TYPES[kind] if TYPES[kind] != "" else DB.table_for(kind).keys()[0]
	return C.put(_plain(kind, type), boon, price)


## Plain Epic gear, with this boon and price put straight on (whatever would never roll together too).
func _wear(boon: String = "", price: String = "") -> void:
	for slot in game.equipped:
		game.equipped[slot] = null
	for k in TYPES:
		game.equipped[k] = _plain(k, TYPES[k] if TYPES[k] != "" else DB.table_for(k).keys()[0])
	game.equipped["flask"] = _plain("flask", "tonic")
	game.equipped["face"] = _plain("face", "oak")
	if boon != "":
		var k: String = C.BOONS[boon].kind
		game.equipped[k] = _cursed(k, boon, price if price != "" else "greedy")
	elif price != "":
		game.equipped["haft"] = _cursed("haft", "quickening", price)
	game.recalc()


# ---------------- rolls ----------------

func _rolls() -> void:
	seed(7)
	var n := 0
	var early := 0
	var bad: Array = []
	var seen := {}
	for i in 20000:
		early += int(DB.roll_part(1).has("curse"))
		var it: Dictionary = DB.roll_part(3)
		if it.has("curse"):
			n += 1
			if int(it.rarity) != 3 or it.affixes.size() != 2 and it.kind != "gem" or not it.kind in C.KINDS or it.has("prop"):
				bad.append(it)
	_check("none on floor 1", early == 0, str(early))
	_check("2 to 3% of what drops from floor 2 on", n > 350 and n < 620, "%d of 20000" % n)
	_check("all Epic, 2 bonuses, weapon, armor and boots only", bad.is_empty(), str(bad.slice(0, 2)))
	var was := [game.slot, game.progress, game.sandbox, game.dev_run]      # a save that hasn't bought them
	game.slot = 2
	game.progress = {}
	game.sandbox = false
	game.dev_run = false
	var locked := 0
	for i in 3000:
		locked += int(DB.roll_part(4).has("curse"))
	game.progress = {"unlocks": ["cursed_items"]}
	var bought := 0
	for i in 3000:
		bought += int(DB.roll_part(4).has("curse"))
	game.slot = was[0]
	game.progress = was[1]
	game.sandbox = was[2]
	game.dev_run = was[3]
	_check("none until opal unlocks them", locked == 0 and bought > 0, "%d, then %d" % [locked, bought])
	bad = []
	for i in 6000:
		var kind: String = C.KINDS[i % 5]
		var it: Dictionary = C.put(DB.make_item(kind, DB.table_for(kind).keys().pick_random(), 3, 2))
		var b: String = it.curse.boon
		var pr: String = it.curse.price
		seen[b] = true
		seen[pr] = true
		if C.BOONS[b].kind != kind or C.BOONS[b].big != C.PRICES[pr].big or pr in C.CLASH.get(b, []) or pr == "dull" and it.type == "pick" \
				or it.curse.has("second") and it.curse.second == it.type:
			bad.append(it)
		var tip: String = DB.tooltip_bb(it, game.equipped, game.boons, true)
		if not tip.contains(C.BOONS[b].name) or not tip.contains(C.PRICES[pr].text):
			bad.append("tooltip " + str(it.curse))
	_check("big boons cost big prices, never one that undoes it, both on the card", bad.is_empty(), str(bad.slice(0, 2)))
	_check("every boon and price turns up", seen.size() == C.BOONS.size() + C.PRICES.size(), str(seen.size()))
	_check("its name and colour say Cursed", DB.item_name(_cursed("head", "reaper", "blind")).begins_with("Cursed ") \
			and DB.rarity_color(_cursed("head", "reaper", "blind")) == C.COLOR)


# ---------------- staying on ----------------

func _binding() -> void:
	_wear()
	game.sandbox = false
	game.floor_num = 2
	for i in game.bag.size():
		game.bag[i] = null
	var head := _cursed("head", "reaper", "blind")
	var other := _plain("head", "hatchet", 4)
	game.equipped.gem = null
	var gem := _cursed("gem", "lingering", "blind")
	var ring := _cursed("gem", "lingering", "dull")
	game.bag[0] = head
	game.bag[1] = other
	game.bag[2] = gem
	_check("a cursed head goes on", game.equip_from_bag(0) and is_same(game.equipped.head, head) and game.bound(head))
	_check("...and nothing takes its place", not game.equip_from_bag(1) and not game.unequip_to("head", 1) and is_same(game.equipped.head, head) and is_same(game.bag[1], other))
	_check("a second Blind item stays in the bag", not game.equip_from_bag(2) and is_same(game.bag[2], gem), game.cant_equip(gem))
	game.bag[2] = ring
	_check("one with another price goes on beside it", game.equip_from_bag(2) and game.curse("lingering") and game.curse("dull") and game.curse("reaper"))
	_check("a cursed gem can't be taken off or salvaged", not game.unequip("gem") and game.salvage_equipped("gem") == 0 and is_same(game.equipped.gem, ring))
	_check("the workbench can't use it up", not game.can_use_up(ring, _plain("gem", "topaz")))
	_check("a chest's item goes to the bag instead of its place", game.equip_item(_plain("head", "maul", 2)) == null and is_same(game.equipped.head, head))
	game.floor_num = 3
	_check("next floor it comes off", game.equip_from_bag(1) and is_same(game.equipped.head, other) and game.unequip("gem") and not game.curse("dull"))
	var at: int = game.bag.find(head)
	_check("put on again, it is stuck again", game.equip_from_bag(at) and game.bound(head) and not game.unequip_to("head", at))
	game.sandbox = true
	_check("never stuck in the sandbox", not game.bound(head))
	for i in game.bag.size():
		game.bag[i] = null


# ---------------- numbers ----------------

func _ratio(id: String, stat: String) -> float:
	_wear()
	var was: float = game.stats[stat]
	if C.BOONS.has(id):
		_wear(id)
	else:
		_wear("", id)
	return float(game.stats[stat]) / was if was != 0.0 else float(game.stats[stat])


func _is(name: String, got: float, want: float) -> void:
	_check(name, absf(got - want) < 0.002, "%.3f, not %.3f" % [got, want])


func _stats() -> void:
	_is("Bloodthirst: +40% weapon damage", _ratio("bloodthirst", "damage"), 1.4)
	_is("...not to statuses", _ratio("bloodthirst", "dmg_scale"), 1.0)
	_is("Frenzy: +25% swing speed", _ratio("frenzy", "attack_speed"), 1.25)
	_wear()
	var r: float = game.stats.reach
	_wear("long_shadow")
	_is("Long Shadow: +1 m", game.stats.reach - r, 1.0)
	_is("Overflowing: burn twice as strong", _ratio("overflowing", "burn"), 2.0)
	_wear("two_faced")
	var types: Array = DB.gem_types(game.equipped.gem)
	_check("Two-Faced: a second gem's effect", types.size() == 2 and types[0] != types[1] and float(game.stats[DB.GEMS[types[1]].effect]) > 0.0, str(types))
	_is("Windborne: +20% move speed", _ratio("windborne", "move_speed"), 1.2)
	_check("...and an air jump", p._max_air_jumps(game.stats) == 1)
	_wear("feast")
	_is("Feast: kills heal 3%", game.stats.heal_on_kill, game.stats.max_health * 0.03)
	_is("Hollow: half max health", _ratio("hollow", "max_health"), 0.5)
	_wear()
	game.health = game.stats.max_health * 0.6
	_wear("", "hollow")
	_is("...and the same share of it left", game.health / game.stats.max_health, 0.6)
	_wear()
	_is("...given back when it comes off", game.health / game.stats.max_health, 0.6)
	_is("Marked: 40% more damage taken", _ratio("marked", "dmg_taken"), 1.4)
	_is("Winded: half stamina in a fight", _ratio("winded", "stamina_regen"), 0.5)
	_wear()
	p._calm = 99.0
	var rest: float = p.stamina_rate()
	_wear("", "winded")
	_is("...and out of one", p.stamina_rate() / rest, 0.5)
	_is("Parched: the flask heals half", _ratio("parched", "flask_heal"), 0.5)
	_wear("", "dull")
	_is("Dull: no crits", game.stats.crit, 0.0)
	_wear("", "jealous")
	game.equipped.armor.affixes = [{"id": "max_hp", "v": 20.0}]
	game.equipped.haft.affixes = [{"id": "dmg_pct", "v": 40.0}]
	var was: float = game.stats.max_health
	var dmg: float = game.stats.dmg_scale
	game.recalc()
	_is("Jealous: other gear's +20 health is +15", game.stats.max_health - was, 15.0)
	_is("...its own bonus stays whole", game.stats.dmg_scale - dmg, 0.4)
	seed(3)
	var chest = load("res://scripts/World/chest.gd").new()
	_wear()
	chest.roll_options()
	var had: int = chest.options.size()
	_wear("", "greedy")
	chest.roll_options()
	_check("Greedy: one item less in a chest", chest.options.size() == had - 1, "%d and %d" % [had, chest.options.size()])
	chest.free()


# ---------------- fighting ----------------

func _enemy(hp: float = 100000.0) -> Object:
	var e = load("res://scenes/enemies/dune_burrower.tscn").instantiate()
	p.get_parent().add_child(e)
	e.health_component.set_max(hp, hp)
	e.global_position = p.global_position + p._look_flat() * 2.0 + Vector3.DOWN * 0.95
	e.process_mode = Node.PROCESS_MODE_DISABLED
	return e


## One combo step landed on `e`; what it dealt.
func _strike(e, ctx: String = "", fresh: bool = true) -> float:
	m._end_now()
	if fresh:
		m.lose_combo()
		m.streak = 0
		m._quality = 0.0
		m._clear_count()
	m._ctx = ctx
	m._perfect_next = true
	m._sloppy = false
	m._start_step()
	m._luck = 0.999
	p._surge_t = 0.0
	e.health_component.clear_invuln()
	var h: float = e.health_component.health
	m._hit_enemies(Vector2(-70, 0), Vector2(70, 0), 3.5)
	return h - e.health_component.health


func _statuses(e) -> Array:
	var st = e.status
	st.on_death()
	for k in ["burn_t", "poison_t", "chill_t", "charge_t", "siphon_t"]:
		st.set(k, 0.0)
	st.poison_stacks = 0
	e._weak_t = 0.0
	e._expose_cd = 0.0
	st.add_burn(30.0, 3.0)
	st.add_poison(1, 2.0)
	st.add_chill(0.3, 2.0)
	st.add_charge()
	st.add_siphon(2.0)
	e.expose(1.0)
	return [st.burn_t, st.poison_t, st.chill_t, st.charge_t, st.siphon_t, e._weak_t, st.burn_dps]


func _fight() -> void:
	p.camera.rotation.x = 0.0
	_wear()
	var e = _enemy()
	await _frames(2)
	var plain := {}
	var count := {}
	for c in ["", "dash", "air", "slide"]:
		plain[c] = _strike(e, c)
		count[c] = m.combo
	_check("(a test strike lands)", plain[""] > 0.0 and plain.dash > 0.0)
	_wear("predator")
	for c in ["dash", "air", "slide"]:
		_is("Predator: a %s strike deals +50%%" % c, _strike(e, c) / plain[c], 1.5)
	_is("...a plain one no more", _strike(e) / plain[""], 1.0)
	_wear("quickening")
	for c in ["dash", "air", "slide"]:
		_strike(e, c)
		_check("Quickening: a %s strike adds 1 more" % c, m.combo == count[c] + 1, "%d, was %d" % [m.combo, count[c]])
	_strike(e)
	_check("...a plain one doesn't", m.combo == count[""])

	# the timer and the multiplier
	_wear()
	_strike(e)
	var full: float = m.timer_full()
	_wear("", "impatient")
	_is("Impatient: half the timer", m.timer_full() / full, 0.5)
	_wear("timeless")
	m._run_timer(60.0)
	_check("Timeless: a minute later the combo is alive", m.running() and m.combo > 0)
	m.hurt()
	_check("...a hit still ends it", not m.running() and m.combo == 0)
	_wear()
	_check("(x4 at most)", is_equal_approx(m._eased(50.0), 4.0))
	var past: float = m._eased(4.0) - 2.5
	_wear("no_ceiling")
	_check("No Ceiling: twice as fast past x2.5, up to x6", is_equal_approx(m._eased(4.0) - 2.5, past * 2.0) and is_equal_approx(m._eased(50.0), 6.0))

	# Brittle: a strike graded a Glance ends it, a clean one doesn't
	game.flawless_timing = false
	_wear("", "brittle")
	var out := {}
	for d in [0.9, 1.4, 2.0, 2.4, 2.8, 3.1, 3.3]:
		e.global_position = p.global_position + p._look_flat() * d + Vector3.DOWN * 0.95
		await _frames(1)
		if _strike(e) > 0.0:
			out[mini(m._step_grade, 1)] = m.running()
	_check("Brittle: a Glance ends the combo, a clean hit doesn't", out.get(0, true) == false and out.get(1, false) == true, str(out))
	game.flawless_timing = true
	e.global_position = p.global_position + p._look_flat() * 2.0 + Vector3.DOWN * 0.95
	await _frames(1)

	# the kill glow, and what it promises
	var hc = e.health_component
	hc.health = hc.MaxHealth * 0.19
	_wear()
	_check("(no kill at 19% health)", m.next_blow(e) < hc.health and not e.looks.doomed() if e.get("looks") else m.next_blow(e) < hc.health)
	_wear("reaper")
	_check("Reaper: the glow says it dies", e.damage_from(m.next_blow(e)) >= hc.health)
	hc.health = hc.MaxHealth * 0.21
	_check("...not at 21%", e.damage_from(m.next_blow(e)) < hc.health)
	hc.health = hc.MaxHealth * 0.19
	_strike(e)
	_check("...and it does", e.is_dead)
	_clear()
	await _frames(2)
	e = _enemy(1.0)
	await _frames(2)
	var looks = e.find_children("*", "", true, false).filter(func(n): return n.has_method("doomed"))
	if looks.is_empty():
		_check("(found the kill glow)", false)
	else:
		_wear()
		var lit: bool = looks[0].doomed()
		_wear("", "blind")
		_check("Blind: no kill glow", lit and not looks[0].doomed(), str(lit))
	_clear()
	await _frames(2)
	e = _enemy()
	await _frames(2)

	# statuses
	_wear()
	var a := _statuses(e)
	_wear("lingering")
	var b := _statuses(e)
	var twice := true
	for i in 6:
		twice = twice and absf(float(b[i]) - 2.0 * float(a[i])) < 0.01
	_check("Lingering: all six last twice as long, no stronger", twice and is_equal_approx(a[6], b[6]), "%s then %s" % [a, b])

	# crits
	e._weak_t = 5.0
	_wear("", "dull")
	game.equipped.head = _plain("head", "pick")
	game.recalc()
	_check("Dull: not even on an Exposed enemy", p.crit_chance(e) == 0.0 and not m._sure_crit(e))

	# stamina and blood
	game.god = false
	_wear("weightless")
	p.stamina = 1.0
	p._dash_cd = 0.0
	_check("(on the floor)", p.is_on_floor())
	Input.action_press("forward")
	Input.action_press("sprint")
	await _frames(3)
	Input.action_release("sprint")
	Input.action_release("forward")
	_check("Weightless: a dash is free", p._dash_t > 0.0 and p.stamina >= 1.0, "%.2f %.2f" % [p._dash_t, p.stamina])
	_wear("blood_pact")
	p.legend.blood = 0.0
	p.skill_fx.on_dodge("dash")
	p.skill_fx.on_dodge("dash")
	_is("Blood Pact: a dodge gives 10%, once", p.legend.blood, game.stats.max_health * 0.1)
	await _frames(40)
	p.legend.blood = 0.0
	p._on_blocked(e, 1.0, true, false)
	_is("...a perfect block too", p.legend.blood, game.stats.max_health * 0.1)
