extends RefCounted
class_name ItemDB
## All item data + rolling. Items are plain Dictionaries so they're easy to save:
##   { "kind": "head"|"haft"|"gem"|"armor"|"boots", "type": "maul", "rarity": 0..4,
##     "affixes": [ {"id": "crit", "v": 4.0}, ... ], "ilvl": floor it dropped on,
##     "perks": ["dash", ...] (boots only) }
## A weapon = one head + one haft + (optional) gem. The head decides the swing style.
## Armor reduces damage; boots carry the movement abilities (dash, wall jump...).

const PartFX := preload("res://scripts/Items/part_fx.gd")

const RARITIES := [
	{"name": "Common", "color": Color(0.78, 0.78, 0.76), "mult": 1.0, "affixes": 0, "weight": 60.0, "value": 3},
	{"name": "Uncommon", "color": Color(0.45, 0.9, 0.45), "mult": 1.1, "affixes": 1, "weight": 26.0, "value": 6},
	{"name": "Rare", "color": Color(0.4, 0.65, 1.0), "mult": 1.22, "affixes": 1, "weight": 10.0, "value": 12},
	{"name": "Epic", "color": Color(0.78, 0.45, 1.0), "mult": 1.36, "affixes": 2, "weight": 3.5, "value": 25},
	{"name": "Legendary", "color": Color(1.0, 0.62, 0.18), "mult": 1.55, "affixes": 3, "weight": 0.8, "value": 50},
]

## damage per hit, speed = swing-speed multiplier, reach (m), arc (half-angle deg),
## crit chance, knockback, style = swing animation.
# speed: what the tooltip shows, hits a second next to the Hatchet's. The pace itself is the moveset's tempo and beat
# (weapon_movesets.gd). Damage is set against that pace, so the weapons do about the same over a fight (Drayton, Dec 24 2026).
const HEADS := {
	"hatchet": {"name": "Hatchet", "damage": 25.0, "speed": 1.0, "reach": 2.4, "arc": 55.0, "crit": 0.05, "knock": 6.0, "style": "chop",
		"desc": "Balanced chopper."},
	"maul": {"name": "Mace", "damage": 30.0, "speed": 0.92, "reach": 2.3, "arc": 50.0, "crit": 0.03, "knock": 13.0, "style": "slam",
		"desc": "Heavy, crushing, sends enemies flying."},
	"sickle": {"name": "Sickle", "damage": 20.0, "speed": 1.17, "reach": 2.2, "arc": 85.0, "crit": 0.08, "knock": 3.0, "style": "sweep",
		"desc": "Fast, wide sweeps."},
	"pick": {"name": "War Pick", "damage": 22.0, "speed": 0.98, "reach": 2.3, "arc": 40.0, "crit": 0.22, "knock": 5.0, "style": "chop",
		"desc": "Narrow strikes, high crit chance."},
	"spear": {"name": "Spear", "damage": 22.0, "speed": 1.0, "reach": 3.5, "arc": 22.0, "crit": 0.07, "knock": 7.0, "style": "thrust",
		"desc": "Long reach, narrow thrust."},
}

## Haft bonuses (scaled by rarity).
const HAFTS := {
	"wood": {"name": "Ash Shaft", "damage_pct": 0.05, "speed_pct": 0.0, "reach": 0.0, "crit": 0.0, "desc": "Reliable."},
	"bone": {"name": "Bone Shaft", "damage_pct": 0.0, "speed_pct": 0.12, "reach": 0.0, "crit": 0.0, "desc": "Light and quick."},
	"iron": {"name": "Iron Shaft", "damage_pct": 0.18, "speed_pct": -0.08, "reach": 0.0, "crit": 0.0, "desc": "Heavy hitting."},
	"crystal": {"name": "Crystal Shaft", "damage_pct": 0.0, "speed_pct": 0.0, "reach": 0.0, "crit": 0.08, "desc": "Keen-edged: more crits."},
	"long": {"name": "Long Shaft", "damage_pct": 0.0, "speed_pct": -0.05, "reach": 0.6, "crit": 0.0, "desc": "Extra reach."},
}

## The end of the shaft: a few plain numbers beside its effect (PartFX: what kills and combos do).
const POMMELS := {
	"iron": {"name": "Iron Pommel", "damage_pct": 0.08, "speed_pct": 0.0, "crit": 0.0, "desc": "A heavy counterweight."},
	"horn": {"name": "Horn Pommel", "damage_pct": 0.0, "speed_pct": 0.06, "crit": 0.0, "desc": "Light in the hand."},
	"glass": {"name": "Glass Pommel", "damage_pct": 0.0, "speed_pct": 0.0, "crit": 0.04, "desc": "Keeps your aim true."},
}

## Gem on-hit effects (magnitude scaled by rarity).
const GEMS := {
	"ruby": {"name": "Ruby", "color": Color(1.0, 0.4, 0.35), "effect": "burn", "amount": 0.4, "desc": "Hits burn for %d%%"},
	"sapphire": {"name": "Sapphire", "color": Color(0.45, 0.6, 1.0), "effect": "slow", "amount": 0.4, "desc": "Hits chill, %d%% slower"},
	# Gems are one per theme (Drayton, Dec 16 2026). Emerald: Siphon (blood), a flat damage over time
	# whose ticks feed the blood shield. Amethyst: Exposed (precision), the whole enemy takes more damage.
	"emerald": {"name": "Emerald", "color": Color(0.4, 1.0, 0.55), "effect": "siphon", "amount": 1.0,
		"desc": "Hits siphon %.1f a second"},
	"amethyst": {"name": "Amethyst", "color": Color(0.8, 0.5, 1.0), "effect": "expose", "amount": 1.2,
		"desc": "Flawless hits expose for %.1f s"},
	# Topaz: Charge (EnemyStatus). It used to stagger, which cuts wind-ups like a hold (items never do).
	"topaz": {"name": "Topaz", "color": Color(1.0, 0.85, 0.35), "effect": "charge", "amount": 0.25,
		"desc": "Hits shock, arcing %d%% between shocked enemies"},
	# Malachite: deep banded green, apart from Emerald. Poison stacks (EnemyStatus).
	# Its poison is flat (STATUS_BASE.poison), scaled by the gem's own rarity and item level, not by the
	# weapon (Drayton, Dec 14 2026: tying it to weapon damage made the slow, heavy Mace the poison weapon).
	"malachite": {"name": "Malachite", "color": Color(0.1, 0.62, 0.42), "effect": "poison", "amount": 1.0,
		"desc": "Hits poison, %.1f a second per stack"},
}

## Damage of statuses and spells that don't come from a weapon hit. Drayton, Dec 14 2026: they scale
## with the item that causes them (base x rarity x item level, the affix curve), then damage % affixes
## and run boons; never with weapon damage, which would favour the heaviest head.
const STATUS_BASE := {
	"poison": 1.0,       # damage a second per stack (Malachite)
	"burn": 12.0,        # an off-hand Ruby's burn on a hooked enemy, over 3 s
	"spell": 25.0,       # a staff's spell damage before staff power and scroll (about a Hatchet hit)
	"siphon": 2.0,       # Siphon damage a second (Emerald, siphon infusions); half its ticks feed the blood shield
}
const OFFHAND_EXPOSE := 2.0   # seconds an off-hand Amethyst (perfect block, hook) exposes for
const STAFF_EXPOSE := 1.0     # seconds a staff Amethyst exposes what a spell hits

## An item's own power for STATUS_BASE amounts: rarity x item level.
static func item_power(item: Dictionary) -> float:
	return rmult(item) * affix_scale(int(item.get("ilvl", 1)))


## Body armour. armor -> damage reduction armor/(armor+50); scaled by rarity.
const ARMORS := {
	"leather": {"name": "Leather Jerkin", "armor": 6.0, "hp": 10.0, "move": 0.04, "stam_regen": 0.15, "desc": "Light; keeps you quick."},
	"gambeson": {"name": "Padded Gambeson", "armor": 8.0, "hp": 10.0, "move": 0.02, "stam": 1.0, "weight": 0.4, "desc": "Quilted and roomy; made for running."},
	"chain": {"name": "Chain Hauberk", "armor": 12.0, "hp": 15.0, "move": 0.0, "desc": "Solid all-round protection."},
	"plate": {"name": "Crystal Plate", "armor": 20.0, "hp": 20.0, "move": -0.06, "stam_regen": -0.15, "desc": "Heavy; shrugs off blows, but winds you."},
}

## Everyone always has the full move set: crouch, slide, mantle, dash, air dash
## and wall jump. Gear *enhances* those moves. Boots have a signature enhancement
## and rarer boots roll more (Common/Uncommon 1, Rare/Epic 2, Legendary 3); Rare+
## body armour rolls one or two as well. The same enhancement twice does nothing extra.
const PERKS := {
	"dash": {"name": "Quick dash", "desc": "30% less stamina, 20% further"},
	"endurance": {"name": "Endurance", "desc": "+%d stamina bar%s"},
	"second_wind": {"name": "Second wind", "desc": "+%d%% stamina regen in combat"},
	"air_dash": {"name": "Twin air dash", "desc": "2 air dashes per jump"},
	"wall_jump": {"name": "Wall runner", "desc": "%d wall jumps in a row, each losing less height; slower wall slide"},
	"high_jump": {"name": "Spring step", "desc": "Jump about 25% higher"},
	"long_slide": {"name": "Long slide", "desc": "Longer slides that keep more speed"},
	"double_jump": {"name": "Double jump", "desc": "Jump again in mid-air"},
}
## Rare enhancements: only roll on gear of at least this rarity, and only this often per pick.
const RARE_PERKS := {"double_jump": {"min_rarity": 3, "chance": 0.3},
	"endurance": {"min_rarity": 2, "chance": 0.35}}     # extra bars: rarer than regen (Marathon Treads always have it)
const PERKS_BY_RARITY := [1, 1, 2, 2, 3]
const ARMOR_PERKS_BY_RARITY := [0, 0, 1, 1, 2]
const BOOTS := {
	"runner": {"name": "Runner's Boots", "perk": "dash", "armor": 2.0, "move": 0.04, "desc": "Built for bursts of speed."},
	"climber": {"name": "Climber's Wraps", "perk": "wall_jump", "armor": 3.0, "move": 0.0, "desc": "Grippy, clawed soles."},
	"feather": {"name": "Featherstep Boots", "perk": "high_jump", "armor": 1.0, "move": 0.02, "desc": "Light as air."},
	"wind": {"name": "Windwalkers", "perk": "air_dash", "armor": 1.0, "move": 0.03, "desc": "The wind carries you."},
	"marathon": {"name": "Marathon Treads", "perk": "endurance", "armor": 2.0, "move": 0.02, "weight": 0.4, "desc": "Made for the long haul."},
	"pacer": {"name": "Pacer's Sandals", "perk": "second_wind", "armor": 1.0, "move": 0.03, "desc": "Easy on the lungs."},
}
## Base move set (no enhancements)
const BASE_DASH_COOLDOWN := 1.0
## Stamina (spent by dashes, air jumps and repeat wall jumps): bars, and bars per second.
const BASE_STAMINA := 3.0
const BASE_STAMINA_REGEN := 0.25    # in a fight (Player.REST_REGEN out of one): one bar every 4 s (timed special attacks are the main refill); gear, skills and affixes build on it
const BASE_WALL_JUMPS := 2

## ---- Shields (off-hand, right mouse to block) ----
## A shield is a FACE (the body: how much of a blocked hit gets through, how much
## blocking slows you) + optional RIM (guard meter, refill, blocking arc) + optional
## EMBLEM (the special move) + optional gem (an on-block effect). No face = no shield.
const FACES := {
	"hide": {"name": "Hide Buckler", "pass": 0.4, "move": 0.85, "desc": "Light; you barely slow down while blocking."},
	"oak": {"name": "Oak Board", "pass": 0.28, "move": 0.7, "desc": "Sturdy planks bound in iron."},
	"iron": {"name": "Iron Kite", "pass": 0.15, "move": 0.55, "desc": "Stops nearly everything; heavy to hold up."},
	"crystal": {"name": "Crystal Pane", "pass": 0.22, "move": 0.72, "parry": 0.04, "desc": "Slightly wider perfect-block window."},
}
const RIMS := {
	"bronze": {"name": "Bronze Rim", "guard": 60.0, "regen": 32.0, "arc": 120.0, "desc": "Small guard that refills fast."},
	"iron": {"name": "Iron Rim", "guard": 100.0, "regen": 18.0, "arc": 120.0, "desc": "A deep guard that refills slowly."},
	"spiked": {"name": "Spiked Rim", "guard": 70.0, "regen": 22.0, "arc": 110.0, "thorns": 8.0, "desc": "Melee attackers you block are cut."},
	"wide": {"name": "Broad Rim", "guard": 75.0, "regen": 22.0, "arc": 170.0, "desc": "Covers a much wider arc."},
}
const NO_RIM := {"guard": 40.0, "regen": 14.0, "arc": 100.0}   # every rim (even Rusted) beats this
const EMBLEMS := {
	"bash": {"name": "Ram Emblem", "move": "Heavy Bash", "desc": "Bashes (attack while blocking) reach further, hit harder and stagger longer."},
	"parry": {"name": "Duelist Emblem", "move": "Parry", "desc": "Much wider perfect-block window. Perfect blocks stun, and your next hit on that enemy is a big crit."},
	"reflect": {"name": "Mirror Emblem", "move": "Reflect", "desc": "Blocked projectiles fly back at the shooter, harder on a perfect block."},
	"bulwark": {"name": "Tower Emblem", "move": "Bulwark", "desc": "Blocks cost half the guard, cover a wider arc and slow you less."},
}
const PERFECT_WINDOW := 0.18      # seconds after raising the shield that count as a perfect block
## What each gem does in a shield (amount scales with the gem's rarity).
const SHIELD_GEMS := {
	"ruby": "Blocks burn for half the blocked damage",
	"sapphire": "Blocks chill, 40% slower",
	"emerald": "Blocks siphon",
	"topaz": "Bashes and blocks shock",
	"malachite": "Blocks poison x3",
	"amethyst": "Perfect blocks expose for 2s",
}

## ---- Grapples (Grappler off-hand, right mouse to fire) ----
## HOOK (required: what it does when it catches an enemy; every hook zips you to
## walls) + optional CHAIN (range, reel speed) + GLOVE (cooldown / charges and a
## special) + gem (an on-hook effect).
const HOOKS := {
	"claw": {"name": "Claw Hook", "enemy": "yank", "desc": "Enemies you pull are staggered twice as long."},
	"harpoon": {"name": "Harpoon", "enemy": "strike", "desc": "Flying to an enemy ends in a strike (110% weapon damage, can crit)."},
	"snare": {"name": "Snare Hook", "enemy": "root", "desc": "Hooked enemies are slowed 80% and take +20% damage for 2 s."},
	"grapnel": {"name": "Grapnel", "enemy": "zip", "desc": "Reels 25% faster and refunds your air dash and wall jumps."},
}
const CHAINS := {
	"rope": {"name": "Hemp Rope", "range": 20.0, "reel": 15.0, "desc": "Light and quick."},
	"iron": {"name": "Iron Chain", "range": 24.0, "reel": 16.0, "desc": "A solid all-rounder."},
	"long": {"name": "Long Chain", "range": 34.0, "reel": 14.0, "desc": "Reaches across the biggest rooms."},
	"spring": {"name": "Spring Coil", "range": 21.0, "reel": 17.0, "launch": 1.35, "desc": "You keep much more speed when the reel ends."},
}
const NO_CHAIN := {"range": 14.0, "reel": 11.0}   # every chain (even Rusted) beats this
const REEL_PER_RARITY := 0.08     # reel speed +8% per rarity step of the chain (no chain: the hook's)
const GLOVES := {
	"leather": {"name": "Leather Glove", "cooldown": 1.2, "charges": 1, "desc": "Quick to reload."},
	"twin": {"name": "Twin-Reel Gauntlet", "cooldown": 1.9, "charges": 2, "desc": "2 hooks, each recharging on its own."},
	# ("cling": it was Climber's Grip and hung you on walls until Dec 31 2026. Saves and its picture know it by that.)
	"cling": {"name": "Binder's Grip", "cooldown": 1.4, "charges": 1, "special": "binder", "desc": "Wrapped enemies stay tied 1.5 s longer, and enemies within 4 m are tied up too."},
	"slam": {"name": "Brawler's Fist", "cooldown": 1.4, "charges": 1, "special": "slam", "desc": "Zips end in a shockwave (40% weapon damage, knockback)."},
}
const NO_GLOVE := {"cooldown": 2.4, "charges": 1}   # every glove (even Rusted) beats this
## What each gem does in a grapple.
const HOOK_GEMS := {
	"ruby": "Hooks burn for %d over 3s",
	"sapphire": "Hooks chill, 40% slower",
	"emerald": "Hooks siphon",
	"topaz": "Hooks shock",
	"malachite": "Hooks poison x3",
	"amethyst": "Hooks expose for 2s",
}

