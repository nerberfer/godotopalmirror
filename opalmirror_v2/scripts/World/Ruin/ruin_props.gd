class_name RuinProps
extends RefCounted
## The props layer of the ruin generator: loose things on the floor that dress a room
## without changing how it plays. It runs once the floor is built and its collision exists
## (after torches and rubble), and before the props check (verify), which drops anything
## that breaks a rule. Nothing here collides: props never impede movement.
##
## Bones (tools/kit/bone_build.py, models in assets/models/props): placed sparingly, in heaps
## by the walls. Many rooms get none; a few get one heap of 3-5; at most one a floor is a
## charnel room with 2-3 heaps of 4-7. Thighs and beast bones also lie alone: most rooms get
## one or two. Darker, more ruined rooms lean toward
## more bones and toward the worn versions. Beast bones only come broken and lie by walls.
##
## Pots (tools/kit/pottery_build.py): about 30 a floor (Noah), in groups of 3-7 packed against
## walls, big pots at the back and small ones in front, in rooms (bigger rooms more often,
## and a room can take several groups) and along hallway walls. More ruined rooms lean
## toward worn pots. Each is a RuinPot: it doesn't block you, and bursts into pieces when you
## walk, dash, slide or swing into it (jars and urns may spill loot).
##
## Growth (Noah, Dec 15 2026): each floor rolls a heatmap of overgrowth (growth_map): one or
## two rooms are the most overgrown, and growth fades room by room (through the doorways)
## away from them. It is the floor's own, independent of how ruined a room is, and every
## plant or natural prop added later reads it (growth). Ferns (tools/kit/fern_build.py) grow
## in patches of one species: along wall bases and in corners, thicker round fallen stone
## and under caved-in ceilings, more in caverns; the large ones also out on the floor, off
## the paths between doorways.

const DIR := "res://assets/models/props/"
const TEX := "res://assets/textures/props/"
## A room's share of bones: [chance, how many (min, max)]. Rolled once per room.
## Bones come in heaps (Noah, 2026-12-14): [chance, heaps (min, max), bones a heap (min, max)].
const DENSITY := {"none": [0.5, 0, 0, 0, 0], "few": [0.36, 1, 1, 3, 5], "charnel": [0.14, 2, 3, 4, 7]}
const HEAP_GAP := 0.08           # between two bones of one heap (they may lie close)
## The biggest bones (beast bones, thighs) also lie alone (Noah, 2026-12-14): most rooms get
## one or two, whatever their heaps.
const LONE_CHANCE := 0.7
const LONE := Vector2i(1, 2)
## More ruin, more bones: the none / charnel chances shift by the room's ruin level (0-3).
const RUIN_SHIFT := [0.0, 0.05, 0.1, 0.15]
## Share of worn bones by ruin level.
const WORN := [0.25, 0.45, 0.65, 0.85]
## What a bone is: [weight, pieces, where] (where: "wall" by a wall base, "corner", "floor").
const BONES := [
	[0.32, ["bone_clump_a", "bone_clump_b", "bone_clump_c"], "corner"],
	[0.2, ["bone_long_s_a", "bone_long_s_b"], "wall"],
	[0.18, ["bone_long_m_a", "bone_long_m_b"], "wall"],
	[0.18, ["bone_rib_a", "bone_rib_b", "bone_rib_c"], "floor"],
	[0.12, ["bone_long_l_snap_a", "bone_long_l_snap_b", "bone_long_l_half_a", "bone_long_l_half_b"], "wall"],
]
## Pots a floor (min, max), and pots in a group (min, max).
const POTS_PER_FLOOR := Vector2i(26, 34)
const POT_GROUP := Vector2i(3, 7)
## A hallway pot group keeps this far from either end of the hall (its doorways).
const HALL_END_CLEAR := 2.5
## Chance a jar or urn holds loot (with ~30 pots a floor, about what ~11 pots gave before).
const POT_LOOT := 0.35
## Pot shapes: [weight, shape, spills loot]. Each has an _a and a _b.
const POTS := [[0.25, "pot_jar", true], [0.2, "pot_urn", true], [0.25, "pot_flask", false], [0.3, "pot_bowl", false]]
const POT_GAP := 0.04            # between two pots of a group
const DOOR_CLEAR := 4.2          # floor round a doorway kept bare (CLEAR_DEPTH and a bit)
const CHEST_CLEAR := 1.6
const GAP := 0.35                # between two props
# growth: the heatmap (growth_map) and the ferns that read it
const GROWTH_FADE := 0.4         # overgrowth kept per room further from a hub (Noah)
const GROWTH_JITTER := 0.12
const FERN_PER_M2 := 0.09        # fern patches per square metre at full overgrowth
const FERN_CAVERN := 1.5         # (caverns: damp rock, more of them)
const FERN_GROTTO := 1.6         # (the Grotto: more of them, and no room without: at least FERN_LEAST overgrown)
const FERN_LEAST := 0.6
const FERN_SPECIES := {          # species -> its pieces, smallest first
	"broad": ["fern_broad_sprig", "fern_broad_clump", "fern_broad_large"],
	"sword": ["fern_sword_sprig", "fern_sword_clump"],
	"lacy": ["fern_lacy_sprig", "fern_lacy_clump", "fern_lacy_large"],
	"plume": ["fern_plume_sprig", "fern_plume_clump", "fern_plume_large"],
	"lady": ["fern_lady_sprig", "fern_lady_clump"],
}
const FERN_SPRIG_SCALE := 1.5    # sprigs drawn half again as big (Noah: they barely showed)
const FERN_R := {"sprig": 0.27, "clump": 0.45, "large": 0.9}    # how much floor each spreads over (for spacing)
const FERN_DOOR := {"sprig": 2.4, "clump": 3.2, "large": DOOR_CLEAR}
const FERN_PATH := 1.8           # a large fern keeps this far off the line between two doorways
const FLOOR_TOL := 0.04          # a prop's ends must find the room's own floor within this

