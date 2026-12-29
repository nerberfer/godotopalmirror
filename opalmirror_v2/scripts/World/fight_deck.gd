extends RefCounted
## Which enemies share a room and how the fight starts (Drayton, Dec 29 2026; notes/enemy-design.md, "Pairings"). A card is
## a mix of enemies plus a start; a floor deals one card to each room that has a fight. No card comes twice in a run, and
## cards your last runs dealt come back last (Game.fights_seen). Any other biome or floor is filled the old way.
## No class_name on purpose: Dungeon preloads it.
##   wait      both there when you walk in, the rooted ones deep in the room and the others in front
##   wave      the last group bursts out of the floor once the others are down to half their health
##   ambush    the room looks empty or dead: Sentries doze, the rest burst out round you
##   champion  one of them is an elite

## "groups": [[enemy, how many]...], for a wave the last one comes second. "from": first floor it may appear on.
## "mixed": more than one kind of enemy (the floor's share of these is MIXED). "small": fits a chamber on a hallway.
const ALL := ["wait", "wave", "ambush", "champion"]
const MIXES := {
	"sandstone": [
		{"id": "sentry", "groups": [["sentry", 1]], "from": 1, "small": true, "starts": ["wait", "ambush"]},
		{"id": "scarabs", "groups": [["scarab", 3]], "from": 1, "small": true, "starts": ["wait", "ambush"]},
		{"id": "burrower", "groups": [["burrower", 1]], "from": 1, "starts": ["wait", "ambush"]},
		{"id": "sentries", "groups": [["sentry", 1], ["sentry", 1]], "from": 2, "starts": ["wait", "ambush", "champion"]},
		{"id": "burrowers", "groups": [["burrower", 1], ["burrower", 1]], "from": 2, "starts": ALL},
		{"id": "sentry_scarabs", "groups": [["sentry", 1], ["scarab", 3]], "from": 1, "mixed": true, "starts": ALL},
		{"id": "sentry_burrower", "groups": [["sentry", 1], ["burrower", 1]], "from": 1, "mixed": true, "starts": ALL},
		{"id": "scarabs_burrower", "groups": [["scarab", 2], ["burrower", 1]], "from": 1, "mixed": true, "starts": ALL},
		{"id": "sandstone_all", "groups": [["sentry", 1], ["scarab", 2], ["burrower", 1]], "from": 2, "mixed": true, "starts": ALL},
	],
	"grotto": [
		{"id": "toad", "groups": [["toad", 1]], "from": 3, "small": true, "starts": ["wait", "ambush"]},
		{"id": "puffer", "groups": [["puffer", 1]], "from": 3, "small": true, "starts": ["wait", "ambush"]},
		{"id": "lasher", "groups": [["lasher", 1]], "from": 3, "small": true, "starts": ["wait", "ambush"]},
		{"id": "toads", "groups": [["toad", 1], ["toad", 1]], "from": 3, "starts": ALL},
		{"id": "lashers", "groups": [["lasher", 1], ["lasher", 1]], "from": 3, "starts": ALL},
		{"id": "lasher_toad", "groups": [["lasher", 1], ["toad", 1]], "from": 3, "mixed": true, "starts": ALL},
		{"id": "puffer_lasher", "groups": [["puffer", 1], ["lasher", 1]], "from": 3, "mixed": true, "starts": ALL},
		{"id": "puffer_toad", "groups": [["puffer", 1], ["toad", 1]], "from": 3, "mixed": true, "starts": ALL},
		{"id": "lasher_toads", "groups": [["lasher", 1], ["toad", 2]], "from": 4, "mixed": true, "starts": ALL},
		{"id": "toads_puffer", "groups": [["toad", 2], ["puffer", 1]], "from": 4, "mixed": true, "starts": ALL},
		{"id": "grotto_all", "groups": [["lasher", 1], ["puffer", 1], ["toad", 1]], "from": 4, "mixed": true, "starts": ALL},
	],
	"amethyst": [
		{"id": "wisp", "groups": [["wisp", 1]], "from": 5, "small": true, "starts": ["wait", "ambush"]},
		{"id": "opalbuster", "groups": [["opalbuster", 1]], "from": 5, "small": true, "starts": ["wait", "ambush"]},
		{"id": "geodeback", "groups": [["geodeback", 1]], "from": 5, "starts": ["wait", "ambush"]},
		{"id": "wisps", "groups": [["wisp", 1], ["wisp", 1]], "from": 5, "starts": ALL},
		{"id": "opalbusters", "groups": [["opalbuster", 1], ["opalbuster", 1]], "from": 6, "starts": ALL},
		{"id": "geodeback_wisp", "groups": [["geodeback", 1], ["wisp", 1]], "from": 5, "mixed": true, "starts": ALL},
		{"id": "wisp_opalbuster", "groups": [["wisp", 1], ["opalbuster", 1]], "from": 5, "mixed": true, "starts": ALL},
		{"id": "geodeback_opalbuster", "groups": [["geodeback", 1], ["opalbuster", 1]], "from": 5, "mixed": true, "starts": ALL},
		{"id": "geodeback_wisps", "groups": [["geodeback", 1], ["wisp", 2]], "from": 5, "mixed": true, "starts": ALL},
		{"id": "opalbuster_wisps", "groups": [["opalbuster", 1], ["wisp", 2]], "from": 5, "mixed": true, "starts": ALL},
		{"id": "opalbusters_wisp", "groups": [["opalbuster", 2], ["wisp", 1]], "from": 6, "mixed": true, "starts": ALL},
		{"id": "amethyst_all", "groups": [["geodeback", 1], ["wisp", 1], ["opalbuster", 1]], "from": 6, "mixed": true, "starts": ALL},
	],
}
const FLOORS := {"sandstone": [1, 2], "grotto": [3, 4], "amethyst": [5, 6]}
const MIXED := {1: 0.4, 2: 0.7, 3: 0.6, 4: 0.7, 5: 0.75, 6: 0.8}      # share of a floor's fights with more than one kind of enemy
const CHAMPION_FROM := 2                 # floor 1 has no champion cards
## Of each start a floor, at most:
const START_MOST := {
	1: {"ambush": 1, "wave": 1}, 2: {"ambush": 1, "wave": 2, "champion": 1}, 3: {"ambush": 1, "wave": 2, "champion": 1},
	4: {"ambush": 1, "wave": 2, "champion": 1}, 5: {"ambush": 2, "wave": 2, "champion": 1}, 6: {"ambush": 2, "wave": 2, "champion": 1}}
