extends RefCounted
## What a save opens between runs, for opal (Drayton, Dec 23 and 29 2026; notes/progression.md). Every floor cleared pays opal, kept
## whatever happens to the run, and the hub's opal pool sells what isn't in the game yet: most of the skill tree's keystones,
## and cursed items. Everything else is there from the first run.
## In the save: "opal" (what you have), "unlocks" (ids bought), "opal_floors" (floors whose first clear has paid),
## "new_keys" (keystones bought since the last run began: the next one is sure to roll them).
## Classes come from boss wins instead: class_open.
## No class_name on purpose: Game and the pool's screen preload it.

const SkillTree := preload("res://scripts/Important/skill_tree.gd")
const PAY := [1, 3, 6, 12, 20, 30]        # clearing floors 1 to 6: later floors give much more (Drayton)
const PAY_LAST := 50                      # the last boss
const PAY_FIRST := 5                      # on top, the first time this save clears each floor
const FREE := 2                           # keystones each branch starts with: two, so that runs still differ
const PRICES := [5, 12, 25, 40]           # the branch's others, in KEYS order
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


## Has `cls` beaten one of `among` (any boss at all when empty)?
static func _beat(save: Dictionary, cls: String, among: Array = []) -> bool:
	var by: Dictionary = save.get("bosses", {}).get(cls, {})
	return by.keys().any(func(b): return int(by[b]) > 0 and (among.is_empty() or b in among))


## id -> its price, everything there is to buy.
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
	var price := int(wares().get(id, 0))
	if price <= 0 or has(save, id) or int(save.get("opal", 0)) < price:
		return false
	save["opal"] = int(save.get("opal", 0)) - price
	save.get_or_add("unlocks", []).append(id)
	if id != CURSED:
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
