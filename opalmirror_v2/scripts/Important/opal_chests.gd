extends RefCounted
## The opal pool's chests (Drayton, Dec 30 2026: "let's do chests by slot but each slot chest costs more when there are fewer options
## left"; notes/progression.md): one for each slot, holding the named parts (PartFX.PARTS) a save can't find yet. Opal buys a roll: one
## part, the rarer the less likely, never one you have. As a chest empties, a roll costs more and the odds of what is left go up.
## In the save: "named" (the part ids rolled so far, in order); a new one also goes in "fresh" (sure to turn up in the next run).
## No class_name on purpose: Unlocks and the pool's screen preload it.

const PartFX := preload("res://scripts/Items/part_fx.gd")

## There from the start, at least two for every slot; a class's Uncommon comes with the class.
const START := ["full_strength", "wind_shear", "undertow", "piercing_dash", "long_stride", "lucky_seven", "ghost_step", "steady_hands", "grit",
	"earthshaker", "stomp", "double_dash", "furnace_heart", "storm_herald", "bastion", "swing_weight", "open_channel"]
## Kind of part -> [the chest's name, the class it is for ("" for all)], in the order they stand.
const SLOTS := {"head": ["Weapon Heads", ""], "boots": ["Boots", ""], "gem": ["Gems", ""], "haft": ["Shafts", ""], "pommel": ["Pommels", ""],
	"armor": ["Armor", ""], "face": ["Shields", "guardian"], "chain": ["Chains", "grappler"], "staff": ["Staffs", "arcanist"]}
const FIRST := 3                              # chests a new save sees; the rest come once it has opened this many
const WEIGHT := [0.0, 4.0, 3.0, 2.0, 1.0]     # how likely a part is, by rarity
const PRICE := [3, 40]                        # a chest's first roll, and its last


## Everything a slot's chest holds on a new save.
static func all_of(slot: String) -> Array:
	return PartFX.PARTS.keys().filter(func(id): return PartFX.PARTS[id][0] == slot and not id in START)


static func open(save: Dictionary, id: String) -> bool:
	return id in START or id in save.get("named", [])


## What is still in it.
static func left(save: Dictionary, slot: String) -> Array:
	return all_of(slot).filter(func(id): return not open(save, id))


static func opened(save: Dictionary) -> int:
	return save.get("named", []).size()


## The chests a save sees; `classes`: the ones it can play.
static func shown(save: Dictionary, classes: Array) -> Array:
	var out: Array = SLOTS.keys().filter(func(s): return SLOTS[s][1] == "" or SLOTS[s][1] in classes)
	return out if opened(save) >= FIRST else out.slice(0, FIRST)


## What a roll costs now: the same first and last price for every slot, however many parts it has. 0: it is empty.
static func price(save: Dictionary, slot: String) -> int:
	var of := all_of(slot).size()
	var n := left(save, slot).size()
	if n == 0:
		return 0
	return roundi(PRICE[0] * pow(float(PRICE[1]) / PRICE[0], float(of - n) / maxf(of - 1, 1.0)))


## The cheapest roll there is, 0 when every chest is empty.
static func cheapest(save: Dictionary, classes: Array) -> int:
	var costs: Array = shown(save, classes).map(func(s): return price(save, s)).filter(func(p): return p > 0)
	return 0 if costs.is_empty() else costs.min()


## The chance of each rarity among `ids`: rarity -> 0..1, rarest first.
static func odds(ids: Array) -> Dictionary:
	var out := {}
	var sum := 0.0
	for r in [4, 3, 2, 1]:
		var w: float = WEIGHT[r] * ids.filter(func(id): return PartFX.PARTS[id][2] == r).size()
		if w > 0.0:
			out[r] = w
			sum += w
	for r: int in out:
		out[r] /= sum
	return out


## One of `ids` by those odds.
static func roll(ids: Array) -> String:
	var at: float = randf() * ids.reduce(func(s, id): return s + WEIGHT[PartFX.PARTS[id][2]], 0.0)
	for id: String in ids:
		at -= WEIGHT[PartFX.PARTS[id][2]]
		if at < 0.0:
			return id
	return ids.back()



## The `n` cards of a reel out of `ids`, `won` on card `at` (Drayton, Dec 30 2026: "there are duplicates sometimes but not all of the
## options are shown (rolled for a gem and no legendary popped up)"). Everything in the chest runs past before the reel stops, wherever
## there is room for it; the cards left over are drawn by the real odds, never one that is on a card close by.
static func strip(ids: Array, won: String, at: int, n: int) -> Array:
	var out: Array = []
	out.resize(n)
	out[at] = won
	var free := range(at)
	free.shuffle()
	var each := ids.filter(func(id): return id != won)
	each.shuffle()
	for i in mini(each.size(), free.size()):
		out[free[i]] = each[i]
	var gap := mini((ids.size() - 1) / 2, 3)
	for i in n:
		if out[i] == null:
			var close := out.slice(maxi(i - gap, 0), i + gap + 1)
			var from := ids.filter(func(id): return not id in close)
			out[i] = roll(ids if from.is_empty() else from)
	return out


## Pays for a roll and keeps what came out: its id, or "" if it can't be had.
static func buy(save: Dictionary, slot: String, classes: Array) -> String:
	var cost := price(save, slot) if slot in shown(save, classes) else 0
	if cost <= 0 or int(save.get("opal", 0)) < cost:
		return ""
	var id := roll(left(save, slot))
	save["opal"] = int(save.get("opal", 0)) - cost
	save.get_or_add("named", []).append(id)
	save.get_or_add("fresh", []).append(id)
	return id
