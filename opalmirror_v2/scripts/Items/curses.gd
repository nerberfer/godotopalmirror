extends RefCounted
class_name Curses
## Cursed items (Drayton, Dec 29 2026: "i really like cursed items. we can consider cursed a different rarity"; notes/items.md).
## An Epic item (rarity 3, so every table by rarity still fits) that also has item.curse = {"boon", "price"}: one strong effect from
## its slot's pool, and one drawback of the same size. A Two-Faced gem has "second", the other status. Once worn it stays on until
## the next floor (Game.bound). Numbers that are plain stats are applied here (apply); the rest ask Game.curse(id) where they act.

const NAME := "Cursed"
const COLOR := Color(0.8, 0.13, 0.27)      # darker and pinker than the kill glow's red
const KINDS := ["head", "haft", "gem", "armor", "boots"]     # (what every class wears)
const CHANCE := 0.03                       # of each item of those kinds that didn't roll legendary
const FROM_FLOOR := 2

## big: what it may be paired with (a big boon costs a big price).
const BOONS := {
	"bloodthirst": {"kind": "head", "big": true, "name": "Bloodthirst", "text": "+40% weapon damage"},
	"no_ceiling": {"kind": "head", "big": true, "name": "No Ceiling", "text": "Past x2.5, your multiplier climbs twice as fast, up to x6"},
	"reaper": {"kind": "head", "big": false, "name": "Reaper", "text": "Hits kill enemies below 20% health (not bosses)"},
	"frenzy": {"kind": "haft", "big": true, "name": "Frenzy", "text": "+25% swing speed"},
	"quickening": {"kind": "haft", "big": false, "name": "Quickening", "text": "Dash, jump and slide strikes add 1 more combo"},
	"long_shadow": {"kind": "haft", "big": false, "name": "Long Shadow", "text": "+1 m reach"},
	"overflowing": {"kind": "gem", "big": true, "name": "Overflowing", "text": "This gem's effect is twice as strong"},
	"two_faced": {"kind": "gem", "big": true, "name": "Two-Faced", "text": "Also has a second gem's effect"},
	"lingering": {"kind": "gem", "big": false, "name": "Lingering", "text": "Statuses last twice as long"},
	"timeless": {"kind": "armor", "big": true, "name": "Timeless", "text": "Your combo timer never runs out"},
	"feast": {"kind": "armor", "big": true, "name": "Feast", "text": "Kills heal 3% max health"},
	"blood_pact": {"kind": "armor", "big": false, "name": "Blood Pact", "text": "Dodges and perfect blocks give a blood shield of 10% max health"},
	"weightless": {"kind": "boots", "big": true, "name": "Weightless", "text": "Dashes cost no stamina"},
	"predator": {"kind": "boots", "big": true, "name": "Predator", "text": "Dash, jump and slide strikes deal +50% damage"},
	"windborne": {"kind": "boots", "big": false, "name": "Windborne", "text": "+20% move speed, +1 air jump"},
}
const PRICES := {
	"hollow": {"big": true, "name": "Hollow", "text": "Half max health"},
	"marked": {"big": true, "name": "Marked", "text": "You take 40% more damage"},
	"brittle": {"big": true, "name": "Brittle", "text": "A Glance ends your combo"},
	"winded": {"big": true, "name": "Winded", "text": "Stamina returns half as fast"},
	"impatient": {"big": true, "name": "Impatient", "text": "Combo timer is half as long"},
	"parched": {"big": false, "name": "Parched", "text": "Your flask heals half"},
	"dull": {"big": false, "name": "Dull", "text": "Your hits never crit"},
	"jealous": {"big": false, "name": "Jealous", "text": "Bonuses on your other gear are 25% weaker"},
	"greedy": {"big": false, "name": "Greedy", "text": "Chests offer 1 less item"},
	"blind": {"big": false, "name": "Blind", "text": "No kill glow on enemies"},
}
## Never together: the price would undo the boon, or cost nothing beside it.
const CLASH := {"weightless": ["winded"], "timeless": ["impatient"], "feast": ["hollow"]}


static func of(item) -> Dictionary:
	return item.get("curse", {}) if item is Dictionary else {}

static func has(item, id: String) -> bool:
	var c := of(item)
	return not c.is_empty() and (c.boon == id or c.price == id)


static func boons_for(item: Dictionary) -> Array:
	return BOONS.keys().filter(func(id): return BOONS[id].kind == item.kind and (id != "two_faced" or not _seconds(item).is_empty()))

## The gems a Two-Faced one can also be.
static func _seconds(item: Dictionary) -> Array:
	var have := ItemDB.gem_types(item)
	return ItemDB.GEMS.keys().filter(func(t): return not t in have and ItemDB.type_open("gem", t))

static func prices_for(item: Dictionary, boon: String) -> Array:
	return PRICES.keys().filter(func(id): return PRICES[id].big == BOONS[boon].big and not id in CLASH.get(boon, []) \
			and not (id == "dull" and item.type == "pick"))       # (a War Pick is its crits)


static func can_roll(kind: String, floor_num: int) -> bool:
	return Game.cursed_unlocked and floor_num >= FROM_FLOOR and kind in KINDS

## Curse an Epic item, in place: with these, or rolled ones.
static func put(item: Dictionary, boon: String = "", price: String = "") -> Dictionary:
	if boon == "":
		boon = boons_for(item).pick_random()
	if price == "":
		price = prices_for(item, boon).pick_random()
	item["curse"] = {"boon": boon, "price": price}
	if boon == "two_faced":
		item.curse["second"] = _seconds(item).pick_random()
	return item


static func boon_text(item: Dictionary) -> String:
	var c := of(item)
	if c.has("second"):
		return "Also has a %s's effect" % ItemDB.GEMS[c.second].name
	return BOONS[c.boon].text


## Everything worn, as {id: true}: boons and prices.
static func worn(equipped: Dictionary) -> Dictionary:
	var out := {}
	for slot in equipped:
		var c := of(equipped[slot])
		if not c.is_empty():
			out[c.boon] = true
			out[c.price] = true
	return out


## The plain numbers, on top of gear, boons and the skill tree (ItemDB.compute_stats). Overflowing and Two-Faced are in the
## gem's own (ItemDB.rmult, gem_types), Jealous where the bonuses add up.
static func apply(s: Dictionary) -> void:
	var on: Dictionary = s.curses
	if on.has("bloodthirst"): s.damage *= 1.4
	if on.has("frenzy"): s.attack_speed *= 1.25
	if on.has("long_shadow"): s.reach += 1.0
	if on.has("windborne"): s.move_speed *= 1.2
	if on.has("hollow"): s.max_health *= 0.5
	if on.has("feast"): s.heal_on_kill += s.max_health * 0.03
	if on.has("marked"): s.dmg_taken *= 1.4
	if on.has("winded"): s.stamina_regen *= 0.5          # (and what comes back out of a fight: Player.stamina_rate)
	if on.has("parched"): s.flask_heal *= 0.5
	if on.has("dull"): s.crit = 0.0
