extends RefCounted
## The parts you find (Drayton, Dec 30 2026; notes/parts.md): a fixed list, each with its own name, one effect and one rarity, the same
## in every run ("that way players can get to know them"; "for rarities ... we just make the stronger effect items rarer"). An item is one
## of these when it has item.part; without, it is a plain part (its base type's own numbers or move). Each slot answers one question.
## The effects are the old Reflections, skills and legendary properties: what is worn becomes Game.perks and stats.props, and only a few
## are new (NEW). Two gems of different statuses also make their Fusion.
## With Game.tree_rules on, the game rolls bonus lines and grows a skill tree instead, as before.
## No class_name on purpose: its users preload it.

const SkillTree := preload("res://scripts/Important/skill_tree.gd")

## effect -> [kind, base type, rarity 0..4].
const PARTS := {
	# head: what does a swing do?
	"full_strength": ["head", "hatchet", 1], "mirror_twin": ["head", "hatchet", 3],
	"collector": ["head", "sickle", 1], "loosed_edge": ["head", "sickle", 3], "still_life": ["head", "sickle", 4],
	"opening_act": ["head", "maul", 1], "full_moon": ["head", "maul", 3],
	"wind_shear": ["head", "spear", 1], "momentum_edge": ["head", "spear", 2],
	"variety_show": ["head", "pick", 1], "killer_instinct": ["head", "pick", 2],
	# shaft: what is your rhythm, and what do movement strikes do?
	"undertow": ["haft", "long", 1], "piercing_dash": ["haft", "long", 1], "afterimage": ["haft", "bone", 1], "riptide": ["haft", "wood", 1],
	"meteor_strike": ["haft", "iron", 2], "great_weight": ["haft", "iron", 2], "quicksilver": ["haft", "bone", 2], "updraft": ["haft", "crystal", 2],
	"blade_rush": ["haft", "crystal", 3], "refrain": ["haft", "crystal", 4],
	# pommel: what do kills and combos do?
	"overkill": ["pommel", "iron", 1], "long_stride": ["pommel", "horn", 1],
	"domino": ["pommel", "iron", 2], "skyfall": ["pommel", "horn", 2], "crescendo": ["pommel", "horn", 2], "lucky_seven": ["pommel", "glass", 2],
	"curtain_call": ["pommel", "glass", 3], "standing_ovation": ["pommel", "glass", 4],
	# armor: what do dodges, counters and close calls do?
	"ghost_step": ["armor", "leather", 1], "slipstream": ["armor", "gambeson", 1], "steady_hands": ["armor", "chain", 1], "grit": ["armor", "plate", 1],
	"reprisal": ["armor", "chain", 2], "razors_edge": ["armor", "leather", 3], "last_stand": ["armor", "plate", 4],
	# boots: what does moving do?
	"earthshaker": ["boots", "marathon", 1], "ground_skimmer": ["boots", "runner", 1], "stomp": ["boots", "feather", 1],
	"double_dash": ["boots", "runner", 2], "air_jump": ["boots", "feather", 2], "perpetual_motion": ["boots", "pacer", 2], "blitz": ["boots", "wind", 2],
	"wake": ["boots", "climber", 3], "phantom": ["boots", "wind", 4],
	# gems: how does your status behave?
	"furnace_heart": ["gem", "ruby", 1], "wildfire": ["gem", "ruby", 2], "conflagration": ["gem", "ruby", 3],
	"blight": ["gem", "malachite", 1], "plague_heart": ["gem", "malachite", 2], "bottomless": ["gem", "malachite", 3],
	"avalanche": ["gem", "sapphire", 1], "shatter": ["gem", "sapphire", 2], "absolute_zero": ["gem", "sapphire", 3],
	"storm_herald": ["gem", "topaz", 1], "live_current": ["gem", "topaz", 2], "overcharge": ["gem", "topaz", 3],
	"marked_prey": ["gem", "amethyst", 1], "executioner": ["gem", "amethyst", 2], "kill_window": ["gem", "amethyst", 3], "prism": ["gem", "amethyst", 4],
	"hemorrhage": ["gem", "emerald", 1], "blood_frenzy": ["gem", "emerald", 2], "bursting_heart": ["gem", "emerald", 3],
	# off-hand: what does your class do? (on the piece that has no move of its own)
	"bastion": ["face", "oak", 1], "aegis_strike": ["face", "hide", 2], "retribution": ["face", "crystal", 3], "iron_colossus": ["face", "iron", 4],
	"swing_weight": ["chain", "rope", 1], "chain_gang": ["chain", "iron", 2], "meat_hook": ["chain", "long", 3], "wrecking_ball": ["chain", "iron", 4], "hangman": ["chain", "rope", 4],
	"open_channel": ["staff", "ash", 1], "grand_finale": ["staff", "bone", 2], "arcane_weave": ["staff", "crystal", 3], "twin_cast": ["staff", "storm", 4]}

