extends RefCounted
class_name RuinGraph
## Layer 1 + 2 of the new generator (see the project doc "level-generator"): what a floor
## is (spaces with a purpose, linked into a graph with loops) and where everything sits
## (real positions, any angle, no grid). RuinBuilder turns the result into geometry.
##
## A space: {kind, purpose, center: Vector3 (floor centre, y = floor height), angle,
##   radius (keep-out circle), poly: PackedVector2Array (world xz outline, counter-clockwise),
##   doors: Array of {link, pos: Vector3, normal: Vector3 (out of the room), width}}
## A link: {a, b, path: PackedVector3Array (floor line from door a to door b)}

const DOOR_W := 3.2
const HALL_W := 3.6
const GAP := 7.0              # least room left between two spaces for a hallway
const LONG_HALL := 26.0       # links longer than this get a small chamber halfway
const MAX_GRADE := 0.32
const STEP_RISE := 0.2        # every stair: 20 cm up, 40 cm deep (the kit's stair_step)
const STEP_RUN := 0.4
const FLIGHT_MAX := 10        # steps per flight before a landing
const CAVE_DOOR_GAP := 10.0   # least distance between two doorways of a cavern       # steepest hallway climb (rise / run); steeper reads as a stair

const GREAT_BAY := 8.4        # a great hall's double bay (the kit's great arch)
const TIER_H := 3.0
const HALL_STUB := 2.0        # a hallway runs straight this far out of each doorway (less on short ones)
const NAVE_MEZZ_D := 5.2      # a nave mezzanine's depth (RuinBuilder builds it)           # one level up: a great hall's terrace
const JOIN := 2.0             # a thick doorway: two rooms wall to wall, a 2 m passage between
const JOIN_CHANCE := 0.65     # how often a room is set against the one before it (if it fits)
const JOINABLE := ["nave", "rotunda", "chamber", "cavern"]
## Rooms only one biome has (RuinSandstone builds these): BIOME_PER_FLOOR of them, never the same one twice,
## take the place of shared rooms on each of its floors (Drayton, Dec 22 2026: each biome gets rooms of its own).
const BIOME_ROOMS := {"sandstone": ["dune_bowl", "fallen_arches", "island", "crossing"]}
const BIOME_PER_FLOOR := 2
## Rooms built round the grappling hook, one a floor in every biome (RuinHookRooms; Drayton, Dec 31 2026).
const HOOK_ROOMS := ["giant", "colonnade"]
const PIT_DEPTH := 6.0        # a fighting pit's floor under its doorways (Noah, Dec 15 2026: "a real drop into danger")
const PIT_DOOR_GAP := 19.0    # a pit's doorways keep about 80 degrees apart round it: each climb out needs its stretch of wall
const CHASM_GAP := 24.0       # the chasm's width across a chasm hall (six 4 m bridge spans on piers)

var rng := RandomNumberGenerator.new()
var force_kind := ""          # tests: make room 1 this kind
var biome := ""               # the floor's theme id, for BIOME_ROOMS
var boss_exit := false        # a boss floor: the exit is a fighting pit, the boss's arena (LevelTheme.BOSSES). It is sealed
                              # until every other enemy is dead (PitGate), so the other rooms are linked without it
var walkable := false         # (a real boss floor; not the sandbox) every other room can be walked to (an island's abyss is dashed): no second pit to climb
                              # out of, no gap in a chasm's bridge, no hallway ending in a ledge
var spaces: Array = []
var links: Array = []
var joins: Array = []         # thick doorways: {a, b, pa, na, pb, nb} (2D door spots and outward normals)
var pruned_links := 0
var nudged_rooms := 0
var _clips: Array = []        # this round's hallways with no clear way: [room in the way, where]
var _no_upper := false       # (_door_options) a nave's lower doorways only
var clipped_links := 0       # (tests) hallways that couldn't find a clear route
var _propose := false        # door functions: only suggest a doorway, don't add it
var extra: Array = []         # (tests) links added to join the floor up or give a room a second way in
var cluster: Array = []       # per room: the group of rooms joined wall to wall (moved as one)
var start := 0
var exit := 0