## ---- Staffs (Arcanist off-hand: right mouse casts, the last movement picks the scroll) ----
## STAFF (required: charges, recharge, spell power, and how many scroll slots its
## rarity opens) + SCROLLS (one spell each, 1-3 slots) + gem (an on-spell effect).
## Charges recharge one at a time; spells are meant to support the weapon, not
## replace it (sustained spell damage is roughly a quarter of melee).
## Flasks: hold your healing doses. Q raises the flask, click drinks (slowly, and you
## move slowly while you do), Q lowers it again. Rarity heals more (and Epic+ holds one
## more dose). heal: fraction of max health; over: seconds it heals across (0 = at once);
## drink: seconds to drink; slow: move speed while drinking.
const FLASKS := {
	"tonic": {"name": "Healer's Flask", "charges": 3, "heal": 0.40, "over": 0.0, "drink": 0.9, "slow": 0.45,
		"color": Color(0.95, 0.25, 0.3), "desc": "A plain flask: heals at once."},
	"draught": {"name": "Troll Draught", "charges": 2, "heal": 0.45, "over": 15.0, "drink": 0.7, "slow": 0.5,
		"color": Color(0.45, 0.85, 0.35), "desc": "Two big doses that heal slowly over 15 s."},
	"quick": {"name": "Quicksilver Vial", "charges": 3, "heal": 0.28, "over": 0.0, "drink": 0.45, "slow": 0.75,
		"color": Color(0.7, 0.85, 1.0), "desc": "Small doses, downed in a flash; you barely slow."},
	"deep": {"name": "Deep Flagon", "charges": 5, "heal": 0.30, "over": 0.0, "drink": 1.25, "slow": 0.3,
		"color": Color(0.75, 0.3, 0.75), "desc": "Holds five doses, but takes a long swig."},
}

static func flask_heal(item: Dictionary) -> float:
	return float(FLASKS[item.type].heal) * rmult(item)

static func flask_charges(item: Dictionary) -> int:
	return int(FLASKS[item.type].charges) + (1 if int(item.rarity) >= 3 and not item.get("rusted", false) else 0)

static func flask_drink(item: Dictionary) -> float:
	return float(FLASKS[item.type].drink) / sqrt(rmult(item))


const STAFFS := {
	"ash": {"name": "Ashwood Staff", "charges": 3, "recharge": 2.6, "power": 1.0, "boost": "dash", "desc": "Even-handed."},
	"crystal": {"name": "Crystal Staff", "charges": 2, "recharge": 2.4, "power": 1.3, "boost": "jump", "desc": "Few charges, heavy spells."},
	"bone": {"name": "Bone Staff", "charges": 4, "recharge": 3.0, "power": 0.85, "boost": "slide", "desc": "A deep well of weaker spells."},
	"storm": {"name": "Storm Rod", "charges": 3, "recharge": 1.9, "power": 0.8, "boost": "dash", "desc": "Recharges fast."},
}
const STAFF_SOCKET_RARITY := [0.0, 0.0, 0.05, 0.05, 0.10]
const MOVEMENT_SCROLL_SLOTS := {"dash": "scroll1", "jump": "scroll2", "slide": "scroll3"}

static func staff_socket_bonus(staff: Dictionary) -> float:
	return 0.15 + float(STAFF_SOCKET_RARITY[int(staff.rarity)])


## The staff's own spell: what every cast is without a movement behind it, so a bare staff still works.
const ARCANE_BOLT := {"name": "Arcane Bolt", "spell": "Arcane Bolt", "color": Color(0.8, 0.55, 1.0),
	"desc": "The staff's own bolt (70% spell damage)."}


## Name and colour for any castable scroll or the staff's Arcane Bolt.
static func spell_info(kind: String) -> Dictionary:
	return ARCANE_BOLT if kind == "arcane" else SCROLLS[kind]


const SCROLLS := {
	"firebolt": {"name": "Scroll of Firebolt", "spell": "Firebolt", "color": Color(1.0, 0.5, 0.2),
		"desc": "Bursts on impact (100% spell damage, half nearby) and burns."},
	"frost": {"name": "Scroll of Frost Shards", "spell": "Frost Shards", "color": Color(0.55, 0.8, 1.0),
		"desc": "A fan of 3 shards (40% spell damage each) that chill, 40% slower."},
	"spark": {"name": "Scroll of Chain Spark", "spell": "Chain Spark", "color": Color(0.75, 0.7, 1.0),
		"desc": "Strikes your target (70% spell damage), then 3 more nearby."},
	"stone": {"name": "Scroll of Stone Fist", "spell": "Stone Fist", "color": Color(0.8, 0.65, 0.45),
		"desc": "A delayed eruption where you aim (140% spell damage in an area) that staggers."},
	"blink": {"name": "Scroll of Blink", "spell": "Blink", "color": Color(0.5, 1.0, 0.85),
		"desc": "Teleport where you aim, up to 7 m (1.5 m up)."},
	"ward": {"name": "Scroll of Ward", "spell": "Ward", "color": Color(1.0, 0.9, 0.5),
		"desc": "Soaks damage up to 30% of your max health for 5 s."},
}
## What each gem does in a staff.
const STAFF_GEMS := {
	"ruby": "Spells burn",
	"sapphire": "Spells chill, 40% slower",
	"emerald": "Spells siphon",
	"topaz": "Spells shock",
	"malachite": "Spells poison x2",
	"amethyst": "Spells expose for 1s",
}

## ---- Classes ----
## Picked before each run. The class decides the off-hand (and which off-hand parts
## drop), a passive, and the starting kit.
const CLASSES := {
	"guardian": {"name": "Guardian", "offhand": "Shield", "kinds": ["face", "rim", "emblem"],
		"passive": "Stalwart: +25 max health, backward dashes, and attacking while blocking bashes",
		"desc": "Block, parry and bash with a shield.",
		"kit": {"head": "pick", "haft": "wood", "face": "oak", "armor": "leather"}},
	"grappler": {"name": "Grappler", "offhand": "Grapple", "kinds": ["hook", "chain", "glove"],
		"passive": "Light-footed: +30% stamina regen in combat, +6% move speed",
		"desc": "Tap to fly to an enemy or wall. Hold to pull the enemy to you, or to swing under a roof and round a pillar. Rope wound round an enemy wraps it up. The faster you strike, the harder.",
		"kit": {"head": "sickle", "haft": "bone", "hook": "claw", "chain": "rope"}},
	"arcanist": {"name": "Arcanist", "offhand": "Staff", "kinds": ["staff", "scroll"],
		"passive": "Siphon: kills restore a spell charge. Always knows Arcane Bolt",
		"desc": "Cast spells after a dash, jump or slide to add them to your combo. Weapon hits deal 80% damage.",
		"kit": {"head": "spear", "haft": "long", "staff": "ash"}}     # the staff casts Arcane Bolt on its own,
}
const CLASS_BOONS := {
	"guardian": {"max_health": 25.0, "back_dash": 1.0},
	"grappler": {"move": 1.06, "stam_regen": 1.3},
	"arcanist": {"kill_charge": 1.0},
}

## Equipment slots, in display order. kind = item kind it accepts.
## required slots can be swapped but never left empty.
const SLOT_DEFS := {
	"head": {"kind": "head", "label": "head", "required": true},
	"haft": {"kind": "haft", "label": "shaft", "required": true},
	"pommel": {"kind": "pommel", "label": "pommel", "required": false},
	"gem": {"kind": "gem", "label": "gem", "required": false},
	"armor": {"kind": "armor", "label": "armor", "required": false},
	"boots": {"kind": "boots", "label": "boots", "required": false},
	"face": {"kind": "face", "label": "face", "required": false},
	"rim": {"kind": "rim", "label": "rim", "required": false},
	"emblem": {"kind": "emblem", "label": "emblem", "required": false},
	"hook": {"kind": "hook", "label": "hook", "required": false},
	"chain": {"kind": "chain", "label": "chain", "required": false},
	"glove": {"kind": "glove", "label": "glove", "required": false},
	"staff": {"kind": "staff", "label": "staff", "required": false},
	"scroll1": {"kind": "scroll", "label": "Dash", "required": false},
	"scroll2": {"kind": "scroll", "label": "Jump", "required": false},
	"scroll3": {"kind": "scroll", "label": "Slide", "required": false},
	"sgem": {"kind": "gem", "label": "gem", "required": false},
	"flask": {"kind": "flask", "label": "flask", "required": false},
}

static func slot_accepts(slot: String, item) -> bool:
	if not SLOT_DEFS.has(slot):
		return false
	if item == null:
		return true
	return SLOT_DEFS[slot].kind == item.kind


## Random bonus pool: id -> [label format, min, max]
const AFFIXES := {
	"dmg_pct": ["+%d%% damage", 5.0, 15.0],
	"spd_pct": ["+%d%% swing speed", 4.0, 12.0],
	"crit": ["+%d%% crit chance", 2.0, 6.0],
	"crit_mult": ["+%d%% crit damage", 10.0, 30.0],
	"max_hp": ["+%d max health", 8.0, 20.0],
	"move": ["+%d%% move speed", 3.0, 8.0],
	"reach": ["+%.1fm reach", 0.1, 0.4],
	"heal_kill": ["Heal %d on kill", 1.0, 4.0],
	"coin_find": ["+%d%% coin find", 10.0, 30.0],
	"xp_gain": ["+%d%% XP gain", 10.0, 25.0],
	"stam_regen": ["+%d%% stamina regen in combat", 8.0, 18.0],
	"stam_max": ["+%d stamina bar", 1.0, 1.0],      # rare: see AFFIX_RARE; always one whole bar
	# amplifiers (synergy plan step 2): strengthen a status; Rare and up, on their own parts (AFFIX_SLOTS)
	"burn_pct": ["Burn damage +%d%%", 20.0, 40.0],
	"burn_time": ["Burns last +%.1f s", 1.0, 2.0],
	"poison_pct": ["Poison damage +%d%%", 20.0, 40.0],
	"poison_cap": ["Poison max stacks +%d", 3.0, 5.0],
	"chill_pct": ["Chill slows +%d%%", 10.0, 20.0],
	"chill_time": ["Chill lasts +%.1f s", 1.0, 2.0],
	"shock_pct": ["Shock damage +%d%%", 20.0, 40.0],
	"arc_range": ["Shock arcs reach +%.1fm", 1.0, 2.0],
	"heal_pct": ["Healing +%d%%", 15.0, 30.0],
	"expose_time": ["Exposed lasts +%.1f s", 0.5, 1.0],
	"expose_pct": ["Exposed enemies take +%d%%", 10.0, 20.0],
	"siphon_pct": ["Siphon damage +%d%%", 20.0, 40.0],
	"blood_cap": ["Blood shield holds +%d%% of max health", 5.0, 10.0],
}
## Affixes that only roll on these part kinds (the amplifiers compete with defence and movement there).
const AFFIX_SLOTS := {
	"burn_pct": ["armor", "haft"], "burn_time": ["boots", "haft"],
	"poison_pct": ["armor", "haft"], "poison_cap": ["boots", "armor"],
	"chill_pct": ["armor", "boots"], "chill_time": ["haft", "boots"],
	"shock_pct": ["armor", "haft"], "arc_range": ["boots", "haft"],
	"heal_pct": ["armor", "boots"],
	"expose_time": ["boots", "haft"], "expose_pct": ["armor", "haft"],
	"siphon_pct": ["armor", "haft"], "blood_cap": ["armor", "boots"],
}
## Every amplifier id (compute_stats starts each at 0; EnemyStatus.amp reads them).
const AMPS := ["burn_pct", "burn_time", "poison_pct", "poison_cap", "chill_pct", "chill_time", "shock_pct",
	"arc_range", "heal_pct", "expose_time", "expose_pct", "siphon_pct", "blood_cap",
	"shock_time", "poison_time", "siphon_time"]          # (these three only from the skill tree)
const CHILL_MAX := 0.7        # chill slows at most this much, amplifiers included

