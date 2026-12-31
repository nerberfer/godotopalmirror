extends RefCounted
## What a save opens between runs, for opal (Drayton, Dec 23 and 29 2026; notes/progression.md). Every floor cleared pays opal, kept
## whatever happens to the run, and the pool sells what isn't in the game yet. The big things (GATES: the skill tree, a menu of the
## pool, a class) go on sale once their missions are met, which add up over runs, and bring a first thing of their own. Past its gate
## a menu sells in any order, each one dearer than the last; a branch's keystones come weakest first. Enemies stay tuned for a save with a lot unlocked.
## In the save: "opal" (what you have), "unlocks" (ids bought, in order), "opal_floors" (floors whose first clear has paid),
## "tally" (what missions count), "mastery" (status or "head:type" -> how far), "pool_due" (something must be bought before the next run),
## "new_keys" (keystones bought since the last run began: the next one is sure to roll them), "fresh" (parts and statuses it is sure to find).
## Ids: a gate, a section of the tree by its name ("dash", "burn"), a keystone by its perk, a part as "kind:type".
## No class_name on purpose: Game and the pool's screen preload it.

const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const Chests := preload("res://scripts/Important/opal_chests.gd")
const SaveSlots := preload("res://scripts/Important/save_slots.gd")
const PAY := [2, 4, 7, 12, 20, 30]        # clearing floors 1 to 6: later floors give much more (Drayton)
const PAY_LAST := 50                      # the last boss
const PAY_PART := 0.5                     # a run that ends with this much of a floor's enemies dead gets this share of its pay, 1 at least
const FIRST_LEAST := 2                    # a save's first run leaves it with at least this: enough for the skill tree (Drayton)
const PAY_FIRST := 5                      # on top, the first time this save clears each floor
const FREE := 1                           # keystones each branch starts with (Drayton, Dec 29 2026; it was two)
const PRICES := [2, 5, 10, 20, 40]        # a branch's others: the first you buy, the second...
const MOVE_PRICES := [2, 4, 8]            # the first section of its kind you have, the second... (the first comes with its gate)
const STATUS_PRICES := [3, 5, 8, 12, 16, 20]
const PART_PRICES := [2, 3, 4, 6, 8, 10, 12, 15, 18, 21, 24, 27]       # the same for a page's parts
const CURSED := "cursed_items"
## What missions put on sale, in the order a player meets them: its price, what it brings, what to own first ("after") and its
## missions, each [what counts it, how much, the text]. Drayton, Dec 29 2026: "before you can get grappler, you need to beat the floor 2 boss
## with guardian, unlock some number of statuses or movement"; "we should make players defeat the boss".
const GATES := {
	"skills": {"price": 2, "after": [], "needs": [["runs", 1, "Finish a run"]]},
	"moves": {"price": 2, "gives": "dash", "after": ["skills"], "needs": []},
	"statuses": {"price": 3, "gives": "burn", "after": ["skills"], "needs": []},
	"weapons": {"price": 3, "gives": "head:hatchet", "after": ["skills"], "needs": [["kills", 60, "Defeat 60 enemies"]]},
	"gear": {"price": 3, "gives": "armor:gambeson", "after": ["skills"], "needs": [["chests", 8, "Open 8 chests"]]},
	"combo": {"price": 5, "after": ["skills"], "needs": [["combo", 15, "Reach a 15 combo"]]},
	"grappler": {"price": 10, "after": ["skills"], "needs": [["boss:guardian:sandstone", 1, "Beat floor 2's boss as Guardian"],
			["statuses", 2, "Unlock 2 statuses"], ["moves", 2, "Unlock 2 of Dash, Jump, Slide"]]},
	"guardian_gear": {"price": 5, "gives": "face:hide", "after": ["skills"], "needs": [["boss:guardian:", 1, "Beat a boss as Guardian"]]},
	"grappler_gear": {"price": 5, "gives": "hook:harpoon", "after": ["grappler"], "needs": [["boss:grappler:", 1, "Beat a boss as Grappler"]]},
	"wild": {"price": 12, "after": ["skills"], "needs": [["keys", 5, "Learn 5 different keystones"]]},
	"arcanist": {"price": 20, "after": ["grappler"], "needs": [["boss:grappler:sandstone", 1, "Beat floor 2's boss as Grappler"],
			["statuses", 3, "Unlock 3 statuses"], ["parts", 4, "Unlock 4 weapons or gear"]]},
	"arcanist_gear": {"price": 5, "gives": "staff:crystal", "after": ["arcanist"], "needs": [["boss:arcanist:", 1, "Beat a boss as Arcanist"]]},
	CURSED: {"price": 25, "after": ["skills"], "needs": [["wins", 1, "Complete a run: beat the final boss"]]}}
