extends RefCounted
## One run's skill tree (Drayton, Dec 21 2026; notes/items.md "Skill tree"): Path of Exile style, about 250 nodes.
## Each class starts in its own place on the inner ring. The same every run: the roads (small stat nodes and road
## notables) and the Combo hub in the middle. Rolled from the run's seed: which class, status and movement
## notables and keystones there are, which status sits in which outer socket, where dash, jump and slide sit, the
## Wildcard in front of each start, and so the three Fusions, each between two neighbouring statuses.
## Game.tree holds it; Game.skills the learned node ids. Node ids are the same places on the map every run.
## No class_name on purpose: Game preloads it (an editor open during a pull can miss a new type name).
##
## A node: {"pos", "kind" ("small", "notable", "key", "wild", "fusion", "start"), "region", "name", "desc", "fx" {stat: amount},
## "perk" (what combat code asks for with Game.perk; "" for plain stats), "rolled", "needs" (a class, or ""),
## "pair" (a Fusion's two statuses, else [])}.
## Stats add up over the whole tree (two +4% damage nodes are +8%) and go in through ItemDB.compute_stats.
## Skills never touch poise or holds, and status chances to freeze keep Chill's own rules.

const CENTRE := Vector2(550, 550)
const COLORS := {
	"basic": Color("b8aa88"), "class": Color("e6e9f2"), "move": Color("9ee6ff"), "combo": Color("ffb3db"),
	"burn": Color("ff8540"), "poison": Color("73d94d"), "chill": Color("8cc7ff"), "charge": Color("ffe659"),
	"crit": Color("d18cff"), "blood": Color("ff5fc4"),
	"wild": Color("ffc94d"), "fusion": Color("f4ecff"),
}
const REGION_NAMES := {"basic": "Road", "class": "Class", "move": "Movement", "combo": "Combo", "burn": "Burn",
	"poison": "Poison", "chill": "Chill", "charge": "Shock", "crit": "Exposed", "blood": "Siphon", "wild": "Wildcard", "fusion": "Fusion"}
const KIND_NAMES := {"small": "node", "notable": "notable", "key": "keystone", "wild": "", "fusion": "", "start": "start"}
const CLASS_NEEDS := {"guardian": "a shield", "grappler": "a grapple", "arcanist": "a staff"}

## Every stat a node can give: [text, what to multiply the amount by for the text]. compute_stats applies them.
const STATS := {
	"damage": ["+%s%% damage", 100.0], "max_health": ["+%s max health", 1.0], "stam_regen": ["+%s%% stamina regen in combat", 100.0],
	"move": ["+%s%% move speed", 100.0], "speed": ["+%s%% swing speed", 100.0], "reach": ["+%s m reach", 1.0],
	"stam_max": ["+%s stamina bar", 1.0], "dmg_taken": ["-%s%% damage taken", 100.0], "jump": ["Jump %s%% higher", 100.0],
	"heal_on_kill": ["Heal %s per kill", 1.0], "crit": ["+%s%% crit chance", 100.0], "crit_mult": ["+%s%% crit damage", 100.0],
	"burn_pct": ["Burns deal +%s%%", 100.0], "burn_time": ["Burns last +%s s", 1.0],
	"poison_pct": ["Poison deals +%s%%", 100.0], "poison_cap": ["+%s poison stack cap", 1.0], "poison_time": ["Poison lasts +%s s", 1.0],
	"chill_pct": ["Chill slows +%s%%", 100.0], "chill_time": ["Chill lasts +%s s", 1.0],
	"shock_pct": ["Shock arcs deal +%s%%", 100.0], "shock_time": ["Shock lasts +%s s", 1.0], "arc_range": ["Shock arcs reach +%s m", 1.0],
	"expose_time": ["Exposed lasts +%s s", 1.0],
	"siphon_pct": ["Siphon deals +%s%%", 100.0], "siphon_time": ["Siphon lasts +%s s", 1.0], "blood_cap": ["Blood shield holds +%s%% of max health", 100.0],
	"c_dash": ["Dash strikes +%s%% damage", 1.0], "c_jump": ["Air strikes +%s%% damage", 1.0], "c_slide": ["Slide strikes +%s%% damage", 1.0],
	"c_line": ["Grapple strikes +%s%% damage", 1.0], "c_shield": ["Block counters +%s%% damage", 1.0],
	"c_encore": ["Combo milestones add +%s%% damage", 1.0], "c_link": ["Spell countdown +%s s", 1.0],
	"c_prime": ["Movement strikes stay ready +%s s", 1.0],
	"dash_surge": ["Dash strikes surge +%s m", 1.0], "slide_surge": ["Slide strikes surge +%s m", 1.0],
	"slide_time": ["Slides last +%s%%", 100.0],
	"guard_pct": ["Shield guard +%s%%", 100.0], "guard_regen_pct": ["Guard recovers %s%% faster", 100.0], "bash_pct": ["Bash damage +%s%%", 100.0],
	"parry_pct": ["Perfect block window +%s%%", 100.0],
	"hook_cd_pct": ["Grapple recharges %s%% faster", 100.0], "reel_pct": ["Reel speed +%s%%", 100.0],
	"hook_range": ["+%s m grapple range", 1.0], "hook_charges": ["+%s grapple charge", 1.0],
	"spell_pct": ["Spell power +%s%%", 100.0], "spell_cd_pct": ["Spells recharge %s%% faster", 100.0],
	"socket_pct": ["Boosted socket +%s%%", 100.0],
}

const ROAD := [{"damage": 0.04}, {"max_health": 6.0}, {"stam_regen": 0.05}, {"move": 0.03}, {"speed": 0.04}, {"reach": 0.1}]