## Combo affixes (Drayton, Dec 13 2026): each rewards one move or habit, so loot points players at
## the part of the combo system their floor teaches. "tier" = the first floor (item level) it
## rolls on: basics and class affixes from 1, combining moves from 3, mastery from 5. "rarity" =
## the lowest rarity that rolls it; "slots" = the part kinds; "move" = the move it names (its
## how-to shows under it); "flat" = always the same value. Read through Game.stats.combo[id].
const WEAPON_PARTS := ["head", "haft"]      # gems roll only the gem triggers below (Drayton, Dec 14 2026)
const WEAR_PARTS := ["armor", "boots"]
const GEM_PARTS := ["gem"]
# (c_encore, c_circle and c_encore_mend keep the ids of the Encore and Full Circle they came from, for saved runs)
const COMBO_AFFIXES := {
	"c_finisher": {"text": "Killing blows also hit the nearest enemy within 3 m for %d%%", "min": 30.0, "max": 60.0, "tier": 1, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_beat": {"text": "Timed hits +%d%% damage", "min": 6.0, "max": 14.0, "tier": 1, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_dash": {"text": "Dash strikes +%d%% damage", "min": 15.0, "max": 30.0, "tier": 1, "rarity": 1, "slots": WEAPON_PARTS, "move": "dash"},
	"c_jump": {"text": "Jump strikes +%d%% damage", "min": 15.0, "max": 30.0, "tier": 1, "rarity": 1, "slots": WEAPON_PARTS, "move": "jump"},
	"c_slide": {"text": "Slide strikes +%d%% damage", "min": 15.0, "max": 30.0, "tier": 1, "rarity": 1, "slots": WEAPON_PARTS, "move": "slide"},
	"c_flawless": {"text": "Flawless hits +%d combo count", "min": 1.0, "max": 1.0, "tier": 1, "rarity": 2, "slots": WEAPON_PARTS, "move": "", "flat": true},
	"c_counter": {"text": "Counters +%d%% damage", "min": 15.0, "max": 30.0, "tier": 3, "rarity": 2, "slots": WEAPON_PARTS, "move": ""},
	"c_variety": {"text": "Killing blows with a different move than the last: +%d combo count", "min": 1.0, "max": 1.0, "tier": 3, "rarity": 2, "slots": WEAPON_PARTS, "move": "", "flat": true},
	"c_dodge": {"text": "Dodge timing window +%.2f s", "min": 0.03, "max": 0.08, "tier": 3, "rarity": 1, "slots": WEAR_PARTS, "move": ""},
	"c_prime": {"text": "Movement strikes stay ready +%.1f s", "min": 0.1, "max": 0.3, "tier": 3, "rarity": 1, "slots": WEAR_PARTS, "move": ""},
	"c_encore": {"text": "Each combo milestone: +%d%% damage until the combo ends", "min": 5.0, "max": 9.0, "tier": 5, "rarity": 3, "slots": WEAPON_PARTS, "move": "milestone"},
	"c_circle": {"text": "Combo milestones refund %d stamina bar", "min": 1.0, "max": 1.0, "tier": 5, "rarity": 3, "slots": WEAR_PARTS, "move": "milestone", "flat": true},
	"c_momentum": {"text": "Timed movement strikes refund %.2f stamina", "min": 0.25, "max": 0.5, "tier": 5, "rarity": 2, "slots": WEAR_PARTS, "move": ""},
	"c_headstart": {"text": "Combos start with +%d count", "min": 1.0, "max": 1.0, "tier": 5, "rarity": 4, "slots": WEAPON_PARTS, "move": "", "flat": true},
	# class off-hands (only that class's parts roll them), from floor 1 (Drayton)
	"c_shield": {"text": "Block counters +%d%% damage", "min": 15.0, "max": 30.0, "tier": 1, "rarity": 1, "slots": ["face", "rim", "emblem"], "move": ""},
	"c_line": {"text": "Grapple strikes +%d%% damage", "min": 15.0, "max": 30.0, "tier": 1, "rarity": 1, "slots": ["hook", "chain", "glove"], "move": ""},
	"c_carry": {"text": "Strikes carry +%d%% reel speed", "min": 15.0, "max": 30.0, "tier": 1, "rarity": 1, "slots": ["chain"], "move": ""},
	"c_link": {"text": "Time to attack after a spell +%.2f s", "min": 0.1, "max": 0.25, "tier": 1, "rarity": 1, "slots": ["staff"], "move": ""},
	"c_weave": {"text": "Spell damage +%d%% during a weapon combo", "min": 10.0, "max": 20.0, "tier": 1, "rarity": 1, "slots": ["staff"], "move": ""},
	# gem triggers (Drayton, Dec 14 2026): the only affixes gems roll, and they roll only on gems.
	# A gem keeps its own on-hit effect; these fire on combo events. Never poise or holds.
	"c_ignite": {"text": "Killing blows burn enemies within 3 m for %d%%", "min": 30.0, "max": 60.0, "tier": 1, "rarity": 1, "slots": GEM_PARTS, "move": ""},
	"c_shock": {"text": "Flawless hits also shock enemies within 3 m for %d%%", "min": 25.0, "max": 50.0, "tier": 1, "rarity": 1, "slots": GEM_PARTS, "move": ""},
	"c_weak": {"text": "Crits on exposed enemies +%d%% damage", "min": 30.0, "max": 60.0, "tier": 3, "rarity": 1, "slots": GEM_PARTS, "move": ""},
	"c_mend": {"text": "Counters heal %d", "min": 3.0, "max": 6.0, "tier": 3, "rarity": 1, "slots": GEM_PARTS, "move": ""},
	"c_chill": {"text": "Dodge counters chill, %d%% slower", "min": 25.0, "max": 40.0, "tier": 3, "rarity": 1, "slots": GEM_PARTS, "move": ""},
	"c_encore_mend": {"text": "Combo milestones heal %d", "min": 3.0, "max": 6.0, "tier": 5, "rarity": 1, "slots": GEM_PARTS, "move": "milestone"},
	# infusions (synergy plan step 2): status sources on weapon parts, so a second element can run
	# beside the gem's. Burn is % of the hit; poison stacks use STATUS_BASE.poison x the part's power.
	"c_fin_ignite": {"text": "Killing blows leave fire for 3 s that burns for %d%%", "min": 25.0, "max": 45.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_dash_ignite": {"text": "Dash strikes burn for %d%%", "min": 25.0, "max": 45.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "dash"},
	"c_beat_poison": {"text": "Timed hits poison x%d", "min": 1.0, "max": 1.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "", "flat": true},
	"c_slide_poison": {"text": "Slide strikes poison x%d", "min": 3.0, "max": 3.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "slide", "flat": true},
	"c_slide_chill": {"text": "Slide strikes chill, %d%% slower", "min": 25.0, "max": 35.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "slide"},
	"c_counter_chill": {"text": "Counters chill, %d%% slower", "min": 25.0, "max": 35.0, "tier": 3, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_dash_charge": {"text": "Dash strikes shock for %d s", "min": 4.0, "max": 4.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "dash", "flat": true},
	"c_jump_charge": {"text": "Jump strikes shock for %d s", "min": 4.0, "max": 4.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "jump", "flat": true},
	# Exposed and Siphon sources (Drayton, Dec 16 2026: like the other themes, only gems and these apply them)
	"c_fin_expose": {"text": "Killing blows expose the nearest enemy within 6 m for %.1f s", "min": 1.5, "max": 2.5, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_counter_expose": {"text": "Counters expose for %.1f s", "min": 1.5, "max": 2.5, "tier": 3, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_jump_expose": {"text": "Jump strikes expose for %.1f s", "min": 1.0, "max": 2.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "jump"},
	"c_slide_siphon": {"text": "Slide strikes siphon for %d s", "min": 4.0, "max": 4.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": "slide", "flat": true},
	"c_fin_siphon": {"text": "Killing blows fill your blood shield by %d%% of max health", "min": 5.0, "max": 10.0, "tier": 2, "rarity": 1, "slots": WEAPON_PARTS, "move": ""},
	"c_counter_siphon": {"text": "Dodge counters siphon for %d s", "min": 4.0, "max": 4.0, "tier": 3, "rarity": 1, "slots": WEAPON_PARTS, "move": "", "flat": true},
}

## ---- Legendary properties (synergy plan steps 3-4; Drayton, Dec 15 2026: "implement the rest") ----
## A legendary rolls one property for its slot on top of its affixes: it changes how one combo move
## works and pays off its theme. A legendary gem's property comes from its type. Never poise, holds,
## timing windows, finisher/milestone/whiff rules, never on taking a hit, never store-and-spend.
## Read through Game.has_prop(id). Numbers are first guesses for playtest.
const LEGENDARY_PROPS := {
	# Burn
	"furnace_heart": {"name": "Furnace Heart", "kind": "head", "theme": "burn",
		"text": "Killing blows on a burning enemy spread its remaining burn to all within 3 m"},
	"ember_wake": {"name": "Ember Wake", "kind": "haft", "theme": "burn",
		"text": "Dash strikes leave a line of fire for 3 s"},
	"cinder_step": {"name": "Cinder Step", "kind": "boots", "theme": "burn",
		"text": "Dashing or sliding through a burning enemy restarts its burn, 50% stronger"},
	"wildfire": {"name": "Wildfire", "kind": "gem", "type": "ruby", "theme": "burn",
		"text": "Burns add up, to at most 3x the strongest"},
	# Poison
	"thousand_cuts": {"name": "Thousand Cuts", "kind": "head", "theme": "poison",
		"text": "Timed plain attacks add 1 more poison stack; killing blows on a poisoned enemy deal 3 s of poison to all other poisoned enemies"},
	"vipers_fall": {"name": "Viper's Fall", "kind": "haft", "theme": "poison",
		"text": "Jump strikes add poison stacks: half your combo count (at least 1)"},
	"toxic_wake": {"name": "Toxic Wake", "kind": "boots", "theme": "poison",
		"text": "Slides leave a 4 m toxic trail for 3 s: 1 poison stack every 0.5 s"},
	"blight": {"name": "Blight", "kind": "gem", "type": "malachite", "theme": "poison",
		"text": "On death, poison stacks jump to the nearest enemy within 6 m"},
	# Chill
	"shatterpoint": {"name": "Shatterpoint", "kind": "head", "theme": "chill",
		"text": "Killing blows on a chilled enemy throw shards: 50% of the hit and chill within 3 m"},
	"glacial_run": {"name": "Glacial Run", "kind": "haft", "theme": "chill",
		"text": "Slide strikes leave a 3 m strip of chilling ice for 4 s"},
	"cold_snap": {"name": "Cold Snap", "kind": "armor", "theme": "chill",
		"text": "Counters chill enemies within 3 m"},
	"frostglide": {"name": "Frostglide", "kind": "boots", "theme": "chill",
		"text": "On frozen ground, slides keep full speed and dashes are free"},
	# Shock (Charge)
	"conductor": {"name": "Conductor", "kind": "head", "theme": "charge",
		"text": "Arcs can jump to unshocked enemies: +1 jump per 3 combo count"},
	"thunderfall": {"name": "Thunderfall", "kind": "haft", "theme": "charge",
		"text": "Jump strikes arc to all shocked enemies within 5 m for 40% of the hit"},
	"grounding_plate": {"name": "Grounding Plate", "kind": "armor", "theme": "charge",
		"text": "Counters deal 50% of the hit to all shocked enemies within 4 m"},
	"storm": {"name": "Storm", "kind": "gem", "type": "topaz", "theme": "charge",
		"text": "Shock lasts 8 s, and arcs can hit the same enemy twice"},
	# Precision
	"true_verdict": {"name": "True Verdict", "kind": "head", "theme": "crit",
		"text": "Hits always crit exposed enemies"},
	"needlepoint": {"name": "Needlepoint", "kind": "haft", "theme": "crit",
		"text": "Dash strikes on exposed enemies refund 1 stamina"},
	"riposte_mail": {"name": "Riposte Mail", "kind": "armor", "theme": "crit",
		"text": "Counters expose for 1.5 s, with no cooldown"},
	"prism": {"name": "Prism", "kind": "gem", "type": "amethyst", "theme": "crit",
		"text": "Crits deal +15% per status on the target (Exposed and Siphon count)"},
	# Blood
	"blood_ward": {"name": "Blood Ward", "kind": "armor", "theme": "blood",
		"text": "Siphon ticks give double blood shield"},
	"crimson_edge": {"name": "Crimson Edge", "kind": "head", "theme": "blood",
		"text": "Hits deal up to +30% damage, by how full your blood shield is"},
	"vein_runner": {"name": "Vein Runner", "kind": "boots", "theme": "blood",
		"text": "Dash and slide dodges siphon enemies within 3 m"},
	"heartstone": {"name": "Heartstone", "kind": "gem", "type": "emerald", "theme": "blood",
		"text": "On siphoned enemies, your other statuses also feed the blood shield, at half siphon's rate"},
}

## Whether something of this status turns up on this save (Game.open_statuses; "" has none).
static func status_open(th: String) -> bool:
	return th == "" or th in Game.open_statuses()

static func affix_open(id: String) -> bool:
	return not AFFIX_THEMES.has(id) or status_open(AFFIX_THEMES[id][0])

static func type_open(kind: String, type: String) -> bool:
	var of: Dictionary = GEM_THEMES if kind == "gem" else SCROLL_THEMES if kind == "scroll" else {}
	return status_open(of[type][0]) if of.has(type) else Game.part_open(kind, type)


## The properties an item of this kind (and type, for gems) can roll.
static func props_for(item: Dictionary) -> Array:
	var out: Array = []
	for id in LEGENDARY_PROPS:
		var pr: Dictionary = LEGENDARY_PROPS[id]
		if pr.kind == item.kind and status_open(pr.theme) and (not pr.has("type") or pr.type == item.type):
			out.append(id)
	return out

## A legendary gets one property, evenly from its slot's (no theme lean; Drayton).
static func roll_prop(item: Dictionary) -> void:
	item.erase("prop")
	if int(item.get("rarity", 0)) < 4 or item.get("rusted", false):
		return
	var pool := props_for(item)
	if not pool.is_empty():
		item["prop"] = pool.pick_random()

## The tooltip's gold line for a legendary property.
static func prop_bb(id: String) -> String:
	var pr: Dictionary = LEGENDARY_PROPS[id]
	return "[color=#ffb347][b]%s[/b][/color]  [color=%s]%s[/color]" % [pr.name, _hex(theme_color(pr.theme)), pr.text]


## ---- Theme tags (Drayton, Dec 15 2026) ----
## So players read their builds instead of equipping by rarity: every effect names its theme and
## whether it applies that status ("source") or strengthens it ("boost"). Tooltips, inventory pips,
## ground drops and the compare all read these. Plain stats (damage, armour, speed) have no theme.
const THEMES := {
	"burn": {"name": "Burn", "color": Color(1.0, 0.52, 0.25)},
	"poison": {"name": "Poison", "color": Color(0.45, 0.85, 0.3)},
	"chill": {"name": "Chill", "color": Color(0.55, 0.78, 1.0)},
	# Drayton, Dec 17 2026: each theme is shown by its status's name (ids unchanged), so the
	# inventory says one word per element: Shock (was Charge), Exposed (Precision), Siphon (Blood).
	"charge": {"name": "Shock", "color": Color(1.0, 0.9, 0.35)},
	"crit": {"name": "Exposed", "color": Color(0.82, 0.55, 1.0)},
	# Siphon is pink (Drayton, Dec 21 2026): in red, "+ Siphon" looked like something being taken away
	"blood": {"name": "Siphon", "color": Color("ff5fc4")},
}
const THEME_ORDER := ["burn", "poison", "chill", "charge", "crit", "blood"]
const GEM_THEMES := {"ruby": ["burn", "source"], "malachite": ["poison", "source"], "sapphire": ["chill", "source"],
	"topaz": ["charge", "source"], "amethyst": ["crit", "source"], "emerald": ["blood", "source"]}
const SCROLL_THEMES := {"firebolt": ["burn", "source"], "frost": ["chill", "source"]}
## Plain crit, crit damage, heal on kill, healing % and the heal triggers have no theme (Drayton, Dec 16 2026):
## Precision and Blood come only from Exposed and Siphon, like the other statuses.
const AFFIX_THEMES := {
	"c_ignite": ["burn", "source"], "c_shock": ["charge", "source"], "c_chill": ["chill", "source"],
	"c_weak": ["crit", "boost"],
	"c_fin_expose": ["crit", "source"], "c_counter_expose": ["crit", "source"], "c_jump_expose": ["crit", "source"],
	"c_slide_siphon": ["blood", "source"], "c_fin_siphon": ["blood", "boost"], "c_counter_siphon": ["blood", "source"],
	"expose_time": ["crit", "boost"], "expose_pct": ["crit", "boost"], "siphon_pct": ["blood", "boost"], "blood_cap": ["blood", "boost"],
	"c_fin_ignite": ["burn", "source"], "c_dash_ignite": ["burn", "source"], "c_beat_poison": ["poison", "source"],
	"c_slide_poison": ["poison", "source"], "c_slide_chill": ["chill", "source"], "c_counter_chill": ["chill", "source"],
	"c_dash_charge": ["charge", "source"], "c_jump_charge": ["charge", "source"],
	"burn_pct": ["burn", "boost"], "burn_time": ["burn", "boost"], "poison_pct": ["poison", "boost"],
	"poison_cap": ["poison", "boost"], "chill_pct": ["chill", "boost"], "chill_time": ["chill", "boost"],
	"shock_pct": ["charge", "boost"], "arc_range": ["charge", "boost"],
	# another gem's own effect, added at the workbench (never rolls; gem_types)
	"g_ruby": ["burn", "source"], "g_malachite": ["poison", "source"], "g_sapphire": ["chill", "source"],
	"g_topaz": ["charge", "source"], "g_amethyst": ["crit", "source"], "g_emerald": ["blood", "source"]}

## The gem type whose effect a bonus is ("g_topaz" -> "topaz"), "" for any other bonus.
static func gem_of(id: String) -> String:
	return id.substr(2) if id.begins_with("g_") else ""

## The types whose effects a gem has: its own, then any added at the workbench.
static func gem_types(gem: Dictionary) -> Array:
	var out: Array = [gem.type]
	for a in gem.get("affixes", []):
		if gem_of(a.id) != "":
			out.append(gem_of(a.id))
	if Curses.of(gem).has("second"):                     # Two-Faced
		out.append(gem.curse.second)
	return out

## `gem` as if it were of another type, for what that type's effect does at its strength.
static func gem_as(gem: Dictionary, type: String) -> Dictionary:
	var out := {"kind": "gem", "type": type, "rarity": gem.rarity, "ilvl": gem.get("ilvl", 1)}
	if Curses.has(gem, "overflowing"):
		out["curse"] = gem.curse
	return out

## Theme -> its roles on one item ({"source": true, ...}): "source" applies it, "boost" strengthens
## it, "payoff" is a legendary property of that theme.
static func item_roles(item) -> Dictionary:
	var out := {}
	if not (item is Dictionary) or item.is_empty():
		return out
	if item.kind == "gem" and GEM_THEMES.has(item.type):
		_add_role(out, GEM_THEMES[item.type])
	if item.kind == "scroll" and SCROLL_THEMES.has(item.type):
		_add_role(out, SCROLL_THEMES[item.type])
	if Curses.of(item).has("second"):
		_add_role(out, GEM_THEMES[item.curse.second])
	for a in item.get("affixes", []):
		if AFFIX_THEMES.has(a.id):
			_add_role(out, AFFIX_THEMES[a.id])
	var pr: String = item.get("prop", "")
	if pr != "" and LEGENDARY_PROPS.has(pr):
		_add_role(out, [LEGENDARY_PROPS[pr].theme, "payoff"])
	return out

static func _add_role(out: Dictionary, tr: Array) -> void:
	if not out.has(tr[0]):
		out[tr[0]] = {}
	out[tr[0]][tr[1]] = true

## Every role of every theme across a kit (equipped dict).
static func kit_roles(equipped: Dictionary) -> Dictionary:
	var out := {}
	for slot in equipped:
		var r := item_roles(equipped[slot])
		for th in r:
			for role in r[th]:
				_add_role(out, [th, role])
	return out

const ROLE_ORDER := ["payoff", "source", "boost"]
## Theme -> its strongest role (payoff > source > boost), for pips and short tags.
static func top_roles(roles: Dictionary) -> Dictionary:
	var out := {}
	for th in roles:
		for role in ROLE_ORDER:
			if roles[th].has(role):
				out[th] = role
				break
	return out

static func item_themes(item) -> Dictionary:
	return top_roles(item_roles(item))

static func kit_themes(equipped: Dictionary) -> Dictionary:
	return top_roles(kit_roles(equipped))

## "source + payoff"
static func role_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	for role in ROLE_ORDER:
		if r.has(role):
			parts.append(role)
	return " + ".join(parts)

## This run's Fusions (skill tree) whose two statuses a kit applies on its own: their node ids.
static func kit_fusions(roles: Dictionary) -> Array:
	if Game.tree == null or not Game.tree_rules:
		return []
	return Game.tree.fusions.filter(func(id): return Game.tree.nodes[id].pair.all(func(th): return roles.get(th, {}).has("source")))

## Legendary properties that change a combo move (for the inventory's move chips).
const PROP_MOVES := {"ember_wake": ["dash"], "cinder_step": ["dash", "slide"], "vipers_fall": ["jump"],
	"toxic_wake": ["slide"], "glacial_run": ["slide"], "frostglide": ["dash", "slide"],
	"thunderfall": ["jump"], "needlepoint": ["dash"], "vein_runner": ["dash", "slide"]}

## Move ("dash", "jump", "slide", "milestone") -> its themed effects in the kit, as [theme, text]
## pairs in theme order: combo affixes with that move and a theme (text with the rolled value),
## and legendary properties of that move ("Name: what it does").
static func move_effects(equipped: Dictionary) -> Dictionary:
	var found := {}
	for slot in equipped:
		var it = equipped[slot]
		if not (it is Dictionary) or it.is_empty():
			continue
		for a in it.get("affixes", []):
			var ca: Dictionary = COMBO_AFFIXES.get(a.id, {})
			var mv: String = ca.get("move", "")
			if mv != "" and AFFIX_THEMES.has(a.id):
				var v: float = float(a.get("v", ca.max))
				found.get_or_add(mv, []).append([AFFIX_THEMES[a.id][0], String(ca.text) % v])
		var pr: String = it.get("prop", "")
		if PROP_MOVES.has(pr):
			for mv in PROP_MOVES[pr]:
				found.get_or_add(mv, []).append([LEGENDARY_PROPS[pr].theme, "%s: %s" % [LEGENDARY_PROPS[pr].name, LEGENDARY_PROPS[pr].text]])
	for mv in found:
		found[mv].sort_custom(func(x, y): return THEME_ORDER.find(x[0]) < THEME_ORDER.find(y[0]))
	return found

## Move -> the themes of its effects (move_effects), each once, in theme order.
static func move_themes(equipped: Dictionary) -> Dictionary:
	var out := {}
	var fx := move_effects(equipped)
	for mv in fx:
		var th: Array = []
		for e in fx[mv]:
			if not th.has(e[0]):
				th.append(e[0])
		out[mv] = th
	return out

## Every themed effect the character has, from Game.stats (gear plus F1 test effects), as
## [theme, text, tooltip or ""] in theme order: gem on-hit effects, themed combo affixes
## (infusions, triggers), amplifiers and legendary properties (name; the tooltip says what it does).
const _AMP_PCT := ["burn_pct", "poison_pct", "chill_pct", "shock_pct", "heal_pct", "expose_pct", "siphon_pct", "blood_cap"]
static func kit_effects(st: Dictionary) -> Array:
	var out: Array = []
	if float(st.get("burn", 0.0)) > 0.0: out.append(["burn", "Hits burn for %d%%" % (st.burn * 100.0), ""])
	if float(st.get("poison", 0.0)) > 0.0: out.append(["poison", "Hits poison (%.1f a second per stack)" % st.poison, ""])
	if float(st.get("charge", 0.0)) > 0.0: out.append(["charge", "Hits charge, arcs %d%%" % (st.charge * 100.0), ""])
	if float(st.get("slow", 0.0)) > 0.0: out.append(["chill", "Hits chill %d%%" % (st.slow * 100.0), ""])
	if float(st.get("expose", 0.0)) > 0.0: out.append(["crit", "Flawless hits expose for %.1f s" % st.expose, ""])
	if float(st.get("siphon", 0.0)) > 0.0: out.append(["blood", "Hits siphon (%.1f a second)" % st.siphon, ""])
	var combo: Dictionary = st.get("combo", {})
	for id in combo:
		if AFFIX_THEMES.has(id) and COMBO_AFFIXES.has(id) and float(combo[id]) > 0.0:
			out.append([AFFIX_THEMES[id][0], String(COMBO_AFFIXES[id].text) % float(combo[id]), ""])
	for id in AFFIX_THEMES:
		if AFFIXES.has(id) and AFFIX_SLOTS.has(id) and float(st.get(id, 0.0)) > 0.0:
			var v: float = float(st[id]) * (100.0 if id in _AMP_PCT else 1.0)
			out.append([AFFIX_THEMES[id][0], String(AFFIXES[id][0]) % v, ""])
	for id in st.get("props", {}):
		if LEGENDARY_PROPS.has(id):
			var pr: Dictionary = LEGENDARY_PROPS[id]
			out.append([pr.theme, pr.name, pr.text])
	out.sort_custom(func(x, y): return THEME_ORDER.find(x[0]) < THEME_ORDER.find(y[0]))
	return out

## Themes in display order.
static func sorted_themes(themes: Dictionary) -> Array:
	var out: Array = []
	for th in THEME_ORDER:
		if themes.has(th):
			out.append(th)
	return out

static func theme_color(th: String) -> Color:
	return THEMES[th].color

## "Burn source · Precision boost" for a tooltip.
static func theme_tags_bb(item: Dictionary) -> String:
	var t := item_roles(item)
	var parts: Array[String] = []
	for th in sorted_themes(t):
		parts.append("[color=%s][b]%s[/b][/color] [color=#a8a2b4]%s[/color]" % [_hex(theme_color(th)), THEMES[th].name, role_text(t[th])])
	return "  ·  ".join(parts)

## Gained and lost, wherever an item is compared: green and red mean only this, and a status keeps its own
## colour (Drayton, Dec 21 2026). The sign itself is a bold icon.
const GAIN := "#7ee08a"
const LOSS := "#ff7a6e"

## The menus' small symbols: one shape each, drawn as vectors (assets/ui/symbols/*.svg, white ones take a colour). The .tres
## beside each draws it smooth at any size, where the project's own setting is hard pixels.
const SYMBOL := "res://assets/ui/symbols/%s.tres"

## A status's own symbol (flame, drop, snowflake...): filled where something applies it, an outline where it is boosted.
static func status_icon(theme: String, boost := false) -> String:
	return SYMBOL % ("status_" + theme + ("_boost" if boost else ""))

static func sign_icon(gain: bool) -> String:
	return SYMBOL % ("sign_gain" if gain else "sign_loss")

## The bold green + or red - in front of a gained or lost line (or after a number).
static func sign_bb(gain: bool) -> String:
	return "[img=8x8 color=%s]%s[/img] " % [GAIN if gain else LOSS, sign_icon(gain)]

## What swapping in an item changes in the kit's themes, and which of this run's Fusions it feeds (green gained, red lost).
static func theme_compare_lines(before: Dictionary, after: Dictionary) -> Array[String]:
	var good := GAIN
	var bad := LOSS
	var out: Array[String] = []
	var tb := kit_roles(before)
	var ta := kit_roles(after)
	# Drayton, Dec 17 2026: the effect lines themselves ("+ Hits poison, 1.2/s a stack"), not
	# "+ Causes Poison". Matched without their numbers, so a stronger roll of the same effect shows
	# as one line with the old number beside it.
	var lb := _effect_lines(before)
	var la := _effect_lines(after)
	for k in la:
		if not lb.has(k):
			out.append("%s%s[color=%s]%s[/color]" % [sign_bb(true), role_bb(la[k][0], la[k][1]), good, la[k][2]])
		elif lb[k][2] != la[k][2]:
			out.append("%s%s  [color=#a8a2b4]was %s[/color]" % [role_bb(la[k][0], la[k][1]), la[k][2], _first_num(lb[k][2])])
	for k in lb:
		if not la.has(k):
			out.append("%s%s[color=%s]%s[/color]" % [sign_bb(false), role_bb(lb[k][0], lb[k][1]), bad, lb[k][2]])
	var xb := kit_fusions(tb)
	var xa := kit_fusions(ta)
	for id: String in Game.tree.fusions if Game.tree and Game.tree_rules else []:
		var nm: String = Game.tree.nodes[id].name
		if id in xa and not id in xb:
			out.append("%s[color=%s]Both %s Fusion statuses[/color]" % [sign_bb(true), good, nm])
		elif id in xb and not id in xa:
			out.append("%s[color=%s]A %s Fusion status[/color]" % [sign_bb(false), bad, nm])
	return out


## A kit's status effect lines keyed by their text without numbers: key -> [theme, role, text].
static func _effect_lines(kit: Dictionary) -> Dictionary:
	var out := {}
	var re := RegEx.create_from_string("[0-9.]+")
	var ks := kit_status(kit)
	for th in ks:
		for l in ks[th]:
			var key := "%s|%s|%s" % [th, l[0], re.sub(l[1], "#", true)]
			if not out.has(key):
				out[key] = [th, l[0], l[1]]
	return out

static func _first_num(t: String) -> String:
	var m := RegEx.create_from_string("[0-9.]+%?s?").search(t)
	return m.get_string() if m else ""

## ---- Inventory categories (Drayton, Dec 17 2026) ----
## Everything an item can change sorts into one of these (11 px outlined icons), with the same header in item tooltips and
## the inventory's Character tabs: plain numbers, movement upgrades, combo bonuses (rewards for how
## you strike), status effects (each line causes or boosts one), legendary properties,
## and an off-hand part's own ability.
const CATEGORIES := {
	"stats": {"name": "Stats", "color": Color(0.96, 0.9, 0.72)},
	"move": {"name": "Movement", "color": Color(0.62, 0.9, 1.0)},
	"combo": {"name": "Combo bonuses", "color": Color(1.0, 0.9, 0.63)},
	"status": {"name": "Status effects", "color": Color(0.8, 0.77, 0.95)},
	"legend": {"name": "Legendary", "color": Color(1.0, 0.7, 0.28)},
	"curse": {"name": Curses.NAME, "color": Color(0.93, 0.3, 0.42)},      # (Curses.COLOR, lighter: it is read as text)
	"ability": {"name": "Ability", "color": Color(0.56, 0.83, 1.0)},
	"skill": {"name": "Skills", "color": Color(0.62, 0.95, 0.78)},
}

static func cat_icon(cat: String) -> String:
	return SYMBOL % ("legend" if cat == "curse" else cat)

## A category header line: its 7 px icon and name in its colour, then an optional dim note.
static func cat_head_bb(cat: String, title: String = "", note: String = "") -> String:
	var c := _hex(CATEGORIES[cat].color)
	var t := title if title != "" else String(CATEGORIES[cat].name)
	var bb := "[img=11x11 color=%s]%s[/img] [color=%s]%s[/color]" % [c, cat_icon(cat), c, t]
	if note != "":
		bb += "  [color=#8e889a]%s[/color]" % note
	return bb

## Each status as the verb its effect lines use (Drayton, Dec 17 2026: one plain sentence a line,
## trigger first, the status as its verb: "Hits burn for 48%", "Slide strikes poison x3").
const THEME_VERBS := {"burn": "burns", "poison": "poisons", "chill": "chills", "charge": "shocks",
	"crit": "exposes", "blood": "siphons"}

## The marker in front of a status line: the status's symbol, filled where it is applied, an outline where it is boosted (a diamond
## for no status in particular),
## a crown is a legendary. `dim` greys it (a gem's off-hand effect, listed under its weapon effect).
static func role_bb(theme: String, role: String, dim: bool = false) -> String:
	var col := "#6f6a7a" if dim else _hex(theme_color(theme))
	if role == "legend":
		return "[img=11x11 color=#ffb347]%s[/img] " % cat_icon("legend")
	var boost := role == "boosts"
	return "[img=9x9 color=%s]%s[/img] " % [col, status_icon(theme, boost) if THEMES.has(theme) else SYMBOL % ("role_off" if boost else "role_on")]

## A source label: the slot's own caption ("shaft", "boots"); F1 test effects say "test".
static func src_label(slot: String) -> String:
	if slot == "sgem":
		return "%s gem" % offhand_word()
	return String(SLOT_DEFS[slot].label).to_lower() if SLOT_DEFS.has(slot) else "test"

## An affix's text (F1 test effects carry no value: they use the top roll).
static func affix_line(a: Dictionary) -> String:
	if a.has("v") or gem_of(a.id) != "":
		return affix_text(a)
	var top: float = float(COMBO_AFFIXES[a.id].max) if COMBO_AFFIXES.has(a.id) else float(AFFIXES[a.id][2])
	return affix_text({"id": a.id, "v": top})

## A weapon gem's on-hit effect ("Burns for 40% of hit damage").
static func gem_hit_text(item: Dictionary) -> String:
	var g: Dictionary = GEMS[item.type]
	var amt: float = g.amount * rmult(item)
	if g.effect in ["poison", "siphon"]:
		amt = STATUS_BASE[g.effect] * item_power(item)
	if g.effect in ["burn", "slow", "charge"]:
		amt *= 100.0
	return g.desc % amt

## The current class's off-hand in one word, for "in shield" / "shield gem" tags.
static func offhand_word() -> String:
	match Game.player_class:
		"grappler": return "hook"
		"arcanist": return "staff"
	return "shield"

## What a gem does in the current class's off-hand.
static func offhand_gem_text(item: Dictionary) -> String:
	match Game.player_class:
		"grappler": return hook_gem_text(item)
		"arcanist": return staff_gem_text(item)
	return shield_gem_text(item)

## An item's status-effect lines as [theme, role, text, tip]: role "causes" (applies the status),
## "boosts" (strengthens it) or "legend" (a legendary property: text = its name, tip = what it does).
## slot "sgem" reads a gem as the off-hand's. A fifth entry says which hand applies it: "weapon", "offhand", or "" for what
## helps a status whoever applies it (amplifiers, armor, boots, a gem's legendary property).
static func item_status_lines(item: Dictionary, slot: String = "gem") -> Array:
	var out: Array = []
	var gem_hand := "offhand" if slot == "sgem" else "weapon"
	if item.get("kind", "") == "gem" and GEM_THEMES.has(item.type):
		var txt := offhand_gem_text(item) if slot == "sgem" else gem_hit_text(item)
		out.append([GEM_THEMES[item.type][0], "causes", txt, "", gem_hand])
		if slot == "sgem" and not Game.tree_rules:             # (the second gem is on your weapon's hits too)
			for t: String in gem_types(item):
				out.append([GEM_THEMES[t][0], "causes", gem_hit_text(gem_as(item, t)), "", "weapon"])
		if Curses.of(item).has("second"):
			var two := gem_as(item, item.curse.second)
			out.append([GEM_THEMES[two.type][0], "causes", offhand_gem_text(two) if slot == "sgem" else gem_hit_text(two), "", gem_hand])
	if item.get("kind", "") == "scroll" and SCROLL_THEMES.has(item.type):
		out.append([SCROLL_THEMES[item.type][0], "causes", "%s %s" % [SCROLLS[item.type].spell, THEME_VERBS[SCROLL_THEMES[item.type][0]]], "", "offhand"])
	for a in item.get("affixes", []):
		if AFFIX_THEMES.has(a.id):
			var added := gem_of(a.id)
			var line := affix_line(a)
			if added != "":
				line = offhand_gem_text(gem_as(item, added)) if slot == "sgem" else gem_hit_text(gem_as(item, added))
			out.append([AFFIX_THEMES[a.id][0], "causes" if AFFIX_THEMES[a.id][1] == "source" else "boosts", line, "",
					"" if AFFIX_THEMES[a.id][1] != "source" else (gem_hand if added != "" else "weapon")])        # (triggers are on your strikes)
	var pr: String = item.get("prop", "")
	if LEGENDARY_PROPS.has(pr):
		out.append([LEGENDARY_PROPS[pr].theme, "legend", LEGENDARY_PROPS[pr].name, LEGENDARY_PROPS[pr].text,
				"weapon" if LEGENDARY_PROPS[pr].kind in ["head", "haft"] else ""])
	return out

## The kit's status effects: theme -> [[role, text, source label, tip], ...], causes first, then
## boosts, then legendaries. Themes in THEME_ORDER.
static func kit_status(kit: Dictionary) -> Dictionary:
	var by := {}
	for slot in kit:
		var it = kit[slot]
		if not (it is Dictionary) or it.is_empty():
			continue
		for l in item_status_lines(it, slot):
			by.get_or_add(l[0], []).append([l[1], l[2], src_label(slot), l[3]])
	var out := {}
	var rank := {"causes": 0, "boosts": 1, "legend": 2}
	for th in THEME_ORDER:
		if by.has(th):
			by[th].sort_custom(func(x, y): return rank[x[0]] < rank[y[0]])
			out[th] = by[th]
	return out

## The number beside each status in the inventory, split by the hand that applies it: {"weapon": {theme: n}, "offhand": {..}}.
## What helps a status whoever applies it counts for each hand that does, and for the weapon when neither does.
static func kit_hands(kit: Dictionary) -> Dictionary:
	var n := {"weapon": {}, "offhand": {}, "": {}}
	for slot in kit:
		var it = kit[slot]
		if it is Dictionary and not it.is_empty():
			for l in item_status_lines(it, slot):
				n[l[4]][l[0]] = int(n[l[4]].get(l[0], 0)) + 1
	var out := {"weapon": {}, "offhand": {}}
	for th in THEME_ORDER:
		var both: int = n[""].get(th, 0)
		var off: int = n.offhand.get(th, 0)
		var weapon: int = n.weapon.get(th, 0)
		if off > 0:
			out.offhand[th] = off + both
		if weapon > 0 or (off == 0 and both > 0):
			out.weapon[th] = weapon + both
	return out

## Legendary properties that put their status on an enemy that doesn't have it yet; the rest need it there first.
const APPLYING_PROPS := ["ember_wake", "vipers_fall", "toxic_wake", "glacial_run", "cold_snap", "riposte_mail", "vein_runner"]

## The statuses a kit can put on an enemy by itself, by the hand that does: {"weapon": {theme: true}, "offhand": {..}}.
## What only strengthens a status is left out. Boots and armor count as the weapon.
static func kit_applies(kit: Dictionary) -> Dictionary:
	var out := {"weapon": {}, "offhand": {}}
	for slot in kit:
		var it = kit[slot]
		if it is Dictionary and not it.is_empty():
			for l in item_status_lines(it, slot):
				if l[1] == "causes" or (l[1] == "legend" and it.prop in APPLYING_PROPS):
					out["offhand" if l[4] == "offhand" else "weapon"][l[0]] = true
	return out

## The kit's combo bonuses without a theme (rewards for how you strike) as [text, source, move].
static func kit_combo(kit: Dictionary) -> Array:
	var out: Array = []
	for slot in kit:
		var it = kit[slot]
		if not (it is Dictionary) or it.is_empty():
			continue
		for a in it.get("affixes", []):
			if COMBO_AFFIXES.has(a.id) and not AFFIX_THEMES.has(a.id):
				out.append([affix_line(a), src_label(slot), String(COMBO_AFFIXES[a.id].move)])
	return out

## Movement upgrades worn, as [name, what it does, source], each once (a second copy adds nothing).
static func kit_moves(kit: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for slot in ["boots", "armor"]:
		var it = kit.get(slot)
		if not (it is Dictionary) or it.is_empty():
			continue
		var plist: Array = it.get("perks", [])
		if slot == "boots" and plist.is_empty() and BOOTS.has(it.type):
			plist = [BOOTS[it.type].perk]
		for p in plist:
			var rar := int(it.get("rarity", 0))
			if PERKS.has(p) and rar > int(seen.get(p, -1)):          # on both, the rarer one counts
				seen[p] = rar
				out = out.filter(func(o): return o[0] != PERKS[p].name)
				out.append([PERKS[p].name, perk_desc(p, rar), src_label(slot)])
	return out


## Share of affix rolls that are combo affixes, by item level (floor): early loot stays simple.
static func combo_share(ilvl: int) -> float:
	return 0.3 if ilvl <= 2 else (0.45 if ilvl <= 4 else 0.6)

## The combo affixes this item can roll.
static func combo_pool(item: Dictionary) -> Array:
	var out: Array = []
	for id in COMBO_AFFIXES:
		var c: Dictionary = COMBO_AFFIXES[id]
		if int(item.ilvl) >= int(c.tier) and int(item.rarity) >= int(c.rarity) and String(item.kind) in c.slots and affix_open(id):
			out.append(id)
	return out

static func affix_scale(ilvl: int) -> float:
	if not Game.tree_rules:                              # (a part is as good on any floor: you grow at the mirror)
		return 1.0
	return 1.0 + 0.08 * (ilvl - 1)


# ---------------------------------------------------------------- rolling

## Higher luck shifts odds toward rarer items.
## Rarity odds by floor (Common, Uncommon, Rare, Epic, Legendary). Higher tiers
## simply don't exist early: no Epic before floor 2, no Legendary before floor 5,
## so gear power climbs with enemy scaling instead of outrunning it.
const RARITY_BY_FLOOR := [      # common, uncommon, rare, epic, legendary
	[72.0, 24.0, 4.0, 0.0, 0.0],    # floor 1
	[62.0, 30.0, 7.0, 1.0, 0.0],    # 2
	[54.0, 33.0, 11.0, 2.0, 0.0],   # 3
	[46.0, 35.0, 15.0, 4.0, 0.0],   # 4
	[40.0, 35.0, 18.0, 6.0, 1.0],   # 5
	[34.0, 35.0, 21.0, 8.0, 2.0],   # 6
	[29.0, 34.0, 24.0, 10.0, 3.0],  # 7
	[25.0, 33.0, 26.0, 12.0, 4.0],  # 8
	[22.0, 31.0, 28.0, 14.0, 5.0],  # 9
	[19.0, 30.0, 29.0, 16.0, 6.0],  # 10
	[17.0, 29.0, 30.0, 17.0, 7.0],  # 11
	[15.0, 28.0, 30.0, 19.0, 8.0],  # 12
]

## luck nudges odds toward the better tiers the floor allows (it can't unlock new ones).
## Typical luck: normal enemy 0, breakable 0.3, chest/elite/merchant 0.6.
static func roll_rarity(floor_num: int, luck: float = 0.0) -> int:
	var base: Array = RARITY_BY_FLOOR[clampi(floor_num, 1, RARITY_BY_FLOOR.size()) - 1] if Game.tree_rules else PartFX.odds(floor_num)
	var total := 0.0
	var weights: Array[float] = []
	for i in RARITIES.size():
		var w: float = base[i] * (1.0 + luck * 0.35 * i)
		weights.append(w)
		total += w
	var r := randf() * total
	for i in weights.size():
		r -= weights[i]
		if r <= 0.0:
			return i
	return 0

## What drops: weapon parts most often, then armour and boots.
## Drop weights. Off-hand kinds only drop for the class that uses them (see drop_kinds()).
const DROP_KINDS := {"head": 0.2, "haft": 0.16, "pommel": 0.14, "gem": 0.14, "armor": 0.15, "boots": 0.15,
	"face": 0.07, "rim": 0.07, "emblem": 0.06, "hook": 0.07, "chain": 0.07, "glove": 0.06,
	"staff": 0.08, "scroll": 0.12, "flask": 0.06}

## The off-hand part kinds of the current class.
static func class_kinds() -> Array:
	var c: Dictionary = CLASSES.get(Game.player_class, CLASSES.guardian)
	return c.kinds

## DROP_KINDS minus other classes' off-hand parts (weights renormalised).
static func drop_kinds() -> Dictionary:
	var mine := class_kinds()
	var out := {}
	var total := 0.0
	for k in DROP_KINDS:
		var offhand := false
		for c in CLASSES:
			if CLASSES[c].kinds.has(k):
				offhand = true
		if k == "pommel" and Game.tree_rules or offhand and not mine.has(k) or k == "gem" and Game.open_statuses().is_empty():      # (every gem is a status)
			continue
		out[k] = DROP_KINDS[k]
		total += DROP_KINDS[k]
	for k in out:
		out[k] /= total
	return out

static func table_for(kind: String) -> Dictionary:
	match kind:
		"head": return HEADS
		"haft": return HAFTS
		"pommel": return POMMELS
		"gem": return GEMS
		"armor": return ARMORS
		"boots": return BOOTS
		"face": return FACES
		"rim": return RIMS
		"emblem": return EMBLEMS
		"hook": return HOOKS
		"chain": return CHAINS
		"glove": return GLOVES
		"staff": return STAFFS
		"scroll": return SCROLLS
		"flask": return FLASKS
	return {}

static func roll_part(floor_num: int, luck: float = 0.0, kind: String = "") -> Dictionary:
	if kind == "":
		var r := randf()
		var kinds := drop_kinds()
		for k in kinds:
			r -= kinds[k]
			if r <= 0.0:
				kind = k
				break
		if kind == "":
			kind = "head"
	if not Game.tree_rules:
		if Curses.can_roll(kind, floor_num) and randf() < Curses.CHANCE:
			var c := PartFX.pick_cursed(kind, floor_num)
			if not c.is_empty():
				return c
		return PartFX.pick([kind], roll_rarity(floor_num, luck), floor_num)
	# types roll evenly unless they carry a "weight" (default 1; extra-stamina-bar gear is rarer)
	var table: Dictionary = table_for(kind)
	var types: Array = table.keys().filter(func(t): return type_open(kind, t))
	var total := 0.0
	for t in types:
		total += float(table[t].get("weight", 1.0))
	var pick := randf() * total
	var type: String = types[0]
	for t in types:
		pick -= float(table[t].get("weight", 1.0))
		if pick <= 0.0:
			type = t
			break
	var rarity := roll_rarity(floor_num, luck)
	if rarity < 4 and Curses.can_roll(kind, floor_num) and randf() < Curses.CHANCE:
		return Curses.put(make_item(kind, type, 3, floor_num))
	return make_item(kind, type, rarity, floor_num)

## A sure legendary: any part that has a legendary property, by the usual drop weights. (They all belong to a status: Epic on a
## save without any.)
static func roll_legendary(floor_num: int) -> Dictionary:
	if not Game.tree_rules:
		return PartFX.pick(drop_kinds().keys(), 4, floor_num, 4)
	var it := roll_part(floor_num)
	if Game.open_statuses().is_empty():
		return make_item(it.kind, it.type, 3, floor_num)
	while props_for(it).is_empty():
		it = roll_part(floor_num)
	return make_item(it.kind, it.type, 4, floor_num)


## A fresh item with its random bonuses (and boot perks) rolled.
static func make_item(kind: String, type: String, rarity: int, ilvl: int) -> Dictionary:
	if not Game.tree_rules:
		return PartFX.plain(kind, type, ilvl)
	var item := {"kind": kind, "type": type, "rarity": rarity, "affixes": [], "ilvl": ilvl}
	# only parts with a legendary property can be legendary; the rest top out at epic (Drayton)
	if rarity >= 4 and props_for(item).is_empty():
		rarity = 3
		item.rarity = 3
	reroll_affixes(item)
	if kind == "boots" or (kind == "armor" and ARMOR_PERKS_BY_RARITY[rarity] > 0):
		var perks: Array = [BOOTS[type].perk] if kind == "boots" else []
		var want: int = PERKS_BY_RARITY[rarity] if kind == "boots" else ARMOR_PERKS_BY_RARITY[rarity]
		var others: Array = PERKS.keys()
		others.shuffle()
		for p in others:
			if perks.size() >= want:
				break
			if RARE_PERKS.has(p) and (rarity < RARE_PERKS[p].min_rarity or randf() >= RARE_PERKS[p].chance):
				continue
			if not perks.has(p):
				perks.append(p)
		item["perks"] = perks
	return item

## Affixes that only roll on gear of at least this rarity, and then only this often.
const AFFIX_RARE := {"stam_max": {"min_rarity": 2, "chance": 0.25},
	"burn_pct": {"min_rarity": 2, "chance": 1.0}, "burn_time": {"min_rarity": 2, "chance": 1.0},
	"poison_pct": {"min_rarity": 2, "chance": 1.0}, "poison_cap": {"min_rarity": 2, "chance": 1.0},
	"chill_pct": {"min_rarity": 2, "chance": 1.0}, "chill_time": {"min_rarity": 2, "chance": 1.0},
	"shock_pct": {"min_rarity": 2, "chance": 1.0}, "arc_range": {"min_rarity": 2, "chance": 1.0},
	"heal_pct": {"min_rarity": 2, "chance": 1.0},
	"expose_time": {"min_rarity": 2, "chance": 1.0}, "expose_pct": {"min_rarity": 2, "chance": 1.0},
	"siphon_pct": {"min_rarity": 2, "chance": 1.0}, "blood_cap": {"min_rarity": 2, "chance": 1.0}}
## Affixes with a fixed value (no item-level scaling).
const AFFIX_FLAT := ["stam_max"]

static func reroll_affixes(item: Dictionary) -> void:
	var ids: Array = AFFIXES.keys().filter(affix_open)
	ids.shuffle()
	var combo := combo_pool(item)
	combo.shuffle()
	var out: Array = []
	for i in int(RARITIES[item.rarity].affixes):
		var a := _roll_affix(item, combo, ids)
		if not a.is_empty():
			out.append(a)
	item.affixes = out
	roll_prop(item)

## One bonus from these shuffled ids, which lose it so that it can't come twice; {} if none is left that fits the item.
static func _roll_affix(item: Dictionary, combo: Array, ids: Array) -> Dictionary:
	var gem := String(item.kind) in GEM_PARTS                     # gems: triggers only, no stat affixes
	if not combo.is_empty() and (gem or randf() < combo_share(int(item.ilvl))):
		var cid: String = combo.pop_back()
		var c: Dictionary = COMBO_AFFIXES[cid]
		return {"id": cid, "v": float(c.min) if c.get("flat", false) else randf_range(float(c.min), float(c.max)) * affix_scale(int(item.ilvl))}
	while not gem and not ids.is_empty():
		var id: String = ids.pop_back()
		if AFFIX_RARE.has(id) and (int(item.rarity) < AFFIX_RARE[id].min_rarity or randf() >= AFFIX_RARE[id].chance):
			continue
		if AFFIX_SLOTS.has(id) and not String(item.kind) in AFFIX_SLOTS[id]:
			continue
		var a: Array = AFFIXES[id]
		var v: float = a[1] if id in AFFIX_FLAT else randf_range(a[1], a[2]) * affix_scale(int(item.ilvl))
		return {"id": id, "v": roundf(v) if id == "poison_cap" else v}
	return {}


# ---- the merchant's focused reforge (Drayton, Dec 23 2026): one bonus is rerolled, the rest stay ----

const REFORGE_PICKS := 3
const PROP_LINE := -1           # a legendary's property, among an item's lines (the others are places in its affixes)

## The lines of an item that can come out as something else.
static func reforge_lines(item) -> Array:
	var out: Array = []
	if item == null:
		return out
	if item.has("prop") and props_for(item).size() > 1:
		out.append(PROP_LINE)
	if item.kind == "gem":                                       # early gems have very few triggers to roll
		var have: Array = item.affixes.map(func(a): return a.id)
		if combo_pool(item).all(func(id): return id in have):
			return out
	out.append_array(range(item.affixes.size()))
	return out

## What to choose from instead of `line`: up to REFORGE_PICKS different ones, none of them on the item already. Affixes, or
## property ids for PROP_LINE. Rolled with the odds of a fresh item.
static func reforge_options(item: Dictionary, line: int) -> Array:
	if line == PROP_LINE:
		var props := props_for(item).filter(func(id): return id != item.prop)
		props.shuffle()
		return props.slice(0, REFORGE_PICKS)
	var have: Array = item.affixes.map(func(a): return a.id)
	var combo := combo_pool(item).filter(func(id): return not id in have)
	var ids := AFFIXES.keys().filter(func(id): return not id in have and affix_open(id))
	combo.shuffle()
	ids.shuffle()
	var out: Array = []
	for i in REFORGE_PICKS:
		var a := _roll_affix(item, combo, ids)
		if not a.is_empty():
			out.append(a)
	return out

static func reforge_apply(item: Dictionary, line: int, pick) -> void:
	if line == PROP_LINE:
		item.prop = pick
	else:
		item.affixes[line] = pick

## A line (or what could replace it) as plain text (a property's name: what it does is in the tooltip), and the colour of its status or legendary gold.
static func reforge_text(pick) -> String:
	return LEGENDARY_PROPS[pick].name if pick is String else affix_text(pick)

static func reforge_color(pick) -> Color:
	if pick is String:
		return RARITIES[4].color
	return theme_color(AFFIX_THEMES[pick.id][0]) if AFFIX_THEMES.has(pick.id) else Color8(237, 230, 214)

# ---- the workbench (Drayton, Dec 23 2026): a status from an old item goes on a better one of its kind, gems too ----

const GEM_LINE := -2            # a gem's own effect
const ADD_LINE := -3            # nothing to replace: the status is simply added (a gem without bonuses)

## What an item could hand on: places in its affixes that cause or boost a status, and a gem's own effect.
static func transfer_moves(item) -> Array:
	if item == null or item.get("rusted", false):
		return []
	var out: Array = [GEM_LINE] if item.kind == "gem" and GEM_THEMES.has(item.type) else []
	out.append_array(range(item.affixes.size()).filter(func(l): return AFFIX_THEMES.has(item.affixes[l].id)))
	return out

## The affix `old` hands on, as strong as if it had rolled on `target` (as good a roll, at the target's level). A gem's effect
## is as strong as the target's own.
static func transfer_affix(old: Dictionary, move: int, target: Dictionary) -> Dictionary:
	var type: String = old.type if move == GEM_LINE else gem_of(old.affixes[move].id)
	if type != "":
		return {"id": "g_" + type, "v": 1.0, "rarity": target.rarity, "ilvl": target.ilvl}
	var a: Dictionary = old.affixes[move]
	if a.id in AFFIX_FLAT or COMBO_AFFIXES.get(a.id, {}).get("flat", false):
		return a.duplicate()
	var v: float = a.v / affix_scale(int(old.ilvl)) * affix_scale(int(target.ilvl))
	return {"id": a.id, "v": roundf(v) if a.id == "poison_cap" else v}

## The lines of `target` the status can take the place of; none if it can't go there. A bonus the target already has can only
## take its own place, and only if it is stronger. A gem has at most one added effect: a second takes the first one's place.
static func transfer_lines(old: Dictionary, move: int, target) -> Array:
	# (any item may give to any other of its kind, whichever is stronger: Drayton, Dec 24 2026, "at the player's discretion")
	if target == null or is_same(old, target) or target.kind != old.kind or target.get("rusted", false):
		return []
	var a := transfer_affix(old, move, target)
	if target.kind == "gem" and (target.type == gem_of(a.id) or a.id == "g_" + String(Curses.of(target).get("second", ""))):
		return []
	if int(target.rarity) < int(AFFIX_RARE.get(a.id, {}).get("min_rarity", 0)):
		return []
	for l in target.affixes.size():
		if target.affixes[l].id == a.id:
			return [l] if a.v > target.affixes[l].v else []
	if gem_of(a.id) != "":
		for l in target.affixes.size():
			if gem_of(target.affixes[l].id) != "":
				return [l]
	if target.kind == "gem" and target.affixes.is_empty():
		return [ADD_LINE]
	return range(target.affixes.size())

static func transfer_apply(old: Dictionary, move: int, target: Dictionary, line: int) -> void:
	if line == ADD_LINE:
		target.affixes.append(transfer_affix(old, move, target))
	else:
		target.affixes[line] = transfer_affix(old, move, target)

static func starter_weapon() -> Dictionary:
	return {
		"head": {"kind": "head", "type": "hatchet", "rarity": 0, "affixes": [], "ilvl": 1, "rusted": true},
		"haft": {"kind": "haft", "type": "wood", "rarity": 0, "affixes": [], "ilvl": 1, "rusted": true},
		"gem": null,
		"flask": {"kind": "flask", "type": "tonic", "rarity": 0, "affixes": [], "ilvl": 1, "rusted": true},
	}

## A class's starting equipment: all Rusted (weaker than Common, crumbles when replaced).
static func starting_kit(cls: String) -> Dictionary:
	var eq := starter_weapon()
	var kit: Dictionary = CLASSES.get(cls, CLASSES.guardian).kit
	for slot in kit:
		eq[slot] = {"kind": SLOT_DEFS[slot].kind, "type": kit[slot], "rarity": 0, "affixes": [], "ilvl": 1, "rusted": true}
	return eq


# ---------------------------------------------------------------- text / visuals

## Rusted: a rarity below Common that only the starting kit has (flagged with "rusted": true,
## rarity stays 0 so the per-rarity tables still work). It crumbles when replaced.
const RUSTED := {"name": "Rusted", "color": Color(0.4, 0.39, 0.4), "mult": 0.85}
const RUST_TINT := Color(0.7, 0.62, 0.58)    # sprites and icons of Rusted parts


## Stat multiplier for an item's rarity (Rusted is weaker than Common).
static func rmult(item: Dictionary) -> float:
	if item.get("rusted", false):
		return RUSTED.mult
	return (RARITIES[item.rarity].mult if Game.tree_rules else 1.0) * (2.0 if item.kind == "gem" and Curses.has(item, "overflowing") else 1.0)


static func rarity_color(item: Dictionary) -> Color:
	if item.get("rusted", false):
		return RUSTED.color
	if item.has("curse"):
		return Curses.COLOR
	return RARITIES[item.rarity].color

static func base_name(item: Dictionary) -> String:
	return table_for(item.kind)[item.type].name

static func item_name(item: Dictionary) -> String:
	if not Game.tree_rules and not item.get("rusted", false):
		return PartFX.row(item.part)[0] if item.has("part") else Curses.BOONS[item.curse.boon].name if item.has("curse") else base_name(item)
	return "%s %s" % [RUSTED.name if item.get("rusted", false) else Curses.NAME if item.has("curse") else RARITIES[item.rarity].name, base_name(item)]

static func icon_path(item: Dictionary) -> String:
	if item.has("part") and ResourceLoader.exists(PICTURE % ("part_" + item.part)):
		return PICTURE % ("part_" + item.part)
	return PICTURE % ("%s_%s%s" % [item.kind, item.type, "_" + look_of(item) if item.kind in LOOKED else ""])

## How a weapon or off-hand part is made, by its rarity (Drayton, Dec 29 2026, "all three, by rarity"): rough iron and wood,
## forged steel, or a relic in black iron and brass. Each has models of its own (tools/weapon_models/gear) and a picture.
const LOOKS := ["rough", "steel", "steel", "relic", "relic"]
const LOOKED := ["head", "haft", "face", "rim", "emblem", "staff", "hook"]

static func look_of(item: Dictionary) -> String:
	return LOOKS[clampi(int(item.get("rarity", 0)), 0, LOOKS.size() - 1)]

## Pictures of items for the menus, made from their 3D models by tools/ui/item_pictures.gd (Drayton, Dec 30 2026).
const PICTURE := "res://assets/ui/items/%s.png"
static var _pictures := {}

## A picture or symbol from its path, drawn smooth at any size. (192 px: give it a size of its own.) Kept for good: a texture let
## go of before the frame is drawn comes out as a plain square.
static func picture(path: String) -> Texture2D:
	if not _pictures.has(path) and path.ends_with(".tres"):
		_pictures[path] = load(path)
	if not _pictures.has(path):
		var t := CanvasTexture.new()
		t.diffuse_texture = load(path)
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_pictures[path] = t
	return _pictures[path]

static func icon(item: Dictionary) -> Texture2D:
	return picture(icon_path(item))

static func sprite_path(item: Dictionary) -> String:
	return "res://assets/weapons/%s_%s.png" % [item.kind, item.type]

static func salvage_value(item: Dictionary) -> int:
	if item.get("rusted", false):
		return 0
	return int(RARITIES[item.rarity].value * (1.0 + 0.1 * (int(item.ilvl) - 1)))

static func price(item: Dictionary) -> int:
	return salvage_value(item) * 4

## A combo affix's value. A flat one is always the same, whatever an older save's item says (c_flawless was a damage %).
static func affix_value(a: Dictionary) -> float:
	var c: Dictionary = COMBO_AFFIXES[a.id]
	return float(c.min) if c.get("flat", false) else float(a.v)


static func affix_text(a: Dictionary) -> String:
	if gem_of(a.id) != "":
		return gem_hit_text(gem_as(a, gem_of(a.id)))
	if COMBO_AFFIXES.has(a.id):
		return String(COMBO_AFFIXES[a.id].text) % affix_value(a)
	var spec: Array = AFFIXES[a.id]
	return spec[0] % a.v

const STYLE_NAMES := {"chop": "diagonal chop", "slam": "overhead slam", "sweep": "wide sweep", "thrust": "forward thrust"}
const KIND_NAMES := {"head": "Weapon Head", "haft": "Shaft", "pommel": "Pommel", "gem": "Gem", "armor": "Body Armor", "boots": "Boots",
	"face": "Shield Face", "rim": "Shield Rim", "emblem": "Shield Emblem",
	"hook": "Grapple Hook", "chain": "Grapple Chain", "glove": "Grapple Glove",
	"staff": "Staff", "scroll": "Spell Scroll", "flask": "Flask"}
## Player-facing slot names (internally the shaft is still called "haft").
const SLOT_LABELS := {"head": "head", "haft": "shaft", "pommel": "pommel", "gem": "gem", "armor": "armor", "boots": "boots",
	"face": "shield face", "rim": "shield rim", "emblem": "shield emblem", "sgem": "off-hand gem",
	"hook": "hook", "chain": "chain", "glove": "glove",
	"staff": "staff", "scroll1": "Dash", "scroll2": "Jump", "scroll3": "Slide", "flask": "flask"}

## Damage reduction from an armour total.
static func armor_dr(armor: float) -> float:
	return armor / (armor + 50.0)

static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)

## Plain multi-line description (used where rich text isn't available).
static func describe(item: Dictionary) -> String:
	var t := tooltip_bb(item, {}, {}, false)
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	return re.sub(t, "", true)

## Rich-text (BBCode) tooltip. If `equipped`/`boons` are given and compare is
## true, adds a "If equipped" section with green/red stat changes.
## Laid out to be read at a glance (Drayton, Dec 15 2026: players should read builds, not equip by
## rarity): name, its themes, then what changes play (effects and combo bonuses), then the numbers
## (plain stat bonuses on one line), then what equipping it gains or loses. `full` adds the flavour
## text and the combo moves' how-tos; `shift_hint` says how to see them.
static func tooltip_bb(item: Dictionary, equipped: Dictionary, boons: Dictionary, compare: bool = true,
		full: bool = true, shift_hint: bool = false) -> String:
	var m: float = rmult(item)
	var dim := "#a8a2b4"
	var good := "#7ee08a"
	var out: Array[String] = []
	var fx: Array[String] = []        # what changes how you play
	var st: Array[String] = []        # numbers
	var flav: Array[String] = []      # descriptions (full only)
	var is_what: String = KIND_NAMES[item.kind]
	if not Game.tree_rules and not item.get("rusted", false):
		is_what = "%s %s" % [Curses.NAME if item.has("curse") else RARITIES[item.rarity].name,
				base_name(item) + (" Head" if item.kind == "head" else "") if item.has("part") or item.has("curse") else is_what]
	out.append("[color=%s][b]%s[/b][/color]  [color=%s]%s[/color]" % [_hex(rarity_color(item)), item_name(item), dim, is_what])
	var mv: Array[String] = []        # movement upgrades
	var sx: Array[String] = []        # status effects (causes / boosts)
	var cb: Array[String] = []        # combo bonuses
	if item.get("rusted", false):
		out.append("[color=#8c8789]Rusted: %d%% of Common strength. Crumbles when replaced.[/color]" % (RUSTED.mult * 100.0))
	match item.kind:
		"head":
			var h: Dictionary = HEADS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, h.desc])
			st.append("[color=%s]Swing: %s[/color]" % [dim, STYLE_NAMES[h.style]])
			st.append("Damage [b]%d[/b]    Speed [b]x%.2f[/b]" % [h.damage * m, h.speed])
			st.append("Reach [b]%.1fm[/b]    Arc [b]%d°[/b]    Crit [b]%d%%[/b]" % [h.reach, h.arc * 2.0, h.crit * 100.0])
		"haft":
			var f: Dictionary = HAFTS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, f.desc])
			if f.damage_pct != 0.0: st.append("Damage [b]%+d%%[/b]" % (f.damage_pct * m * 100.0))
			if f.speed_pct != 0.0: st.append("Swing speed [b]%+d%%[/b]" % (f.speed_pct * (m if f.speed_pct > 0 else 1.0) * 100.0))
			if f.reach != 0.0: st.append("Reach [b]+%.1fm[/b]" % (f.reach * m))
			if f.crit != 0.0: st.append("Crit chance [b]+%d%%[/b]" % (f.crit * m * 100.0))
		"pommel":
			var pm: Dictionary = POMMELS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, pm.desc])
			if pm.damage_pct != 0.0: st.append("Damage [b]%+d%%[/b]" % (pm.damage_pct * m * 100.0))
			if pm.speed_pct != 0.0: st.append("Swing speed [b]%+d%%[/b]" % (pm.speed_pct * m * 100.0))
			if pm.crit != 0.0: st.append("Crit chance [b]+%d%%[/b]" % (pm.crit * m * 100.0))
		"gem":
			pass                             # its on-hit and off-hand effects are status lines (below)
		"face":
			var fa: Dictionary = FACES[item.type]
			(flav if item.type == "oak" else fx).append("[color=%s]%s[/color]" % [dim, fa.desc])   # the Oak Board has no ability
			st.append("Blocked hits let through [b]%d%%[/b]" % (face_pass(item) * 100.0))
			st.append("Speed while blocking [b]%d%%[/b]" % (fa.move * 100.0))
		"rim":
			var ri: Dictionary = RIMS[item.type]
			fx.append("[color=%s]%s[/color]" % [dim, ri.desc])
			st.append("Guard [b]%d[/b]    Refill [b]%d/s[/b]    Arc [b]%d°[/b]" % [ri.guard * m, ri.regen * m, ri.arc])
			if ri.has("thorns"):
				st.append("Thorns [b]%d[/b]" % (ri.thorns * m))
			if equipped.get("face") == null:
				st.append("[color=%s]Needs a shield face to block.[/color]" % dim)
		"flask":
			var fl: Dictionary = FLASKS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, fl.desc])
			var over: float = fl.over
			st.append("Heals [b]%d%%[/b] max health%s    Doses [b]%d[/b]" % [flask_heal(item) * 100.0,
				(" over [b]%.0fs[/b]" % over) if over > 0.0 else " at once", flask_charges(item)])
			st.append("Drink [b]%.2fs[/b]    Move [b]%d%%[/b] while drinking" % [flask_drink(item), float(fl.slow) * 100.0])
			st.append("[color=%s]Q raises or lowers it, click drinks.[/color]" % dim)
		"staff":
			var sf: Dictionary = STAFFS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, sf.desc])
			st.append("Charges [b]%d[/b]    Recharge [b]%.1fs[/b] each" % [sf.charges, staff_recharge(item)])
			st.append("Spell power [b]%d%%[/b]" % (staff_power(item) * 100.0))
			st.append("[b]%s socket[/b]  +%d%% power" % [String(sf.boost).capitalize(), roundi(staff_socket_bonus(item) * 100.0)])
			st.append("[color=%s]Casts Arcane Bolt. Dash, jump or slide first to cast a scroll.[/color]" % dim)
		"scroll":
			var sc: Dictionary = SCROLLS[item.type]
			fx.append("[color=#8fd3ff][b]%s[/b][/color] [color=%s]%s[/color]" % [sc.spell, dim, sc.desc])
			st.append("[color=%s]Fits Dash, Jump or Slide.[/color]" % dim)
			if item.type != "blink" and int(item.rarity) > 0 and not item.get("rusted", false):
				st.append("[color=%s]Scroll power +%d%%[/color]" % [dim, (scroll_mult(item) - 1.0) * 100.0])
		"hook":
			var hk: Dictionary = HOOKS[item.type]
			var head_txt := "Every hook" if item.type == "grapnel" else "On an enemy"
			fx.append("[color=#8fd3ff][b]%s[/b][/color] [color=%s]%s[/color]" % [head_txt, dim, hk.desc])
			st.append("[color=%s]Zips you to walls.%s[/color]" % [dim, " Reel +%d%%" % (int(item.rarity) * REEL_PER_RARITY * 100.0) if int(item.rarity) > 0 else ""])
		"chain":
			var ch: Dictionary = CHAINS[item.type]
			(fx if ch.has("launch") else flav).append("[color=%s]%s[/color]" % [dim, ch.desc])
			st.append("Range [b]%d m[/b]    Reel [b]%.1f m/s[/b]" % [chain_range(item), float(ch.reel) * (1.0 + int(item.rarity) * REEL_PER_RARITY)])
			if equipped.get("hook") == null:
				st.append("[color=%s]Needs a hook.[/color]" % dim)
		"glove":
			var gl: Dictionary = GLOVES[item.type]
			(fx if gl.has("special") else flav).append("[color=%s]%s[/color]" % [dim, gl.desc])
			st.append("Cooldown [b]%.1fs[/b]    Charges [b]%d[/b]" % [glove_cooldown(item), gl.charges])
			if equipped.get("hook") == null:
				st.append("[color=%s]Needs a hook.[/color]" % dim)
		"emblem":
			var em: Dictionary = EMBLEMS[item.type]
			fx.append("[color=#8fd3ff][b]%s[/b][/color] [color=%s]%s[/color]" % [em.move, dim, em.desc])
			if equipped.get("face") == null:
				st.append("[color=%s]Needs a shield face to block.[/color]" % dim)
		"armor":
			var a: Dictionary = ARMORS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, a.desc])
			st.append("Armor [b]%d[/b]  ([b]%d%%[/b] less damage)" % [a.armor * m, armor_dr(a.armor * m) * 100.0])
			st.append("Max health [b]+%d[/b]" % (a.hp * m))
			if a.move != 0.0:
				st.append("Move speed [b]%+d%%[/b]" % (a.move * 100.0))
			if a.has("stam"):
				st.append("Stamina [b]%+d[/b] bar" % int(a.stam))
			if a.has("stam_regen"):
				st.append("Stamina regen in combat [b]%+d%%[/b]" % roundi(a.stam_regen * 100.0))
			for p in item.get("perks", []):
				mv.append("[color=#9ee6ff]%s[/color] [color=%s]%s[/color]" % [PERKS[p].name, dim, perk_desc(p, int(item.rarity))])
		"boots":
			var b: Dictionary = BOOTS[item.type]
			flav.append("[color=%s]%s[/color]" % [dim, b.desc])
			for p in item.get("perks", [b.perk]):
				if PERKS.has(p):
					mv.append("[color=#9ee6ff]%s[/color] [color=%s]%s[/color]" % [PERKS[p].name, dim, perk_desc(p, int(item.rarity))])
			st.append("Armor [b]%d[/b]    Move speed [b]%+d%%[/b]" % [b.armor * m, b.move * 100.0])
	# Drayton, Dec 17 2026: everything sorts into the inventory's categories, each under its header
	var plain: Array[String] = []
	var how: Array[String] = []
	var has_how := false
	for a in item.affixes:
		if COMBO_AFFIXES.has(a.id) and not AFFIX_THEMES.has(a.id):
			cb.append(affix_text(a))
			var mvid: String = COMBO_AFFIXES[a.id].move
			if mvid != "":                           # teach the move it rewards (same text as its inventory tip)
				has_how = true
				if full:
					how.append("[color=%s]%s[/color]" % [dim, Game.move_howto(mvid)])
		elif not AFFIX_THEMES.has(a.id):
			plain.append(affix_text(a))
	var gslot := "sgem" if item.kind == "gem" and Game.player_class != "" and equipped.get("sgem") == item else "gem"
	for l in item_status_lines(item, gslot):
		if l[1] == "legend":
			continue
		# just the effect, in its theme colour ("Siphon causes Siphons: ..." read as nonsense)
		sx.append("%s[color=%s]%s[/color]" % [role_bb(l[0], l[1]), _hex(theme_color(l[0])), l[2]])
	if item.kind == "gem" and gslot == "gem" and GEM_THEMES.has(item.type):
		# grey: it only counts in the off-hand's gem socket (Drayton: say so, for the class being played)
		for t: String in gem_types(item):
			sx.append("%s[color=%s]%s[/color]  [color=#6f6a7a]%s %s[/color]" % [role_bb(GEM_THEMES[t][0], "causes", true), dim, offhand_gem_text(gem_as(item, t)), "in" if Game.tree_rules else "also in", offhand_word()])
	if not plain.is_empty():
		st.append("[color=%s]%s[/color]" % [good, ", ".join(plain)])
	var secs := [["stats", st], ["move", mv], ["combo", cb], ["status", sx], ["ability", fx]]
	if LEGENDARY_PROPS.has(item.get("prop", "")):
		var pr: Dictionary = LEGENDARY_PROPS[item.prop]
		secs.append(["legend", ["[color=#ffb347]%s[/color] [color=%s]%s[/color]" % [pr.name, dim, pr.text]]])
	if item.has("curse"):
		secs.push_front(["curse", curse_lines(item)])
	if item.has("part"):                                # what it does, first
		secs.push_front(["skill", ["[color=%s]%s[/color]" % [_hex(PartFX.color(item.part)), PartFX.row(item.part)[1]]]])
	for sec in secs:
		if sec[1].is_empty():
			continue
		out.append(cat_head_bb(sec[0], "Combo bonus" if sec[0] == "combo" and sec[1].size() == 1 else "Effect" if sec[0] == "skill" else ""))
		out.append_array(sec[1])
	if full and not (flav.is_empty() and how.is_empty()):
		out.append("")
		out.append_array(flav)
		out.append_array(how)
	elif shift_hint and (not flav.is_empty() or has_how):
		out.append("[color=#6f6a7a]Hold %s for details[/color]" % Game.input_word("Shift", "L3"))
	if compare and not equipped.is_empty():
		var lines := compare_bb_lines(item, equipped, boons)
		if not lines.is_empty():
			out.append("")
			out.append("[color=%s]If equipped:[/color]" % dim)
			out.append_array(lines)
	return "\n".join(out)

