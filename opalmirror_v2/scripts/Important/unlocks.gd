extends RefCounted
## What a save opens between runs, for opal (Drayton, Dec 23 and 29 2026; notes/progression.md). Every floor cleared pays opal, kept
## whatever happens to the run, and the hub's opal pool sells what isn't in the game yet: most of the skill tree's keystones,
## the six statuses (each with its branch of the tree, its gem and its bonuses on items), and cursed items. The tree itself opens
## when a save's first run ends, or with the first floor 2 boss. Enemies stay tuned for a save with a lot unlocked.
## In the save: "opal" (what you have), "unlocks" (ids bought), "opal_floors" (floors whose first clear has paid),
## "tree" (the skill tree is open), "new_keys" (keystones bought since the last run began: the next one is sure to roll them).
## Classes come from boss wins instead: class_open.
## No class_name on purpose: Game and the pool's screen preload it.

const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const PAY := [2, 4, 7, 12, 20, 30]        # clearing floors 1 to 6: later floors give much more (Drayton)
const PAY_LAST := 50                      # the last boss
const PAY_FIRST := 5                      # on top, the first time this save clears each floor
const FREE := 1                           # keystones each branch starts with (Drayton, Dec 29 2026; it was two)
const PRICES := [2, 5, 10, 20, 40]          # the branch's others, in KEYS order. Early unlocks are cheap (Drayton)
const STATUS_PRICES := [4, 8, 14, 22, 32, 45]      # the first status you buy, the second...: any order
const CURSED := "cursed_items"
const CURSED_PRICE := 30
const TEST_SLOT := 1
## A new save has the Guardian only (Drayton, Dec 29 2026). Class -> the one whose first floor 2 boss win opens it.
const CLASS_AFTER := {"grappler": "guardian", "arcanist": "grappler"}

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


## Can its trees grow into this branch? Movement always, a status once bought, a class once opened.
static func branch_open(save: Dictionary, branch: String) -> bool:
	return has(save, branch) if SkillTree.STATUS.has(branch) else class_open(save, branch)


## A save has the skill tree once a run of it has ended, however it went (Drayton, Dec 29 2026).
static func tree_open(save: Dictionary) -> bool:
	return bool(save.get("tree", false)) or int(save.get("runs", 0)) > 0


## What one costs this save now; 0: not for sale.
static func price(save: Dictionary, id: String) -> int:
	if has(save, id):
		return 0
	if SkillTree.STATUS.has(id):
		return STATUS_PRICES[statuses(save).size()]
	for branch: String in KEYS:
		if not branch_open(save, branch) and KEYS[branch].any(func(k): return SkillTree.perk_id(k) == id):
			return 0
	return int(wares().get(id, 0))


## id -> its price: the keystones and cursed items. (The statuses' depends on how many you have: price.)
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
	if id != CURSED and not SkillTree.STATUS.has(id):
		save.get_or_add("new_keys", []).append(id)
	return true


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