# A notable or keystone: [name, text, stats, class it needs]. With an empty text it is a plain bonus, written from
# its stats; with a text it does something of its own, under its name in snake_case (Game.perk). A class cluster's
# skills need that class's off-hand unless they say "any".
const STATUS := {
	"burn": {"small": [{"burn_pct": 0.08}, {"burn_time": 0.5}, {"burn_pct": 0.08}, {"damage": 0.04}],
		"notables": [
			["Spreading Flame", "On death, burns jump to the nearest enemy within 6 m."],
			["Kindling", "Your first hit on an enemy burns for 20% of the hit."],
			["Flashpoint", "Your hits kill burning enemies below 10% health. Not bosses."],
			["Hearthside", "In combat, stamina regenerates 20% faster within 6 m of a burning enemy."],
			["Smoulder", "Burns last twice as long."]],
		"keys": [
			["Pyre", "Burns stack, up to 3 on one enemy."],
			["Ash Walker", "Slides leave a burning strip for 2 s."],
			["Searing Crescendo", "Combo milestones burn enemies within 4 m."],
			["White Heat", "Burns deal double damage while your combo count is 5+."],
			["Conflagration", "Every second, burning enemies ignite others within 3 m. Those fires end with the first."]]},
	"poison": {"small": [{"poison_pct": 0.08}, {"poison_cap": 1.0}, {"poison_pct": 0.08}, {"damage": 0.04}],
		"notables": [
			["Virulent", "", {"poison_cap": 3.0}],
			["Festering", "Poison ticks 20% faster at full stacks."],
			["Contagion", "On death, half an enemy's poison stacks jump to the nearest enemy within 6 m."],
			["Venom Edge", "Timed hits add a poison stack."],
			["Slow Rot", "", {"poison_time": 3.0}]],
		"keys": [
			["Plague Heart", "Enemies burst on reaching full stacks: 3 stacks to all within 3 m, once every 4 s."],
			["Toxic Tempo", "+2% hit damage per poison stack on the target."],
			["Bottomless", "No limit on poison stacks."],
			["Rupture", "Your next hit kills an enemy once its remaining poison would. Not bosses."],
			["Patient Killer", "Poison ticks can crit, at your crit chance."]]},
	"chill": {"small": [{"chill_pct": 0.05}, {"chill_time": 0.5}, {"chill_pct": 0.05}, {"max_health": 6.0}],
		"notables": [
			["Deep Cold", "", {"chill_pct": 0.1}],
			["Brittle Bones", "Your hits kill frozen enemies below 20% health. Not bosses."],
			["Hoarfrost", "", {"chill_time": 1.0}],
			["Frostbite", "Dodge counters deal +10% to chilled enemies."],
			["Rime Step", "Dashing through chilled enemies chills them again."]],
		"keys": [
			["Permafrost", "Freezes last 0.4 s longer and need 2 fewer chills."],
			["Avalanche", "Chilled enemies that die chill others within 4 m."],
			["Glacier Heart", "Perfect blocks freeze chilled attackers.", {}, "guardian"],
			["Shatter", "Enemies that die frozen burst for 20% of their max health within 4 m."],
			["Absolute Zero", "Freezes last 2 s or until your next hit, which deals double damage."],
			["Cold Blooded", "Deal 20% more to chilled enemies and take 20% less from them."]]},
	"charge": {"small": [{"shock_pct": 0.08}, {"shock_time": 0.5}, {"shock_pct": 0.08}, {"speed": 0.04}],
		"notables": [
			["Long Arc", "", {"arc_range": 1.5}],
			["Static Build", "", {"shock_time": 2.0}],
			["Jolt", "", {"shock_pct": 0.2}],
			["Live Wire", "Dash strikes shock."],
			["Spark Gap", "Arcs can jump to 1 unshocked enemy."]],
		"keys": [
			["Storm Herald", "Flawless hits arc to all shocked enemies within 6 m for 40% of the hit."],
			["Capacitor", "Shocked enemies store 10% of your hits and release it within 4 m on death."],
			["Overcharge", "Unlimited arc jumps, each dealing 20% more."],
			["Live Current", "Dashes on the beat shock enemies you pass and give arcs +50% damage for 3 s."],
			["Closed Circuit", "With no other shocked enemy in range, arcs hit the same one again for 60%."]]},
	"crit": {"small": [{"expose_time": 0.3}, {"crit": 0.03}, {"crit_mult": 0.1}, {"reach": 0.1}],
		"notables": [
			["Open Guard", "", {"expose_time": 0.5}],
			["Read the Gap", "A Flawless hit on an exposed enemy also exposes the nearest other one within 6 m for 2 s."],
			["Seam Finder", "Dodge counters expose for 1 s."],
			["Cruel Angle", "+10% crit chance against exposed enemies."],
			["Pressure", "Killing blows on exposed enemies refund 1 stamina."]],
		"keys": [
			["Executioner", "Your hits kill exposed enemies below 15% health. Not bosses."],
			["Unmasked", "Exposing has no cooldown while your combo count is 5+."],
			["Kill Window", "Enemies take double damage in their first second exposed."],
			["Killer Instinct", "Each crit in a combo gives its later crits +15%."],
			["Marked Prey", "An enemy exposed by a Flawless hit stays exposed until it dies or you expose another."]]},
	"blood": {"small": [{"siphon_pct": 0.08}, {"blood_cap": 0.05}, {"siphon_pct": 0.08}, {"max_health": 6.0}],
		"notables": [
			["Deep Vein", "", {"blood_cap": 0.1}],
			["Bloodletting", "Siphon ticks 25% faster."],
			["Red Tide", "Slide strikes siphon."],
			["Clotting", "Blood shield fades half as fast."],
			["Thin Blood", "", {"siphon_time": 2.0}],
			["Bloodthirst", "", {"heal_on_kill": 3.0}]],
		"keys": [
			["Hemorrhage", "Hits deal +10% to siphoned enemies, +30% while you have a blood shield."],
			["Sanguine Crescendo", "Combo milestones siphon enemies within 4 m."],
			["Blood Pact", "Blood shield can hold up to your full max health."],
			["Blood Frenzy", "Killing a siphoned enemy gives weapon hits +40% damage for 5 s."],
			["Bursting Heart", "When a hit breaks your blood shield, it deals 3x its cap within 5 m."]]},
}