## A cursed item's two halves, the good one first, and when it comes off.
static func curse_lines(item: Dictionary) -> Array[String]:
	var c: Dictionary = item.curse
	var out: Array[String] = [
		"%s[color=%s]%s[/color] [color=#a8a2b4]%s[/color]" % [sign_bb(true), GAIN, Curses.BOONS[c.boon].name, Curses.boon_text(item)],
		"%s[color=%s]%s[/color] [color=#a8a2b4]%s[/color]" % [sign_bb(false), LOSS, Curses.PRICES[c.price].name, Curses.PRICES[c.price].text]]
	out.append("[color=#8e889a]%s[/color]" % ("Stuck on until the next floor" if Game.bound(item) else "Once equipped, stuck on until the next floor"))
	return out

## A line without its colours, icons and spacing.
static func _bare(l: String) -> String:
	return RegEx.create_from_string("\\[img.*?\\[/img\\]|\\[[^\\]]*\\]|\\s").sub(l, "", true)

## What equipping `item` changes (themes and Fusions, then stats); empty for the worn item itself.
static func compare_bb_lines(item: Dictionary, equipped: Dictionary, boons: Dictionary, slot: String = "") -> Array[String]:
	var into := slot if slot != "" else String(item.kind)
	var cur: Dictionary = equipped.get(into) if equipped.get(into) != null else {}
	if cur == item:
		return []
	var after := equipped.duplicate()
	after[into] = item
	var lines := theme_compare_lines(equipped, after)
	if not Game.tree_rules:
		lines = PartFX.compare(equipped, after) + lines
	lines.append_array(_feature_compare_lines(cur, item, equipped, after))
	var said := {}                   # (a legendary or an infusion is in both lists: say it once)
	for l in lines:
		said[_bare(l)] = true
	for l in compare_lines(compute_stats(equipped, boons), compute_stats(after, boons), true):
		if not said.has(_bare(l)):
			lines.append(l)
	if lines.size() > 1:
		lines.erase("[color=#a8a2b4]No change[/color]")
	return lines

