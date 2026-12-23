extends RefCounted
## One run's skill tree (Drayton, Dec 21 2026; notes/items.md "Skill tree"): Path of Exile style, about 250 nodes.
## Each class starts in its own place on the inner ring. The same every run: the roads (small stat nodes and road
## notables) and the Encore hub in the middle. Rolled from the run's seed: which class, status and movement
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
	"basic": Color("b8aa88"), "class": Color("e6e9f2"), "move": Color("9ee6ff"), "encore": Color("ffb3db"),
	"burn": Color("ff8540"), "poison": Color("73d94d"), "chill": Color("8cc7ff"), "charge": Color("ffe659"),
	"crit": Color("d18cff"), "blood": Color("ff5fc4"),
	"wild": Color("ffc94d"), "fusion": Color("f4ecff"),
}
const REGION_NAMES := {"basic": "Road", "class": "Class", "move": "Movement", "encore": "Encore", "burn": "Burn",
	"poison": "Poison", "chill": "Chill", "charge": "Shock", "crit": "Exposed", "blood": "Siphon", "wild": "Wildcard", "fusion": "Fusion"}
const KIND_NAMES := {"small": "node", "notable": "notable", "key": "keystone", "wild": "", "fusion": "", "start": "start"}
const CLASS_NEEDS := {"guardian": "a shield", "grappler": "a grapple", "arcanist": "a staff"}

## Every stat a node can give: [text, what to multiply the amount by for the text]. compute_stats applies them.
const STATS := {
	"damage": ["+%s%% damage", 100.0], "max_health": ["+%s max health", 1.0], "stam_regen": ["+%s%% stamina regen", 100.0],
	"move": ["+%s%% move speed", 100.0], "speed": ["+%s%% swing speed", 100.0], "reach": ["+%s m reach", 1.0],
	"stam_max": ["+%s stamina bar", 1.0], "dmg_taken": ["Take %s%% less damage", 100.0], "jump": ["Jump %s%% higher", 100.0],
	"heal_on_kill": ["Heal %s per kill", 1.0], "crit": ["+%s%% crit chance", 100.0], "crit_mult": ["+%s%% crit damage", 100.0],
	"burn_pct": ["Burns deal +%s%%", 100.0], "burn_time": ["Burns last %s s longer", 1.0],
	"poison_pct": ["Poison deals +%s%%", 100.0], "poison_cap": ["+%s poison stack cap", 1.0], "poison_time": ["Poison lasts %s s longer", 1.0],
	"chill_pct": ["Chill slows %s%% more", 100.0], "chill_time": ["Chill lasts %s s longer", 1.0],
	"shock_pct": ["Shock arcs deal +%s%%", 100.0], "shock_time": ["Shock lasts %s s longer", 1.0], "arc_range": ["Shock arcs reach %s m further", 1.0],
	"expose_time": ["Exposed lasts %s s longer", 1.0],
	"siphon_pct": ["Siphon deals +%s%%", 100.0], "siphon_time": ["Siphon lasts %s s longer", 1.0], "blood_cap": ["Blood shield holds +%s%% of max health", 100.0],
	"c_dash": ["Dash strikes +%s%% damage", 1.0], "c_jump": ["Air strikes +%s%% damage", 1.0], "c_slide": ["Slide strikes +%s%% damage", 1.0],
	"c_line": ["Grapple strikes +%s%% damage", 1.0], "c_shield": ["Block counters +%s%% damage", 1.0],
	"c_encore": ["Each Encore loop +%s%% more damage", 1.0], "c_link": ["Spell countdown +%s s", 1.0],
	"dash_surge": ["Dash strikes surge %s m further", 1.0], "slide_surge": ["Slide strikes surge %s m further", 1.0],
	"slide_time": ["Slides last %s%% longer", 100.0],
	"guard_pct": ["Shield guard +%s%%", 100.0], "guard_regen_pct": ["Guard recovers %s%% faster", 100.0], "bash_pct": ["Bash damage +%s%%", 100.0],
	"parry_pct": ["Perfect block window %s%% longer", 100.0],
	"hook_cd_pct": ["Grapple recharges %s%% faster", 100.0], "reel_pct": ["Reel speed +%s%%", 100.0],
	"hook_range": ["+%s m grapple range", 1.0], "hook_charges": ["+%s grapple charge", 1.0],
	"spell_pct": ["Spell power +%s%%", 100.0], "spell_cd_pct": ["Spells recharge %s%% faster", 100.0],
	"socket_pct": ["The staff's boosted socket +%s%%", 100.0],
}