var b: RuinBuilder
var g: RuinGraph
var rng := RandomNumberGenerator.new()
## Everything placed: {piece, xf (Transform3D), room, group, ends (PackedVector3Array)}.
var placed: Array = []
## What the props check removed: [piece, room, reason].
var dropped: Array = []
var room_density := {}           # room index -> "none" / "few" / "charnel" (bones)
var room_pots := {}              # "s<room>" / "l<hall>" -> pots placed there
var pots: Array = []             # the RuinPot nodes, once built
## Room index -> overgrowth 0..1 (1 at the floor's most overgrown rooms); see growth_map.
var growth := {}
var growth_hubs: Array = []      # the most overgrown rooms
var room_ferns := {}             # room index -> ferns placed there
var _fern_m: StandardMaterial3D
var _meshes := {}
var _mat: StandardMaterial3D
var _clay: StandardMaterial3D


func place(builder: RuinBuilder, graph: RuinGraph, space: PhysicsDirectSpaceState3D) -> void:
	b = builder
	g = graph
	rng.seed = hash([g.rng.seed, "props"])
	for i in g.spaces.size():
		var s: Dictionary = g.spaces[i]
		if s.get("poly", PackedVector2Array()).size() < 3 or String(s.kind) == "dune_bowl":     # (nothing lies still on the bowl's sliding sand)
			continue
		var lvl := _room_ruin(i)
		var tier := _tier(lvl)
		if tier == "charnel" and room_density.values().has("charnel"):
			tier = "few"                         # sparingly: one charnel room a floor at most
		room_density[i] = tier
		var heaps := rng.randi_range(int(DENSITY[tier][1]), int(DENSITY[tier][2]))
		var made := 0
		for _t in heaps * 4:
			if made >= heaps:
				break
			if _bone_heap(i, s, lvl, space, rng.randi_range(int(DENSITY[tier][3]), int(DENSITY[tier][4]))) > 0:
				made += 1
		if rng.randf() < LONE_CHANCE:
			var lone := rng.randi_range(LONE.x, LONE.y)
			var lay := 0
			for _t in lone * 8:
				if lay >= lone:
					break
				if _lone_bone(i, s, lvl, space):
					lay += 1
	_place_pot_groups(space)
	growth_map()
	if not b.mine:                                # (nothing green this deep)
		_place_ferns(space)


## One big bone on its own (a thigh or a beast bone): along a wall, or out on the floor at
## any angle.
func _lone_bone(i: int, s: Dictionary, lvl: int, space: PhysicsDirectSpaceState3D) -> bool:
	var kind: Array = BONES[2] if rng.randf() < 0.5 else BONES[4]
	var pieces: Array = kind[1]
	var piece: String = pieces[rng.randi() % pieces.size()]
	if rng.randf() < float(WORN[clampi(lvl, 0, 3)]):
		piece += "_worn"
	var at := Vector2.INF
	var yaw := rng.randf() * TAU
	if rng.randf() < 0.6:
		var spot := _by_wall(s.poly, false)
		if spot.is_empty():
			return false
		at = spot[0]
		yaw = -(spot[1] as Vector2).angle() + rng.randf_range(-0.4, 0.4)
	else:
		at = _in_room(s.poly)
	if at == Vector2.INF:
		return false
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, float(s.center.y) + 0.002, at.y))
	var p := {"piece": piece, "xf": xf, "room": i, "group": "s%d" % i, "ends": _ends(piece, xf)}
	if _breaks(p, space) != "":
		return false
	placed.append(p)
	return true


