extends RefCounted
## Which enemies share a room and how the fight starts (Drayton, Dec 29 2026; notes/enemy-design.md, "Pairings"). A card is
## a mix of enemies plus a start; a floor deals one card to each room that has a fight. No card comes twice in a run, and
## cards your last runs dealt come back last (Game.fights_seen). Sandstone only so far: other biomes are filled the old way.
## No class_name on purpose: Dungeon preloads it.
##   wait      both there when you walk in, the rooted ones deep in the room and the others in front
##   wave      the last group bursts out of the floor once the others are down to half their health
##   ambush    the room looks empty or dead: Sentries doze, the rest burst out round you
##   champion  one of them is an elite

## "groups": [[enemy, how many]...], for a wave the last one comes second. "from": first floor it may appear on.
## "mixed": more than one kind of enemy (the floor's share of these is MIXED). "most": times a floor at most (1 if not given).
const MIXES := {
	"sandstone": [
		{"id": "sentry", "groups": [["sentry", 1]], "from": 1, "starts": ["wait", "ambush"]},
		{"id": "scarabs", "groups": [["scarab", 3]], "from": 1, "starts": ["wait", "ambush"]},
		{"id": "burrower", "groups": [["burrower", 1]], "from": 1, "starts": ["wait", "ambush"]},
		{"id": "sentries", "groups": [["sentry", 1], ["sentry", 1]], "from": 2, "starts": ["wait", "ambush", "champion"]},
		{"id": "burrowers", "groups": [["burrower", 1], ["burrower", 1]], "from": 2, "starts": ["wait", "wave", "ambush", "champion"]},
		{"id": "sentry_scarabs", "groups": [["sentry", 1], ["scarab", 3]], "from": 1, "mixed": true, "starts": ["wait", "wave", "ambush", "champion"]},
		{"id": "sentry_burrower", "groups": [["sentry", 1], ["burrower", 1]], "from": 1, "mixed": true, "starts": ["wait", "wave", "ambush", "champion"]},
		{"id": "scarabs_burrower", "groups": [["scarab", 2], ["burrower", 1]], "from": 1, "mixed": true, "starts": ["wait", "wave", "ambush", "champion"]},
		{"id": "sandstone_all", "groups": [["sentry", 1], ["scarab", 2], ["burrower", 1]], "from": 2, "mixed": true, "starts": ["wait", "wave", "ambush", "champion"]},
	],
}
const MIXED := {1: 0.4, 2: 0.7}          # share of a floor's fights with more than one kind of enemy
const CHAMPION_FROM := 2                 # floor 1 has no champion cards
const START_MOST := {1: {"ambush": 1, "wave": 1}, 2: {"ambush": 1, "wave": 2, "champion": 1}}      # of each start a floor


static func has(biome: String, floor_num: int) -> bool:
	return MIXES.has(biome) and MIXED.has(floor_num)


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
		# what can give way, if nothing fits: how often a start comes, then the mix on a floor, then the run's repeats
		for strict in [3, 2, 1, 0]:
			best = _cards(biome, floor_num).filter(func(c) -> bool:
				return bool(c.mixed) == want[i] and _fits(c, rooms[i]) \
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
				out.append({"id": "%s/%s" % [m.id, s], "mix": m.id, "start": s, "groups": m.groups, "mixed": m.get("mixed", false)})
	return out


static func _fits(c: Dictionary, room: Dictionary) -> bool:
	var solo_sentry: bool = c.mix == "sentry"
	if room.small:                                 # (its scarabs come as two: Dungeon.CHAMBER_MOST)
		return c.mix in ["sentry", "scarabs"] and (solo_sentry or c.start == "wait")
	if c.start == "ambush":
		return room.ambush or c.mix in ["sentry", "sentries"]      # (they doze: nothing bursts out)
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