const ROAD := [{"damage": 0.04}, {"max_health": 6.0}, {"stam_regen": 0.05}, {"move": 0.03}, {"speed": 0.04}, {"reach": 0.1}]

# A notable or keystone: [name, text, stats, class it needs]. With an empty text it is a plain bonus, written from
# its stats; with a text it does something of its own, under its name in snake_case (Game.perk). A class cluster's
# skills need that class's off-hand unless they say "any".
const STATUS := {
	"burn": {"small": [{"burn_pct": 0.08}, {"burn_time": 0.5}, {"burn_pct": 0.08}, {"damage": 0.04}],
		"notables": [
			["Spreading Flame", "A burning enemy that dies passes its burn to the nearest enemy within 6 m."],
			["Kindling", "Your first hit on each enemy burns it for 20% of the hit."],
			["Flashpoint", "Finishers deal +20% to burning enemies."],
			["Hearthside", "Stamina regenerates 20% faster while an enemy within 6 m is burning."],
			["Smoulder", "Burns last twice as long."]],
		"keys": [
			["Pyre", "Burns stop replacing each other: up to 3 burn on one enemy at once."],
			["Ash Walker", "Your slides leave a burning strip for 2 s."],
			["Searing Encore", "Each Encore loop sets every enemy within 4 m burning."],
			["White Heat", "Your burns deal double damage while your streak is 5 or more."],
			["Conflagration", "Every second, a burning enemy sets fire to every enemy within 3 m. The new fires end when the first one does."]]},
	"poison": {"small": [{"poison_pct": 0.08}, {"poison_cap": 1.0}, {"poison_pct": 0.08}, {"damage": 0.04}],
		"notables": [
			["Virulent", "", {"poison_cap": 3.0}],
			["Festering", "Poison ticks 20% faster on enemies at full stacks."],
			["Contagion", "A poisoned enemy that dies passes half its stacks to the nearest enemy within 6 m."],
			["Venom Edge", "Timed hits add a poison stack."],
			["Slow Rot", "", {"poison_time": 3.0}]],
		"keys": [
			["Plague Heart", "An enemy that reaches full stacks bursts: 3 stacks to everything within 3 m, once every 4 s."],
			["Toxic Tempo", "Each poison stack on your target gives your hits +2% damage."],
			["Bottomless", "Poison has no stack limit."],
			["Rupture", "Flawless finishers deal all the poison damage an enemy has left at once, and the poison stays on it."],
			["Patient Killer", "Poison ticks can crit, at your crit chance."]]},
	"chill": {"small": [{"chill_pct": 0.05}, {"chill_time": 0.5}, {"chill_pct": 0.05}, {"max_health": 6.0}],
		"notables": [
			["Deep Cold", "", {"chill_pct": 0.1}],
			["Brittle Bones", "Frozen enemies take +30% from finishers."],
			["Hoarfrost", "", {"chill_time": 1.0}],
			["Frostbite", "Chilled enemies take +10% from dodge counters."],
			["Rime Step", "Dashing through a chilled enemy chills it again."]],
		"keys": [
			["Permafrost", "Freezes last 0.4 s longer and need two chills fewer."],
			["Avalanche", "A chilled enemy that dies chills every enemy within 4 m."],
			["Glacier Heart", "A perfect block freezes an attacker that is already chilled.", {}, "guardian"],
			["Shatter", "An enemy that dies frozen bursts for 20% of its max health to everything within 4 m."],
			["Absolute Zero", "Freezes last 2 s, or until you hit the enemy. That hit deals double damage."],
			["Cold Blooded", "You deal 20% more to chilled enemies, and they deal 20% less to you."]]},
	"charge": {"small": [{"shock_pct": 0.08}, {"shock_time": 0.5}, {"shock_pct": 0.08}, {"speed": 0.04}],
		"notables": [
			["Long Arc", "", {"arc_range": 1.5}],
			["Static Build", "", {"shock_time": 2.0}],
			["Jolt", "", {"shock_pct": 0.2}],
			["Live Wire", "Dash strikes shock what they hit."],
			["Spark Gap", "Arcs can jump to one unshocked enemy."]],
		"keys": [
			["Storm Herald", "Flawless hits arc to every shocked enemy within 6 m for 40% of the hit."],
			["Capacitor", "Shocked enemies store 10% of your hits and release it on everything within 4 m when they die."],
			["Overcharge", "Arcs have no jump limit and gain 20% damage with every jump."],
			["Live Current", "A dash on the beat shocks every enemy you pass, and your arcs deal 50% more for 3 s."],
			["Closed Circuit", "With no other shocked enemy in range, an arc strikes the same enemy again for 60%."]]},
	"crit": {"small": [{"expose_time": 0.3}, {"crit": 0.03}, {"crit_mult": 0.1}, {"reach": 0.1}],
		"notables": [
			["Open Guard", "", {"expose_time": 0.5}],
			["Read the Gap", "Flawless hits on exposed enemies deal +25%."],
			["Seam Finder", "Dodge counters expose for 1 s."],
			["Cruel Angle", "+10% crit chance against exposed enemies."],
			["Pressure", "Finishers on exposed enemies refund 1 stamina."]],
		"keys": [
			["Executioner", "Finishers on exposed enemies always crit, and those crits deal 50% more."],
			["Unmasked", "Exposing an enemy has no cooldown while your streak is 5 or more."],
			["Kill Window", "Enemies take double damage for the first second they're exposed."],
			["Killer Instinct", "Each crit in a string makes your later crits in it deal 15% more."],
			["Marked Prey", "An enemy you expose with a Flawless hit stays exposed until it dies or you expose another one."]]},
	"blood": {"small": [{"siphon_pct": 0.08}, {"blood_cap": 0.05}, {"siphon_pct": 0.08}, {"max_health": 6.0}],
		"notables": [
			["Deep Vein", "", {"blood_cap": 0.1}],
			["Bloodletting", "Siphon ticks 25% faster."],
			["Red Tide", "Slide strikes siphon."],
			["Clotting", "The blood shield fades half as fast."],
			["Thin Blood", "", {"siphon_time": 2.0}],
			["Bloodthirst", "", {"heal_on_kill": 3.0}]],
		"keys": [
			["Hemorrhage", "Siphoned enemies take +10% from your hits, +30% while your blood shield is up."],
			["Sanguine Encore", "Each Encore loop siphons every enemy within 4 m."],
			["Blood Pact", "Your blood shield can hold as much as your full max health."],
			["Blood Frenzy", "Killing a siphoned enemy gives your weapon hits +40% damage for 5 s."],
			["Bursting Heart", "When a hit breaks your blood shield, it deals 3 times what the shield could hold to everything within 5 m."]]},
}