const CLASSES := {
	"guardian": {"name": "Guardian", "ang": -90.0,
		"small": [{"max_health": 6.0}, {"guard_pct": 0.1}, {"bash_pct": 0.1}, {"guard_regen_pct": 0.1}],
		"notables": [
			["Tight Window", "", {"parry_pct": 0.4}],
			["Shoulder Check", "Bashes knock enemies about 2 m further."],
			["Second Wind", "Perfect blocks refund 1 stamina."],
			["Iron Riposte", "", {"c_shield": 25.0}],
			["Backstep", "Dash strikes out of a back dash deal +25%."],
			["Rampart", "Blocked projectiles fly back at 50% damage."]],
		"keys": [
			["Bastion", "Holding block for 1 s makes the next block perfect."],
			["Aegis Strike", "Killing blows shield bash all enemies within 3 m."],
			["Unbroken Line", "Counters after a perfect block add 1 more to your combo count."],
			["Last Stand", "Once per floor, survive a killing blow at 1 health and heal 30% over 3 s.", {}, "any"],
			["Retribution", "Perfect blocks deal 5x the stopped damage back."],
			["Iron Colossus", "Double guard, and bashes hit as hard as your weapon.", {"guard_pct": 1.0}]]},
	"grappler": {"name": "Grappler", "ang": 30.0,
		"small": [{"hook_cd_pct": 0.08}, {"reel_pct": 0.08}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Reel Strike", "", {"c_line": 20.0}],
			["Free Zip", "Zipping to a wall refunds half a grapple charge."],
			["Extra Hook", "", {"hook_charges": 1.0}],
			["Slingshot", "Jumping off mid-reel launches you 30% further."],
			["Catch Breath", "Hooking an enemy refunds 0.5 stamina."],
			["Long Line", "", {"hook_range": 3.0}]],
		"keys": [
			["Anchor Point", "Grapple strikes add 1 more to your combo count."],
			["Chain Gang", "Hooking an enemy also drags in others within 3 m of it."],
			["Swing Weight", "Grapple strikes deal +2% per m/s of your speed."],
			["Meat Hook", "Hooked enemies take +40% damage for 4 s."],
			["Wrecking Ball", "Enemies you pull crash into others for a full normal hit each. So do you when you zip."],
			["Chain Reaction", "Grapple strike kills refund every grapple charge."]]},
	"arcanist": {"name": "Arcanist", "ang": 150.0,
		"small": [{"spell_pct": 0.06}, {"spell_cd_pct": 0.06}, {"c_link": 0.1}, {"max_health": 6.0}],
		"notables": [
			["Echo Bolt", "Arcane Bolts that kill split in two."],
			["Spell Link", "", {"c_link": 0.3}],
			["Ward Strike", "Ward soaking a hit primes a counter."],
			["Blink Edge", "Blink cuts enemies along its path."],
			["Focused Socket", "", {"socket_pct": 0.1}],
			["Overflow", "Kills restore 1 more spell charge."]],
		"keys": [
			["Spellblade", "Weapon hits deal full damage instead of 80%, and +30% for 3 s after a spell."],
			["Resonant Staff", "Spells cast off a movement add 1 to your combo count."],
			["Twin Cast", "Attack spells cast off a movement fire twice."],
			["Open Channel", "Flawless hits make your next spell free."],
			["Grand Finale", "Killing blows fire 3 free Arcane Bolts at nearby enemies at 40% power."],
			["Arcane Weave", "Flawless hits fire a free Arcane Bolt at 40% power."]]},
}

const MOVES := {
	"dash": {"name": "Dash", "small": [{"c_dash": 8.0}, {"dash_surge": 0.3}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Piercing Dash", "Dash strikes also hit the next enemy within 3 m behind."],
			["Long Lunge", "", {"dash_surge": 1.0}],
			["Afterimage", "Timed dash strikes hit again 0.3 s later at 40%."],
			["Slipstream", "Dash dodges heal 5 and give half a stamina bar on top of the refund."],
			["Ghost Step", "Dashing through an attack makes you immune for 0.5 s."],
			["Running Start", "Dash strikes that open a combo deal +40%."]],
		"keys": [
			["Double Dash", "+1 stamina bar, and dash twice in the air.", {"stam_max": 1.0}],
			["Blade Rush", "Dash strikes add 1 more to your combo count, and each in a combo deals 20% more than the last, up to +100%."],
			["Blitz", "Dashes on the beat cut enemies you pass for 60% of a normal hit."],
			["Phantom", "Dash twice as far, passing through enemies."],
			["Razor's Edge", "Dodge counters deal double damage."]]},
	"jump": {"name": "Jump", "small": [{"c_jump": 8.0}, {"jump": 0.05}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Hang Time", "Air strikes hold you in the air for 0.3 s."],
			["Meteor Strike", "Look down mid-air and attack to slam the ground, harder from higher up."],
			["High Pogo", "The spear's down stab bounces you 30% higher."],
			["Wind Shear", "Air strikes also deal 50% within 2 m of the target."],
			["Stomp", "Landing on an enemy deals 60% of a normal hit and bounces you off."],
			["Light Landing", "Landing within 1 s of an air strike refunds half a stamina bar."]],
		"keys": [
			["Air Jump", "+1 mid-air jump, restored when you land or hit an enemy."],
			["Skyfall", "Killing blows in the air send out a shockwave for 60% of the hit within 4 m."],
			["Sky Dancer", "Fall slowly. Each hit in the air deals 15% more than the last, up to +60%, until you land."],
			["Earthshaker", "Landing a jump deals 50% of a normal hit within 3 m."],
			["Never Land", "Timed air strike hits refill all your stamina."]]},
	"slide": {"name": "Slide", "small": [{"c_slide": 8.0}, {"slide_surge": 0.3}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Long Slide", "", {"slide_time": 0.3}],
			["Sweeping Slide", "Slide strikes hit every enemy in reach within 120°."],
			["Low Profile", "Sliding under attacks counts as a dodge 0.1 s longer."],
			["Undertow", "Slide strikes pull enemies toward you."],
			["Grit", "Take 30% less damage while sliding."],
			["Low Blow", "Slide strikes deal +30% to enemies under a third of their health."]],
		"keys": [
			["Ground Skimmer", "Slide jumps are 20% faster and keep their speed on landing."],
			["Riptide", "After a slide strike, your next timed click is a dash strike."],
			["Momentum Edge", "Hit harder the faster you move, up to +40% at dash speed."],
			["Perpetual Motion", "Slides don't slow down until you let go."],
			["Opening Act", "Slide strikes deal double damage to full-health enemies."]]},
}