## A heap of bones by a wall: a long bone laid along the wall first, then ribs, clumps and
## smaller bones piled round it, each at the free spot nearest the heap's middle. Returns how
## many lay (a heap of fewer than three is taken back).
func _bone_heap(i: int, s: Dictionary, lvl: int, space: PhysicsDirectSpaceState3D, count: int) -> int:
	var spot := _by_wall(s.poly, rng.randf() < 0.4)
	if spot.is_empty():
		return 0
	var anchor: Vector2 = spot[0]
	var along: Vector2 = (spot[1] as Vector2).normalized()
	var inward := along.orthogonal()
	if not Geometry2D.is_point_in_polygon(anchor + inward * 0.6, s.poly):
		inward = -inward
	var heap := rng.randi()
	var lay: Array[Vector2] = []
	for k in count:
		var kind: Array = BONES[rng.randi_range(1, 2) if rng.randf() < 0.5 else 4] if k == 0 else _pick_kind()
		var pieces: Array = kind[1]
		var piece: String = pieces[rng.randi() % pieces.size()]
		if rng.randf() < float(WORN[clampi(lvl, 0, 3)]):
			piece += "_worn"
		var mid := anchor
		if not lay.is_empty():
			mid = Vector2.ZERO
			for q in lay:
				mid += q
			mid /= lay.size()
		var best: Dictionary = {}
		var best_d := INF
		for _c in (6 if lay.is_empty() else 16):
			var c := anchor + along * rng.randf_range(-0.3, 0.3)
			if not lay.is_empty():
				c = anchor + along * rng.randf_range(-1.8, 1.8) + inward * rng.randf_range(0.0, 1.4)
			var d := c.distance_to(mid)
			if d >= best_d:
				continue
			# long bones lie roughly along the wall, the rest any way
			var yaw := -along.angle() + rng.randf_range(-0.5, 0.5) if String(kind[2]) == "wall" else rng.randf() * TAU
			var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, float(s.center.y) + 0.002, c.y))
			var p := {"piece": piece, "xf": xf, "room": i, "group": "s%d" % i, "ends": _ends(piece, xf), "heap": heap}
			if _breaks(p, space) != "":
				continue
			best = p
			best_d = d
		if best.is_empty():
			continue
		placed.append(best)
		lay.append(Vector2((best.xf as Transform3D).origin.x, (best.xf as Transform3D).origin.z))
	if lay.size() < 3:
		placed.resize(placed.size() - lay.size())
		return 0
	return lay.size()


## Rules every prop must keep, checked against the finished floor; a prop that breaks one is
## removed (the floor itself is fine). Returns the number removed.
func verify(space: PhysicsDirectSpaceState3D) -> int:
	var keep: Array = []
	for p in placed:
		var why := _breaks(p, space)
		if why == "":
			keep.append(p)
		else:
			dropped.append([p.piece, p.room, why])
	placed = keep
	return dropped.size()