## While the skill tree is off opal buys rolls for named parts (Chests), and of these only the classes and cursed items
## (Drayton, Dec 30 2026; notes/progression.md).
const NOW := ["grappler", "arcanist", "cursed_items"]
const MASTER := {"status": 300, "head": 200}      # enemies that took the status, or fell to the head: the merchant takes orders for it
const TEST_SLOT := 1

## The basic part of each slot, which every save drops (Drayton, Dec 29 2026: "the first run should limit drop pools to just the most
## basic option in each inventory slot"), and so do the parts each class you have starts with (ItemDB.CLASSES.kit): with the
## Guardian only that is one of each.
const BASIC := {"head": [], "haft": [], "armor": ["leather"], "boots": ["runner"], "flask": ["tonic"],
	"face": ["oak"], "rim": ["bronze"], "emblem": ["bash"], "hook": ["claw"], "chain": ["rope"], "glove": ["leather"],
	"staff": ["ash"], "scroll": ["spark"]}
## Page of the pool -> the kinds of part it sells (gems and two scrolls come with their status), and the gate it is behind.
const PAGES := {"weapons": ["head", "haft"], "gear": ["armor", "boots", "flask"], "guardian": ["face", "rim", "emblem"],
	"grappler": ["hook", "chain", "glove"], "arcanist": ["staff", "scroll"]}
const PAGE_GATE := {"weapons": "weapons", "gear": "gear", "guardian": "guardian_gear", "grappler": "grappler_gear", "arcanist": "arcanist_gear"}

## Branch (SkillTree cluster) -> its keystones, weakest first and sold in that order (Drayton, Dec 29 2026: "each unlock does dilute the
## pool, but it makes the pool stronger on average"); the first FREE are there from the start. The ranking is Claude's.
const KEYS := {
	"burn": ["Ash Walker", "Searing Crescendo", "White Heat", "Pyre", "Conflagration"],
	"poison": ["Patient Killer", "Plague Heart", "Toxic Tempo", "Bottomless", "Rupture"],
	"chill": ["Avalanche", "Permafrost", "Glacier Heart", "Cold Blooded", "Shatter", "Absolute Zero"],
	"charge": ["Storm Herald", "Closed Circuit", "Capacitor", "Live Current", "Overcharge"],
	"crit": ["Marked Prey", "Executioner", "Unmasked", "Killer Instinct", "Kill Window"],
	"blood": ["Sanguine Crescendo", "Blood Pact", "Hemorrhage", "Blood Frenzy", "Bursting Heart"],
	"dash": ["Phantom", "Double Dash", "Razor's Edge", "Blitz", "Blade Rush"],
	"jump": ["Air Jump", "Never Land", "Earthshaker", "Skyfall", "Sky Dancer"],
	"slide": ["Ground Skimmer", "Perpetual Motion", "Riptide", "Opening Act", "Momentum Edge"],
	"guardian": ["Bastion", "Unbroken Line", "Aegis Strike", "Retribution", "Iron Colossus", "Last Stand"],
	"grappler": ["Anchor Point", "Swing Weight", "Chain Gang", "Chain Reaction", "Meat Hook", "Wrecking Ball"],
	"arcanist": ["Resonant Staff", "Open Channel", "Grand Finale", "Arcane Weave", "Twin Cast", "Spellblade"]}
## What each branch started with before they were ranked: saves from then keep them (bring_up).
const OLD_FREE := ["Pyre", "Toxic Tempo", "Permafrost", "Storm Herald", "Executioner", "Hemorrhage", "Double Dash", "Air Jump",
	"Perpetual Motion", "Bastion", "Meat Hook", "Spellblade"]


## Save 1 has everything while the game runs from the Godot editor, for testing (Drayton, Dec 29 2026: "on save file 1 we leave
## everything unlocked for testing purposes, but file 2 and 3 could be preserved for true games"). An exported game has no such save.
static func test_save(slot: int) -> bool:
	return slot == TEST_SLOT and OS.has_feature("editor")