# A milestone: every 5 combo (MeleeCombo.MILESTONE).
const COMBO_NOTABLES := [
	["Curtain Call", "Each killing blow gives +4% damage until the combo ends, up to +40%."],
	["Long Stride", "Combo milestones refund 1 stamina."],
	["Full Voice", "Milestones come every 4 combo instead of 5."]]
const COMBO_KEY := ["Standing Ovation", "Past 20 combo, your damage multiplier climbs twice as fast, up to x5."]
# One in front of each class's start, all different: skills for the whole run that fit any build.
const WILDCARDS := [
	["Collector", "+10% damage per different status on the enemy."],
	["Treasure Map", "Chests offer 1 more item to choose from."],
	["Well Traveled", "Small road nodes give double."],
	["Lucky Seven", "Every 7th killing blow in a combo drops an item."],
	["Steady Hands", "Once per combo, taking a hit halves it instead of ending it."],
	["Trophy Hunter", "Each elite you kill gives +3% damage for the run."],
	["Overkill", "Excess damage from kills hits the nearest enemy within 6 m."],
	["Variety Show", "Each different movement attack in a combo gives the rest of it +12%."],
	["Prodigy", "+2 extra points per level."],
	["Full Strength", "+25% damage at full health."]]

# A Fusion for every two statuses (Drayton, Dec 21 2026: they replaced reactions, which came free with any two
# statuses). The three pairs side by side on the outer edge, with no class skills between them, are this run's.
const FUSIONS := {
	"burn+poison": ["Toxic Flare", "Poison ticks 3x as fast on burning enemies."],
	"burn+chill": ["Steam Burst", "A burning enemy that freezes deals its remaining burn at once to itself and all within 4 m."],
	"burn+charge": ["Firestorm", "Arcs from burning enemies pass their full burn to every enemy they reach."],
	"burn+crit": ["Melting Point", "Enemies that burn for 3 s are exposed until the fire goes out."],
	"burn+blood": ["Boiling Blood", "Burns deal +50% to siphoned enemies and fill your blood shield."],
	"poison+chill": ["Numbing Venom", "Poison never runs out on chilled enemies, and each chill adds 2 stacks."],
	"poison+charge": ["Galvanic", "Arcs that hit poisoned enemies add 3 stacks."],
	"poison+crit": ["Weak Point", "Exposing a poisoned enemy deals 3 s of its poison at once. The poison stays."],
	"poison+blood": ["Leech", "Siphon drains 20% faster per poison stack on the enemy."],
	"chill+charge": ["Superconductor", "Arcs always crit chilled enemies and deal double to frozen ones."],
	"chill+crit": ["Faultline", "Frozen enemies count as exposed and take +50% from your crits."],
	"chill+blood": ["Winter Heart", "Hits chill while you have a blood shield. Freezing an enemy fills it."],
	"charge+crit": ["Lightning Rod", "Exposing also shocks, and arcs deal double to exposed enemies."],
	"charge+blood": ["Blood Circuit", "Half your arc damage fills your blood shield."],
	"crit+blood": ["Open Vein", "Siphon drains 3x as fast on exposed enemies."]}

## Never in the same cluster: with this keystone, that notable would do next to nothing.
const CLASHES := {"Conflagration": "Spreading Flame"}
const GAP_ANGS := [-30.0, 90.0, 210.0]            # the road notables between the classes, each a way out to two statuses
const GAPS := [["Hardy", "", {"max_health": 20.0}], ["Light Step", "", {"move": 0.06, "stam_regen": 0.1}], ["Keen Edge", "", {"damage": 0.1}]]
const ARC_NOTABLES := [["Heavy Hand", "", {"damage": 0.15}], ["Stout", "", {"max_health": 20.0}], ["Flurry", "", {"speed": 0.12}],
	["Deep Breath", "", {"stam_max": 1.0}], ["Long Reach", "", {"reach": 0.3}], ["Thick Skin", "", {"dmg_taken": 0.08}]]
const SOCKET_ANGS := [-54.0, -6.0, 66.0, 114.0, 186.0, 234.0]
const MOVE_ANGS := [90.0, 210.0, 330.0]
const INNER_R := 250.0
const WILD_R := 160.0
const FUSION_R := 445.0

var run_seed := 0
var player_class := ""
var nodes := {}                 # id -> node
var links: Array = []           # [a, b] pairs
var near := {}                  # id -> Array of the ids it's joined to
var labels: Array = []          # {"pos", "text", "region", "dir" (Vector2: which way the text runs from pos)}
var starts := {}                # class -> its start's id
var clusters := {}              # "dash", "burn", "guardian", "combo"... -> its node ids
var sockets: Array = []         # the statuses in SOCKET_ANGS order
var move_spots: Array = []      # the moves in MOVE_ANGS order
var wilds := {}                 # class -> the Wildcard in front of its start
var fusions: Array = []         # this run's three Fusions' ids, in GAP_ANGS order

var _roll := RandomNumberGenerator.new()     # this run's rolls
var _road := RandomNumberGenerator.new()     # the roads: the same every run
var _bag: Array = []
var _without: Array = []
var _sure: Array = []
var _statuses: Array = []
var classic := false            # everything is unlocked: the full map. Otherwise it is laid out round the sections it has (_build_around)
var sections: Array = []        # what it has of SECTIONS, and the classes this save has
var _pre := ""                  # node ids start with this in a tree laid out round its sections: the same node keeps its id in a bigger one

## What a save's tree can have besides your own class's skills (Unlocks sells them).
static var SECTIONS: Array = MOVES.keys() + ["combo", "wild"] + STATUS.keys()


