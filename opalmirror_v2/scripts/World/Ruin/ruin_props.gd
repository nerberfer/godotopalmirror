class_name RuinProps
extends RefCounted
## The props layer of the ruin generator: loose things on the floor that dress a room
## without changing how it plays. It runs once the floor is built and its collision exists
## (after torches and rubble), and before the props check (verify), which drops anything
## that breaks a rule. Nothing here collides: props never impede movement.
##
## Bones (tools/kit/bone_build.py, models in assets/models/props): placed sparingly. Many
## rooms get none; at most one a floor is a charnel room with many. Darker, more ruined rooms lean toward
## more bones and toward the worn versions. Beast bones only come broken and lie by walls.
##
## Pots (tools/kit/pottery_build.py): a little more common than bones, in small groups along
## walls and in corners; at most one a floor is a storeroom with many. More ruined rooms lean
## toward worn pots. Each is a RuinPot: it doesn't block you, and bursts into pieces when you
## walk, dash, slide or swing into it (jars and urns may spill loot).

const DIR := "res://assets/models/props/"
const TEX := "res://assets/textures/props/"
## A room's share of bones: [chance, how many (min, max)]. Rolled once per room.
const DENSITY := {"none": [0.5, 0, 0], "few": [0.36, 1, 3], "charnel": [0.14, 6, 11]}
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
## A room's share of pots: [chance, how many (min, max)]. At most one storeroom a floor.
const POT_DENSITY := {"none": [0.42, 0, 0], "few": [0.44, 1, 3], "store": [0.14, 6, 10]}
## Pot shapes: [weight, shape, spills loot]. Each has an _a and a _b.
const POTS := [[0.25, "pot_jar", true], [0.2, "pot_urn", true], [0.25, "pot_flask", false], [0.3, "pot_bowl", false]]
const POT_GAP := 0.04            # between two pots of a group
const DOOR_CLEAR := 4.2          # floor round a doorway kept bare (CLEAR_DEPTH and a bit)
const CHEST_CLEAR := 1.6
const GAP := 0.35                # between two props
const FLOOR_TOL := 0.04          # a prop's ends must find the room's own floor within this

var b: RuinBuilder
var g: RuinGraph
var rng := RandomNumberGenerator.new()
## Everything placed: {piece, xf (Transform3D), room, group, ends (PackedVector3Array)}.
var placed: Array = []
## What the props check removed: [piece, room, reason].
var dropped: Array = []
var room_density := {}           # room index -> "none" / "few" / "charnel" (bones)
var room_pots := {}              # room index -> "none" / "few" / "store"
var pots: Array = []             # the RuinPot nodes, once built
var _meshes := {}
var _mat: StandardMaterial3D
var _clay: StandardMaterial3D


func place(builder: RuinBuilder, graph: RuinGraph, space: PhysicsDirectSpaceState3D) -> void:
	b = builder
	g = graph
	rng.seed = hash([g.rng.seed, "props"])
	for i in g.spaces.size():
		var s: Dictionary = g.spaces[i]
		if s.get("poly", PackedVector2Array()).size() < 3:
			continue
		var lvl := _room_ruin(i)
		var tier := _tier(lvl)
		if tier == "charnel" and room_density.values().has("charnel"):
			tier = "few"                         # sparingly: one charnel room a floor at most
		room_density[i] = tier
		var n := rng.randi_range(int(DENSITY[tier][1]), int(DENSITY[tier][2]))
		var tries := 0
		var got := 0
		while got < n and tries < n * 25:
			tries += 1
			if _try_bone(i, s, lvl, space):
				got += 1
		_place_pots(i, s, lvl, space)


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
	var by := {}
	for p in placed:
		if p.get("pot", false):
			var aabb := _mesh(p.piece).get_aabb()
			var pot := RuinPot.make(_mesh(p.piece), String(p.shape) + "_frags", _clay_mat(), float(p.r), aabb.size.y, bool(p.loot))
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
		mmi.material_override = _bone_mat()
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


