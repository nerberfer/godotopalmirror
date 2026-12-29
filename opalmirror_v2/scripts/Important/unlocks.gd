extends RefCounted
## What a save opens between runs, for opal (Drayton, Dec 23 and 29 2026; notes/progression.md). Every floor cleared pays opal, kept
## whatever happens to the run, and the hub's opal pool sells what isn't in the game yet, in PAGES: sections of the skill tree and
## their keystones, weapon parts, gear, each class's off-hand parts, and cursed items. The tree opens with your class's skills only,
## when a save's first run ends, or with the first floor 2 boss. Enemies stay tuned for a save with a lot unlocked.
## In the save: "opal" (what you have), "unlocks" (ids bought, in order), "opal_floors" (floors whose first clear has paid),
## "tree" (the skill tree is open), "pool_due" (something must be bought before the next run),
## "new_keys" (keystones bought since the last run began: the next one is sure to roll them).
## Ids: a section of the tree by its name ("dash", "burn"), a keystone by its perk, a part as "kind:type".
## Classes come from boss wins instead: class_open.
## No class_name on purpose: Game and the pool's screen preload it.

const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const PAY := [2, 4, 7, 12, 20, 30]        # clearing floors 1 to 6: later floors give much more (Drayton)
const PAY_LAST := 50                      # the last boss
const FIRST_LEAST := 2                    # a save's first run leaves it with at least this: enough for one unlock (Drayton)
const PAY_FIRST := 5                      # on top, the first time this save clears each floor
const FREE := 1                           # keystones each branch starts with (Drayton, Dec 29 2026; it was two)
const PRICES := [2, 5, 10, 20, 40]          # the branch's others, in KEYS order. Early unlocks are cheap (Drayton)
const SECTION_PRICES := [2, 5, 8, 12, 16, 20, 25, 30, 36, 42, 50]      # the first section of the tree you buy, the second...: any order
const PART_PRICES := [2, 3, 4, 6, 8, 10, 12, 15, 18, 21, 24, 27]       # the first part you buy on a page, the second...
const CURSED := "cursed_items"
const CURSED_PRICE := 30
const TEST_SLOT := 1
## A new save has the Guardian only (Drayton, Dec 29 2026). Class -> the one whose first floor 2 boss win opens it.
const CLASS_AFTER := {"grappler": "guardian", "arcanist": "grappler"}

## The basic part of each slot, which every save drops (Drayton, Dec 29 2026: "the first run should limit drop pools to just the most
## basic option in each inventory slot"), and so do the parts each class you have starts with (ItemDB.CLASSES.kit): with the
## Guardian only that is one of each.
const BASIC := {"head": [], "haft": [], "armor": ["leather"], "boots": ["runner"], "flask": ["tonic"],
	"face": ["oak"], "rim": ["bronze"], "emblem": ["bash"], "hook": ["claw"], "chain": ["rope"], "glove": ["leather"],
	"staff": ["ash"], "scroll": ["spark"]}
## Page of the pool -> the kinds of part it sells. (Gems and two scrolls come with their status.)
const PAGES := {"weapons": ["head", "haft"], "gear": ["armor", "boots", "flask"], "guardian": ["face", "rim", "emblem"],
	"grappler": ["hook", "chain", "glove"], "arcanist": ["staff", "scroll"]}