const HUGE := ["burrower", "geodeback"]  # never in a chamber
const DOZES := ["sentry"]                # in an ambush these stand there asleep; the others lie under the floor


static func has(biome: String, floor_num: int) -> bool:
	return floor_num in FLOORS.get(biome, [])


## A card for each room. `rooms`: [{"small": a chamber on a hallway, "ambush": open floor all round,
## "wave": floor a second wave can burst out of}], nearest the
## start first. `seen`: card ids dealt before, oldest first; `run`: those dealt this run. Returns [{"id", "mix", "start",
## "groups", "mixed"}], one per room.
static func deal(biome: String, floor_num: int, rooms: Array, seen: Array, run: Array) -> Array:
	var want := _which_mixed(rooms, float(MIXED[floor_num]))
	var out := []
	out.resize(rooms.size())
	var starts := {}
	var mixes := {}
	var order := range(rooms.size())
	# the rooms with the fewest cards that fit choose first
	order.sort_custom(func(a, b) -> bool: return _ease(rooms[a]) < _ease(rooms[b]))
	for i in order:
		var best := []
		# what can give way, if nothing fits: how often a start comes, the mix on a floor, how many kinds this room was to
		# have (two may share a chamber then), and last the run's repeats
		for step: Array in [[3, false], [2, false], [1, false], [1, true], [0, false]]:
			var strict: int = step[0]
			best = _cards(biome, floor_num).filter(func(c) -> bool:
				return (step[1] or bool(c.mixed) == want[i]) and _fits(c, rooms[i], step[1]) \
						and (strict < 1 or not c.id in run) \
						and (strict < 2 or not mixes.has(c.mix)) \
						and (strict < 3 or int(starts.get(c.start, 0)) < int(START_MOST[floor_num].get(c.start, 99))))
			if not best.is_empty():
				break
		var c: Dictionary = _pick(best, seen, run)
		out[i] = c
		run.append(c.id)
		starts[c.start] = int(starts.get(c.start, 0)) + 1
		mixes[c.mix] = true
	return out


## Rooms far from the start get the mixes (the floor builds up), never a small chamber.
static func _which_mixed(rooms: Array, share: float) -> Array:
	var n := int(rooms.size() * share + randf())
	var out := []
	out.resize(rooms.size())
	out.fill(false)
	for i in range(rooms.size() - 1, -1, -1):
		if n > 0 and not rooms[i].small:
			out[i] = true
			n -= 1
	return out


static func _ease(room: Dictionary) -> int:
	return 0 if room.small else 1 + int(room.ambush) + int(room.wave)


static func _cards(biome: String, floor_num: int) -> Array:
	var out := []
	for m: Dictionary in MIXES[biome]:
		if floor_num < int(m.from):
			continue
		for s: String in m.starts:
			if s != "champion" or floor_num >= CHAMPION_FROM:
				out.append({"id": "%s/%s" % [m.id, s], "mix": m.id, "start": s, "groups": m.groups, "mixed": m.get("mixed", false), "small": m.get("small", false)})
	return out


static func _fits(c: Dictionary, room: Dictionary, pairs: bool) -> bool:
	var dozes: bool = c.groups.all(func(g) -> bool: return g[0] in DOZES)
	if room.small:                                 # (its scarabs come as two: Dungeon.CHAMBER_MOST)
		var pair: bool = pairs and c.groups.size() == 2 and c.groups.all(func(g) -> bool: return g[1] == 1 and not g[0] in HUGE)
		return (c.small or pair) and (dozes or c.start == "wait")
	if c.start == "ambush":
		return room.ambush or dozes
	return room.wave or c.start != "wave"


## Any of the half of `from` that has gone unseen longest, but a mix this run hasn't had before one it has.
static func _pick(from: Array, seen: Array, run: Array) -> Dictionary:
	var had := {}
	for id: String in run:
		had[id.get_slice("/", 0)] = true
	var fresh := from.filter(func(c) -> bool: return not had.has(c.mix))
	var pool: Array = (fresh if not fresh.is_empty() else from).duplicate()
	pool.shuffle()
	pool.sort_custom(func(a, b) -> bool: return seen.rfind(a.id) < seen.rfind(b.id))
	var never := pool.filter(func(c) -> bool: return not c.id in seen)
	return (never if not never.is_empty() else pool.slice(0, ceili(pool.size() * 0.5))).pick_random()