## Can this save play `cls`? A new one has the Guardian only (Drayton, Dec 29 2026); the others are gates.
static func class_open(save: Dictionary, cls: String) -> bool:
	return cls == "guardian" or has(save, cls)


## A save from before the gates keeps all it had: whatever is open in it opens its gates.
static func bring_up(save: Dictionary) -> void:
	if save.has("path"):
		return
	save["path"] = 1
	var mine: Array = save.get_or_add("unlocks", [])
	var add: Array = []
	for cls: String in ["grappler", "arcanist"]:
		var before: String = {"grappler": "guardian", "arcanist": "grappler"}[cls]
		if int(save.get("wins", {}).get(cls, 0)) > 0 or _beat(save, cls) or _beat(save, before, LevelTheme.BOSSES.sandstone):
			add.append(cls)
	if bool(save.get("tree", false)) or int(save.get("runs", 0)) > 0:
		add.append("skills")
		for name_: String in OLD_FREE:
			add.append(SkillTree.perk_id(name_))
	if mine.any(func(id): return id in SkillTree.MOVES):
		add.append("moves")
	if mine.any(func(id): return id in SkillTree.STATUS):
		add.append("statuses")
	for page: String in PAGES:
		if mine.any(func(id): return page_of(id) == page):
			add.append(PAGE_GATE[page])
	for id: String in add:
		if id not in mine and not (id in KEYS.values().map(func(k): return SkillTree.perk_id(k[0]))):
			mine.append(id)


## Has `cls` beaten one of `among` (any boss at all when empty)?
static func _beat(save: Dictionary, cls: String, among: Array = []) -> bool:
	var by: Dictionary = save.get("bosses", {}).get(cls, {})
	return by.keys().any(func(b): return int(by[b]) > 0 and (among.is_empty() or b in among))


## The statuses this save has.
static func statuses(save: Dictionary) -> Array:
	return SkillTree.STATUS.keys().filter(func(st): return has(save, st))


## The sections of the tree this save has.
static func sections(save: Dictionary) -> Array:
	return SkillTree.SECTIONS.filter(func(k): return has(save, k))


## Is this branch in its trees? A class once opened, the rest once bought.
static func branch_open(save: Dictionary, branch: String) -> bool:
	return has(save, branch) if branch in SkillTree.SECTIONS else class_open(save, branch)


## Can this part drop on this save?
static func part_open(save: Dictionary, kind: String, type: String) -> bool:
	return type in BASIC.get(kind, [type]) or has(save, "%s:%s" % [kind, type]) or part_class(save, kind, type) != ""


## Can this named part (PartFX.PARTS) turn up on this save? From the start, or once a chest gave it.
static func named_open(save: Dictionary, id: String) -> bool:
	return Chests.open(save, id)


## Opal a save spent on what isn't sold any more comes back, once, at the price it paid then. What it bought stays in "unlocks", for
## the day the skill tree returns. Before bring_up, which gives old saves things they never paid for.
static func refund(save: Dictionary) -> int:
	if Game.tree_rules or save.has("chests"):
		return 0
	save["chests"] = 1
	var sum := 0
	var then := {"unlocks": []}
	for id: String in save.get("unlocks", []):
		if not id in NOW:
			sum += _paid(then, id)
		then.unlocks.append(id)
	save["opal"] = int(save.get("opal", 0)) + sum
	return sum


## What `id` cost a save that had `then`. (What came free with a gate was paid for with it.)
static func _paid(then: Dictionary, id: String) -> int:
	for g: String in GATES:
		if GATES[g].get("gives", "") == id and has(then, g):
			return 0
	if GATES.has(id):
		return GATES[id].price
	if SkillTree.MOVES.has(id):
		return MOVE_PRICES[mini(_count(then, "moves"), MOVE_PRICES.size() - 1)]
	if SkillTree.STATUS.has(id):
		return STATUS_PRICES[mini(statuses(then).size(), STATUS_PRICES.size() - 1)]
	if id.contains(":"):
		var page := page_of(id)
		return 0 if page == "" else PART_PRICES[mini(parts(page).filter(func(k): return has(then, k)).size(), PART_PRICES.size() - 1)]
	for branch: String in KEYS:
		var keys: Array = KEYS[branch].map(func(k): return SkillTree.perk_id(k))
		if id in keys:
			return PRICES[mini(keys.filter(func(k): return has(then, k)).size(), PRICES.size() - 1)]
	return 0