const CLASSES := {
	"guardian": {"name": "Guardian", "ang": -90.0,
		"small": [{"max_health": 6.0}, {"guard_pct": 0.1}, {"bash_pct": 0.1}, {"guard_regen_pct": 0.1}],
		"notables": [
			["Tight Window", "", {"parry_pct": 0.4}],
			["Shoulder Check", "Bashes knock enemies about 2 m further."],
			["Second Wind", "Perfect blocks refund 1 stamina."],
			["Iron Riposte", "", {"c_shield": 25.0}],
			["Backstep", "A dash strike out of a back dash deals +25%."],
			["Rampart", "Projectiles you block fly back at 50% damage."]],
		"keys": [
			["Bastion", "Holding block for 1 s makes your next block perfect."],
			["Aegis Strike", "Your shield stays up through a finisher's follow-through. Blocking a hit that way doubles your next finisher."],
			["Unbroken Line", "A perfect block counts as a move for Full Circle."],
			["Last Stand", "Once per floor, a killing blow leaves you at 1 health instead, and you heal 30% over 3 s.", {}, "any"],
			["Retribution", "A perfect block deals 5 times the damage it stopped back to the attacker."],
			["Iron Colossus", "Your guard doubles, and bashes hit as hard as your weapon.", {"guard_pct": 1.0}]]},
	"grappler": {"name": "Grappler", "ang": 30.0,
		"small": [{"hook_cd_pct": 0.08}, {"reel_pct": 0.08}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Reel Strike", "", {"c_line": 20.0}],
			["Free Zip", "Zipping to a wall gives back half a grapple charge."],
			["Extra Hook", "", {"hook_charges": 1.0}],
			["Slingshot", "Jumping off mid-reel launches you 30% further."],
			["Catch Breath", "Hooking an enemy refunds 0.5 stamina."],
			["Long Line", "", {"hook_range": 3.0}]],
		"keys": [
			["Anchor Point", "A grapple strike counts as a dash and a jump for Full Circle."],
			["Chain Gang", "Hooking an enemy also drags in enemies within 3 m of it."],
			["Swing Weight", "Grapple strikes deal +2% for every m/s you're moving."],
			["Meat Hook", "Enemies you hook take 40% more damage for 4 s."],
			["Wrecking Ball", "An enemy you pull crashes into the others on its way, and so do you when you zip. Each takes a full normal hit."],
			["Chain Reaction", "Killing an enemy with a grapple strike gives back every grapple charge."]]},
	"arcanist": {"name": "Arcanist", "ang": 150.0,
		"small": [{"spell_pct": 0.06}, {"spell_cd_pct": 0.06}, {"c_link": 0.1}, {"max_health": 6.0}],
		"notables": [
			["Echo Bolt", "An Arcane Bolt that kills splits in two."],
			["Spell Link", "", {"c_link": 0.3}],
			["Ward Strike", "Ward soaking a hit primes a counter."],
			["Blink Edge", "Blink cuts every enemy along its path."],
			["Focused Socket", "", {"socket_pct": 0.1}],
			["Overflow", "Kills restore one more spell charge."]],
		"keys": [
			["Spellblade", "Weapon hits deal full damage instead of 80%, and +30% for 3 s after a spell."],
			["Resonant Staff", "Spells cast off a movement count as a link in the string."],
			["Twin Cast", "Attack spells cast off a movement fire twice."],
			["Open Channel", "A Flawless hit makes your next spell free."],
			["Grand Finale", "The first spell you cast after a timed finisher is twice as strong."],
			["Arcane Weave", "Every Flawless hit also fires a free Arcane Bolt at 40% power."]]},
}