## `have`: the sections and classes this save has unlocked. `without`: keystones that can't be rolled (not unlocked on this save,
## Unlocks); `sure`: ones their branch rolls for certain, as perks. `keep`: another tree's sockets, so that this one is that one grown.
func _init(tree_seed: int, cls: String, without: Array = [], sure: Array = [], have: Array = SECTIONS + CLASSES.keys(), keep: Array = []) -> void:
	_without = without
	_sure = sure
	_statuses = STATUS.keys().filter(func(st): return st in have)
	sections = have.duplicate()
	classic = (SECTIONS + CLASSES.keys()).all(func(k): return k in have)
	run_seed = tree_seed
	player_class = cls
	_roll.seed = tree_seed
	_road.seed = 6
	sockets = _shuffled(STATUS.keys(), _roll).filter(func(st): return st in have)
	if not keep.is_empty():                             # (new ones go last, so that the Fusions it had stay)
		sockets = keep.filter(func(st): return st in have) + sockets.filter(func(st): return not st in keep)
	move_spots = _shuffled(MOVES.keys(), _roll)
	if classic:
		_build()
	else:
		_build_around()


# ---------------- reading it ----------------

func start_id() -> String:
	return starts.get(player_class, "start_guardian")


## The nodes to learn to get to `id`, in order, from what's learned (`have`) or the class's start: the shortest way.
## Another class's start costs nothing and is a way through (Drayton, Dec 29 2026); it isn't in the path.
## Empty if it's learned already, a start, or can't be reached.
func path_to(id: String, have: Dictionary) -> Array:
	if not nodes.has(id) or have.has(id) or nodes[id].kind == "start":
		return []
	var prev := {start_id(): ""}
	var queue: Array = [start_id()]
	for h: String in have:
		prev[h] = ""
		queue.append(h)
	var i := 0
	while i < queue.size() and not prev.has(id):
		var at: String = queue[i]
		i += 1
		for n: String in near[at]:
			if not prev.has(n):
				prev[n] = at
				if nodes[n].kind == "start":
					queue.insert(i, n)                    # (free: as near as the node before it)
				else:
					queue.append(n)
	if not prev.has(id):
		return []
	var out: Array = []
	while id != "" and not have.has(id):
		if nodes[id].kind != "start":
			out.push_front(id)
		id = prev[id]
	return out


## Is this a start you can go on from: your own, or one beside something learned?
func start_open(id: String, have: Dictionary) -> bool:
	return nodes[id].kind == "start" and (id == start_id() or near[id].any(func(n): return have.has(n)))


## The start a way goes through between two nodes that aren't joined themselves, or "".
func start_between(a: String, b: String) -> String:
	if not b in near[a]:
		for s: String in starts.values():
			if s in near[a] and s in near[b]:
				return s
	return ""


## Joined to something learned (or the start): one point away.
func open(id: String, have: Dictionary) -> bool:
	if have.has(id) or not nodes.has(id) or nodes[id].kind == "start":
		return false
	for n: String in near[id]:
		if have.has(n) or start_open(n, have):
			return true
	return false


## Every stat those nodes give, added up: {stat: amount}, in STATS order. `roads`: what a small road node counts for
## (2 with Well Traveled).
func stat_sums(ids: Array, roads: float = 1.0) -> Dictionary:
	var sums := {}
	for id: String in ids:
		var fx: Dictionary = nodes[id].fx
		var k_road: float = roads if nodes[id].region == "basic" and nodes[id].kind == "small" else 1.0
		for k in fx:
			sums[k] = float(sums.get(k, 0.0)) + float(fx[k]) * k_road
	var out := {}
	for k in STATS:
		if sums.has(k):
			out[k] = sums[k]
	return out


static func stat_text(key: String, v: float) -> String:
	var row: Array = STATS[key]
	var n := String.num(v * float(row[1]), 2)
	if n.contains("."):
		n = n.rstrip("0").trim_suffix(".")
	var t: String = row[0] % n
	return t + "s" if key in ["stam_max", "hook_charges"] and v > 1.0 else t


func stat_lines(ids: Array, roads: float = 1.0) -> Array:
	var out: Array = []
	var sums := stat_sums(ids, roads)
	for k in sums:
		out.append(stat_text(k, sums[k]))
	return out


## Why a node would do nothing for this class ("Needs a shield"), or "".
func needs_text(id: String) -> String:
	var need: String = nodes[id].needs
	return "" if need == "" or need == player_class else "Needs %s" % CLASS_NEEDS[need]


## A skill that does something of its own, by what Game.perk calls it: [name, text, region] ([] if there is none).
static func skill_of(perk: String) -> Array:
	var groups := {"combo": COMBO_NOTABLES + [COMBO_KEY], "wild": WILDCARDS, "fusion": FUSIONS.values()}
	for st: String in STATUS:
		groups[st] = STATUS[st].notables + STATUS[st]["keys"]
	for part in [["class", CLASSES], ["move", MOVES]]:
		groups[part[0]] = []
		for k: String in part[1]:
			groups[part[0]] += part[1][k].notables + part[1][k]["keys"]
	for region: String in groups:
		for w: Array in groups[region]:
			if w[1] != "" and perk_id(w[0]) == perk:
				return [w[0], w[1], region]
	return []


## The Fusion of two statuses, whichever comes first: [name, text].
static func fusion_of(a: String, b: String) -> Array:
	return FUSIONS.get("%s+%s" % [a, b], FUSIONS.get("%s+%s" % [b, a], []))


# ---------------- building it ----------------

## The sockets that share a gap: a Fusion lies between their statuses.
func _pairs() -> Array:
	return GAP_ANGS.map(func(g): return range(6).filter(func(i): return absf(_turn(SOCKET_ANGS[i], g)) < 30.0))



static func _shuffled(from: Array, rng: RandomNumberGenerator) -> Array:
	var out := from.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return out


static func _polar(ang: float, r: float, from: Vector2 = CENTRE) -> Vector2:
	return from + Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang))) * r


