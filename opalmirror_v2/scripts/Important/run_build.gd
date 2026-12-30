class_name RunBuild
extends RefCounted
## The gear, levels and skills a run usually has by some floor, rolled with the game's own drops and odds. For F1's boss fights
## (Game.fight_boss; Drayton, Dec 23 2026: "a way to fight against the later bosses with average gear and levels you'd have at
## the time? the levels should be automatic and should be in line with how a player might build based on their gear") and for
## sizing the floor curve (tools/qa/build_curve.gd), so both mean the same run.

const LEVELS_A_FLOOR := 1.8      # (level 10 on floor 6)
const RUNS := 7                  # rolled; the middle one by its gear's worth is the one you get
const LEAN := 2                  # statuses at most that you look for more of, from what you wear


## A run to `boss` (the floor it is on is Game.floor_num already, and a new run has begun): the middle of RUNS loot rolls, the levels
## of the floors behind you, and their points spent to suit the gear.
static func to_boss(boss: String) -> void:
	var fl := Game.floor_num
	var beyond: bool = boss in LevelTheme.ISLAND_BOSSES       # (its floor's mirror is behind you)
	var fresh: Dictionary = Game.equipped.duplicate()
	var runs: Array = []
	for i in RUNS:
		Game.equipped = fresh.duplicate()
		loot(fl if beyond else fl - 1)
		if not beyond:                                    # this floor too, up to its boss: all but the clear chest
			Game.floor_num = fl
			drops(fl)
		runs.append([score(Game.equipped, []), Game.equipped])
	Game.floor_num = fl
	runs.sort_custom(func(a, b): return a[0] < b[0])
	Game.equipped = runs[RUNS / 2][1]
	Game.boots_given = true
	Game.recalc()
	level_to(fl if beyond else fl - 1)
	learn_for_gear()
	Game.potions = Game.max_potions()
	Game.health = Game.stats.max_health


# ---------------- loot ----------------

## Every floor up to `last`, cleared: its enemies' drops, its chest and a silver clear chest. You wear what is best for you.
## `want`: the statuses you are after; null: more of those you happen to wear.
static func loot(last: int, want = null) -> void:
	for f in range(1, last + 1):
		Game.floor_num = f
		drops(f, want)
		take(range(3).map(func(_i): return at_least(f, 1)), want)


## A floor's enemies and its chest.
static func drops(f: int, want = null) -> void:
	for i in mini(3 + f * 2, 22):
		var elite: bool = randf() < Game.elite_chance()
		if elite and (Game.tree_rules or randf() < ItemDB.PartFX.ELITE_DROP) or randf() < (0.12 if Game.tree_rules else ItemDB.PartFX.DROP):
			take([ItemDB.roll_part(f, 0.6 if elite else 0.0)], want)
	take([ItemDB.roll_part(f, 0.6), ItemDB.roll_part(f, 0.6)], want)


static func at_least(f: int, rarity: int) -> Dictionary:
	for i in 40:
		var it: Dictionary = ItemDB.roll_part(f, 1.0)
		if it.rarity >= rarity:
			return it
	return ItemDB.roll_part(f, 1.0)


## Wear the best of these if it beats what's on.
static func take(items: Array, want = null) -> void:
	var after: Array = leaning().slice(0, LEAN) if want == null else want
	var best: Dictionary = {}
	var best_by := 0.0
	for it: Dictionary in items:
		var slot: String = Game.slot_for(it)
		if slot == "":
			continue
		var kit: Dictionary = Game.equipped.duplicate()
		var was := score(kit, after)
		kit[slot] = it
		var by := score(kit, after) - was
		if by > best_by:
			best_by = by
			best = it
	if not best.is_empty():
		Game.note_part(best)
		Game.equipped[Game.slot_for(best)] = best
		Game.recalc()


## What a kit is worth to someone after these statuses.
static func score(kit: Dictionary, want: Array) -> float:
	var st: Dictionary = ItemDB.compute_stats(kit, Game.boons)
	var s: float = float(st.damage) * float(st.attack_speed) * (1.0 + float(st.crit) * (float(st.crit_mult) - 1.0)) + float(st.max_health) * 0.1 + float(st.armor) * 0.3
	for slot in kit:
		if kit[slot] != null:
			s += float(kit[slot].rarity) * (1.5 if Game.tree_rules else 6.0)
	for th in want:
		var fed := false
		for slot in kit:
			var r: Dictionary = ItemDB.item_roles(kit[slot]).get(th, {})
			fed = fed or r.has("source")
			s += 2.0 * int(r.has("source")) + 2.0 * int(r.has("boost")) + 5.0 * int(r.has("payoff"))
		s += 8.0 if fed else 0.0
	return s