const MOVES := {
	"dash": {"name": "Dash", "small": [{"c_dash": 8.0}, {"dash_surge": 0.3}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Piercing Dash", "Dash strikes go through: the next enemy within 3 m behind takes the hit too."],
			["Long Lunge", "", {"dash_surge": 1.0}],
			["Afterimage", "A timed dash strike hits again 0.3 s later at 40%."],
			["Slipstream", "Dodging an attack with a dash heals you for 5 and gives half a stamina bar on top of the dash."],
			["Ghost Step", "After you dash through an attack, nothing can hurt you for half a second."],
			["Running Start", "A dash strike that opens a string deals +40%."]],
		"keys": [
			["Double Dash", "One more stamina bar, and dash twice in the air.", {"stam_max": 1.0}],
			["Blade Rush", "Dash strikes add one more link to the streak, and each one in a string deals 20% more than the last."],
			["Blitz", "A dash on the beat cuts every enemy it passes for 60% of a normal hit."],
			["Phantom", "You dash twice as far and pass through enemies."],
			["Razor's Edge", "Dodge counters deal double damage."]]},
	"jump": {"name": "Jump", "small": [{"c_jump": 8.0}, {"jump": 0.05}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Hang Time", "Air strikes hold you in the air for 0.3 s."],
			["Meteor Strike", "Look down mid-air and attack to slam the ground, harder the higher you fell from."],
			["High Pogo", "Down strikes bounce you 30% higher."],
			["Wind Shear", "Air strikes also hit everything within 2 m of the target for 50%."],
			["Stomp", "Landing on an enemy hits it for 60% of a normal hit and bounces you off."],
			["Light Landing", "Landing within 1 s of an air strike gives back half a stamina bar."]],
		"keys": [
			["Air Jump", "Jump once more in mid-air. It comes back when you land or hit an enemy."],
			["Skyfall", "Air finishers send out a shockwave: 60% of the hit to everything within 4 m."],
			["Sky Dancer", "You fall slowly, and each hit in the air deals 15% more than the last, up to +60%, until you land."],
			["Earthshaker", "Landing from a jump hits everything within 3 m for 50% of a normal hit."],
			["Never Land", "Every timed air strike that lands refills all your stamina."]]},
	"slide": {"name": "Slide", "small": [{"c_slide": 8.0}, {"slide_surge": 0.3}, {"stam_regen": 0.05}, {"move": 0.03}],
		"notables": [
			["Long Slide", "", {"slide_time": 0.3}],
			["Sweeping Slide", "Slide strikes also hit every enemy in reach within 120 degrees."],
			["Low Profile", "Sliding under an attack counts as a dodge 0.1 s longer."],
			["Undertow", "Slide strikes pull enemies toward you."],
			["Grit", "You take 30% less damage while sliding."],
			["Low Blow", "Slide strikes deal +30% to enemies under a third of their health."]],
		"keys": [
			["Ground Skimmer", "Jump out of a slide 20% faster, and your speed doesn't fade when you land."],
			["Riptide", "After a slide strike, your next timed click is a dash strike."],
			["Momentum Edge", "The faster you move, the harder you hit: up to +40% damage at dash speed."],
			["Perpetual Motion", "Your slides don't slow down until you let go."],
			["Opening Act", "Slide strikes deal double damage to enemies at full health."]]},
}