## Plain parts that are not Common: a move of their own is worth more than a few numbers.
const PLAIN := {"boots:wind": 1, "boots:marathon": 1, "rim:spiked": 1, "rim:wide": 1, "emblem:bulwark": 1, "emblem:parry": 2, "emblem:reflect": 2,
	"hook:harpoon": 1, "hook:snare": 1, "hook:grapnel": 2, "chain:spring": 1, "glove:cling": 1, "glove:slam": 1, "glove:twin": 2,
	"scroll:stone": 1, "scroll:ward": 1, "scroll:blink": 2, "flask:draught": 1, "flask:quick": 1, "flask:deep": 2}

## Cursed parts: boon -> [base type, price, a Two-Faced gem's other type].
const CURSED := {
	"bloodthirst": ["maul", "hollow"], "no_ceiling": ["hatchet", "brittle"], "reaper": ["pick", "greedy"],
	"frenzy": ["bone", "winded"], "quickening": ["long", "blind"], "long_shadow": ["wood", "parched"],
	"overflowing": ["ruby", "marked"], "two_faced": ["topaz", "impatient", "malachite"], "lingering": ["sapphire", "dull"],
	"timeless": ["plate", "marked"], "feast": ["leather", "winded"], "blood_pact": ["chain", "parched"],
	"weightless": ["wind", "hollow"], "predator": ["runner", "marked"], "windborne": ["feather", "greedy"]}

## Odds of each rarity by floor. What is stronger is rarer, but there is a Legendary's chance from the first floor: a run should have
## something to build on early.
const ODDS := [[36.0, 40.0, 18.0, 5.0, 1.0], [30.0, 40.0, 21.0, 7.0, 2.0], [24.0, 38.0, 25.0, 10.0, 3.0],
	[19.0, 36.0, 28.0, 13.0, 4.0], [15.0, 33.0, 30.0, 16.0, 6.0], [12.0, 30.0, 32.0, 18.0, 8.0]]

const NEW := {
	"great_weight": ["Great Weight", "Your beat is 40% slower. Hits deal 170% and reach 0.6 m further"],
	"updraft": ["Updraft", "Hits in the air bounce you back up"],
	"crescendo": ["Crescendo", "Combo milestones put your gems' statuses on enemies within 4 m"],
	"refrain": ["Refrain", "After a movement strike, your next 3 timed strikes each throw a copy of it"],
	"still_life": ["Still Life", "Strikes hang in the air for 3 s and cut enemies that touch them"],
	"hangman": ["Hangman's Rope", "Enemies you wrap are Exposed while tied, and 1 s more"],
	"reprisal": ["Reprisal", "Counters put your gems' statuses on enemies within 3 m"]}
## Plain numbers that come with an effect (SkillTree.STATS).
const STATS := {"great_weight": {"reach": 0.6}, "double_dash": {"stam_max": 1.0}, "iron_colossus": {"guard_pct": 1.0}}
const DROP := 0.04                # an enemy's chance of a part, and an elite's
const ELITE_DROP := 0.4
const NO_PERK := "none"            # named boots have their effect instead of their base type's move

static var _rows := {}
## What the chest or merchant being filled already offers (key -> true), so one never shows the same part twice. Empty otherwise.
static var offered := {}