## Put the meshes in the world: one MultiMesh per piece per room group, hidden with the room
## when it's far (RuinBuilder.details). No collision of any kind.
func build() -> void:
	var shapes := {}
	for p in placed:
		if p.get("pot", false):
			shapes[String(p.shape) + "_frags"] = true
	RuinPot.prewarm(shapes.keys())
	var by := {}
	for p in placed:
		if p.get("pot", false):
			var aabb := _mesh(p.piece).get_aabb()
			var pot := RuinPot.make(_mesh(p.piece), String(p.shape) + "_frags", _clay_mat(), float(p.r), aabb.size.y, bool(p.loot))
			pot.inward = p.get("inward", Vector3.ZERO)
			b.solid.add_child(pot)
			pot.global_transform = p.xf
			b.details.get_or_add(String(p.group), []).append(pot)
			pots.append(pot)
			continue
		by.get_or_add(String(p.group) + "|" + String(p.piece), []).append(p.xf)
	for key: String in by:
		var arr: Array = by[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(key.get_slice("|", 1))
		mm.instance_count = arr.size()
		for k in arr.size():
			mm.set_instance_transform(k, arr[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _fern_mat() if key.get_slice("|", 1).begins_with("fern_") else _bone_mat()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # (too small to matter; saves draws)
		b.solid.add_child(mmi)
		b.details.get_or_add(key.get_slice("|", 0), []).append(mmi)


func _tier(lvl: int) -> String:
	var shift: float = RUIN_SHIFT[clampi(lvl, 0, 3)]
	var r := rng.randf()
	var none: float = float(DENSITY.none[0]) - shift
	var charnel: float = float(DENSITY.charnel[0]) + shift * 0.5
	if r < none:
		return "none"
	if r < none + charnel:
		return "charnel"
	return "few"


func _room_ruin(i: int) -> int:
	return int(b.room_ruin[i]) if i < b.room_ruin.size() else b.ruin_base


func _pick_kind() -> Array:
	var r := rng.randf()
	for e in BONES:
		r -= float(e[0])
		if r <= 0.0:
			return e
	return BONES[0]


## About 30 pots a floor, in groups: each group picks a room (by floor area) or a hallway
## (by length), halving that place's chance for the next, packs 3-7 pots against a wall
## there, and counts what stood (a group that can't stand three is taken back).
func _place_pot_groups(space: PhysicsDirectSpaceState3D) -> void:
	var sites: Array = []                       # [weight, "room" / "hall", index]
	for i in g.spaces.size():
		var poly: PackedVector2Array = g.spaces[i].get("poly", PackedVector2Array())
		if poly.size() >= 3 and String(g.spaces[i].kind) != "dune_bowl":
			sites.append([absf(_area(poly)), "room", i])
	for li in g.links.size():
		var hl := _hall_len(li)
		if hl >= HALL_END_CLEAR * 2.0 + 2.0:
			sites.append([hl * 3.0, "hall", li])
	if sites.is_empty():
		return
	var total := 0.0
	for st in sites:
		total += float(st[0])
	var target := rng.randi_range(POTS_PER_FLOOR.x, POTS_PER_FLOOR.y)
	var got := 0
	var tries := 0
	while got < target and tries < 60:
		tries += 1
		var r := rng.randf() * total
		var site: Array = sites[0]
		for st in sites:
			r -= float(st[0])
			if r <= 0.0:
				site = st
				break
		var want := mini(rng.randi_range(POT_GROUP.x, POT_GROUP.y), maxi(target - got, POT_GROUP.x))
		var n := _pot_group(site, want, space)
		if n > 0:
			var key := ("s%d" if site[1] == "room" else "l%d") % int(site[2])
			room_pots[key] = int(room_pots.get(key, 0)) + n
			# spread them out: a place that has taken a group is half as likely to take another
			total -= float(site[0]) * 0.5
			site[0] = float(site[0]) * 0.5
		got += n


## A group of pots packed against a wall: the biggest first, each later one at the free spot
## nearest the group's middle (so they heap rather than line up), smaller ones further out.
## Returns how many stood.
func _pot_group(site: Array, count: int, space: PhysicsDirectSpaceState3D) -> int:
	var anchor := Vector2.INF
	var along := Vector2.RIGHT
	var inward := Vector2.UP
	var y := 0.0
	var lvl := 0
	var room := -1
	var hall := -1
	if site[1] == "room":
		room = int(site[2])
		var s: Dictionary = g.spaces[room]
		var spot := _by_wall(s.poly, rng.randf() < 0.35)
		if spot.is_empty():
			return 0
		anchor = spot[0]
		along = (spot[1] as Vector2).normalized()
		inward = along.orthogonal()
		if not Geometry2D.is_point_in_polygon(anchor + inward * 0.6, s.poly):
			inward = -inward
		y = float(s.center.y)
		lvl = _room_ruin(room)
	else:
		hall = int(site[2])
		var path: PackedVector3Array = g.links[hall].path
		var at := rng.randf_range(HALL_END_CLEAR + 1.0, _hall_len(hall) - HALL_END_CLEAR - 1.0)
		var pt := _hall_at(path, at)
		along = Vector2(pt[1].x, pt[1].z).normalized()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		inward = -along.orthogonal() * side
		anchor = Vector2(pt[0].x, pt[0].z) - inward * (RuinGraph.HALL_W * 0.5 - 0.42)
		y = float(pt[0].y)
		lvl = b.ruin_base
	# choose the group's pots, biggest first
	var picks: Array = []
	for k in count:
		var pick := _pick_pot()
		var shape: String = String(pick[1]) + ("_a" if rng.randf() < 0.5 else "_b")
		var piece := shape + ("_worn" if rng.randf() < float(WORN[clampi(lvl, 0, 3)]) else "")
		var aabb := _mesh(piece).get_aabb()
		picks.append([piece, shape, maxf(aabb.size.x, aabb.size.z) * 0.5, bool(pick[2]) and rng.randf() < POT_LOOT, aabb.size.y])
	picks.sort_custom(func(a, c): return a[4] > c[4])
	var stood: Array[Vector2] = []
	for pk in picks:
		var r: float = pk[2]
		var mid := anchor
		if not stood.is_empty():
			mid = Vector2.ZERO
			for q in stood:
				mid += q
			mid /= stood.size()
		var best: Dictionary = {}
		var best_d := INF
		for _c in (1 if stood.is_empty() else 16):
			# the first stands against the wall; the rest spread along it and out in front,
			# the bigger ones kept back toward the wall
			var c := anchor + inward * maxf(r - 0.3, 0.0)
			if not stood.is_empty():
				c = anchor + along * rng.randf_range(-1.4, 1.4) + inward * rng.randf_range(0.0, 1.0)
			var d := c.distance_to(mid) + inward.dot(c - anchor) * r * 1.5
			if d >= best_d:
				continue
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(c.x, y + 0.002, c.y))
			var o := xf.origin
			var p := {"piece": pk[0], "shape": pk[1], "xf": xf, "pot": true, "r": r, "loot": pk[3],
					"inward": Vector3(inward.x, 0.0, inward.y),
					"ends": PackedVector3Array([o, o + Vector3(r, 0, 0), o - Vector3(r, 0, 0), o + Vector3(0, 0, r), o - Vector3(0, 0, r)])}
			if room >= 0:
				p.room = room
				p.group = "s%d" % room
			else:
				p.room = -1 - hall
				p.hall = hall
				p.y = y
				p.group = "l%d" % hall
			if _breaks(p, space) != "":
				continue
			best = p
			best_d = d
		if best.is_empty():
			if stood.is_empty():
				return 0                         # (the wall spot itself won't take a pot)
			continue
		placed.append(best)
		stood.append(Vector2((best.xf as Transform3D).origin.x, (best.xf as Transform3D).origin.z))
	if stood.size() < POT_GROUP.x:           # a group is at least three, or nothing
		placed.resize(placed.size() - stood.size())
		return 0
	return stood.size()


func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for k in poly.size():
		var p := poly[k]
		var q := poly[(k + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


func _hall_len(li: int) -> float:
	var l: Dictionary = g.links[li]
	if not l.has("path"):
		return 0.0
	var path: PackedVector3Array = l.path
	var d := 0.0
	for k in range(1, path.size()):
		d += Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
	return d


## The point a distance along a hallway's path, and the way the path runs there.
func _hall_at(path: PackedVector3Array, dist: float) -> Array:
	for k in range(1, path.size()):
		var seg := Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z).length()
		if dist <= seg or k == path.size() - 1:
			var t := clampf(dist / maxf(seg, 0.001), 0.0, 1.0)
			return [path[k - 1].lerp(path[k], t), path[k] - path[k - 1]]
		dist -= seg
	return [path[-1], path[-1] - path[0]]


func _pick_pot() -> Array:
	var r := rng.randf()
	for e in POTS:
		r -= float(e[0])
		if r <= 0.0:
			return e
	return POTS[0]


## A spot by the room's wall: [point, the wall's direction]. Corners: where the outline
## turns sharply, tucked in along the corner's bisector.
func _by_wall(poly: PackedVector2Array, corner: bool) -> Array:
	var n := poly.size()
	var inside := 1.0 if _ccw(poly) else -1.0
	if corner:
		var cs := []
		for k in n:
			var a := poly[(k - 1 + n) % n]
			var c := poly[k]
			var d := poly[(k + 1) % n]
			var e1 := (a - c).normalized()
			var e2 := (d - c).normalized()
			if e1.dot(e2) > -0.5:                       # turns by more than 60 degrees
				cs.append([c, (e1 + e2).normalized()])
		if not cs.is_empty():
			var pick: Array = cs[rng.randi() % cs.size()]
			var dir: Vector2 = pick[1]
			if not Geometry2D.is_point_in_polygon(pick[0] + dir * 0.3, poly):
				dir = -dir
			return [pick[0] + dir * rng.randf_range(0.5, 0.9), dir.orthogonal()]
	# anywhere along the wall, weighted by length
	var total := 0.0
	for k in n:
		total += poly[k].distance_to(poly[(k + 1) % n])
	var r := rng.randf() * total
	for k in n:
		var a := poly[k]
		var c := poly[(k + 1) % n]
		var l := a.distance_to(c)
		if r <= l:
			var t := (c - a) / maxf(l, 0.001)
			var inward := Vector2(-t.y, t.x) * inside
			return [a + t * r + inward * rng.randf_range(0.4, 0.75), t]
		r -= l
	return []


func _in_room(poly: PackedVector2Array) -> Vector2:
	var lo := Vector2(INF, INF)
	var hi := -lo
	for v in poly:
		lo = lo.min(v)
		hi = hi.max(v)
	for _k in 20:
		var q := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		if Geometry2D.is_point_in_polygon(q, poly):
			return q
	return Vector2.INF


func _ccw(poly: PackedVector2Array) -> bool:
	var a := 0.0
	for k in poly.size():
		var p := poly[k]
		var q := poly[(k + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a > 0.0


## The points a prop rests on: its middle and both ends of its long side (from the mesh).
func _ends(piece: String, xf: Transform3D) -> PackedVector3Array:
	var bb := _mesh(piece).get_aabb()
	var c := bb.get_center()
	var half := Vector3(bb.size.x * 0.45, 0, 0) if bb.size.x >= bb.size.z else Vector3(0, 0, bb.size.z * 0.45)
	return PackedVector3Array([xf * Vector3(c.x, 0, c.z), xf * (Vector3(c.x, 0, c.z) + half), xf * (Vector3(c.x, 0, c.z) - half)])


## Which rule a prop breaks ("" if none): off its room's floor, near a doorway, a chest, a
## stair or terrace edge, in fallen stone or a pier, or crowding another prop.
func _breaks(p: Dictionary, space: PhysicsDirectSpaceState3D) -> String:
	if p.has("fern"):
		return _breaks_fern(p, space)
	if p.has("hall"):
		var why := _breaks_hall(p, space)
		return why if why != "" else _crowds(p)
	var s: Dictionary = g.spaces[int(p.room)]
	var poly: PackedVector2Array = s.poly
	var y: float = s.center.y
	for e: Vector3 in p.ends:
		var q := Vector2(e.x, e.z)
		if not Geometry2D.is_point_in_polygon(q, poly):
			return "outside the room"
		# the room's own floor under it: not a dais, rubble, a stair, a pier base or the void
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(e.x, y + 2.5, e.z), Vector3(e.x, y - 1.0, e.z)))
		if hit.is_empty():
			return "no floor"
		if absf(float(hit.position.y) - y) > FLOOR_TOL or (hit.normal as Vector3).y < 0.95:
			return "not on the room's floor"
		for d in s.doors:
			if q.distance_to(Vector2(d.pos.x, d.pos.z)) < DOOR_CLEAR:
				return "in a doorway's way in"
		for ns in b.nospawn:
			if q.distance_to(ns[0]) < float(ns[1]):
				return "on a stair or terrace edge"
		for fb in b.fog_blockers:
			if q.distance_to(fb[0]) < float(fb[1]) + 0.3:
				return "against a pier"
	var cp = b.chest_spots.get(String(p.group))
	if cp != null and Vector2(p.xf.origin.x, p.xf.origin.z).distance_to(Vector2(cp.x, cp.z)) < CHEST_CLEAR:
		return "on the chest's spot"
	return _crowds(p)


## Too close to another prop in the same room or hallway.
func _crowds(p: Dictionary) -> String:
	for o in placed:
		if o != p and o.room == p.room:
			if p.has("fern") or o.has("fern"):
				var oc: Vector3 = (o.xf as Transform3D).origin
				var pc: Vector3 = (p.xf as Transform3D).origin
				var both: bool = p.has("fern") and o.has("fern")
				# ferns may overlap each other's fronds a little; other props keep clear of the root
				var need: float = (float(p.get("r", 0.0)) + float(o.get("r", 0.0))) * 0.55 if both else float(p.get("r", o.get("r", 0.0))) * 0.6 + GAP
				if Vector2(pc.x - oc.x, pc.z - oc.z).length() < need:
					return "crowding another prop"
				continue
			if p.get("pot", false) and o.get("pot", false):
				var oc: Vector3 = (o.xf as Transform3D).origin
				var pc: Vector3 = (p.xf as Transform3D).origin
				if Vector2(pc.x - oc.x, pc.z - oc.z).length() < float(p.r) + float(o.r) + POT_GAP * 0.5:
					return "crowding another pot"
				continue
			var gap := HEAP_GAP if p.has("heap") and o.get("heap", -1) == p.heap else GAP
			for e: Vector3 in p.ends:
				for f: Vector3 in o.ends:
					if Vector2(e.x, e.z).distance_to(Vector2(f.x, f.z)) < gap:
						return "crowding another prop"
	return ""


## A hallway prop: on the hall's own level floor (not a stair or the void), inside its walls,
## clear of both ends (its doorways) and of every room.
func _breaks_hall(p: Dictionary, space: PhysicsDirectSpaceState3D) -> String:
	var path: PackedVector3Array = g.links[int(p.hall)].path
	var y: float = p.y
	var ends := [Vector2(path[0].x, path[0].z), Vector2(path[-1].x, path[-1].z)]
	for e: Vector3 in p.ends:
		var q := Vector2(e.x, e.z)
		var near := INF
		for k in range(1, path.size()):
			near = minf(near, Geometry2D.get_closest_point_to_segment(q, Vector2(path[k - 1].x, path[k - 1].z),
					Vector2(path[k].x, path[k].z)).distance_to(q))
		if near > RuinGraph.HALL_W * 0.5 - 0.05:
			return "outside the hallway"
		for en: Vector2 in ends:
			if q.distance_to(en) < HALL_END_CLEAR:
				return "in a doorway's way in"
		for sp in g.spaces:
			var poly: PackedVector2Array = sp.get("poly", PackedVector2Array())
			if poly.size() >= 3 and Geometry2D.is_point_in_polygon(q, poly):
				return "in a room"
		for ns in b.nospawn:
			if q.distance_to(ns[0]) < float(ns[1]):
				return "on a stair"
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(e.x, y + 2.5, e.z), Vector3(e.x, y - 1.5, e.z)))
		if hit.is_empty():
			return "no floor"
		if absf(float(hit.position.y) - y) > 0.12 or (hit.normal as Vector3).y < 0.95:
			return "not on the hallway's floor"
	return ""


# ---------------- growth ----------------

## The floor's overgrowth heatmap: one or two hub rooms at 1, each room further away (counted
## in doorways) keeps GROWTH_FADE of its neighbour's, with a little jitter. Rolled with the
## floor, independent of ruin.
func growth_map() -> void:
	growth.clear()
	growth_hubs.clear()
	var rooms := []
	for i in g.spaces.size():
		if g.spaces[i].get("poly", PackedVector2Array()).size() >= 3:
			rooms.append(i)
	if rooms.is_empty():
		return
	var hubs := 2 if rooms.size() >= 7 and rng.randf() < 0.45 else 1
	for _h in hubs:
		var pick: int = rooms[rng.randi() % rooms.size()]
		if not growth_hubs.has(pick):
			growth_hubs.append(pick)
	var hops := {}
	var frontier: Array = growth_hubs.duplicate()
	for h in growth_hubs:
		hops[h] = 0
	while not frontier.is_empty():
		var nxt := []
		for r in frontier:
			for l in g.links:
				var o: int = l.b if l.a == r else (l.a if l.b == r else -1)
				if o >= 0 and not hops.has(o):
					hops[o] = int(hops[r]) + 1
					nxt.append(o)
		frontier = nxt
	for i in rooms:
		var h: int = hops.get(i, 99)
		var v := pow(GROWTH_FADE, h) + (rng.randf_range(-GROWTH_JITTER, GROWTH_JITTER) if h > 0 else 0.0)
		growth[i] = clampf(v, 0.0, 1.0)


## Overgrowth in a room (0..1).
func growth_at(room: int) -> float:
	return float(growth.get(room, 0.0))


## Fern patches in every room, as many as its floor area and overgrowth call for: each patch
## one species round a seed spot (fallen stone, under a caved ceiling, a wall base or corner,
## or for a large fern the open floor off the paths), a bigger fern at its heart and smaller
## ones round it.
func _place_ferns(space: PhysicsDirectSpaceState3D) -> void:
	var caved_by := {}
	var stone_by := {}
	for i in growth:
		var poly: PackedVector2Array = g.spaces[i].poly
		for cs in b.caved_spots:
			if Geometry2D.is_point_in_polygon(cs[0], poly):
				caved_by.get_or_add(i, []).append(cs)
		for d in b.debris_log:
			var o: Vector3 = (d[1] as Transform3D).origin
			if Geometry2D.is_point_in_polygon(Vector2(o.x, o.z), poly) and absf(o.y - float(g.spaces[i].center.y)) < 2.0:
				stone_by.get_or_add(i, []).append(Vector2(o.x, o.z))
	for i in growth:
		var s: Dictionary = g.spaces[i]
		var green := g.biome == "grotto"
		var v: float = maxf(growth[i], FERN_LEAST) if green else growth[i] * (0.3 if b.heights else 1.0)
		var want := absf(_area(s.poly)) * FERN_PER_M2 * v * v * (FERN_GROTTO if green else 1.0) * (FERN_CAVERN if String(s.kind) == "cavern" else 1.0)
		var patches := int(want) + (1 if rng.randf() < want - int(want) else 0)
		room_ferns[i] = 0
		if String(s.kind) == "dune_bowl":
			continue
		for _p in patches:
			for _t in 6:
				var seed_at := _fern_seed(i, s, stone_by.get(i, []), caved_by.get(i, []))
				if seed_at.is_empty():
					continue
				var n := _fern_patch(i, s, seed_at, v, space)
				if n > 0:
					room_ferns[i] += n
					break


## Where a patch starts: [xz, kind of spot ("stone", "caved", "wall", "open")].
func _fern_seed(i: int, s: Dictionary, stones: Array, caved: Array) -> Array:
	var r := rng.randf()
	if not stones.is_empty() and r < 0.4:          # (thickest round fallen stone)
		var st: Vector2 = stones[rng.randi() % stones.size()]
		return [st + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.7, 1.4), "stone"]
	if not caved.is_empty() and r < 0.6:
		var cs: Array = caved[rng.randi() % caved.size()]
		return [(cs[0] as Vector2) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.3, float(cs[1]) + 1.0), "caved"]
	if r < 0.88:
		var spot := _by_wall(s.poly, rng.randf() < 0.35)
		return [] if spot.is_empty() else [spot[0], "wall"]
	var q := _in_room(s.poly)
	return [] if q == Vector2.INF else [q, "open"]