const ENCORE_NOTABLES := [
	["Curtain Call", "Finishers that can Encore deal +15%."],
	["Encore Stride", "Each Encore loop refunds 1 stamina."],
	["Full Voice", "A Full Circle adds 3 to Encore instead of 2."]]
const ENCORE_KEY := ["Standing Ovation", "Each Encore loop adds 20% to later hits instead of 10%.", {"c_encore": 10.0}]
# One in front of each class's start, all different: skills for the whole run that fit any build.
const WILDCARDS := [
	["Collector", "You deal 10% more for each different status on an enemy."],
	["Treasure Map", "Every chest offers one more item to choose from."],
	["Well Traveled", "Small road nodes give double."],
	["Lucky Seven", "Every 7th timed hit in a row counts as a finisher."],
	["Steady Hands", "Once per string, a mistimed click doesn't break it."],
	["Trophy Hunter", "Each elite you kill gives +3% damage for the rest of the run."],
	["Overkill", "Damage beyond what a kill needed hits the nearest enemy within 6 m."],
	["Variety Show", "Each different movement attack in a string makes the rest of it deal +12%."],
	["Prodigy", "You get 2 more points every time you level up."],
	["Full Strength", "You deal +25% while your health is full."]]

# A Fusion for every two statuses (Drayton, Dec 21 2026: they replaced reactions, which came free with any two
# statuses). The three pairs side by side on the outer edge, with no class skills between them, are this run's.
const FUSIONS := {
	"burn+poison": ["Toxic Flare", "Poison ticks three times as fast on burning enemies."],
	"burn+chill": ["Steam Burst", "When a burning enemy freezes, it and everything within 4 m take all its remaining burn at once."],
	"burn+charge": ["Firestorm", "Arcs from a burning enemy pass its full burn to every enemy they reach."],
	"burn+crit": ["Melting Point", "An enemy that has burned for 3 s is exposed until the fire goes out."],
	"burn+blood": ["Boiling Blood", "Burns deal 50% more to siphoned enemies and fill your blood shield."],
	"poison+chill": ["Numbing Venom", "Poison never runs out on a chilled enemy, and each chill adds 2 stacks."],
	"poison+charge": ["Galvanic", "Every arc that hits a poisoned enemy adds 3 stacks."],
	"poison+crit": ["Weak Point", "Exposing a poisoned enemy deals 3 s of its poison at once, and the poison stays on it."],
	"poison+blood": ["Leech", "Siphon drains 20% faster for each poison stack on the enemy."],
	"chill+charge": ["Superconductor", "Arcs always crit on chilled enemies and deal double to frozen ones."],
	"chill+crit": ["Faultline", "Frozen enemies count as exposed, and your crits on them deal 50% more."],
	"chill+blood": ["Winter Heart", "Your hits chill while your blood shield is up, and freezing an enemy fills the shield."],
	"charge+crit": ["Lightning Rod", "Exposing an enemy also shocks it, and arcs deal double to exposed enemies."],
	"charge+blood": ["Blood Circuit", "Half the damage your arcs deal fills your blood shield."],
	"crit+blood": ["Open Vein", "Siphon drains three times as fast on exposed enemies."]}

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
var clusters := {}              # "dash", "burn", "guardian", "encore"... -> its node ids
var sockets: Array = []         # the statuses in SOCKET_ANGS order
var move_spots: Array = []      # the moves in MOVE_ANGS order
var wilds := {}                 # class -> the Wildcard in front of its start
var fusions: Array = []         # this run's three Fusions' ids, in GAP_ANGS order

var _roll := RandomNumberGenerator.new()     # this run's rolls
var _road := RandomNumberGenerator.new()     # the roads: the same every run
var _bag: Array = []