func generate(room_count: int, seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	# build the floor, then check it before it's used: every room reachable from the start
	# through doorways, every link with its doorway at both ends. A floor that fails is
	# thrown away and made again (the same seed always gives the same floor)
	for attempt in 12:
		_build_graph(room_count)
		var why := verify()
		if why == "":
			return
		push_warning("RuinGraph: floor rejected (%s), making another" % why)
	push_error("RuinGraph: no valid floor in 12 attempts")


func _build_graph(room_count: int) -> void:
	spaces.clear()
	links.clear()
	joins.clear()
	extra.clear()
	var kinds := _plan_kinds(room_count)
	for i in room_count:
		spaces.append(_make_space(kinds[i]))
	_place()
	# link the rooms; a hallway that can't find a clear way round a room (from any doorway
	# choice) nudges that room aside, and the floor is linked again (a few rounds at most)
	for round in 4:
		_clips.clear()
		spaces.resize(room_count)              # (drop last round's halfway chambers)
		for sp in spaces:
			sp.doors = []
		links.clear()
		extra.clear()
		var edges := _pick_links()
		_split_long(edges)
		_assign_purposes()
		_ease_heights(edges)
		for sp in spaces:                      # floors on the step grid, so every climb is whole steps
			sp.center.y = snappedf(sp.center.y, STEP_RISE)
		# thick doorways first, so the other doorways of those rooms keep clear of them
		edges.sort_custom(func(x, y): return _join_of(x[0], x[1]) != null and _join_of(y[0], y[1]) == null)
		for e in edges:
			_link(e[0], e[1])
		_untangle()
		if _clips.is_empty() or round == 3:
			break
		nudged_rooms += _clips.size()
		for c in _clips:
			var r: int = c[0]
			if r >= room_count:
				continue                           # (a halfway chamber: it's placed again anyway)
			var away := _xz(spaces[r].center) - (c[1] as Vector2)
			away = away.normalized() if away.length() > 0.01 else Vector2.from_angle(rng.randf() * TAU)
			for k in room_count:
				if cluster[k] == cluster[r]:
					spaces[k].center += Vector3(away.x, 0, away.y) * 3.0
		spaces.resize(room_count)
		_relax()
	_prune_through()


## Doorway choices on room s for a hallway to room o: aimed straight at it, then turned
## 25 and 50 degrees either way (repeats dropped).
func _door_options(s: Dictionary, o: Dictionary, li: int) -> Array:
	var out := []
	var to := _xz(o.center) - _xz(s.center)
	_propose = true
	# a nave's stair-top doorways come first; its lower ones after them (scored a little
	# worse for coming later), so a hallway that can't leave from the top still finds a way
	for low in ([false, true] if String(s.kind) == "nave" and int(s.get("mezz", 0)) != 0 else [false]):
		_no_upper = low
		for turn in [0.0, 25.0, -25.0, 50.0, -50.0]:
			var aim := _xz(s.center) + to.rotated(deg_to_rad(turn))
			var d := _door(s, aim, li, o.center.y)
			var dup := false
			for e in out:
				if Vector3(e.pos).distance_to(d.pos) < 0.5:
					dup = true
			if not dup:
				out.append(d)
	_no_upper = false
	_propose = false
	return out


static func _path_len(path: PackedVector3Array) -> float:
	var t := 0.0
	for k in range(1, path.size()):
		t += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
	return t


## How many points of a hallway (with its walls, HALL_CLEAR either side of its line) come
## inside or too near a room's outline: any room for most of its length, and its own two
## rooms too once it is more than 2.5 m from their doorways (a hallway curling round its
## own room's corner).
const HALL_CLEAR := HALL_W * 0.5 + 0.9
func _clip_count(path: PackedVector3Array, ia: int, ib: int) -> int:
	var hits := 0
	var along := 0.0
	var total := _path_len(path)
	for k in path.size():
		if k > 0:
			along += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		var q := Vector2(path[k].x, path[k].z)
		for r in spaces.size():
			if (r == ia and along < 2.5) or (r == ib and total - along < 2.5):
				continue
			var poly: PackedVector2Array = spaces[r].poly
			if Geometry2D.is_point_in_polygon(q, poly) or _poly_dist(poly, q) < HALL_CLEAR:
				hits += 1
				break
	return hits


## The first room a hallway comes too near (as _clip_count), and where: [room, point] or [].
func _clip_first(path: PackedVector3Array, ia: int, ib: int) -> Array:
	var along := 0.0
	var total := _path_len(path)
	for k in path.size():
		if k > 0:
			along += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		var q := Vector2(path[k].x, path[k].z)
		for r in spaces.size():
			if (r == ia and along < 2.5) or (r == ib and total - along < 2.5):
				continue
			var poly: PackedVector2Array = spaces[r].poly
			if Geometry2D.is_point_in_polygon(q, poly) or _poly_dist(poly, q) < HALL_CLEAR:
				return [r, q]
	return []


static func _poly_dist(poly: PackedVector2Array, q: Vector2) -> float:
	var best := INF
	for k in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(q, poly[k], poly[(k + 1) % poly.size()])
		best = minf(best, c.distance_to(q))
	return best


## A hallway whose curve runs through a third room, or that goes the long way round (over
## 60 m, or more than twice as far as its doorways are apart), is dropped, as long as every room can still
## be reached without it (verify() rejects the floor if a clipping one has to stay).
func _prune_through() -> void:
	var li := links.size() - 1
	while li >= 0:
		var l: Dictionary = links[li]
		var roundabout := false
		if not l.get("join", false):
			var straight := _xz(l.da.pos).distance_to(_xz(l.db.pos))
			var plen := _path_len(l.path)
			roundabout = plen > 60.0 or plen > maxf(straight * 2.0, straight + 14.0)
		var crowds := false
		if not l.get("join", false):
			for m in links:
				if m != l and not m.get("join", false) and _paths_crowd(l.path, m.path):
					crowds = true
		if not l.get("join", false) and (_through_room(l) >= 0 or roundabout or crowds) and _reachable_without(li):
			pruned_links += 1
			spaces[l.a].doors.erase(l.da)
			spaces[l.b].doors.erase(l.db)
			links.remove_at(li)
		li -= 1
	for k in links.size():                    # doorways name their link by index
		links[k].da.link = k
		links[k].db.link = k


## The room (not its own two) that link l's hallway passes through, or -1.
func _through_room(l: Dictionary) -> int:
	if l.get("join", false):
		return -1
	var path: PackedVector3Array = l.path
	var along := 0.0
	var total := _path_len(path)
	for k in path.size():
		if k > 0:
			along += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		var q := Vector2(path[k].x, path[k].z)
		for i in spaces.size():
			if (i == l.a and along < 2.5) or (i == l.b and total - along < 2.5):
				continue
			var poly: PackedVector2Array = spaces[i].poly
			if Geometry2D.is_point_in_polygon(q, poly) or _poly_dist(poly, q) < HALL_CLEAR - 0.3:
				return i
	return -1


func _reachable_without(skip: int) -> bool:
	return _reaches_all(skip) and (not boss_exit or _reaches_all(skip, exit))


## How many hallways each room is from the start: {space: steps}.
func depths() -> Dictionary:
	var adj := {}
	for l in links:
		adj.get_or_add(l.a, []).append(l.b)
		adj.get_or_add(l.b, []).append(l.a)
	var depth := {start: 0}
	var todo := [start]
	while not todo.is_empty():
		var x: int = todo.pop_front()
		for y in adj.get(x, []):
			if not depth.has(y):
				depth[y] = depth[x] + 1
				todo.append(y)
	return depth


## Can every room be reached from the start without link `skip` and without going through room `shut`?
func _reaches_all(skip: int, shut: int = -1) -> bool:
	var adj := {}
	for k in links.size():
		if k == skip or links[k].a == shut or links[k].b == shut:
			continue
		adj.get_or_add(links[k].a, []).append(links[k].b)
		adj.get_or_add(links[k].b, []).append(links[k].a)
	var seen := {start: true}
	var todo := [start]
	while not todo.is_empty():
		var x: int = todo.pop_back()
		for y in adj.get(x, []):
			if not seen.has(y):
				seen[y] = true
				todo.append(y)
	return seen.size() == spaces.size() - (1 if shut >= 0 else 0)


## The floor's final check: "" if it's sound, else what's wrong. Every room must be
## reachable from the start, have at least one doorway, and every link must have a
## doorway in each of its rooms and a path between them.
func verify() -> String:
	var n := spaces.size()
	if n == 0:
		return "no rooms"
	if start == exit:
		return "start is the exit"
	var adj := {}
	for li in links.size():
		var l: Dictionary = links[li]
		if not spaces[l.a].doors.has(l.da) or not spaces[l.b].doors.has(l.db):
			return "link %d-%d is missing a doorway" % [l.a, l.b]
		if not l.has("path") or (l.path as PackedVector3Array).size() < 2:
			return "link %d-%d has no path" % [l.a, l.b]
		for lj in range(li + 1, links.size()):
			var m: Dictionary = links[lj]
			if not l.get("join", false) and not m.get("join", false) and _paths_crowd(l.path, m.path):
				return "hallways %d-%d and %d-%d run into each other" % [l.a, l.b, m.a, m.b]
		var thru := _through_room(l)
		if thru >= 0:
			return "hallway %d-%d runs into room %d" % [l.a, l.b, thru]
		if walkable and _has_ledge(l.path):
			return "hallway %d-%d is too short for its climb" % [l.a, l.b]
		adj.get_or_add(l.a, []).append(l.b)
		adj.get_or_add(l.b, []).append(l.a)
	var seen := {start: true}
	var todo := [start]
	while not todo.is_empty():
		var x: int = todo.pop_back()
		for y in adj.get(x, []):
			if not seen.has(y):
				seen[y] = true
				todo.append(y)
	for i in n:
		if spaces[i].doors.is_empty():
			return "room %d (%s) has no doorway" % [i, spaces[i].kind]
		if not seen.has(i):
			return "room %d (%s) can't be reached from the start" % [i, spaces[i].kind]
	if boss_exit and not _reaches_all(-1, exit):
		return "a room can only be reached through the sealed boss pit"
	return ""


## Does a hallway's floor line jump up or down more than a step?
static func _has_ledge(path: PackedVector3Array) -> bool:
	for k in range(1, path.size()):
		var dy := absf(path[k].y - path[k - 1].y)
		if dy > 0.25 and dy > _xz(path[k]).distance_to(_xz(path[k - 1])):
			return true
	return false


# ---------------- spaces ----------------

## The floor's rooms in the order you'll meet them: modest rooms first, grander ones later,
## and the exit always a grand room (a great hall or a chasm bridge hall).
func _plan_kinds(n: int) -> Array:
	var early := ["rotunda", "cavern", "nave", "cavern", "rotunda"]
	var mid := ["nave", "cavern", "rotunda", "nave", "pit"]
	var grand := ["great", "chasm"]
	if rng.randf() < 0.5:                      # (the floor's own rng: a seed always gives the same floor)
		grand.reverse()
	var out := []
	for i in n:
		var f := float(i) / maxf(n - 1, 1)
		if i == n - 1:
			out.append(grand[0])
		elif i == n - 2 and n >= 6:
			out.append(grand[1] if rng.randf() < 0.6 else "nave")
		elif f < 0.4:
			out.append(early[rng.randi() % early.size()])
		else:
			out.append(mid[rng.randi() % mid.size()])
	if not out.has("nave"):
		out[mini(2, n - 2)] = "nave"
	if BIOME_ROOMS.has(biome):
		var own: Array = (BIOME_ROOMS[biome] as Array).duplicate()
		var at := range(1, n - 1 - (1 if boss_exit else 0))     # (never the start or the exit; a boss floor's last but one is grand)
		for k in mini(BIOME_PER_FLOOR, at.size()):
			out[at.pop_at(rng.randi() % at.size())] = own.pop_at(rng.randi() % own.size())
	var hook: String = HOOK_ROOMS[rng.randi() % HOOK_ROOMS.size()]
	var free := range(1, n - 1 - (1 if boss_exit else 0)).filter(func(i: int) -> bool: return not (BIOME_ROOMS.get(biome, []) as Array).has(out[i]))
	if not free.is_empty():
		out[free[rng.randi() % free.size()]] = hook
	if force_kind != "" and not out.has(force_kind):
		out[maxi(n - 2, 1)] = force_kind
	if boss_exit:
		out[n - 2] = out[n - 1]                # (the grand room moves one on)
		out[n - 1] = "pit"                     # the boss's arena
		if walkable:                           # (an open pit elsewhere would pass for the arena, and has to be climbed out of)
			for i in n - 1:
				if out[i] == "pit":
					out[i] = "rotunda"
	return out


func _pick_kind(i: int) -> String:
	var kinds := ["nave", "nave", "rotunda", "cavern", "cavern"]
	if i == 0:
		return "nave"          # every floor has at least one great nave
	if i == 1:
		if force_kind != "":
			return force_kind
		if rng.randf() < 0.45:
			return "great"     # about half the floors have a great hall
	return kinds[rng.randi() % kinds.size()]


func _make_space(kind: String) -> Dictionary:
	var s := {"kind": kind, "purpose": "fight", "center": Vector3.ZERO, "angle": rng.randf() * TAU, "doors": []}
	match kind:
		"nave":
			var bays := rng.randi_range(6, 8)
			s.bay = 4.2
			s.length = bays * 4.2 + 2.0
			s.width = rng.randf_range(12.0, 15.0)
			s.aisle = 2.8
			s.height = rng.randf_range(10.5, 12.5)
			# a mezzanine one level up across one end (half the naves), its stair down the middle;
			# doorways go at the top of it (_nave_door). 0: none (the builder puts a dais there)
			s.mezz = (1 if rng.randf() < 0.5 else -1) if rng.randf() < 0.5 else 0
			s.radius = Vector2(s.length, s.width).length() * 0.5
		"rotunda":
			s.r = rng.randf_range(11.0, 12.8)    # (8.5 to 10.5 until Dec 31 2026: no room for its columns out in the fight)
			s.sides = 8                      # long enough faces for a framed doorway
			s.height = rng.randf_range(8.0, 10.0)
			s.radius = s.r
		"cavern":
			s.r = rng.randf_range(10.0, 13.5)
			s.height = rng.randf_range(9.0, 13.0)
			s.radius = s.r * 1.15
		"pit":
			# a round fighting pit: doorways PIT_DEPTH up its wall, the floor (center.y) below.
			# You drop in through a stuck portcullis and climb out round the wall (RuinBuilder._pit)
			s.r = 15.5
			s.sides = 16
			s.height = PIT_DEPTH + 12.0
			s.radius = s.r
		"dune_bowl":
			# round, its floor `door_up` under its doorways: a slope to slide down on every side
			s.r = 16.6
			s.sides = 14
			s.height = 9.0
			s.door_up = 3.0
			s.radius = s.r
		"fallen_arches":
			# a cross: a crossing whose four great arches have come down in a ring round its middle
			s.half = 17.0
			s.arm = 11.5
			s.height = 12.0
			s.radius = Vector2(s.half, s.arm).length()
		"island":
			# an uneven round room: the fight stands on an island level with the doorways, an abyss round it
			s.r = 17.6
			s.sides = 10
			s.wobble = range(10).map(func(_k): return rng.randf_range(0.95, 1.04))
			s.height = 9.0
			s.radius = s.r * 1.04
		"crossing":
			# long, narrowing to both ends: a broken bridge runs down its middle
			s.length = 41.0
			s.width = 29.0
			s.height = 11.0
			s.radius = s.length * 0.5 + 1.0
		"giant":
			# round, one huge pillar in its middle (RuinHookRooms)
			s.r = 15.5
			s.sides = 14
			s.height = 9.0
			s.radius = s.r
		"colonnade":
			# long, narrowing to both ends: an abyss across it with columns standing in it, a bridge along one side
			s.length = 42.0
			s.width = 28.0
			s.height = 11.0
			s.r = 14.0
			s.radius = s.length * 0.5 + 1.0
		"swing", "root_slide", "stones":
			# the Grotto's own rooms (RuinGrotto): uneven ovals, long along the angle
			var size: Vector2 = RuinGrotto.SIZE[kind]
			s.length = size.x
			s.width = size.y
			s.sides = 12
			s.wobble = range(12).map(func(_k): return rng.randf_range(0.96, 1.03))
			s.height = 13.0
			s.radius = size.x * 0.52
		"chamber":
			s.r = 3.6
			s.sides = 6                      # (each longer than a doorway is wide: with 8 the floor stopped short beside the frame)
			s.height = 5.6
			s.radius = s.r
		"great":
			# a split-level great hall: a lower floor, and a terrace one level up across the
			# far end reached by a grand stair (or a pair of them)
			var bays := rng.randi_range(4, 5)
			s.bay = GREAT_BAY
			s.length = bays * GREAT_BAY + 2.0
			s.width = rng.randf_range(22.0, 26.0)
			s.aisle = 3.6
			s.height = 20.0
			s.tier_depth = GREAT_BAY + 1.0                   # the terrace's depth (m)
			s.tier_h = TIER_H
			s.stairs = "twin" if rng.randf() < 0.45 else "central"
			s.radius = Vector2(s.length, s.width).length() * 0.5
		"chasm":
			# a hall split across its middle by a drop into the void: crossed by a bridge of 4 m
			# spans on piers from the deep, and no other way over. The spans meeting either side
			# are always whole; usually one or more of the middle ones have crumbled away
			s.length = rng.randf_range(46.0, 50.0)
			s.width = rng.randf_range(22.0, 26.0)
			s.height = 20.0
			s.gap = CHASM_GAP
			s.broken = rng.randf() < 0.75 and not walkable
			s.radius = Vector2(s.length, s.width).length() * 0.5
	return s


## World-space outline of a space (needs center and angle set).
func outline(s: Dictionary) -> PackedVector2Array:
	var p := PackedVector2Array()
	var c := Vector2(s.center.x, s.center.z)
	var rot: float = s.angle
	match String(s.kind):
		"nave", "great", "chasm":
			var hl: float = s.length * 0.5
			var hw: float = s.width * 0.5
			for v in [Vector2(-hl, -hw), Vector2(hl, -hw), Vector2(hl, hw), Vector2(-hl, hw)]:
				p.append(c + v.rotated(rot))
		"rotunda", "chamber", "pit":
			var n: int = s.get("sides", 8)
			for k in n:
				p.append(c + Vector2.from_angle(rot + TAU * k / n) * float(s.r))
		"dune_bowl", "island", "giant":              # (half a side round, so a wall faces along the angle)
			var n: int = s.sides
			for k in n:
				p.append(c + Vector2.from_angle(rot + TAU * (k + 0.5) / n) * float(s.r) * (float(s.wobble[k]) if s.has("wobble") else 1.0))
		"swing", "root_slide", "stones":
			var n: int = s.sides
			for k in n:
				var v := Vector2.from_angle(TAU * (k + 0.5) / n) * float(s.wobble[k])
				p.append(c + Vector2(v.x * float(s.length), v.y * float(s.width)).rotated(rot) * 0.5)
		"fallen_arches":
			var h: float = s.half
			var a: float = s.arm
			for v in [Vector2(h, -a), Vector2(h, a), Vector2(a, a), Vector2(a, h), Vector2(-a, h), Vector2(-a, a),
					Vector2(-h, a), Vector2(-h, -a), Vector2(-a, -a), Vector2(-a, -h), Vector2(a, -h), Vector2(a, -a)]:
				p.append(c + v.rotated(rot))
		"crossing", "colonnade":
			var hl: float = s.length * 0.5
			var hw: float = s.width * 0.5
			for v in [Vector2(hl, -6), Vector2(hl, 6), Vector2(hl - 9.5, hw), Vector2(9.5 - hl, hw),
					Vector2(-hl, 6), Vector2(-hl, -6), Vector2(9.5 - hl, -hw), Vector2(hl - 9.5, -hw)]:
				p.append(c + v.rotated(rot))
		"cavern":
			if not s.has("wobble"):
				var w := []
				for k in 18:
					w.append(rng.randf_range(0.78, 1.12))
				s.wobble = w
			var n: int = s.wobble.size()
			for k in n:
				p.append(c + Vector2.from_angle(rot + TAU * k / n) * float(s.r) * float(s.wobble[k]))
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	return p


# ---------------- placement ----------------

func _place() -> void:
	# scatter, then push apart until every pair has room for a hallway between them,
	# pulling gently toward the middle so the floor stays compact
	# strung out in order along a winding line from the start, so the grander rooms lie
	# further on and the exit ends up at the floor's edge
	var heading := rng.randf() * TAU
	var at := Vector2.ZERO
	cluster.clear()
	for i in spaces.size():
		cluster.append(i)
		var s: Dictionary = spaces[i]
		if i > 0:
			heading += rng.randf_range(-0.9, 0.9)
			# about half the time (rooms that can take it): set it wall to wall against the
			# last room, a thick doorway between them, so a fast line runs straight through
			if i < spaces.size() - 1 and rng.randf() < JOIN_CHANCE:
				var joined := false
				for turn in [0.0, 0.5, -0.5, 1.0, -1.0]:          # (a few headings before giving up)
					if _try_join(i - 1, i, heading + turn):
						heading += turn
						joined = true
						break
				if joined:
					at = _xz(s.center)
					continue
			at += Vector2.from_angle(heading) * (float(spaces[i - 1].radius) + float(s.radius) + GAP)
		s.center = Vector3(at.x, 0, at.y) + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
		s.poly = outline(s)
	_relax()
	# the exit (the last, grandest room) must sit at the floor's edge: if another of the last
	# rooms ended up further out, trade places with it and settle again
	var n := spaces.size()
	var mid := Vector3.ZERO
	for s in spaces:
		mid += s.center
	mid /= n
	var far_i := n - 1
	for i in range(maxi(n - 3, 1), n):
		if _xz(spaces[i].center - mid).length() > _xz(spaces[far_i].center - mid).length():
			far_i = i
	if far_i != n - 1 and cluster[far_i] == far_i and cluster[n - 1] == n - 1 and not _clustered(far_i) and not _clustered(n - 1):
		var tmp: Vector3 = spaces[far_i].center
		spaces[far_i].center = spaces[n - 1].center
		spaces[n - 1].center = tmp
		_relax()
	# heights: gentle differences between rooms; hallways climb between them (rooms joined
	# wall to wall share one floor height)
	var hy := {}
	for i in n:
		if not hy.has(cluster[i]):
			hy[cluster[i]] = snappedf(rng.randf_range(-3.5, 3.5), 0.5)
	var y0: float = hy[cluster[0]]
	for i in n:
		spaces[i].center.y = float(hy[cluster[i]]) - y0
	for s in spaces:
		s.poly = outline(s)


## Push the rooms apart until every pair has room for a hallway between them, pulling them
## gently toward the middle so the floor stays compact.
func _relax() -> void:
	var n := spaces.size()
	for it in 600:
		var moved := false
		var shift := {}
		for i in n:
			for j in range(i + 1, n):
				if cluster[i] == cluster[j]:
					continue                     # joined wall to wall: they move together
				var a: Dictionary = spaces[i]
				var b: Dictionary = spaces[j]
				var d := Vector2(b.center.x - a.center.x, b.center.z - a.center.z)
				var need: float = a.radius + b.radius + GAP
				var l := d.length()
				if l < need:
					var push := (d / maxf(l, 0.01) if l > 0.01 else Vector2.from_angle(rng.randf() * TAU)) * (need - l) * 0.5
					shift[cluster[i]] = shift.get(cluster[i], Vector2.ZERO) - push
					shift[cluster[j]] = shift.get(cluster[j], Vector2.ZERO) + push
					moved = true
		# each group moves as one (by its members' summed pushes, shared out), and the whole
		# floor is pulled gently toward the middle
		var size := {}
		var mid := {}
		for i in n:
			size[cluster[i]] = size.get(cluster[i], 0) + 1
			mid[cluster[i]] = mid.get(cluster[i], Vector2.ZERO) + _xz(spaces[i].center)
		for i in n:
			var c: int = cluster[i]
			var mv: Vector2 = shift.get(c, Vector2.ZERO) / float(size[c]) - mid[c] / float(size[c]) * 0.001
			spaces[i].center += Vector3(mv.x, 0, mv.y)
		if not moved and it > 60:
			break
	for s in spaces:
		s.poly = outline(s)


func _clustered(i: int) -> bool:
	for k in spaces.size():
		if k != i and cluster[k] == cluster[i]:
			return true
	return false


## Set room j against room i (already placed) along heading: a doorway in i's wall facing
## that way, j turned so a doorway of its own faces it squarely, JOIN metres apart, both
## doorways in their usual places (a nave's bay or end, a rotunda's face). Rejected (and
## j placed as usual) if it would touch any other room.
func _try_join(i: int, j: int, heading: float) -> bool:
	var a: Dictionary = spaces[i]
	var b: Dictionary = spaces[j]
	if not (String(a.kind) in JOINABLE and String(b.kind) in JOINABLE):
		return false
	a.poly = outline(a)
	var h := _hit(a, Vector2.from_angle(heading))
	var pa: Vector2 = h[0]
	if String(a.kind) == "nave":
		pa = _nave_bay(a, pa)
	var na: Vector2 = h[1]
	for jn in joins:                                         # (keep clear of its other thick doorway)
		var other_p = null
		if jn.a == i:
			other_p = _xz(a.center) + jn.ra
		elif jn.b == i:
			other_p = _xz(a.center) + jn.rb
		if other_p != null and (other_p as Vector2).distance_to(pa) < DOOR_W + 2.0:
			return false
	var pb := pa + na * JOIN                                 # j's doorway, facing back at i's
	var nb := -na
	match String(b.kind):
		"rotunda", "chamber":
			var sides: int = b.get("sides", 8)
			# face 0's middle (between corners 0 and 1) faces outward along angle + half a side
			b.angle = nb.angle() - PI / sides
			var c := pb + na * float(b.r) * cos(PI / sides)
			b.center = Vector3(c.x, 0, c.y)
		"nave":
			var bay: float = b.bay
			var nbays := int(floor((float(b.length) - 2.0) / bay))
			if rng.randf() < 0.5:                            # through its end wall, down its length
				b.angle = na.angle()
				var c := pb + na * float(b.length) * 0.5
				b.center = Vector3(c.x, 0, c.y)
			else:                                            # into the middle of a bay in a side wall
				b.angle = na.angle() - PI * 0.5
				var u := -nbays * bay * 0.5 + (rng.randi_range(1, nbays - 2) + 0.5) * bay
				var c := pb - Vector2(u, -float(b.width) * 0.5).rotated(b.angle)
				b.center = Vector3(c.x, 0, c.y)
		"cavern":
			b.angle = rng.randf() * TAU
			b.center = Vector3.ZERO
			b.poly = outline(b)
			var hb := _hit(b, nb)
			var off: Vector2 = pb - (hb[0] as Vector2)
			b.center = Vector3(off.x, 0, off.y)
	b.poly = outline(b)
	# the doorway must land where the room's own rules would put one
	var check := _hit(b, nb)
	if (check[0] as Vector2).distance_to(pb) > 0.3:
		return false
	if String(b.kind) != "cavern" and (check[1] as Vector2).dot(nb) < 0.98:
		return false                     # (a cavern's wall is straightened onto the doorway's line)
	# nothing else touched: grown outlines clear of every other placed room
	var grown := Geometry2D.offset_polygon(b.poly, 1.0)
	for k in j:
		var other: Dictionary = spaces[k]
		if not other.has("poly"):
			continue
		if k == i:
			if not Geometry2D.intersect_polygons(b.poly, other.poly).is_empty():
				return false
			continue
		if not grown.is_empty() and not Geometry2D.intersect_polygons(grown[0], other.poly).is_empty():
			return false
		if _xz(b.center).distance_to(_xz(other.center)) < float(b.radius) + float(other.radius) + GAP:
			return false
	var cid: int = cluster[i]
	cluster[j] = cid
	# (doorway spots kept relative to each room's centre: groups move as one while settling)
	joins.append({"a": i, "b": j, "ra": pa - _xz(a.center), "na": na, "rb": pb - _xz(b.center), "nb": nb})
	return true


func _join_of(i: int, j: int):
	for jn in joins:
		if (jn.a == i and jn.b == j) or (jn.a == j and jn.b == i):
			return jn
	return null


# ---------------- links ----------------

## Gabriel graph (no crossings, no hallway through a third room), then the shortest tree
## through it, then extra links for loops: at least half the rooms get two or more ways
## in, and the start and exit end up with two separate routes where the layout allows.
func _pick_links() -> Array:
	var n := spaces.size()
	var cand := []
	for i in n:
		for j in range(i + 1, n):
			var a := _xz(spaces[i].center)
			var b := _xz(spaces[j].center)
			var mid := (a + b) * 0.5
			var ok := true
			for k in n:
				if k == i or k == j:
					continue
				var c := _xz(spaces[k].center)
				if c.distance_to(mid) < a.distance_to(b) * 0.5:
					ok = false
				elif Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < float(spaces[k].radius) + HALL_W:
					ok = false
			if ok:
				cand.append([i, j, a.distance_to(b)])
	cand.sort_custom(func(x, y): return x[2] < y[2])
	for jn in joins:                                         # thick doorways are always links
		var have := false
		for e in cand:
			if (e[0] == jn.a and e[1] == jn.b) or (e[0] == jn.b and e[1] == jn.a):
				have = true
		if not have:
			cand.append([mini(jn.a, jn.b), maxi(jn.a, jn.b), 0.0])
	cand.sort_custom(func(x, y): return (0.0 if _join_of(x[0], x[1]) != null else x[2]) < (0.0 if _join_of(y[0], y[1]) != null else y[2]))
	var parent := range(n)
	var find := func(f: Callable, x: int) -> int:
		while parent[x] != x:
			x = parent[x]
		return x
	var chosen := []
	var spare := []
	# the boss's pit (the last room) is sealed until the rest of the floor is dead: the other rooms
	# are joined up among themselves first, and the pit is hung on afterwards
	var pit := n - 1 if boss_exit else -1
	var pit_cand := cand.filter(func(e): return e[0] == pit or e[1] == pit)
	for e in cand:
		if pit_cand.has(e):
			continue
		var ra: int = find.call(find, e[0])
		var rb: int = find.call(find, e[1])
		if ra != rb:
			parent[ra] = rb
			chosen.append(e)
		else:
			spare.append(e)
	# the clear-line candidates can leave the floor in separate pieces: join each piece to
	# the rest by its nearest pair of rooms (avoiding any line through a third room when
	# there's a choice) until it's all one floor
	var pit_waits := pit >= 0
	while true:
		var comp := {}
		for i in n:
			comp[i] = find.call(find, i)
		var best := []
		var best_score := INF
		for i in n:
			for j in range(i + 1, n):
				if comp[i] == comp[j] or (pit_waits and j == pit):
					continue
				var a := _xz(spaces[i].center)
				var b := _xz(spaces[j].center)
				var gap: float = a.distance_to(b) - float(spaces[i].radius) - float(spaces[j].radius)
				var blocked := 0.0
				for k in n:
					if k != i and k != j and Geometry2D.get_closest_point_to_segment(_xz(spaces[k].center), a, b).distance_to(_xz(spaces[k].center)) < float(spaces[k].radius) + HALL_W:
						blocked = 1000.0
				if gap + blocked < best_score:
					best_score = gap + blocked
					best = [i, j, a.distance_to(b)]
		if best.is_empty():
			if not pit_waits:
				break
			pit_waits = false                        # now the pit, by its shortest clear line if it has one
			for e in pit_cand:
				if find.call(find, e[0]) != find.call(find, e[1]):
					parent[find.call(find, e[0])] = find.call(find, e[1])
					chosen.append(e)
				else:
					spare.append(e)
			continue
		parent[find.call(find, best[0])] = find.call(find, best[1])
		chosen.append(best)
		extra.append([best[0], best[1], "joins two pieces"])
	# start and exit: the two rooms furthest apart along the tree
	start = 0
	exit = n - 1
	# a second way into every room that has only one, where a clear line allows it
	var deg := {}
	for e in chosen:
		deg[e[0]] = deg.get(e[0], 0) + 1
		deg[e[1]] = deg.get(e[1], 0) + 1
	for i in n:
		if deg.get(i, 0) >= 2:
			continue
		var added := false
		for e in spare:
			if (e[0] == i or e[1] == i) and not chosen.has(e):
				chosen.append(e)
				deg[e[0]] = deg.get(e[0], 0) + 1
				deg[e[1]] = deg.get(e[1], 0) + 1
				added = true
				break
		if added:
			continue
		# no clear-line candidate: the nearest room not yet linked to it whose straight line
		# passes clear of every other room, if it isn't too far
		var bj := -1
		var bgap := LONG_HALL
		for j in n:
			if j == i or _has_edge(chosen, i, j):
				continue
			var a := _xz(spaces[i].center)
			var b := _xz(spaces[j].center)
			var gap: float = a.distance_to(b) - float(spaces[i].radius) - float(spaces[j].radius)
			if gap >= bgap:
				continue
			var clear := true
			for k in n:
				if k != i and k != j and Geometry2D.get_closest_point_to_segment(_xz(spaces[k].center), a, b).distance_to(_xz(spaces[k].center)) < float(spaces[k].radius) + HALL_W:
					clear = false
			if clear:
				bgap = gap
				bj = j
		if bj >= 0:
			chosen.append([mini(i, bj), maxi(i, bj), _xz(spaces[i].center).distance_to(_xz(spaces[bj].center))])
			extra.append([mini(i, bj), maxi(i, bj), "second way in"])
			deg[i] = deg.get(i, 0) + 1
			deg[bj] = deg.get(bj, 0) + 1
	for e in spare:
		if _enough_loops(chosen):
			break
		if not chosen.has(e):
			chosen.append(e)
	return chosen


func _has_edge(edges: Array, i: int, j: int) -> bool:
	for e in edges:
		if (e[0] == i and e[1] == j) or (e[0] == j and e[1] == i):
			return true
	return false


func _enough_loops(edges: Array) -> bool:
	var deg := {}
	for e in edges:
		deg[e[0]] = deg.get(e[0], 0) + 1
		deg[e[1]] = deg.get(e[1], 0) + 1
	var multi := 0
	for i in spaces.size():
		if deg.get(i, 0) >= 2:
			multi += 1
	if multi * 2 < spaces.size():
		return false
	# two routes start -> exit: no single link whose loss cuts them apart
	for skip in edges.size():
		if not _connected(edges, skip):
			return false
	return true


func _connected(edges: Array, skip: int) -> bool:
	var adj := {}
	for k in edges.size():
		if k == skip:
			continue
		var e: Array = edges[k]
		adj.get_or_add(e[0], []).append(e[1])
		adj.get_or_add(e[1], []).append(e[0])
	var seen := {start: true}
	var todo := [start]
	while not todo.is_empty():
		var x: int = todo.pop_back()
		for y in adj.get(x, []):
			if not seen.has(y):
				seen[y] = true
				todo.append(y)
	return seen.has(exit)


func _farthest_pair(edges: Array) -> Array:
	var best := [0, 0]
	var bd := -1.0
	for i in spaces.size():
		for j in range(i + 1, spaces.size()):
			var d := _xz(spaces[i].center).distance_to(_xz(spaces[j].center))
			if d > bd:
				bd = d
				best = [i, j]
	return best


## Long links get a small chamber halfway (a vestibule or antechamber), so hallways stay
## a sensible length and the floor gets transitional spaces of different sizes.
func _split_long(edges: Array) -> void:
	for k in range(edges.size() - 1, -1, -1):
		var e: Array = edges[k]
		var a: Dictionary = spaces[e[0]]
		var b: Dictionary = spaces[e[1]]
		var gap: float = _xz(a.center).distance_to(_xz(b.center)) - a.radius - b.radius
		if gap < LONG_HALL:
			continue
		var c := _make_space("chamber")
		var t: float = (a.radius + gap * 0.5) / (a.radius + gap + b.radius)
		c.center = a.center.lerp(b.center, t)
		c.center.y = snappedf(lerpf(a.center.y, b.center.y, 0.5), 0.5)
		c.angle = rng.randf() * TAU
		c.purpose = "passage"
		c.poly = outline(c)
		spaces.append(c)
		var ci := spaces.size() - 1
		edges[k] = [e[0], ci, 0.0]
		edges.append([ci, e[1], 0.0])


## Pull linked rooms' heights together until no hallway climbs steeper than MAX_GRADE.
func _ease_heights(edges: Array) -> void:
	for it in 80:
		var worst := 0.0
		for e in edges:
			var a: Dictionary = spaces[e[0]]
			var b: Dictionary = spaces[e[1]]
			if cluster.size() > maxi(e[0], e[1]) and cluster[e[0]] == cluster[e[1]]:
				continue                         # joined wall to wall: always level
			var run: float = maxf(_xz(a.center).distance_to(_xz(b.center)) - a.radius - b.radius, 2.0)
			var dy: float = door_y(b) - door_y(a)
			var over := absf(dy) - run * MAX_GRADE
			if over > 0.0:
				_lift(e[0], signf(dy) * over * 0.5)
				_lift(e[1], -signf(dy) * over * 0.5)
				worst = maxf(worst, over)
		if worst < 0.01:
			break


## The height its doorways are at: the floor, but a pit's are PIT_DEPTH up its wall (a dune bowl's, door_up).
static func door_y(s: Dictionary) -> float:
	return float(s.center.y) + (PIT_DEPTH if String(s.kind) == "pit" else float(s.get("door_up", 0.0)))


## Raise (or lower) a room, and every room joined wall to wall with it.
func _lift(i: int, dy: float) -> void:
	if i >= cluster.size():
		spaces[i].center.y += dy
		return
	for k in cluster.size():
		if cluster[k] == cluster[i]:
			spaces[k].center.y += dy


func _assign_purposes() -> void:
	spaces[start].purpose = "start"
	spaces[exit].purpose = "exit"


## A doorway on each room's outline facing the other room, and the hallway's floor line
## between them: a curve leaving each door straight out, climbing smoothly (never steeper
## than MAX_GRADE; the builder draws the steep parts as stairs).
func _link(i: int, j: int) -> void:
	var a: Dictionary = spaces[i]
	var b: Dictionary = spaces[j]
	var li := links.size()
	var jn = _join_of(i, j)
	if jn != null:
		# a thick doorway: the two doorways fixed when the rooms were set together, and a
		# short level passage straight between them
		var pi: Vector2 = _xz(a.center) + (jn.ra if jn.a == i else jn.rb)
		var ni: Vector2 = jn.na if jn.a == i else jn.nb
		var pj: Vector2 = _xz(b.center) + (jn.rb if jn.a == i else jn.ra)
		var nj: Vector2 = jn.nb if jn.a == i else jn.na
		var da := {"link": li, "pos": Vector3(pi.x, a.center.y, pi.y), "normal": Vector3(ni.x, 0, ni.y), "width": DOOR_W}
		var db := {"link": li, "pos": Vector3(pj.x, b.center.y, pj.y), "normal": Vector3(nj.x, 0, nj.y), "width": DOOR_W}
		for pr in [[a, pi], [b, pj]]:                  # (a thick doorway is level: where it meets a mezzanine's end, the nave has none)
			if _under_mezz(pr[0], pr[1]):
				pr[0].mezz = 0
		a.doors.append(da)
		b.doors.append(db)
		links.append({"a": i, "b": j, "da": da, "db": db, "join": true,
			"path": PackedVector3Array([da.pos, db.pos]), "flights": []})
		return
	# a few doorway choices at each end (turning the aim a little either way); the pair
	# whose hallway keeps clear of every room's walls and corners wins, the shortest of
	# those, then the one that faces most squarely
	var opts_a := _door_options(a, b, li)
	var opts_b := _door_options(b, a, li)
	var best := []
	var best_score := INF
	for ka in opts_a.size():
		for kb in opts_b.size():
			var r := _route_between(opts_a[ka], opts_b[kb])
			var clip := _clip_count(r[0], i, j)
			var cross := 0
			for other in links:
				if not other.get("join", false) and (_paths_cross(r[0], other.path) or _paths_crowd(r[0], other.path)):
					cross += 1
			var score: float = clip * 1000.0 + cross * 400.0 + _path_len(r[0]) + (ka + kb) * 3.0
			if score < best_score:
				best_score = score
				best = [opts_a[ka], opts_b[kb], r]
	if best_score >= 1000.0:
		clipped_links += 1
		var cf := _clip_first(best[2][0], i, j)
		if not cf.is_empty():
			_clips.append(cf)
	a.doors.append(best[0])
	b.doors.append(best[1])
	links.append({"a": i, "b": j, "da": best[0], "db": best[1], "path": best[2][0], "flights": best[2][1]})


## The hallway's floor line for link li, from its doorway at a to its doorway at b.
func _route(li: int) -> void:
	var l: Dictionary = links[li]
	var r := _route_between(l.da, l.db)
	l.path = r[0]
	l.flights = r[1]


## [path, flights] for a hallway from doorway da to doorway db.
func _route_between(da: Dictionary, db: Dictionary) -> Array:
	var p0: Vector3 = da.pos
	var p3: Vector3 = db.pos
	# a short straight run out of each doorway before the curve, so a hallway that turns
	# hard (two doorways near a room's corner) doesn't swing its wall across the opening
	var stub := clampf(_xz(p0).distance_to(_xz(p3)) * 0.12, 0.0, HALL_STUB)
	var s0: Vector3 = p0 + da.normal * stub
	var s3: Vector3 = p3 + db.normal * stub
	var run := _xz(s0).distance_to(_xz(s3))
	var reach := run * 0.38
	var p1: Vector3 = s0 + da.normal * reach
	var p2: Vector3 = s3 + db.normal * reach
	# the curve, finely sampled, with its length so far at each sample
	var dense := PackedVector3Array()
	var acc := PackedFloat32Array()
	var total := 0.0
	var line := []
	for k in 6:
		line.append(p0.lerp(s0, k / 6.0))
	for k in 121:
		line.append(s0.bezier_interpolate(p1, p2, s3, k / 120.0))
	for k in range(1, 7):
		line.append(s3.lerp(p3, k / 6.0))
	for q: Vector3 in line:
		if not dense.is_empty():
			total += _xz(q).distance_to(_xz(dense[dense.size() - 1]))
		dense.append(q)
		acc.append(total)
	# the climb as flights of whole steps with level landings between, level at both ends
	var dy := p3.y - p0.y
	var n := int(round(absf(dy) / STEP_RISE))
	var flights := []
	var run_k := STEP_RUN
	if n > 0:
		var nf := int(ceil(float(n) / FLIGHT_MAX))
		if n * run_k > total * 0.9:
			run_k = total * 0.9 / n                         # (never with MAX_GRADE, but just in case)
		# the flights (with short landings between them) gathered in the middle of the
		# hallway, where its curve is straightest: a stair on a tight bend is too steep on
		# its inside to walk
		var free := total - n * run_k
		var landing := clampf(free * 0.15, 1.2, 2.4) if nf > 1 else 0.0
		if n * run_k + landing * (nf - 1) > total - 0.8:   # (a short hallway: the landings pushed the last steps past its end)
			run_k = maxf((total - 0.8 - landing * (nf - 1)) / n, STEP_RISE * 1.3)
		var group_len := n * run_k + landing * (nf - 1)
		var at := maxf((total - group_len) * 0.5, 0.5)
		var done := 0
		for f in nf:
			var cnt := (n - done) / (nf - f)
			flights.append({"s0": at, "steps": cnt, "run": run_k, "y0": p0.y + signf(dy) * done * STEP_RISE, "dir": signf(dy)})
			at += cnt * run_k + landing
			done += cnt
	# the path: a point about every 1.2 m plus one at each flight's ends, at the profile's height
	var marks := []
	var count := maxi(int(total / 1.2), 6)
	for k in count + 1:
		marks.append(total * k / count)
	for f in flights:
		marks.append(f.s0 + 0.001)
		marks.append(f.s0 + f.steps * f.run - 0.001)
	marks.sort()
	var path := PackedVector3Array()
	var di := 1
	for sd: float in marks:
		while di < dense.size() - 1 and acc[di] < sd:
			di += 1
		var t := clampf((sd - acc[di - 1]) / maxf(acc[di] - acc[di - 1], 0.0001), 0.0, 1.0)
		var q := dense[di - 1].lerp(dense[di], t)
		q.y = _profile(sd, p0.y, flights)
		path.append(q)
	return [path, flights]


## Two hallways leaving the same room can get their doorways in the wrong order, so they
## cross just outside it and their walls cut through each other: swap those two doorways
## (position and facing) and route both again, until nothing crosses.
func _untangle() -> void:
	for it in 6:
		var swapped := false
		for i in links.size():
			for j in range(i + 1, links.size()):
				var li: Dictionary = links[i]
				var lj: Dictionary = links[j]
				var room := -1
				for r in [li.a, li.b]:
					if r == lj.a or r == lj.b:
						room = r
				if room < 0 or li.get("join", false) or lj.get("join", false) or not _paths_cross(li.path, lj.path):
					continue
				var di: Dictionary = li.da if li.a == room else li.db
				var dj: Dictionary = lj.da if lj.a == room else lj.db
				for k in ["pos", "normal", "upper"]:
					var t = di.get(k)
					if dj.has(k):
						di[k] = dj[k]
					else:
						di.erase(k)
					if t != null:
						dj[k] = t
					else:
						dj.erase(k)
				var before := [li.path, li.flights, lj.path, lj.flights]
				var clip0 := _clip_count(li.path, li.a, li.b) + _clip_count(lj.path, lj.a, lj.b)
				_route(i)
				_route(j)
				if _clip_count(li.path, li.a, li.b) + _clip_count(lj.path, lj.a, lj.b) > clip0:
					for k in ["pos", "normal", "upper"]:             # (undo: it would clip a room)
						var t = di.get(k)
						if dj.has(k):
							di[k] = dj[k]
						else:
							di.erase(k)
						if t != null:
							dj[k] = t
						else:
							dj.erase(k)
					li.path = before[0]
					li.flights = before[1]
					lj.path = before[2]
					lj.flights = before[3]
					continue
				swapped = true
		if not swapped:
			return


## Two hallways running so close (beyond 3 m from their ends) that their walls would meet.
static func _paths_crowd(p: PackedVector3Array, q: PackedVector3Array) -> bool:
	var lp := _path_len(p)
	var lq := _path_len(q)
	var ap := 0.0
	for a in p.size():
		if a > 0:
			ap += Vector2(p[a].x - p[a - 1].x, p[a].z - p[a - 1].z).length()
		if ap < 3.0 or lp - ap < 3.0:
			continue
		var aq := 0.0
		for b in q.size():
			if b > 0:
				aq += Vector2(q[b].x - q[b - 1].x, q[b].z - q[b - 1].z).length()
			if aq < 3.0 or lq - aq < 3.0:
				continue
			if absf(p[a].y - q[b].y) < 6.0 and Vector2(p[a].x - q[b].x, p[a].z - q[b].z).length() < HALL_W + 1.0:
				return true
	return false


static func _paths_cross(p: PackedVector3Array, q: PackedVector3Array) -> bool:
	for a in range(1, p.size()):
		for b in range(1, q.size()):
			if absf(p[a].y - q[b].y) > 6.0:
				continue
			if Geometry2D.segment_intersects_segment(Vector2(p[a - 1].x, p[a - 1].z), Vector2(p[a].x, p[a].z),
					Vector2(q[b - 1].x, q[b - 1].z), Vector2(q[b].x, q[b].z)) != null:
				return true
	return false


## Floor height along a hallway: level, except up (or down) each flight in a straight line
## from its first step's foot to its last step's top.
static func _profile(sd: float, y_start: float, flights: Array) -> float:
	var y := y_start
	for f in flights:
		var length: float = f.steps * f.run
		if sd <= f.s0:
			return y
		var t := clampf((sd - f.s0) / length, 0.0, 1.0)
		y = f.y0 + f.dir * f.steps * STEP_RISE * t
		if t < 1.0:
			return y
	return y





func _door(s: Dictionary, toward: Vector2, link_index: int, toward_y: float = 0.0) -> Dictionary:
	var c := _xz(s.center)
	var dir := (toward - c).normalized()
	if String(s.kind) == "great":
		return _great_door(s, dir, link_index, toward_y)
	if String(s.kind) == "nave" and int(s.get("mezz", 0)) != 0 and not _no_upper:
		var up := _nave_door(s, dir, link_index, toward_y)
		if not up.is_empty():
			return up
	if String(s.kind) == "chasm":
		return _chasm_door(s, dir, link_index)
	var h := _hit(s, dir)
	# caverns: keep doorways well apart, so the flat rock round each frame stays a short
	# band and never runs into the next one (try turning a little either way)
	if String(s.kind) == "cavern":
		var best_gap := -1.0
		for off in [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0]:
			var hh := _hit(s, dir.rotated(deg_to_rad(off)))
			var gap := INF
			for d in s.doors:
				gap = minf(gap, Vector2(d.pos.x, d.pos.z).distance_to(hh[0]))
			if gap >= CAVE_DOOR_GAP:
				h = hh
				break
			if gap > best_gap:                 # (none far enough: the one furthest from the rest)
				best_gap = gap
				h = hh
	var hit: Vector2 = h[0]
	if String(s.kind) == "nave":
		hit = _nave_bay(s, hit)
	# keep clear of the room's other doorways (a thick doorway's spot is fixed early)
	if String(s.kind) != "cavern":
		for off in [0.0, 20.0, -20.0, 40.0, -40.0, 60.0, -60.0, 80.0, -80.0]:
			var hh := _hit(s, dir.rotated(deg_to_rad(off)))
			var q: Vector2 = hh[0]
			if String(s.kind) == "nave":
				q = _nave_bay(s, q)
			var free := not _under_mezz(s, q)
			for d in s.doors:
				if Vector2(d.pos.x, d.pos.z).distance_to(q) < (PIT_DOOR_GAP if String(s.kind) == "pit" else DOOR_W + 1.0):
					free = false
			if free:
				h = hh
				hit = q
				break
	if _under_mezz(s, hit):                          # (no lower doorway clear of the mezzanine: use its top)
		var up := _nave_door(s, dir, link_index, toward_y, true)
		if not up.is_empty():
			return up
	var high := RuinGrotto.HIGH if String(s.kind) == "root_slide" and RuinGrotto.is_high(s, h[1]) else 0.0
	var d := {"link": link_index, "pos": Vector3(hit.x, door_y(s) + high, hit.y),
		"normal": Vector3(h[1].x, 0, h[1].y), "width": DOOR_W}
	if not _propose:
		s.doors.append(d)
	return d


## Is wall point p at a nave's mezzanine end (the end wall, or the side walls along the
## mezzanine and its stair)? A lower doorway there would open into the terrace's face.
func _under_mezz(s: Dictionary, p: Vector2) -> bool:
	if String(s.kind) != "nave" or int(s.get("mezz", 0)) == 0:
		return false
	var ax := Vector2.from_angle(s.angle) * float(s.mezz)
	return (p - _xz(s.center)).dot(ax) > float(s.length) * 0.5 - NAVE_MEZZ_D - 1.5


## A doorway at the top of a nave's mezzanine stair (Noah, Dec 15 2026: stairs should lead to
## a doorway, for a sense of progression): in the end wall, in line with the stair, or in a
## side wall on the mezzanine. Taken for the rooms that lie toward that end or above, and
## most of the others not much below; {} for a lower doorway instead.
func _nave_door(s: Dictionary, dir: Vector2, link_index: int, toward_y: float, must: bool = false) -> Dictionary:
	var e := float(s.mezz)
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var hl: float = s.length * 0.5
	var hw: float = s.width * 0.5
	var y: float = s.center.y
	var toward_end := dir.dot(ax * e) > -0.2
	var keen := posmod(hash([link_index, int(c.x * 10.0), int(c.y * 10.0)]), 4) != 0     # (most of the time; the same answer every call)
	if not must and (toward_y < y - 2.5 or not (toward_y >= y + 1.5 or toward_end or keen)):
		return {}
	var socks := [[c + ax * e * hl, ax * e]]                                           # in line with the stair
	for sd: float in [-1.0, 1.0]:
		# either side, on the mezzanine: in its bay, between the arcade's last two piers (like
		# every side doorway), so no pier or arch stands in it
		socks.append([_nave_bay(s, c + ax * e * (hl - NAVE_MEZZ_D * 0.5) + ac * sd * hw), ac * sd])
	var best := {}
	var best_score := INF
	for sk in socks:
		var free := true
		for d in s.doors:
			if Vector2(d.pos.x, d.pos.z).distance_to(sk[0]) < DOOR_W + 1.0:
				free = false
		if not free or (not must and (sk[1] as Vector2).dot(dir) < 0.0):    # (one facing away sends the hallway round the room)
			continue
		var score: float = 1.0 - (sk[1] as Vector2).dot(dir)
		if score < best_score:
			best_score = score
			best = {"link": link_index, "pos": Vector3(sk[0].x, y + TIER_H, sk[0].y),
				"normal": Vector3(sk[1].x, 0, sk[1].y), "width": DOOR_W, "upper": true}
	if not best.is_empty() and not _propose:
		s.doors.append(best)
	return best


## Where a ray from the room's centre leaves its outline: [point, outward normal], kept off the corners.
func _hit(s: Dictionary, dir: Vector2) -> Array:
	var c := _xz(s.center)
	if s.has("arm"):                               # a cross: only in the ends of its arms, clear of the inner corners
		var v := dir.rotated(-float(s.angle))
		var out := Vector2(signf(v.x), 0) if absf(v.x) > absf(v.y) else Vector2(0, signf(v.y))
		var side := Vector2(-out.y, out.x)
		var along := clampf(v.dot(side) / maxf(v.dot(out), 0.01) * float(s.half), -float(s.arm) + 4.0, float(s.arm) - 4.0)
		return [c + (out * float(s.half) + side * along).rotated(s.angle), out.rotated(s.angle)]
	var poly: PackedVector2Array = s.poly
	var far := c + dir * 200.0
	for k in poly.size():
		var e0 := poly[k]
		var e1 := poly[(k + 1) % poly.size()]
		var x = Geometry2D.segment_intersects_segment(c, far, e0, e1)
		if x != null:
			var t := (e1 - e0).normalized()
			var edge_n := Vector2(t.y, -t.x)       # outward for a counter-clockwise outline
			if edge_n.dot(dir) < 0.0:
				edge_n = -edge_n
			var along := (Vector2(x) - e0).dot(t)
			var len := e0.distance_to(e1)
			var hit := e0 + t * clampf(along, DOOR_W * 0.5 + 0.6, maxf(len - DOOR_W * 0.5 - 0.6, DOOR_W * 0.5 + 0.6))
			return [hit, edge_n]
	return [c, dir]


## A doorway in a nave's long wall goes in the middle of a bay (between two piers of the
## arcade), never behind a pier. Same bay layout as RuinBuilder._nave.
func _nave_bay(s: Dictionary, hit: Vector2) -> Vector2:
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var u := (hit - c).dot(ax)
	var v := (hit - c).dot(ac)
	if absf(absf(v) - float(s.width) * 0.5) > 0.6:
		return hit                     # an end wall: the nave's middle is open
	var bay: float = s.bay
	var nb := int(floor((float(s.length) - 2.0) / bay))
	var best := u
	var bd := INF
	for k in nb:
		var x := -nb * bay * 0.5 + (k + 0.5) * bay
		if absf(x - u) < bd:
			bd = absf(x - u)
			best = x
	return c + ax * best + ac * v


## A great hall's doorways sit at fixed places on either level: the end wall's middle, or a
## side wall in the middle of a bay well clear of the stair and terrace edge. A doorway
## goes on the terrace when the room it leads to is higher (so the hallway climbs less).
func _great_door(s: Dictionary, dir: Vector2, link_index: int, toward_y: float) -> Dictionary:
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var hl: float = s.length * 0.5
	var hw: float = s.width * 0.5
	var split: float = hl - float(s.tier_depth)
	var nb := int(floor((float(s.length) - 2.0) / GREAT_BAY))
	# up on the terrace, at the top of the stairs, most of the time (Noah, Dec 15 2026: stairs
	# should lead to a doorway): for rooms above, toward the terrace's end, or (mostly) level
	var y0: float = s.center.y
	var keen := posmod(hash([link_index, int(c.x * 10.0), int(c.y * 10.0)]), 4) != 0
	var want_up: bool = toward_y >= y0 + 1.5 or (toward_y > y0 - 2.5 and (dir.dot(ax) > -0.2 or (keen and dir.dot(ax) > -0.6)))
	var best := {}
	var best_score := INF
	for up in ([true, false] if want_up else [false, true]):
		var socks := []
		socks.append([c + ax * (hl if up else -hl), ax * (1.0 if up else -1.0)])
		if up and String(s.stairs) == "twin":                # in line with each of a pair of stairs
			for sd: float in [-1.0, 1.0]:
				socks.append([c + ax * hl + ac * sd * (hw - float(s.aisle) - 3.6), ax])
		for k in nb:
			var u := -nb * GREAT_BAY * 0.5 + (k + 0.5) * GREAT_BAY
			if (up and u > split + 2.5) or (not up and u < split - float(GREAT_BAY) * 0.85):
				for sd: float in [-1.0, 1.0]:
					socks.append([c + ax * u + ac * sd * hw, ac * sd])
		for sk in socks:
			var free := true
			for d in s.doors:
				if Vector2(d.pos.x, d.pos.z).distance_to(sk[0]) < DOOR_W + 2.0:
					free = false
			if not free:
				continue
			var score: float = 1.0 - (sk[1] as Vector2).dot(dir)
			if score < best_score:
				best_score = score
				best = {"link": link_index, "pos": Vector3(sk[0].x, s.center.y + (TIER_H if up else 0.0), sk[0].y),
					"normal": Vector3(sk[1].x, 0, sk[1].y), "width": DOOR_W, "upper": up}
		if not best.is_empty():
			break
	if best.is_empty():                     # (every socket taken: fall back to the ray)
		var h := _hit(s, dir)
		best = {"link": link_index, "pos": Vector3(h[0].x, s.center.y, h[0].y), "normal": Vector3(h[1].x, 0, h[1].y), "width": DOOR_W}
	if not _propose:
		s.doors.append(best)
	return best


## A chasm hall's doorways: each end wall's middle, or a side wall in the middle of either
## solid half (never onto the chasm).
func _chasm_door(s: Dictionary, dir: Vector2, link_index: int) -> Dictionary:
	var c := _xz(s.center)
	var ax := Vector2.from_angle(s.angle)
	var ac := Vector2(-ax.y, ax.x)
	var hl: float = s.length * 0.5
	var hw: float = s.width * 0.5
	var mid_half: float = (hl + float(s.gap) * 0.5) * 0.5
	var socks := [[c + ax * hl, ax], [c - ax * hl, -ax]]
	for su: float in [-1.0, 1.0]:
		for sd: float in [-1.0, 1.0]:
			socks.append([c + ax * su * mid_half + ac * sd * hw, ac * sd])
	var best := {}
	var best_score := INF
	for sk in socks:
		var free := true
		for d in s.doors:
			if Vector2(d.pos.x, d.pos.z).distance_to(sk[0]) < DOOR_W + 2.0:
				free = false
		if not free:
			continue
		var score: float = 1.0 - (sk[1] as Vector2).dot(dir)
		if score < best_score:
			best_score = score
			best = {"link": link_index, "pos": Vector3(sk[0].x, s.center.y, sk[0].y), "normal": Vector3(sk[1].x, 0, sk[1].y), "width": DOOR_W}
	if best.is_empty():
		var h := _hit(s, dir)
		best = {"link": link_index, "pos": Vector3(h[0].x, s.center.y, h[0].y), "normal": Vector3(h[1].x, 0, h[1].y), "width": DOOR_W}
	if not _propose:
		s.doors.append(best)
	return best


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