## Abilities (an off-hand part's own move) and movement upgrades gained or lost by swapping `cur` for
## `item` (Drayton, Dec 23 2026: "If equipped" only showed statuses and numbers, not abilities).
static func _feature_compare_lines(cur: Dictionary, item: Dictionary, before: Dictionary, after: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var dim := "#a8a2b4"
	var a_old := ability_line(cur)
	var a_new := ability_line(item)
	if a_new != a_old:
		if not a_new.is_empty():
			out.append("%s[color=%s]%s[/color] [color=%s]%s[/color]" % [sign_bb(true), GAIN, a_new[0], dim, a_new[1]])
		if not a_old.is_empty():
			out.append("%s[color=%s]%s[/color] [color=%s]%s[/color]" % [sign_bb(false), LOSS, a_old[0], dim, a_old[1]])
	if not is_same(cur, item):                   # (a curse's two halves: a price you lose is a gain)
		var c_new := Curses.of(item)
		var c_old := Curses.of(cur)
		if not c_new.is_empty():
			out.append_array(curse_lines(item).slice(0, 2))
		if not c_old.is_empty():
			out.append("%s[color=%s]%s[/color] [color=%s]%s[/color]" % [sign_bb(false), LOSS, Curses.BOONS[c_old.boon].name, dim, Curses.boon_text(cur)])
			out.append("%s[color=%s]No more %s[/color] [color=%s]%s[/color]" % [sign_bb(true), GAIN, Curses.PRICES[c_old.price].name, dim, Curses.PRICES[c_old.price].text])
	if item.kind == "staff" and not cur.is_empty():
		var sock := [item, cur].map(func(i): return "%s socket +%d%% power" % [String(STAFFS[i.type].boost).capitalize(), roundi(staff_socket_bonus(i) * 100.0)])
		if sock[0] != sock[1]:
			out.append("%s[color=%s]%s[/color]" % [sign_bb(true), GAIN, sock[0]])
			out.append("%s[color=%s]%s[/color]" % [sign_bb(false), LOSS, sock[1]])
	var mb := {}
	for m in kit_moves(before):
		mb[m[0]] = m
	var ma := {}
	for m in kit_moves(after):
		ma[m[0]] = m
	for k in ma:
		if not mb.has(k):
			out.append("%s[color=%s]%s[/color] [color=%s]%s[/color]" % [sign_bb(true), GAIN, k, dim, ma[k][1]])
	for k in mb:
		if not ma.has(k):
			out.append("%s[color=%s]%s[/color] [color=%s]%s[/color]" % [sign_bb(false), LOSS, k, dim, mb[k][1]])
	return out

## An item's own ability as [name, what it does] (the tooltip's Ability section), or [] if it has none.
static func ability_line(item: Dictionary) -> Array:
	if item.is_empty() or not item.has("type"):
		return []
	match item.get("kind", ""):
		"face":
			if item.type != "oak":
				return [FACES[item.type].name, FACES[item.type].desc]
		"rim": return [RIMS[item.type].name, RIMS[item.type].desc]
		"scroll": return [SCROLLS[item.type].spell, SCROLLS[item.type].desc]
		"hook": return ["Every hook" if item.type == "grapnel" else "On an enemy", HOOKS[item.type].desc]
		"chain":
			if CHAINS[item.type].has("launch"):
				return [CHAINS[item.type].name, CHAINS[item.type].desc]
		"glove":
			if GLOVES[item.type].has("special"):
				return [GLOVES[item.type].name, GLOVES[item.type].desc]
		"emblem": return [EMBLEMS[item.type].move, EMBLEMS[item.type].desc]
	return []

## How much of a blocked hit a shield face lets through (rarer = less).
static func face_pass(item: Dictionary) -> float:
	return FACES[item.type].pass / rmult(item)

static func shield_gem_amount(item: Dictionary) -> float:
	return rmult(item)

static func chain_range(item: Dictionary) -> float:
	return CHAINS[item.type].range * sqrt(rmult(item))

static func glove_cooldown(item: Dictionary) -> float:
	return GLOVES[item.type].cooldown / rmult(item)

static func staff_recharge(item: Dictionary) -> float:
	return STAFFS[item.type].recharge / sqrt(rmult(item))

static func staff_power(item: Dictionary) -> float:
	return STAFFS[item.type].power * rmult(item)

static func scroll_mult(item: Dictionary) -> float:
	if item.get("rusted", false):
		return RUSTED.mult
	return 1.0 + 0.1 * int(item.rarity)

static func staff_gem_amount(item: Dictionary) -> float:
	return rmult(item)

static func staff_gem_text(item: Dictionary) -> String:
	var t: String = STAFF_GEMS[item.type]
	return t % staff_gem_amount(item) if t.contains("%d") or t.contains("%.") else t

static func hook_gem_amount(item: Dictionary) -> float:
	var m: float = rmult(item)
	match item.type:
		"ruby": return STATUS_BASE.burn * item_power(item)
	return m

static func hook_gem_text(item: Dictionary) -> String:
	var t: String = HOOK_GEMS[item.type]
	return t % hook_gem_amount(item) if t.contains("%d") or t.contains("%.") else t

static func shield_gem_text(item: Dictionary) -> String:
	var t: String = SHIELD_GEMS[item.type]
	return t % shield_gem_amount(item) if t.contains("%d") or t.contains("%.") else t

## A movement upgrade's text, with what it gives at this rarity (so the numbers needn't be listed again).
static func perk_desc(p: String, rarity: int) -> String:
	var t: String = PERKS[p].desc
	match p:
		"endurance": return t % [endurance(rarity), "s" if endurance(rarity) > 1 else ""]
		"second_wind": return t % roundi(second_wind(rarity) * 100.0)
		"wall_jump": return t % wall_jumps(rarity)
	return t

## Quick dash cooldown (base is BASE_DASH_COOLDOWN).
static func dash_cooldown(rarity: int) -> float:
	return 0.6 - 0.04 * rarity

## Wall runner: wall jumps in a row (base is BASE_WALL_JUMPS).
static func wall_jumps(rarity: int) -> int:
	return 4 + rarity / 3

## Endurance: extra stamina bars.
static func endurance(rarity: int) -> int:
	return 2 if rarity >= 3 else 1

## Second wind: extra stamina regen (fraction).
static func second_wind(rarity: int) -> float:
	return 0.4 + 0.05 * rarity

## Stat-by-stat changes between two stat dictionaries, coloured green/red.
## The number in a text's format spec ("+%d%% damage", 12.0 -> "12%").
static func _num(txt: String, v: float) -> String:
	var re := RegEx.new()
	re.compile("%[.0-9]*[df](%%)?")
	var mt := re.search(txt)
	return mt.get_string() % v if mt else str(v)

## Status numbers: when one appears or goes entirely, theme_compare_lines has already said it in words.
const _STATUS_ROWS := ["burn", "slow", "poison", "charge", "expose", "siphon", "burn_pct", "burn_time", "poison_pct", "poison_cap",
	"chill_pct", "chill_time", "shock_pct", "arc_range", "expose_time", "expose_pct", "siphon_pct", "blood_cap"]

## Numbers that are better lower, and those that mean nothing without the piece they belong to (stat -> what must be worn).
const _LESS_IS_BETTER := ["flask_over", "flask_drink", "hook_cd", "block_pass", "spell_cd"]
const _NEEDS := {"flask_over": "flask_charges", "flask_drink": "flask_charges", "flask_slow": "flask_charges", "hook_cd": "grapple",
	"block_pass": "shield", "block_arc": "shield", "block_move": "shield", "parry_window": "shield", "spell_cd": "staff"}

## A flask's or staff's numbers taken together, in %: every dose of a full flask, or the spell power its charges give back
## a second. First of their rows, so they are what a chest card shows: a smaller dose, or a charge less, alone read as a
## downgrade on a better flask or staff.
static func _total(s: Dictionary, what: String) -> float:
	if what == "flask_total":
		return roundf(float(s.get("flask_heal", 0.0)) * int(s.get("flask_charges", 0)) * 100.0)
	return roundf(float(s.get("spell_power", 0.0)) / float(s.spell_cd) * 100.0) if s.get("staff", false) else 0.0

## `themed`: the list goes under theme_compare_lines, so leave out what that already says.
static func compare_lines(a: Dictionary, b: Dictionary, themed: bool = false) -> Array[String]:
	var rows := [
		["damage", "Damage", "%d", 1.0], ["attack_speed", "Swing speed", "x%.2f", 1.0],
		["reach", "Reach", "%.1fm", 1.0], ["arc", "Arc", "%d°", 2.0], ["crit", "Crit", "%d%%", 100.0],
		["crit_mult", "Crit damage", "x%.2f", 1.0], ["max_health", "Max health", "%d", 1.0],
		["move_speed", "Move speed", "x%.2f", 1.0], ["heal_on_kill", "Heal on kill", "%d", 1.0],
		["expose", "Exposes", "%.1f s", 1.0], ["siphon", "Siphon", "%.1f a second", 1.0], ["burn", "Burn", "%d%%", 100.0],
		["slow", "Slow", "%d%%", 100.0], ["poison", "Poison", "%.1f/s", 1.0], ["charge", "Shock arcs", "%d%%", 100.0], ["coin_find", "Coin find", "+%d%%", 100.0], ["xp_gain", "XP gain", "+%d%%", 100.0],
		["damage_reduction", "Damage taken", "-%d%%", 100.0], ["wall_jumps", "Wall jumps", "%d", 1.0],
		["air_dashes", "Air dashes", "%d", 1.0],
		["stamina_max", "Stamina", "%.1f", 1.0], ["stamina_regen", "Stamina regen in combat", "%.2f/s", 1.0],
		["flask_total", "Full flask heals", "%d%%", 1.0],
		["flask_heal", "Heal per dose", "%d%%", 100.0], ["flask_charges", "Flask doses", "%d", 1.0],
		["flask_over", "Heals over", "%ds", 1.0], ["flask_drink", "Drink time", "%.2fs", 1.0], ["flask_slow", "Speed while drinking", "%d%%", 100.0],
		["hook_charges", "Grapple charges", "%d", 1.0], ["hook_cd", "Grapple cooldown", "%.1fs", 1.0],
		["hook_range", "Grapple range", "%dm", 1.0], ["hook_reel", "Reel speed", "%.1f m/s", 1.0],
		["block_pass", "Blocks let through", "%d%%", 100.0], ["guard_max", "Guard", "%d", 1.0], ["guard_regen", "Guard refill", "%d/s", 1.0],
		["block_arc", "Block arc", "%d°", 1.0], ["block_move", "Speed while blocking", "%d%%", 100.0],
		["parry_window", "Perfect block window", "%.2fs", 1.0], ["thorns", "Thorns", "%d", 1.0],
		["spell_rate", "Spell power/s", "%d%%", 1.0], ["spell_charges", "Spell charges", "%d", 1.0], ["spell_power", "Spell power", "%d%%", 100.0], ["spell_cd", "Spell recharge", "%.1fs", 1.0],
		["burn_pct", "Burn damage", "+%d%%", 100.0], ["burn_time", "Burn time", "+%.1f s", 1.0],
		["poison_pct", "Poison damage", "+%d%%", 100.0], ["poison_cap", "Poison cap", "+%d", 1.0],
		["chill_pct", "Chill slow", "+%d%%", 100.0], ["chill_time", "Chill time", "+%.1f s", 1.0],
		["shock_pct", "Shock damage", "+%d%%", 100.0], ["arc_range", "Arc reach", "+%.1fm", 1.0],
		["heal_pct", "Healing", "+%d%%", 100.0],
		["expose_time", "Exposure time", "+%.1f s", 1.0], ["expose_pct", "Exposed damage", "+%d%%", 100.0],
		["siphon_pct", "Siphon damage", "+%d%%", 100.0], ["blood_cap", "Blood shield cap", "+%d%%", 100.0],
	]
	var out: Array[String] = []
	for r in rows:
		if _NEEDS.has(r[0]) and not (a.get(_NEEDS[r[0]]) and b.get(_NEEDS[r[0]])):
			continue                      # (with no flask, hook, shield or staff on one side these are only defaults)
		var va: float = _total(a, r[0]) if r[0] in ["flask_total", "spell_rate"] else a.get(r[0], 0.0) * r[3]
		var vb: float = _total(b, r[0]) if r[0] in ["flask_total", "spell_rate"] else b.get(r[0], 0.0) * r[3]
		if absf(vb - va) < 0.005 or (themed and r[0] in _STATUS_ROWS and minf(va, vb) < 0.005):
			continue
		var better: bool = (vb > va) != (r[0] in _LESS_IS_BETTER)
		var col := "#7ee08a" if better else "#ff7a6e"
		out.append("%s  %s > [color=%s]%s[/color] %s" % [r[1], r[2] % va, col, r[2] % vb, sign_bb(better).strip_edges()])
	var pa: Dictionary = a.get("props", {})
	var pb: Dictionary = b.get("props", {})
	for id in LEGENDARY_PROPS if Game.tree_rules or not themed else {}:      # (else PartFX.compare has said it)
		if pb.has(id) and not pa.has(id):
			out.append(sign_bb(true) + "[color=#ffb347]%s[/color]" % LEGENDARY_PROPS[id].name)
		elif pa.has(id) and not pb.has(id):
			out.append(sign_bb(false) + "[color=#ff7a6e]%s[/color]" % LEGENDARY_PROPS[id].name)
	var ca: Dictionary = a.get("combo", {})
	var cb: Dictionary = b.get("combo", {})
	for id in COMBO_AFFIXES:              # combo and gem-trigger bonuses gained, lost or changed
		var va: float = ca.get(id, 0.0)
		var vb: float = cb.get(id, 0.0)
		if absf(vb - va) < 0.005:
			continue
		var txt: String = COMBO_AFFIXES[id].text
		if va <= 0.0:
			out.append(sign_bb(true) + "[color=#7ee08a]%s[/color]" % (txt % vb))
		elif vb <= 0.0:
			out.append(sign_bb(false) + "[color=#ff7a6e]%s[/color]" % (txt % va))
		else:
			out.append("[color=%s]%s[/color]  [color=#a8a2b4](was %s)[/color]" % ["#7ee08a" if vb > va else "#ff7a6e", txt % vb, _num(txt, va)])
	for p in ["quick_dash", "high_jump", "long_slide", "double_jump"]:
		if a.get(p, false) != b.get(p, false):
			out.append(sign_bb(b.get(p, false)) + "[color=%s]%s[/color]" % [GAIN if b.get(p, false) else LOSS, PERKS["dash" if p == "quick_dash" else p].name])
	if out.is_empty():
		out.append("[color=#a8a2b4]No change[/color]")
	return out


# ---------------------------------------------------------------- stats

## Combine equipped parts + run boons into the numbers the player actually uses.
static func compute_stats(equipped: Dictionary, boons: Dictionary) -> Dictionary:
	var head: Dictionary = equipped.head
	var haft: Dictionary = equipped.haft
	var h: Dictionary = HEADS[head.type]
	var hm: float = rmult(head)
	var f: Dictionary = HAFTS[haft.type]
	var fm: float = rmult(haft)
	var s := {
		"style": h.style,
		"head": head.type, "haft": haft.type, "gem": "",
		"damage": h.damage * hm,
		"attack_speed": h.speed,
		"reach": h.reach,
		"arc": h.arc,
		"crit": h.crit,
		"crit_mult": 1.75,
		"knockback": h.knock,
		"max_health": 100.0,
		"move_speed": 1.0,
		"heal_on_kill": 0.0,
		"burn": 0.0, "slow": 0.0, "poison": 0.0, "charge": 0.0, "siphon": 0.0, "expose": 0.0, "ogem_power": 0.0, "spell_base": 0.0,
		"coin_find": 0.0,
		"xp_gain": 0.0,
		"gem_color": Color(0.9, 0.9, 1.0),
		# armour + boots; the move set is always there, gear only enhances it
		"armor": 0.0, "damage_reduction": 0.0,
		"quick_dash": false, "high_jump": false, "long_slide": false, "double_jump": false,
		# shield (off-hand)
		"shield": false, "block_pass": 1.0, "block_move": 1.0, "guard_max": 0.0, "guard_regen": 0.0,
		"block_arc": 110.0, "parry_window": PERFECT_WINDOW, "emblem": "", "guard_cost": 1.0,
		"thorns": 0.0, "sgem": "", "sgems": [], "sgem_amt": 0.0,       # (..gems: every type whose effect the gem has)
		# grapple (off-hand)
		"grapple": false, "hook": "", "hook_range": 0.0, "hook_reel": 0.0, "hook_launch": 0.6,
		"hook_cd": 0.0, "hook_charges": 0, "glove": "", "hgem": "", "hgems": [], "hgem_amt": 0.0,
		# staff (off-hand)
		"staff": false, "spell_power": 0.0, "spell_charges": 0, "spell_cd": 0.0, "spells": [], "movement_spells": {},
		"mgem": "", "mgems": [], "mgem_amt": 0.0,
		# flask (healing doses)
		"flask_charges": 0, "flask_heal": 0.0, "flask_over": 0.0, "flask_drink": 1.0, "flask_slow": 0.5,
		"air_dashes": 1, "wall_jumps": BASE_WALL_JUMPS, "dash_cooldown": BASE_DASH_COOLDOWN,
		"stamina_max": BASE_STAMINA, "stamina_regen": BASE_STAMINA_REGEN,
	}
	var dmg_pct: float = f.damage_pct * fm
	var spd_pct: float = f.speed_pct * (fm if f.speed_pct > 0.0 else 1.0)
	var stam_regen_pct := 0.0       # stamina regen affixes add together, then multiply
	s["combo"] = {}                 # combo affixes: id -> summed value (COMBO_AFFIXES)
	for k in AMPS:
		s[k] = 0.0                  # amplifiers
	s["props"] = {}                 # legendary properties worn: id -> the item's power (LEGENDARY_PROPS)
	s["poison_dps"] = 0.0           # a stack's damage a second for infusions and legendaries
	s["siphon_dps"] = 0.0           # siphon damage a second for infusions and legendaries
	s["curses"] = Curses.worn(equipped)       # boons and prices of cursed items worn: id -> true
	var combo_cap := {}
	s.reach += f.reach * fm
	s.crit += f.crit * fm
	var pom = equipped.get("pommel")
	if pom != null:
		var pm: Dictionary = POMMELS[pom.type]
		dmg_pct += pm.damage_pct * rmult(pom)
		spd_pct += pm.speed_pct * rmult(pom)
		s.crit += pm.crit * rmult(pom)
	var gem = equipped.get("gem")
	if gem != null:
		s.gem = gem.type
		s.gem_color = GEMS[gem.type].color
	for each in [gem] if Game.tree_rules else [gem, equipped.get("sgem")]:      # (with part effects both gems are on your hits)
		if each == null:
			continue
		for t: String in gem_types(each):
			var g: Dictionary = GEMS[t]
			match g.effect:
				"poison", "siphon": s[g.effect] += STATUS_BASE[g.effect] * item_power(each)
				_: s[g.effect] += g.amount * rmult(each)
	var body = equipped.get("armor")
	if body != null:
		var a: Dictionary = ARMORS[body.type]
		var am: float = rmult(body)
		s.armor += a.armor * am
		s.max_health += a.hp * am
		s.move_speed += a.move
		s.stamina_max += float(a.get("stam", 0.0))      # whole bars, not scaled by rarity
		s.stamina_regen *= 1.0 + float(a.get("stam_regen", 0.0))
	var boots = equipped.get("boots")
	if boots != null:
		var b: Dictionary = BOOTS[boots.type]
		s.armor += b.armor * rmult(boots)
		s.move_speed += b.move
	# movement enhancements from boots and armour (strength from the best item carrying each)
	var best := {}
	for it in [body, boots]:
		if it == null:
			continue
		var plist: Array = it.get("perks", [])
		if it.kind == "boots" and plist.is_empty():
			plist = [BOOTS[it.type].perk]
		for p in plist:
			best[p] = maxi(int(best.get(p, -1)), int(it.rarity))
	if best.has("dash"):
		s.quick_dash = true
		s.dash_cooldown = dash_cooldown(best.dash)
	if best.has("air_dash"):
		s.air_dashes = 2
	if best.has("wall_jump"):
		s.wall_jumps = wall_jumps(best.wall_jump)
	if best.has("endurance"):
		s.stamina_max += endurance(best.endurance)
	if best.has("second_wind"):
		s.stamina_regen *= 1.0 + second_wind(best.second_wind)
	s.high_jump = best.has("high_jump")
	s.long_slide = best.has("long_slide")
	s.double_jump = best.has("double_jump")
	s.damage_reduction = armor_dr(s.armor)
	# shield
	var face = equipped.get("face")
	var rim = equipped.get("rim")
	var emblem = equipped.get("emblem")
	var sgem = equipped.get("sgem")
	if face != null:
		var fa: Dictionary = FACES[face.type]
		var rm: Dictionary = RIMS[rim.type] if rim != null else NO_RIM
		var rmult: float = rmult(rim) if rim != null else 1.0
		s.shield = true
		s.block_pass = face_pass(face)
		s.block_move = fa.move
		s.parry_window = PERFECT_WINDOW + float(fa.get("parry", 0.0))
		s.guard_max = rm.guard * rmult
		s.guard_regen = rm.regen * rmult
		s.block_arc = rm.arc
		s.thorns = float(rm.get("thorns", 0.0)) * rmult
		if emblem != null:
			s.emblem = emblem.type
			match emblem.type:
				"parry": s.parry_window += 0.14
				"bulwark":
					s.guard_cost = 0.5
					s.block_arc = minf(s.block_arc + 50.0, 220.0)
					s.block_move = lerpf(s.block_move, 1.0, 0.5)
		if sgem != null:
			s.sgem = sgem.type
			s.sgems = gem_types(sgem)
			s.sgem_amt = shield_gem_amount(sgem)
	# grapple
	var hook = equipped.get("hook")
	var chain = equipped.get("chain")
	var glove = equipped.get("glove")
	if hook != null:
		var cd: Dictionary = CHAINS[chain.type] if chain != null else NO_CHAIN
		var gd: Dictionary = GLOVES[glove.type] if glove != null else NO_GLOVE
		s.grapple = true
		s.hook = hook.type
		s.hook_range = chain_range(chain) if chain != null else NO_CHAIN.range
		var reel_r: int = int(chain.rarity) if chain != null else int(hook.rarity)
		s.hook_reel = float(cd.reel) * (1.0 + reel_r * REEL_PER_RARITY) * (1.25 if hook.type == "grapnel" else 1.0)
		s.hook_launch = float(cd.get("launch", 0.6))
		s.hook_cd = glove_cooldown(glove) if glove != null else NO_GLOVE.cooldown
		s.hook_charges = int(gd.charges)
		s.glove = String(gd.get("special", ""))
		if sgem != null:
			s.hgem = sgem.type
			s.hgems = gem_types(sgem)
			s.hgem_amt = hook_gem_amount(sgem)
	# flask
	var flask = equipped.get("flask")
	if flask != null:
		var fk: Dictionary = FLASKS[flask.type]
		s.flask_charges = flask_charges(flask)
		s.flask_heal = flask_heal(flask)
		s.flask_over = float(fk.over)
		s.flask_drink = flask_drink(flask)
		s.flask_slow = float(fk.slow)
	# staff
	var staff = equipped.get("staff")
	var scrolls: Array = []
	if staff != null:
		s.staff = true
		s.spell_power = staff_power(staff)
		s.spell_charges = int(STAFFS[staff.type].charges)
		s.spell_cd = staff_recharge(staff) * boons.get("spell_cd", 1.0)
		for move in MOVEMENT_SCROLL_SLOTS:
			var slot: String = MOVEMENT_SCROLL_SLOTS[move]
			var sc = equipped.get(slot)
			var kind := "arcane"
			var mult := 1.0
			if sc != null and slot_accepts(slot, sc):
				kind = sc.type
				mult = scroll_mult(sc)
				scrolls.append(sc)
				s.spells.append(kind)
			var boosted: bool = STAFFS[staff.type].boost == move
			var bonus := 1.0 + staff_socket_bonus(staff) if boosted else 1.0
			s.movement_spells[move] = {"kind": kind, "mult": mult * bonus, "boosted": boosted}
		s.spells.append("arcane")       # the staff's own spells, always available
		if sgem != null:
			s.mgem = sgem.type
			s.mgems = gem_types(sgem)
			s.mgem_amt = staff_gem_amount(sgem)
	var fx := {} if Game.tree_rules else PartFX.worn(equipped)
	for id: String in fx:
		if LEGENDARY_PROPS.has(id):
			s.props[id] = 1.0
	var pois_pow := 0.0
	var sip_pow := 0.0              # the same for siphon: the strongest siphon infusion or Blood legendary
	for part in [head, haft, gem, body, boots, face, rim, emblem, sgem, hook, chain, glove, staff] + scrolls:
		if part == null:
			continue
		var pr: String = part.get("prop", "")
		if pr != "" and LEGENDARY_PROPS.has(pr):
			s.props[pr] = item_power(part)
			if LEGENDARY_PROPS[pr].theme == "poison":
				pois_pow = maxf(pois_pow, item_power(part))
			elif LEGENDARY_PROPS[pr].theme == "blood":
				sip_pow = maxf(sip_pow, item_power(part))
		var bonuses: Array = part.affixes
		if s.curses.has("jealous") and not Curses.has(part, "jealous"):
			bonuses = bonuses.map(_weaker)
		for a in bonuses:
			if a.id in ["c_beat_poison", "c_slide_poison"]:
				pois_pow = maxf(pois_pow, item_power(part))
			elif a.id in ["c_slide_siphon", "c_fin_siphon", "c_counter_siphon"]:
				sip_pow = maxf(sip_pow, item_power(part))
			match a.id:
				"dmg_pct": dmg_pct += a.v / 100.0
				"spd_pct": spd_pct += a.v / 100.0
				"crit": s.crit += a.v / 100.0
				"crit_mult": s.crit_mult += a.v / 100.0
				"max_hp": s.max_health += a.v
				"move": s.move_speed += a.v / 100.0
				"reach": s.reach += a.v
				"heal_kill": s.heal_on_kill += a.v
				"coin_find": s.coin_find += a.v / 100.0
				"xp_gain": s.xp_gain += a.v / 100.0
				"stam_regen": stam_regen_pct += a.v / 100.0
				"stam_max": s.stamina_max += 1.0
				"burn_pct", "poison_pct", "chill_pct", "shock_pct", "heal_pct", "expose_pct", "siphon_pct", "blood_cap": s[a.id] += a.v / 100.0
				"burn_time", "chill_time", "arc_range", "poison_cap", "expose_time": s[a.id] += a.v
				_:
					if COMBO_AFFIXES.has(a.id):   # summed, capped at twice the top roll for the best item level worn
						var c: Dictionary = COMBO_AFFIXES[a.id]
						var top: float = float(c.max) * (1.0 if c.get("flat", false) else affix_scale(int(part.ilvl)))
						combo_cap[a.id] = maxf(float(combo_cap.get(a.id, 0.0)), 2.0 * top)
						s.combo[a.id] = float(s.combo.get(a.id, 0.0)) + affix_value(a)
	# run boons (class passive, levels) and the skill tree's stats, which add up among themselves (SkillTree.STATS)
	var tree: Dictionary = boons.get("tree", {}) if Game.tree_rules else PartFX.stats(fx)
	var dmg_scale: float = (1.0 + dmg_pct) * boons.get("damage", 1.0) * (1.0 + float(tree.get("damage", 0.0)))
	s.damage *= dmg_scale
	# statuses and spells: their source item's power, then damage % and boons (STATUS_BASE)
	s.poison *= dmg_scale
	# poison from infusions and legendaries: the strongest of the gem's and those parts' own power
	s.poison_dps = maxf(s.poison, STATUS_BASE.poison * pois_pow * dmg_scale)
	s.siphon *= dmg_scale
	s.siphon_dps = maxf(s.siphon, STATUS_BASE.siphon * sip_pow * dmg_scale)
	s["dmg_scale"] = dmg_scale
	# statuses the skill tree causes: no item behind them, so the weapon's item level stands in (not its damage)
	s["tree_power"] = affix_scale(maxi(int(head.get("ilvl", 1)), int(haft.get("ilvl", 1)))) * dmg_scale
	if sgem != null:
		s.ogem_power = item_power(sgem) * dmg_scale
	if staff != null:
		s.spell_base = STATUS_BASE.spell * affix_scale(int(staff.get("ilvl", 1))) * dmg_scale   # rarity is in spell_power
	s.attack_speed *= maxf(0.3, 1.0 + spd_pct) * boons.get("speed", 1.0)
	s.reach += boons.get("reach", 0.0)
	s.move_speed *= boons.get("move", 1.0)
	s.max_health += boons.get("max_health", 0.0)
	s.dash_cooldown *= boons.get("dash_cd", 1.0)
	s.stamina_regen *= (1.0 + stam_regen_pct) * float(boons.get("stam_regen", 1.0))
	s.stamina_max = floorf(s.stamina_max + float(boons.get("stam_max", 0.0)) + 0.001)    # always whole bars
	s.heal_on_kill += boons.get("heal_on_kill", 0.0)
	s["dmg_taken"] = float(boons.get("dmg_taken", 1.0))       # skill tree: Thick Skin
	s["jump_mult"] = sqrt(float(boons.get("jump", 1.0)))      # jump height scales with speed squared
	s.crit = minf(s.crit, 0.75)
	for id in s.combo:
		s.combo[id] = minf(float(s.combo[id]), float(combo_cap.get(id, 999.0)))
	if not tree.is_empty():
		_apply_tree(s, tree)
	Curses.apply(s)
	return s


## Jealous: a bonus at 75% (fixed ones, like a stamina bar, stay).
static func _weaker(a: Dictionary) -> Dictionary:
	if not a.has("v") or gem_of(a.id) != "" or a.id in AFFIX_FLAT or COMBO_AFFIXES.get(a.id, {}).get("flat", false):
		return a
	var b := a.duplicate()
	b.v = float(a.v) * 0.75
	return b


## The skill tree's stats on top of everything else (damage is in compute_stats' dmg_scale already).
static func _apply_tree(s: Dictionary, tree: Dictionary) -> void:
	for k: String in tree:
		var v: float = tree[k]
		match k:
			"damage": pass
			"max_health", "reach", "heal_on_kill", "crit_mult": s[k] += v
			"crit": s.crit = minf(s.crit + v, 0.75)
			"stam_max": s.stamina_max += v
			"stam_regen": s.stamina_regen *= 1.0 + v
			"move": s.move_speed *= 1.0 + v
			"speed": s.attack_speed *= 1.0 + v
			"dmg_taken": s.dmg_taken *= 1.0 - v
			"jump": s.jump_mult *= sqrt(1.0 + v)
			"guard_pct": s.guard_max *= 1.0 + v
			"guard_regen_pct": s.guard_regen *= 1.0 + v
			"parry_pct": s.parry_window *= 1.0 + v
			"hook_cd_pct": s.hook_cd /= 1.0 + v
			"reel_pct": s.hook_reel *= 1.0 + v
			"hook_range", "hook_charges":
				if s.grapple:
					s[k] += int(v) if k == "hook_charges" else v
			"spell_pct": s.spell_power *= 1.0 + v
			"spell_cd_pct": s.spell_cd /= 1.0 + v
			"socket_pct":
				for move in s.movement_spells:
					if s.movement_spells[move].get("boosted", false):
						s.movement_spells[move].mult *= 1.0 + v
			_:
				if COMBO_AFFIXES.has(k):
					s.combo[k] = float(s.combo.get(k, 0.0)) + v
				else:                             # amplifiers, and what Player and MeleeCombo read themselves
					s[k] = float(s.get(k, 0.0)) + v