## Branch (SkillTree cluster) -> its keystones: the first FREE are there from the start, the rest are sold, simple ones cheapest.
const KEYS := {
	"burn": ["Pyre", "Ash Walker", "Searing Crescendo", "White Heat", "Conflagration"],
	"poison": ["Toxic Tempo", "Plague Heart", "Patient Killer", "Rupture", "Bottomless"],
	"chill": ["Permafrost", "Avalanche", "Shatter", "Cold Blooded", "Absolute Zero", "Glacier Heart"],
	"charge": ["Storm Herald", "Capacitor", "Overcharge", "Live Current", "Closed Circuit"],
	"crit": ["Executioner", "Kill Window", "Killer Instinct", "Unmasked", "Marked Prey"],
	"blood": ["Hemorrhage", "Blood Pact", "Sanguine Crescendo", "Blood Frenzy", "Bursting Heart"],
	"dash": ["Double Dash", "Phantom", "Blade Rush", "Razor's Edge", "Blitz"],
	"jump": ["Air Jump", "Earthshaker", "Skyfall", "Sky Dancer", "Never Land"],
	"slide": ["Perpetual Motion", "Opening Act", "Ground Skimmer", "Momentum Edge", "Riptide"],
	"guardian": ["Bastion", "Retribution", "Aegis Strike", "Last Stand", "Unbroken Line", "Iron Colossus"],
	"grappler": ["Meat Hook", "Chain Gang", "Swing Weight", "Chain Reaction", "Wrecking Ball", "Anchor Point"],
	"arcanist": ["Spellblade", "Open Channel", "Twin Cast", "Grand Finale", "Arcane Weave", "Resonant Staff"]}


## Save 1 has everything while the game runs from the Godot editor, for testing (Drayton, Dec 29 2026: "on save file 1 we leave
## everything unlocked for testing purposes, but file 2 and 3 could be preserved for true games"). An exported game has no such save.
static func test_save(slot: int) -> bool:
	return slot == TEST_SLOT and OS.has_feature("editor")


## Can this save play `cls`? One that has already beaten a boss or won stays open (saves from before classes were locked).
static func class_open(save: Dictionary, cls: String) -> bool:
	return not CLASS_AFTER.has(cls) or int(save.get("wins", {}).get(cls, 0)) > 0 or _beat(save, cls) \
			or _beat(save, CLASS_AFTER[cls], LevelTheme.BOSSES.sandstone)


static func class_how(cls: String) -> String:
	return "Beat floor 2's boss as the %s" % ItemDB.CLASSES[CLASS_AFTER[cls]].name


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


## A save has the skill tree once a run of it has ended, however it went (Drayton, Dec 29 2026).
static func tree_open(save: Dictionary) -> bool:
	return bool(save.get("tree", false)) or int(save.get("runs", 0)) > 0


## What one costs this save now; 0: not for sale.
static func price(save: Dictionary, id: String) -> int:
	if has(save, id):
		return 0
	if id in SkillTree.SECTIONS:
		return SECTION_PRICES[sections(save).size()]
	if id.contains(":"):
		var page := page_of(id)
		if page == "" or part_open(save, id.get_slice(":", 0), id.get_slice(":", 1)) or ItemDB.CLASSES.has(page) and not class_open(save, page):
			return 0
		return PART_PRICES[parts(page).filter(func(k): return has(save, k)).size()]
	for branch: String in KEYS:
		if not branch_open(save, branch) and KEYS[branch].any(func(k): return SkillTree.perk_id(k) == id):
			return 0
	return int(wares().get(id, 0))


## id -> its price: the keystones and cursed items. (The rest depends on how many you have: price.)
static func wares() -> Dictionary:
	var out := {}
	for branch: String in KEYS:
		for i in range(FREE, KEYS[branch].size()):
			out[SkillTree.perk_id(KEYS[branch][i])] = PRICES[i - FREE]
	out[CURSED] = CURSED_PRICE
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


## Pay for one; false if it isn't sold, is yours already or costs more than you have.
static func buy(save: Dictionary, id: String) -> bool:
	var cost := price(save, id)
	if cost <= 0 or int(save.get("opal", 0)) < cost:
		return false
	save["opal"] = int(save.get("opal", 0)) - cost
	save.get_or_add("unlocks", []).append(id)
	if wares().has(id) and id != CURSED:
		save.get_or_add("new_keys", []).append(id)
	return true


## A save's first run is over: it has at least FIRST_LEAST to spend, and must (Game.pool_due). Returns what was added.
static func first_run(save: Dictionary) -> int:
	if not save.get("unlocks", []).is_empty():
		return 0
	var more := maxi(FIRST_LEAST - int(save.get("opal", 0)), 0)
	save["opal"] = int(save.get("opal", 0)) + more
	save["pool_due"] = true
	return more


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