## A class this save has that starts with this part ("" for none): it drops then.
static func part_class(save: Dictionary, kind: String, type: String) -> String:
	for cls: String in ItemDB.CLASSES:
		if ItemDB.CLASSES[cls].kit.get(kind, "") == type and class_open(save, cls):
			return cls
	return ""


## Everything a page sells, "kind:type", the ones that drop from the start left out unless `all`.
static func parts(page: String, all: bool = false) -> Array:
	var out: Array = []
	for kind: String in PAGES[page]:
		for type: String in ItemDB.table_for(kind):
			if (all or not type in BASIC[kind]) and not (kind == "scroll" and ItemDB.SCROLL_THEMES.has(type)):
				out.append("%s:%s" % [kind, type])
	return out


## The page that sells a part, or "".
static func page_of(id: String) -> String:
	for page: String in PAGES:
		if id.get_slice(":", 0) in PAGES[page]:
			return page if id in parts(page) else ""
	return ""


static func tree_open(save: Dictionary) -> bool:
	return has(save, "skills")


# ---------------- gates and missions ----------------

## The gates there are now.
static func gates() -> Array:
	return GATES.keys() if Game.tree_rules else NOW


## A gate's missions, those about things that aren't sold now left out.
static func _needs(gate: String) -> Array:
	return GATES[gate].needs if Game.tree_rules else GATES[gate].needs.filter(func(n): return n[0].begins_with("boss:") or n[0] == "wins")

## A gate's name, on the pool and in messages.
static func gate_name(gate: String) -> String:
	return {"skills": "Skill Tree", "moves": "Movement", "statuses": "Statuses", "weapons": "Weapons", "gear": "Gear", "combo": "Combo",
			"wild": "Wildcards", "guardian_gear": "Shield Parts", "grappler_gear": "Grapple Parts", "arcanist_gear": "Staffs and Scrolls",
			CURSED: "Cursed Items"}.get(gate, ItemDB.CLASSES[gate].name if ItemDB.CLASSES.has(gate) else gate)


## How far a save is with one of GATES' missions.
static func _count(save: Dictionary, what: String) -> int:
	var mine: Array = save.get("unlocks", [])
	match what:
		"runs": return int(save.get("runs", 0))
		"wins": return SaveSlots.wins(save)
		"statuses": return statuses(save).size()
		"moves": return mine.filter(func(id): return id in SkillTree.MOVES).size()
		"parts": return mine.filter(func(id): return page_of(id) in ["weapons", "gear"]).size()
		"keys": return save.get("tally", {}).get("keys", []).size()
	if what.begins_with("boss:"):
		var bits := what.split(":")
		var among: Array = LevelTheme.BOSSES.get(bits[2], [])
		var by: Array = [bits[1]] if bits[1] != "" else ItemDB.CLASSES.keys()
		return int(by.any(func(c): return _beat(save, c, among)))
	return int(save.get("tally", {}).get(what, 0))


## A gate's missions as this save stands: [{"text", "have", "want"}].
static func missions(save: Dictionary, gate: String) -> Array:
	return _needs(gate).map(func(n): return {"text": n[2], "have": mini(_count(save, n[0]), n[1]), "want": n[1]})


## Can it be seen: is what comes before it yours?
static func shown(save: Dictionary, gate: String) -> bool:
	return gate in gates() and GATES[gate].after.all(func(g): return has(save, g) or not g in gates())


## On sale now.
static func ready(save: Dictionary, gate: String) -> bool:
	return not has(save, gate) and shown(save, gate) and missions(save, gate).all(func(m): return m.have >= m.want)


static func ready_gates(save: Dictionary) -> Array:
	return gates().filter(func(g): return ready(save, g))


## A branch's keystone that is on sale: its weakest one you don't have ("" once you have them all).
static func next_key(save: Dictionary, branch: String) -> String:
	for i in range(FREE, KEYS[branch].size()):
		var id := SkillTree.perk_id(KEYS[branch][i])
		if not has(save, id):
			return id
	return ""