func _add(pos: Vector2, kind: String, region: String, what: Array, rolled: bool = false, needs: String = "", id: String = "") -> String:
	if id == "":
		id = "n%d" % nodes.size() if classic else "%s%d" % [_pre, nodes.keys().filter(func(k): return k.begins_with(_pre)).size()]
	if what.size() > 3:
		needs = "" if what[3] == "any" else what[3]
	var fx: Dictionary = what[2] if what.size() > 2 else {}
	var title: String = what[0]
	var desc: String = what[1] if what.size() > 1 else ""
	var perk := ""
	if desc != "":
		perk = perk_id(title)      # it does something of its own
	else:
		var parts := PackedStringArray()
		for k in fx:
			parts.append(stat_text(k, fx[k]))
		desc = ", ".join(parts)
		if title == "":
			title = desc
	nodes[id] = {"pos": pos, "kind": kind, "region": region, "name": title, "desc": desc, "fx": fx, "perk": perk,
			"rolled": rolled, "needs": needs, "pair": []}
	near[id] = []
	return id


func _small(pos: Vector2, region: String, fx: Dictionary, needs: String = "") -> String:
	return _add(pos, "small", region, ["", "", fx], false, needs)


func _link(a: String, b: String) -> void:
	links.append([a, b])
	near[a].append(b)
	near[b].append(a)


## The next road node: all six stats come up before any repeats.
func _road_fx() -> Dictionary:
	if _bag.is_empty():
		_bag = _shuffled(ROAD, _road)
	return _bag.pop_back()


## `n` road nodes from a to b, in a line or (with `arc` [from angle, to angle]) along the inner ring.
func _chain(a: String, b: String, n: int, arc: Array = []) -> void:
	var prev := a
	var pa: Vector2 = nodes[a].pos
	var pb: Vector2 = nodes[b].pos
	for i in range(1, n + 1):
		var t := float(i) / (n + 1)
		var at := pa.lerp(pb, t) if arc.is_empty() else _polar(lerpf(arc[0], arc[1], t), INNER_R)
		var m := _small(at, "basic", _road_fx())
		_link(prev, m)
		prev = m
	_link(prev, b)


## A ring of nodes round a keystone. The first node faces the middle of the tree; the keystone is reached
## through the ring's notables. Returns the ring's ids, then the keystone's.
func _cluster(key: String, ang: float, r: float, radius: float, region: String, data: Dictionary, ring_n: int, needs: String = "") -> Array:
	var mid := _polar(ang, r)
	var notable_at := [2, 4] if ring_n == 6 else [2, 4, 6]
	var keys := _for_class(data["keys"], needs).filter(func(w): return not w[0] in _without)
	var bought := keys.filter(func(w): return perk_id(w[0]) in _sure)
	if not bought.is_empty():
		keys = bought
	var keystone: Array = keys[_roll.randi_range(0, keys.size() - 1)]
	var picks := _shuffled(_for_class(data.notables, needs), _roll).filter(func(w): return w[0] != CLASHES.get(keystone[0], ""))
	var ids: Array = []
	var small := 0
	for i in ring_n:
		var at := _polar(ang + 180.0 + i * 360.0 / ring_n, radius, mid)
		if i in notable_at:
			ids.append(_add(at, "notable", region, picks[notable_at.find(i)], true, needs))
		else:
			ids.append(_small(at, region, data.small[small % data.small.size()], needs if _off_hand(data.small[small % data.small.size()]) else ""))
			small += 1
	for i in ring_n:
		_link(ids[i], ids[(i + 1) % ring_n])
	var core := _add(mid, "key", region, keystone, true, needs)
	for i: int in notable_at:
		_link(ids[i], core)
	ids.append(core)
	clusters[key] = ids
	return ids


## A small class node that does nothing without that class's off-hand.
func _off_hand(fx: Dictionary) -> bool:
	for k: String in fx:
		if k in ["guard_pct", "guard_regen_pct", "bash_pct", "hook_cd_pct", "reel_pct", "spell_pct", "spell_cd_pct", "c_link"]:
			return true
	return false


## The skills that can turn up for this class: one in a status cluster that needs another class's off-hand can't.
func _for_class(from: Array, needs: String) -> Array:
	var out: Array = []
	for w: Array in from:
		if w.size() < 4 or w[3] == player_class or needs != "":
			out.append(w)
	return out


func _closest(ids: Array, to: Vector2) -> String:
	var best := ""
	var best_d := INF
	for id: String in ids:
		var d: float = (nodes[id].pos as Vector2).distance_squared_to(to)
		if d < best_d - 0.01:
			best_d = d
			best = id
	return best


static func _turn(a: float, b: float) -> float:
	return fposmod(a - b + 180.0, 360.0) - 180.0


## What combat code asks for with Game.perk: the skill's name in snake_case.
static func perk_id(title: String) -> String:
	return title.to_lower().replace(" ", "_").replace("'", "")