## One patch: a species, then a fern at the seed (large where it may, else a clump) and up
## to a few smaller ones round it. Returns how many grew.
func _fern_patch(i: int, s: Dictionary, seed_at: Array, v: float, space: PhysicsDirectSpaceState3D) -> int:
	var species: String = FERN_SPECIES.keys()[rng.randi() % FERN_SPECIES.size()]
	var pieces: Array = FERN_SPECIES[species]
	var at: Vector2 = seed_at[0]
	var heart: String = pieces[1]
	if pieces.size() > 2 and (seed_at[1] == "open" or rng.randf() < 0.35 * v):
		heart = pieces[2]
	elif seed_at[1] == "open":
		return 0                                   # (only large ferns stand out on the floor)
	var grown := 0
	if _fern(i, s, heart, at, space):
		grown += 1
	var around := rng.randi_range(1, 2 + int(round(3.0 * v)))
	for _k in around * 3:
		if grown > around:
			break
		var piece: String = pieces[0] if rng.randf() < 0.6 else pieces[1]
		var q := at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.45, 1.3)
		if _fern(i, s, piece, q, space):
			grown += 1
	return grown


func _fern(i: int, s: Dictionary, piece: String, at: Vector2, space: PhysicsDirectSpaceState3D) -> bool:
	var size := piece.get_slice("_", 2)
	var k := rng.randf_range(0.85, 1.15)
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * k * (FERN_SPRIG_SCALE if size == "sprig" else 1.0)), Vector3(at.x, float(s.center.y), at.y))
	var p := {"piece": piece, "xf": xf, "room": i, "group": "s%d" % i, "fern": size,
		"r": float(FERN_R[size]) * k, "ends": PackedVector3Array([xf.origin])}
	if _breaks(p, space) != "":
		return false
	placed.append(p)
	return true