# ---------------- what a part is ----------------

## An effect's [name, what it does].
static func row(id: String) -> Array:
	if not _rows.has(id):
		var skill: Array = SkillTree.skill_of(id)
		if NEW.has(id):
			_rows[id] = NEW[id]
		elif Reflections.LIST.has(id):
			_rows[id] = [Reflections.LIST[id].name, Reflections.LIST[id].text]
		elif ItemDB.LEGENDARY_PROPS.has(id):
			_rows[id] = [ItemDB.LEGENDARY_PROPS[id].name, ItemDB.LEGENDARY_PROPS[id].text]
		else:
			_rows[id] = [skill[0], String(skill[1]).trim_suffix(".")]
	return _rows[id]


## The effect an item has, "" for a plain one.
static func of(item) -> String:
	return item.get("part", "") if item is Dictionary else ""


static func color(id: String) -> Color:
	return ItemDB.theme_color(ItemDB.GEM_THEMES[PARTS[id][1]][0]) if PARTS[id][0] == "gem" else Color("ffd98a")


static func plain_rarity(kind: String, type: String) -> int:
	return int(PLAIN.get("%s:%s" % [kind, type], 0))


static func make(id: String, floor_num: int) -> Dictionary:
	var p: Array = PARTS[id]
	var out := {"kind": p[0], "type": p[1], "rarity": p[2], "affixes": [], "ilvl": floor_num, "part": id}
	if p[0] == "boots":
		out["perks"] = [NO_PERK]
	return out


static func plain(kind: String, type: String, floor_num: int) -> Dictionary:
	var out := {"kind": kind, "type": type, "rarity": plain_rarity(kind, type), "affixes": [], "ilvl": floor_num}
	if kind == "boots":
		out["perks"] = [ItemDB.BOOTS[type].perk]
	return out


static func cursed(boon: String, floor_num: int) -> Dictionary:
	var c: Array = CURSED[boon]
	var out := plain(Curses.BOONS[boon].kind, c[0], floor_num)
	out.rarity = 3
	out["curse"] = {"boon": boon, "price": c[1]}
	if c.size() > 2:
		out.curse["second"] = c[2]
	return out


## What tells one part from another: its effect, its curse, or its base type.
static func key(item: Dictionary) -> String:
	return item.part if item.has("part") else "curse:" + item.curse.boon if item.has("curse") else "%s:%s" % [item.kind, item.type]


# ---------------- what turns up ----------------

## Every part of these kinds that can turn up now, by rarity. A part you have had this run doesn't come again.
static func _open(kinds: Array, least: int) -> Array:
	var out := [[], [], [], [], []]
	for id: String in PARTS:
		var p: Array = PARTS[id]
		if p[2] >= least and p[0] in kinds and not Game.had.has(id) and not offered.has(id) and Game.named_open(id) and ItemDB.type_open(p[0], p[1]):
			out[p[2]].append(id)
	for kind: String in kinds:
		for type: String in ItemDB.table_for(kind):
			var r := plain_rarity(kind, type)
			if r >= least and not Game.had.has("%s:%s" % [kind, type]) and not offered.has("%s:%s" % [kind, type]) and ItemDB.type_open(kind, type):
				out[r].append("%s:%s" % [kind, type])
	return out


static func odds(floor_num: int) -> Array:
	return ODDS[clampi(floor_num, 1, ODDS.size()) - 1]


## A part of one of these kinds, this rare at least. `rarity`: the one that was rolled; the nearest that is left otherwise.
static func pick(kinds: Array, rarity: int, floor_num: int, least: int = 0) -> Dictionary:
	var from := _open(kinds, least)
	for d in 5:
		for r in ([rarity] if d == 0 else [rarity - d, rarity + d]):
			if r >= 0 and r < 5 and not from[r].is_empty():
				var id: String = from[r].pick_random()
				return plain(id.get_slice(":", 0), id.get_slice(":", 1), floor_num) if id.contains(":") else make(id, floor_num)
	if least > 0:
		return pick(kinds, rarity, floor_num)
	if kinds.size() == 1:                                  # (all of this kind: something else)
		return pick(ItemDB.drop_kinds().keys(), rarity, floor_num)
	var again: Array = []                                  # (you have had them all: a plain one again)
	for kind: String in kinds:
		for type: String in ItemDB.table_for(kind):
			if ItemDB.type_open(kind, type):
				again.append([kind, type])
	var fresh := again.filter(func(a): return not offered.has("%s:%s" % a))
	var one: Array = (again if fresh.is_empty() else fresh).pick_random()
	return plain(one[0], one[1], floor_num)