func _build() -> void:
	# the Combo hub: a ring of six round Standing Ovation
	var hub: Array = []
	for i in 6:
		var at := _polar(90.0 + i * 60.0, 56.0)
		hub.append(_add(at, "notable", "combo", COMBO_NOTABLES[i / 2]) if i % 2 == 1 else _small(at, "combo", {"c_encore": 1.5, "c_prime": 0.1}))
	for i in 6:
		_link(hub[i], hub[(i + 1) % 6])
	var core := _add(CENTRE, "key", "combo", COMBO_KEY)
	for i in [1, 3, 5]:
		_link(hub[i], core)
	clusters["combo"] = hub + [core]
	labels.append({"pos": CENTRE + Vector2(7, 69), "text": "Combo", "key": "combo", "region": "combo", "dir": Vector2.RIGHT})
	# the inner ring: three starts, the gap notables between them, an arc notable halfway to each
	for cid: String in CLASSES:
		starts[cid] = _add(_polar(CLASSES[cid].ang, INNER_R), "start", "class", [CLASSES[cid].name, ""], false, "", "start_" + cid)
	var gaps: Array = []
	for i in 3:
		gaps.append(_add(_polar(GAP_ANGS[i], INNER_R), "notable", "basic", GAPS[i]))
	var arc_i := 0
	for cid: String in CLASSES:
		var a: float = CLASSES[cid].ang
		for g in 3:
			var d := _turn(GAP_ANGS[g], a)
			if absf(absf(d) - 60.0) > 0.5:
				continue
			var mid := _add(_polar(a + d * 0.5, INNER_R), "notable", "basic", ARC_NOTABLES[arc_i])
			arc_i += 1
			_chain(starts[cid], mid, 3, [a, a + d * 0.5])
			_chain(mid, gaps[g], 3, [a + d * 0.5, a + d])
	# movement clusters inside the gaps: from the ring in to the Combo hub
	for i in 3:
		var mv: String = move_spots[i]
		var ang: float = MOVE_ANGS[i]
		var ids := _cluster(mv, ang, 150.0, 40.0, "move", MOVES[mv], 6)
		_chain(_closest(gaps, _polar(ang, INNER_R)), ids[3], 1)
		_chain(ids[0], _closest(hub, nodes[ids[0]].pos), 1)
		var at := _polar(ang, 150.0)
		var side := Vector2.RIGHT if ang == 330.0 else Vector2.LEFT       # beside the cluster, off the Wildcards' roads
		labels.append({"pos": at + side * 54.0, "text": MOVES[mv].name, "key": mv, "region": "move", "dir": side})
	# each class's skills, outside its start
	for cid: String in CLASSES:
		var a: float = CLASSES[cid].ang
		var ids := _cluster(cid, a, 405.0, 56.0, "class", CLASSES[cid], 8, cid)
		_chain(starts[cid], ids[0], 2)
		var out := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		labels.append({"pos": _polar(a, 405.0) + (out * 82.0 if absf(out.x) < 0.3 else Vector2(signf(out.x) * 30.0, 86.0)),
				"text": CLASSES[cid].name + " skills", "key": cid, "region": "class", "dir": Vector2.ZERO})
	# the statuses in the outer sockets, joined to a gap notable and to the class cluster beside them
	for i in 6:
		var st: String = sockets[i]
		var ang: float = SOCKET_ANGS[i]
		var ids := _cluster(st, ang, 420.0, 42.0, st, STATUS[st], 6)
		_chain(_closest(gaps, _polar(ang, INNER_R)), ids[0], 3)
		var cid := ""
		for c: String in CLASSES:
			if cid == "" or absf(_turn(CLASSES[c].ang, ang)) < absf(_turn(CLASSES[cid].ang, ang)):
				cid = c
		var ring: Array = ids.slice(0, 6)
		var theirs: Array = (clusters[cid] as Array).slice(0, 8)
		var a_best := ""
		var best_d := INF
		for id: String in ring:
			var d: float = (nodes[id].pos as Vector2).distance_squared_to(nodes[_closest(theirs, nodes[id].pos)].pos)
			if d < best_d - 0.01:
				best_d = d
				a_best = id
		var b_best := _closest(theirs, nodes[a_best].pos)
		_chain(a_best, b_best, maxi(1, int((nodes[a_best].pos as Vector2).distance_to(nodes[b_best].pos) / 34.0)))
		var out := Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)))
		labels.append({"pos": _polar(ang, 420.0 + 58.0), "text": REGION_NAMES[st], "key": st, "region": st,
				"dir": Vector2(signf(out.x), 0.0) if absf(out.x) > 0.3 else Vector2.ZERO})
	_wildcards(hub)
	_shortcuts()


## Three different Wildcards, one in front of each start, on the way to the Combo hub and the two movements beside it.
func _wildcards(hub: Array) -> void:
	var picks := _shuffled(WILDCARDS.filter(func(w): return w[0] != "Collector" or not _statuses.is_empty()), _roll)
	for cid: String in CLASSES:
		var w := _add(_polar(CLASSES[cid].ang, WILD_R), "wild", "wild", picks.pop_back(), true)
		wilds[cid] = w
		_chain(starts[cid], w, 2)
		_chain(w, _closest(hub, nodes[w].pos), 2)
		for i in 3:
			if absf(_turn(MOVE_ANGS[i], CLASSES[cid].ang)) < 90.0:
				_chain(w, _closest((clusters[move_spots[i]] as Array).slice(0, 6), nodes[w].pos), 1)


## Ways through the outer pockets: from the ring's arc notables to the status beside each, and the three Fusions between
## the statuses that share a gap.
func _shortcuts() -> void:
	var arcs: Array = nodes.keys().filter(func(id): return nodes[id].kind == "notable" and nodes[id].region == "basic" \
			and ARC_NOTABLES.any(func(w): return w[0] == nodes[id].name))
	for i in 6:
		var arc := _closest(arcs, _polar(SOCKET_ANGS[i], 420.0))
		_chain(arc, _closest((clusters[sockets[i]] as Array).slice(0, 6), nodes[arc].pos), 2)
	var pairs := _pairs()
	for i in 3:
		var g: float = GAP_ANGS[i]
		var pair: Array = pairs[i].map(func(k): return sockets[k])
		var f := _add(_polar(g, FUSION_R), "fusion", "fusion", fusion_of(pair[0], pair[1]), true)
		nodes[f].pair = pair
		fusions.append(f)
		for st: String in pair:
			_chain(f, _closest((clusters[st] as Array).slice(0, 6), nodes[f].pos), 2)


# ---------------- a tree with only some of its sections ----------------

const STEP := 32.0              # from one road node to the next, about
const HALF := {"start": 17.0, "notable": 5.0, "wild": 10.0, "fusion": 9.0}      # how far a node reaches into its road
const RING_GAP := 185.0         # between the middles of two neighbouring sections, at least
const FIRST_R := 152.0          # from your start to a section's middle, at least
const OUTER_GAP := 168.0        # from the inner ring to the statuses, once there are two rings
const ONE_RING := 7             # sections that go in one ring