func _init(tree_seed: int, cls: String) -> void:
	run_seed = tree_seed
	player_class = cls
	_roll.seed = tree_seed
	_road.seed = 6
	sockets = _shuffled(STATUS.keys(), _roll)
	move_spots = _shuffled(MOVES.keys(), _roll)
	_build()


# ---------------- reading it ----------------

func start_id() -> String:
	return starts.get(player_class, "start_guardian")


## The nodes to learn to get to `id`, in order, from what's learned (`have`) or the class's start: the shortest way.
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
			if not prev.has(n) and nodes[n].kind != "start":     # (other classes' starts aren't a way through)
				prev[n] = at
				queue.append(n)
	if not prev.has(id):
		return []
	var out: Array = []
	while id != "" and not have.has(id) and nodes[id].kind != "start":
		out.push_front(id)
		id = prev[id]
	return out


## Joined to something learned (or the start): one point away.
func open(id: String, have: Dictionary) -> bool:
	if have.has(id) or not nodes.has(id) or nodes[id].kind == "start":
		return false
	for n: String in near[id]:
		if have.has(n) or n == start_id():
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
	var groups := {"encore": ENCORE_NOTABLES + [ENCORE_KEY], "wild": WILDCARDS, "fusion": FUSIONS.values()}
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
		id = "n%d" % nodes.size()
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
	var keys := _for_class(data["keys"], needs)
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
	# the Encore hub: a ring of six round Standing Ovation
	var hub: Array = []
	for i in 6:
		var at := _polar(90.0 + i * 60.0, 56.0)
		hub.append(_add(at, "notable", "encore", ENCORE_NOTABLES[i / 2]) if i % 2 == 1 else _small(at, "encore", {"c_encore": 1.0}))
	for i in 6:
		_link(hub[i], hub[(i + 1) % 6])
	var core := _add(CENTRE, "key", "encore", ENCORE_KEY)
	for i in [1, 3, 5]:
		_link(hub[i], core)
	clusters["encore"] = hub + [core]
	labels.append({"pos": CENTRE + Vector2(7, 69), "text": "Encore", "region": "encore", "dir": Vector2.RIGHT})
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
	# movement clusters inside the gaps: from the ring in to Encore
	for i in 3:
		var mv: String = move_spots[i]
		var ang: float = MOVE_ANGS[i]
		var ids := _cluster(mv, ang, 150.0, 40.0, "move", MOVES[mv], 6)
		_chain(_closest(gaps, _polar(ang, INNER_R)), ids[3], 1)
		_chain(ids[0], _closest(hub, nodes[ids[0]].pos), 1)
		var at := _polar(ang, 150.0)
		var side := Vector2.RIGHT if ang == 330.0 else Vector2.LEFT       # beside the cluster, off the Wildcards' roads
		labels.append({"pos": at + side * 54.0, "text": MOVES[mv].name, "region": "move", "dir": side})
	# each class's skills, outside its start
	for cid: String in CLASSES:
		var a: float = CLASSES[cid].ang
		var ids := _cluster(cid, a, 405.0, 56.0, "class", CLASSES[cid], 8, cid)
		_chain(starts[cid], ids[0], 2)
		var out := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		labels.append({"pos": _polar(a, 405.0) + (out * 82.0 if absf(out.x) < 0.3 else Vector2(signf(out.x) * 30.0, 86.0)),
				"text": CLASSES[cid].name + " skills", "region": "class", "dir": Vector2.ZERO})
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
		labels.append({"pos": _polar(ang, 420.0 + 58.0), "text": REGION_NAMES[st], "region": st,
				"dir": Vector2(signf(out.x), 0.0) if absf(out.x) > 0.3 else Vector2.ZERO})
	_wildcards(hub)
	_shortcuts()


## Three different Wildcards, one in front of each start, on the way to Encore and the two movements beside it.
func _wildcards(hub: Array) -> void:
	var picks := _shuffled(WILDCARDS, _roll)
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
	for g: float in GAP_ANGS:
		var pair: Array = []
		for i in 6:
			if absf(_turn(SOCKET_ANGS[i], g)) < 30.0:
				pair.append(sockets[i])
		var f := _add(_polar(g, FUSION_R), "fusion", "fusion", fusion_of(pair[0], pair[1]), true)
		nodes[f].pair = pair
		fusions.append(f)
		for st: String in pair:
			_chain(f, _closest((clusters[st] as Array).slice(0, 6), nodes[f].pos), 2)