func _try_bone(i: int, s: Dictionary, lvl: int, space: PhysicsDirectSpaceState3D) -> bool:
	var kind := _pick_kind()
	var pieces: Array = kind[1]
	var piece: String = pieces[rng.randi() % pieces.size()]
	if rng.randf() < float(WORN[clampi(lvl, 0, 3)]):
		piece += "_worn"
	var poly: PackedVector2Array = s.poly
	var at := Vector2.ZERO
	var yaw := 0.0
	match String(kind[2]):
		"wall", "corner":
			var spot := _by_wall(poly, String(kind[2]) == "corner")
			if spot.is_empty():
				return false
			at = spot[0]
			# long bones lie roughly along the wall
			yaw = -spot[1].angle() + rng.randf_range(-0.4, 0.4) if String(kind[2]) == "wall" else rng.randf() * TAU
		_:
			at = _in_room(poly)
			yaw = rng.randf() * TAU
	if at == Vector2.INF:
		return false
	var y: float = s.center.y
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rng.randf_range(0.9, 1.1))
	var xf := Transform3D(basis, Vector3(at.x, y + 0.002, at.y))
	var ends := _ends(piece, xf)
	var p := {"piece": piece, "xf": xf, "room": i, "group": "s%d" % i, "ends": ends}
	if _breaks(p, space) != "":
		return false
	placed.append(p)
	return true


func _place_pots(i: int, s: Dictionary, lvl: int, space: PhysicsDirectSpaceState3D) -> void:
	var r := rng.randf()
	var tier := "none"
	if r < float(POT_DENSITY.store[0]):
		tier = "store"
	elif r < float(POT_DENSITY.store[0]) + float(POT_DENSITY.few[0]):
		tier = "few"
	if tier == "store" and room_pots.values().has("store"):
		tier = "few"                             # one storeroom a floor at most
	room_pots[i] = tier
	var n := rng.randi_range(int(POT_DENSITY[tier][1]), int(POT_DENSITY[tier][2]))
	var got := 0
	var tries := 0
	while got < n and tries < 30:
		tries += 1
		got += _pot_group(i, s, lvl, space, mini(n - got, rng.randi_range(1, 3 if tier == "few" else 4)))


## A group of pots side by side along a wall (or tucked in a corner): returns how many stood.
func _pot_group(i: int, s: Dictionary, lvl: int, space: PhysicsDirectSpaceState3D, count: int) -> int:
	var spot := _by_wall(s.poly, rng.randf() < 0.4)
	if spot.is_empty():
		return 0
	var along: Vector2 = (spot[1] as Vector2).normalized()
	var at: Vector2 = spot[0]
	var placed_n := 0
	var last_r := 0.0
	for k in count:
		var pick := _pick_pot()
		var shape: String = String(pick[1]) + ("_a" if rng.randf() < 0.5 else "_b")
		var piece := shape + ("_worn" if rng.randf() < float(WORN[clampi(lvl, 0, 3)]) else "")
		var aabb := _mesh(piece).get_aabb()
		var r := maxf(aabb.size.x, aabb.size.z) * 0.5
		var c := at
		if k > 0:
			c = at + along * (last_r + r + POT_GAP + rng.randf_range(0.0, 0.18)) + along.orthogonal() * rng.randf_range(-0.08, 0.08)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(c.x, float(s.center.y) + 0.002, c.y))
		var o := xf.origin
		var ends := PackedVector3Array([o, o + Vector3(r, 0, 0), o - Vector3(r, 0, 0), o + Vector3(0, 0, r), o - Vector3(0, 0, r)])
		var p := {"piece": piece, "shape": shape, "xf": xf, "room": i, "group": "s%d" % i, "ends": ends,
				"pot": true, "r": r, "loot": bool(pick[2])}
		if _breaks(p, space) != "":
			continue
		placed.append(p)
		placed_n += 1
		at = c
		last_r = r
	return placed_n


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
	for o in placed:
		if o != p and o.room == p.room:
			if p.get("pot", false) and o.get("pot", false):
				var oc: Vector3 = (o.xf as Transform3D).origin
				var pc: Vector3 = (p.xf as Transform3D).origin
				if Vector2(pc.x - oc.x, pc.z - oc.z).length() < float(p.r) + float(o.r) + POT_GAP * 0.5:
					return "crowding another pot"
				continue
			for e: Vector3 in p.ends:
				for f: Vector3 in o.ends:
					if Vector2(e.x, e.z).distance_to(Vector2(f.x, f.z)) < GAP:
						return "crowding another prop"
	return ""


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