## A fern's rules: its root on the room's own floor (it may lean over stone and steps), clear
## of doorways (the bigger the fern, the further), stairs, the chest and piers; a large one
## also off the straight paths between the room's doorways.
func _breaks_fern(p: Dictionary, space: PhysicsDirectSpaceState3D) -> String:
	var s: Dictionary = g.spaces[int(p.room)]
	var o: Vector3 = (p.xf as Transform3D).origin
	var q := Vector2(o.x, o.z)
	var y: float = s.center.y
	if not Geometry2D.is_point_in_polygon(q, s.poly):
		return "outside the room"
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(o.x, y + 2.5, o.z), Vector3(o.x, y - 1.0, o.z)))
	if hit.is_empty():
		return "no floor"
	if absf(float(hit.position.y) - y) > FLOOR_TOL or (hit.normal as Vector3).y < 0.95:
		return "not on the room's floor"
	var size := String(p.fern)
	for d in s.doors:
		if q.distance_to(Vector2(d.pos.x, d.pos.z)) < float(FERN_DOOR[size]) and absf(float(d.pos.y) - y) < 1.0:
			return "in a doorway's way in"
	for ns in b.nospawn:
		if q.distance_to(ns[0]) < float(ns[1]):
			return "on a stair or terrace edge"
	for fb in b.fog_blockers:
		if q.distance_to(fb[0]) < float(fb[1]) + 0.15:
			return "in a pier"
	if size == "large":
		var ds := []
		for d in s.doors:
			ds.append(Vector2(d.pos.x, d.pos.z))
		for a in ds.size():
			for c in range(a + 1, ds.size()):
				if Geometry2D.get_closest_point_to_segment(q, ds[a], ds[c]).distance_to(q) < FERN_PATH + float(p.r) * 0.5:
					return "on a path between doorways"
	var cp = b.chest_spots.get(String(p.group))
	if cp != null and q.distance_to(Vector2(cp.x, cp.z)) < CHEST_CLEAR + float(p.r) * 0.5:
		return "on the chest's spot"
	return _crowds(p)


func _fern_mat() -> StandardMaterial3D:
	if _fern_m == null:
		_fern_m = StandardMaterial3D.new()
		_fern_m.albedo_texture = load(TEX + "fern.png")
		_fern_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		_fern_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_fern_m.alpha_scissor_threshold = 0.5
		_fern_m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_fern_m.roughness = 0.85
		if b and b.works:
			_fern_m.albedo_color = Color(0.42, 0.5, 0.36)
	return _fern_m


func _mesh(piece: String) -> Mesh:
	if not _meshes.has(piece):
		var n: Node = (load(DIR + piece + ".glb") as PackedScene).instantiate()
		_meshes[piece] = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		n.free()
	return _meshes[piece]


func _clay_mat() -> StandardMaterial3D:
	if _clay == null:
		_clay = StandardMaterial3D.new()
		_clay.albedo_texture = load(TEX + "clay.png")
		_clay.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		_clay.vertex_color_use_as_albedo = true
		_clay.roughness = 0.85
	return _clay


func _bone_mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_texture = load(TEX + "bone.png")
		_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		_mat.vertex_color_use_as_albedo = true            # the crevice shading baked in Blender
		_mat.roughness = 0.9
	return _mat