## Your start in the middle and every section this save has as a petal round it, evenly spread, so that the tree has a whole shape at any
## size (Drayton, Dec 29 2026: "the skill tree shape needs to adapt more to keep it looking good"). Neighbours are joined by a road
## notable, or by their Fusion when both are statuses of a pair. With many sections the statuses move out to a second ring.
func _build_around() -> void:
	_pre = "start_"
	var me := _add(CENTRE, "start", "class", [CLASSES[player_class].name, ""], false, "", "start_" + player_class)
	starts[player_class] = me
	var others: Array = (move_spots + ["wild", "combo"]).filter(func(k): return k in sections)
	var two: bool = sockets.size() >= 3 and 1 + others.size() + sockets.size() > ONE_RING
	var ring: Array = [player_class] + others
	if not two:                                         # your class at the top, the statuses together at the bottom
		var half := ceili(others.size() * 0.5)
		ring = [player_class] + others.slice(0, half) + sockets + others.slice(half)
	var n := ring.size()
	var r := maxf(FIRST_R, RING_GAP * 0.5 / sin(PI / maxi(n, 2)))
	var turn := 90.0 if n == 2 and not two else 360.0 / n
	var first := -135.0 if n == 2 and not two else -90.0
	var roads := _shuffled(GAPS + ARC_NOTABLES, _road)
	for i in n:
		_petal(ring[i], first + turn * i, r)
	for i in n:
		_pre = "way_%s_" % ring[i]
		_run(me, _closest(_ring_of(ring[i]), CENTRE))
	if n > 2 or n == 2 and not two:
		for i in (n if n > 2 else 1):
			_between(ring[i], ring[(i + 1) % n], first + turn * i, turn, r, roads)
	if not two:
		return
	var inside: Array = nodes.keys()
	var out_r := r + OUTER_GAP
	var m := sockets.size()
	turn = 360.0 / m
	first = -90.0 + turn * 0.5
	for i in m:
		_petal(sockets[i], first + turn * i, out_r)
	for i in m:
		_pre = "way_%s_" % sockets[i]
		var door: String = clusters[sockets[i]][0]
		_run(_closest(inside.filter(func(id): return nodes[id].kind in ["small", "notable"]), nodes[door].pos), door)
	for i in m:
		_between(sockets[i], sockets[(i + 1) % m], first + turn * i, turn, out_r, roads)


## One section, `r` out from your start. Its skills are rolled on their own, so that they stay when the tree gets another section.
func _petal(key: String, ang: float, r: float) -> void:
	_pre = key + "_"
	_roll.seed = hash([run_seed, key])
	var wide := 42.0
	var region := key
	var text: String = REGION_NAMES.get(key, "")
	if CLASSES.has(key):
		wide = 56.0
		region = "class"
		text = CLASSES[key].name + " skills"
		_cluster(key, ang, r, wide, region, CLASSES[key], 8, key)
	elif MOVES.has(key):
		region = "move"
		text = MOVES[key].name
		_cluster(key, ang, r, wide, region, MOVES[key], 6)
	elif STATUS.has(key):
		_cluster(key, ang, r, wide, region, STATUS[key], 6)
	elif key == "combo":
		_combo_petal(_polar(ang, r), ang, wide)
	else:
		wide = 50.0
		text = "Wildcards"
		_wild_petal(_polar(ang, r), ang, wide)
	var out := Vector2.from_angle(deg_to_rad(ang))
	labels.append({"pos": _polar(ang, r + wide + (30.0 if absf(out.x) < 0.3 else 18.0)), "text": text, "key": key, "region": region,
			"dir": Vector2(signf(out.x), 0.0) if absf(out.x) > 0.3 else Vector2.ZERO})


func _combo_petal(mid: Vector2, ang: float, wide: float) -> void:
	var ids: Array = []
	for i in 6:
		var at := _polar(ang + 180.0 + i * 60.0, wide, mid)
		ids.append(_add(at, "notable", "combo", COMBO_NOTABLES[i / 2]) if i % 2 == 1 else _small(at, "combo", {"c_encore": 1.5, "c_prime": 0.1}))
	for i in 6:
		_link(ids[i], ids[(i + 1) % 6])
	var core := _add(mid, "key", "combo", COMBO_KEY)
	for i in [1, 3, 5]:
		_link(ids[i], core)
	clusters["combo"] = ids + [core]


## Three of the Wildcards on a ring of road nodes.
func _wild_petal(mid: Vector2, ang: float, wide: float) -> void:
	var picks := _shuffled(WILDCARDS.filter(func(w): return w[0] != "Collector" or not _statuses.is_empty()), _roll)
	var ids: Array = []
	for i in 8:
		var at := _polar(ang + 180.0 + i * 45.0, wide, mid)
		ids.append(_add(at, "wild", "wild", picks.pop_back(), true) if i in [2, 4, 6] else _small(at, "basic", _road_fx()))
	for i in 8:
		_link(ids[i], ids[(i + 1) % 8])
	wilds[player_class] = ids[4]
	clusters["wild"] = ids


## A section's ring, without the keystone inside it.
func _ring_of(key: String) -> Array:
	return clusters[key] if key == "wild" else (clusters[key] as Array).slice(0, -1)


## A straight road with as many nodes as it has room for, evenly spread over what shows between its ends.
func _run(a: String, b: String) -> void:
	var from: Vector2 = nodes[a].pos
	var to: Vector2 = nodes[b].pos
	var dir := from.direction_to(to)
	from += dir * float(HALF.get(nodes[a].kind, 0.0))
	to -= dir * float(HALF.get(nodes[b].kind, 0.0))
	var n := maxi(1, roundi(from.distance_to(to) / STEP) - 1)
	var prev := a
	for i in n:
		var m := _small(from.lerp(to, float(i + 1) / (n + 1)), "basic", _road_fx())
		_link(prev, m)
		prev = m
	_link(prev, b)


## The way from one section to the next, along their circle: a road notable halfway (none left: a plain node), or the Fusion of a pair.
func _between(a: String, b: String, ang: float, turn: float, r: float, roads: Array) -> void:
	_pre = "road_%s_%s_" % [a, b]
	var mid := _polar(ang + turn * 0.5, r)
	var at := sockets.find(a)
	var hub := ""
	if at >= 0 and at % 2 == 0 and sockets.find(b) == at + 1:
		hub = _add(mid, "fusion", "fusion", fusion_of(a, b), true)
		nodes[hub].pair = [a, b]
		fusions.append(hub)
	elif roads.is_empty():
		hub = _small(mid, "basic", _road_fx())
	else:
		hub = _add(mid, "notable", "basic", roads.pop_back())
	for side: String in [a, b]:
		_run(hub, _closest(_ring_of(side), mid))