## The statuses your gear causes, the most invested in first. (A bonus to one that nothing you wear causes is no reason to build
## on it.)
static func leaning() -> Array:
	var worth := {}
	var caused := {}
	for slot in Game.equipped:
		var it = Game.equipped[slot]
		var roles: Dictionary = ItemDB.item_roles(it)
		for th: String in roles:
			var r: Dictionary = roles[th]
			# (the gem in your weapon works on every hit)
			var w := (3.0 if slot == "gem" else 1.5) * int(r.has("source")) + int(r.has("boost")) + 3.0 * int(r.has("payoff"))
			worth[th] = float(worth.get(th, 0.0)) + w * (1.0 + 0.2 * int(it.rarity))
			if r.has("source"):
				caused[th] = true
	var out: Array = caused.keys()
	out.sort_custom(func(a, b): return worth[a] > worth[b])
	return out


## Dash, jump and slide, the one your gear rewards most first; then the nearest on the tree.
static func favourite_moves() -> Array:
	var worth := {}
	for slot in Game.equipped:
		var it = Game.equipped[slot]
		if it == null:
			continue
		for a: Dictionary in it.get("affixes", []):
			var mv := String(ItemDB.COMBO_AFFIXES.get(a.id, {}).get("move", ""))
			worth[mv] = float(worth.get(mv, 0.0)) + 1.0
		for mv: String in ItemDB.PROP_MOVES.get(it.get("prop", ""), []):
			worth[mv] = float(worth.get(mv, 0.0)) + 2.0
	var t = Game.tree
	var far := {}
	for mv: String in t.move_spots.filter(func(k): return t.clusters.has(k)):
		far[mv] = t.path_to(t.clusters[mv][-1], {}).size()
	var out: Array = far.keys()
	out.sort_custom(func(a, b): return far[a] - 100.0 * float(worth.get(a, 0.0)) < far[b] - 100.0 * float(worth.get(b, 0.0)))
	return out


# ---------------- levels ----------------

## The levels of this many cleared floors.
static func level_to(floors: int) -> void:
	if not Game.tree_rules:
		for i in floors:
			Game.mirror_gain()
		return
	Game.skill_points = 0
	for i in roundi(floors * LEVELS_A_FLOOR):
		Game.xp = Game.xp_need()
		Game._level_once()


## Spend every point the way your gear asks for: the Wildcard at the door, the keystone and skills of the status you cause most, a
## second status you cause (the one that has a Fusion with the first, if any, and then that Fusion), the move your gear rewards,
## your class, and what is left on the rest. Nothing on you causes a status: your class and that move first.
static func learn_for_gear() -> void:
	if not Game.tree_open():
		return
	var t = Game.tree
	var on: Array = leaning()
	var cls: Array = t.clusters[Game.player_class]
	var moves: Array = favourite_moves().map(func(k): return t.clusters[k])
	while moves.size() < 3:                                     # (not in this save's tree)
		moves.append([])
	on = on.filter(func(th): return t.clusters.has(th))
	var plan: Array = [[t.wilds[Game.player_class]]] if t.wilds.has(Game.player_class) else []
	if on.is_empty():
		plan += [cls, moves[0], moves[1]]
	else:
		var first: Array = t.clusters[on[0]]
		plan += [[first[-1]], first]
		var fusion := ""
		var second := String(on[1]) if on.size() > 1 else ""
		for id: String in t.fusions:
			var pair: Array = t.nodes[id].pair
			if fusion == "" and pair[0] in on and pair[1] in on and on[0] in pair:
				fusion = id
				second = pair[1] if pair[0] == on[0] else pair[0]
		if second != "":
			var other: Array = t.clusters[second]
			plan += [[other[-1]]] + ([[fusion]] if fusion != "" else []) + [moves[0], other, cls, moves[1]]
		else:
			plan += [moves[0], cls, moves[1]]
	plan += [t.clusters.get("combo", []), moves[2], t.nodes.keys().filter(func(id): return t.nodes[id].region == "basic" and t.nodes[id].kind == "notable")]
	plan.append(t.nodes.keys())                                 # the mirror doesn't let you go with points left
	for group: Array in plan:
		learn(group, group.size() == 1)                         # (a keystone too far off for now: the skills round it first)


## The cheapest way into `ids`, for as long as the points last, even if they only go part of the way.
## `whole`: not unless they go all the way.
static func learn(ids: Array, whole: bool = false) -> void:
	while Game.skill_points > 0:
		var best: Array = []
		for id in ids:
			var path: Array = Game.skill_path(id)
			if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
				best = path
				if best.size() == 1:
					break                                       # (none is cheaper)
		if best.is_empty() or whole and best.size() > Game.skill_points:
			return
		for id in best:
			if Game.take_skill(id) != "":
				return


## The build in two lines, for the screen: "Level 12, Burn and Siphon" and the weapon.
static func text() -> String:
	var on: Array = leaning().slice(0, LEAN).map(func(th): return ItemDB.THEMES[th].name)
	return "%s%s\n%s" % ["Level %d" % Game.level if Game.tree_rules else "Floor %d" % Game.floor_num, "" if on.is_empty() else ", " + " and ".join(on), ItemDB.item_name(Game.equipped["head"])]