## One of a base type ("kind:type"): a named one you haven't had, else the plain part.
static func order(id: String, floor_num: int) -> Dictionary:
	if PARTS.has(id):
		return make(id, floor_num)
	var kind := id.get_slice(":", 0)
	var type := id.get_slice(":", 1)
	var from := PARTS.keys().filter(func(k): return PARTS[k][0] == kind and PARTS[k][1] == type and not Game.had.has(k) and not offered.has(k) and Game.named_open(k))
	return plain(kind, type, floor_num) if from.is_empty() else make(from.pick_random(), floor_num)


## A cursed part of this kind, {} if none is left.
static func pick_cursed(kind: String, floor_num: int) -> Dictionary:
	var from := CURSED.keys().filter(func(b): return Curses.BOONS[b].kind == kind and not Game.had.has("curse:" + b) and not offered.has("curse:" + b) and ItemDB.type_open(kind, CURSED[b][0]))
	return {} if from.is_empty() else cursed(from.pick_random(), floor_num)


# ---------------- what is worn ----------------

## Everything a kit does: its parts' effects and its gems' Fusions, id -> true.
static func worn(equipped: Dictionary) -> Dictionary:
	var out := {}
	for slot in equipped:
		if of(equipped[slot]) != "":
			out[of(equipped[slot])] = true
	for f: Array in fusions(equipped):
		out[SkillTree.perk_id(f[0])] = true
	return out


## The Fusions of the gems worn: [[name, text, [status, status]]].
static func fusions(equipped: Dictionary) -> Array:
	var has: Array = []
	for slot in ["gem", "sgem"]:
		if equipped.get(slot) != null:
			for t: String in ItemDB.gem_types(equipped[slot]):
				if not ItemDB.GEM_THEMES[t][0] in has:
					has.append(ItemDB.GEM_THEMES[t][0])
	var out: Array = []
	for i in has.size():
		for k in range(i + 1, has.size()):
			var f: Array = SkillTree.fusion_of(has[i], has[k])
			if not f.is_empty():
				out.append([f[0], String(f[1]).trim_suffix("."), [has[i], has[k]]])
	return out


static func stats(on: Dictionary) -> Dictionary:
	var out := {}
	for id: String in on:
		for k: String in STATS.get(id, {}):
			out[k] = float(out.get(k, 0.0)) + float(STATS[id][k])
	return out


## Rows for a list: [[name, text, colour, where it is from]], the Fusions first.
static func rows(equipped: Dictionary) -> Array:
	var out: Array = []
	for f: Array in fusions(equipped):
		out.append([f[0], f[1], ItemDB.theme_color(f[2][0]).lerp(ItemDB.theme_color(f[2][1]), 0.5), "Fusion"])
	for slot in ItemDB.SLOT_DEFS:
		var id := of(equipped.get(slot))
		if id != "":
			out.append([row(id)[0], row(id)[1], color(id), ItemDB.src_label(slot)])
	return out


## What a swap gains and loses, as compare lines.
static func compare(before: Dictionary, after: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var a := rows(before)
	var b := rows(after)
	for k in 2:
		var from: Array = [b, a][k]
		var other: Array = [a, b][k].map(func(r): return r[0])
		for r: Array in from:
			if not r[0] in other:
				out.append("%s[color=%s]%s[/color] [color=#a8a2b4]%s[/color]" % [ItemDB.sign_bb(k == 0), [ItemDB.GAIN, ItemDB.LOSS][k],
						r[0] + (" (Fusion)" if r[3] == "Fusion" else ""), r[1]])
	return out