## What one costs this save now; 0: not for sale.
static func price(save: Dictionary, id: String) -> int:
	if has(save, id):
		return 0
	if GATES.has(id):
		return GATES[id].price if ready(save, id) else 0
	if SkillTree.MOVES.has(id):
		return MOVE_PRICES[_count(save, "moves")] if has(save, "moves") else 0
	if SkillTree.STATUS.has(id):
		return STATUS_PRICES[_count(save, "statuses")] if has(save, "statuses") else 0
	if id.contains(":"):
		var page := page_of(id)
		if page == "" or part_open(save, id.get_slice(":", 0), id.get_slice(":", 1)) or not has(save, PAGE_GATE[page]):
			return 0
		return PART_PRICES[parts(page).filter(func(k): return has(save, k)).size()]
	for branch: String in KEYS:
		if next_key(save, branch) == id:
			return PRICES[KEYS[branch].slice(FREE).filter(func(k): return has(save, SkillTree.perk_id(k))).size()] \
					if tree_open(save) and branch_open(save, branch) else 0
	return 0


## Every keystone that is sold.
static func sold_keys() -> Array:
	var out: Array = []
	for branch: String in KEYS:
		out += KEYS[branch].slice(FREE).map(func(k): return SkillTree.perk_id(k))
	return out


static func has(save: Dictionary, id: String) -> bool:
	return id in save.get("unlocks", [])


## The keystones this save's trees can't roll yet, by name.
static func locked_keys(save: Dictionary) -> Array:
	var out: Array = []
	for branch: String in KEYS:
		for i in range(FREE, KEYS[branch].size()):
			if not has(save, SkillTree.perk_id(KEYS[branch][i])):
				out.append(KEYS[branch][i])
	return out


## Pay for one, and what it brings; false if it isn't on sale, is yours already or costs more than you have.
static func buy(save: Dictionary, id: String) -> bool:
	var cost := price(save, id)
	if cost <= 0 or int(save.get("opal", 0)) < cost:
		return false
	save["opal"] = int(save.get("opal", 0)) - cost
	var got: Array = [id]
	var more: String = GATES.get(id, {}).get("gives", "")
	if more != "" and not has(save, more):
		got.append(more)
	for g: String in got:
		save.get_or_add("unlocks", []).append(g)
		if g.contains(":") or SkillTree.STATUS.has(g):
			save.get_or_add("fresh", []).append(g)
		elif g in sold_keys():
			save.get_or_add("new_keys", []).append(g)
	return true


# ---------------- mastery: what the merchant takes orders for ----------------

## How far a status or a "head:type" is: [so far, how much it takes].
static func mastery(save: Dictionary, id: String) -> Vector2i:
	var want: int = MASTER.head if id.contains(":") else MASTER.status
	return Vector2i(mini(int(save.get("mastery", {}).get(id, 0)), want), want)


static func mastered(save: Dictionary, id: String) -> bool:
	var m := mastery(save, id)
	return m.x >= m.y


## A save's first run is over: it has at least FIRST_LEAST to spend, and must (Game.pool_due). Returns what was added.
static func first_run(save: Dictionary) -> int:
	if not save.get("unlocks", []).is_empty():
		return 0
	var least: int = FIRST_LEAST if Game.tree_rules else Chests.PRICE[0]      # (one roll)
	var more := maxi(least - int(save.get("opal", 0)), 0)
	save["opal"] = int(save.get("opal", 0)) + more
	save["pool_due"] = true
	return more


## A run that ended part of the way through a floor (`share` of its enemies dead) still earns something. Returns how much.
static func pay_part(save: Dictionary, floor_num: int, share: float) -> int:
	if share < PAY_PART:
		return 0
	var n := maxi(int(PAY[clampi(floor_num, 1, PAY.size()) - 1] * PAY_PART), 1)
	save["opal"] = int(save.get("opal", 0)) + n
	return n


## A cleared floor's opal goes into the save (`last`: the last boss's island). Returns how much.
static func pay(save: Dictionary, floor_num: int, last: bool) -> int:
	var n: int = PAY_LAST if last else PAY[clampi(floor_num, 1, PAY.size()) - 1]
	if not last:
		var paid: Array = save.get_or_add("opal_floors", [])
		if not paid.any(func(f): return int(f) == floor_num):      # (JSON gives numbers back as floats)
			paid.append(floor_num)
			n += PAY_FIRST
	save["opal"] = int(save.get("opal", 0)) + n
	return n
