extends RefCounted
class_name RuinSandstone
## Sandstone's own rooms (RuinGraph.BIOME_ROOMS), each built round one way of moving through the fight, and the
## fallen arches you slide under. Drayton picked them from test rooms, Dec 22 2026 (notes/world-movement.md,
## "Sandstone's own rooms"). Static: every function works on the RuinBuilder that is building the floor.
##   dune_bowl      slide down any side into the fight; the sand draws you to the hole in the middle, platforms hang over it
##   fallen_arches  slide under a fallen arch to reach the middle
##   island         dash the abyss to reach the fight, and again to go on
##   crossing       up a stair and dash the gap in the bridge, or jump the hanging platforms either side of it, over an abyss

const RISE := 3.0                # one level: 15 steps, or a 6.4 m slope at 25 degrees
const SLOPE := 6.4
const FLIGHT := 6.0
const LOW := 1.5                 # a way through you slide or crouch (you stand 2.3 m, and are 1.3 m low)
const BOWL_FOOT := 7.3
const HANG_R := 10.0             # the dune bowl's platforms: from the middle, half the angle between two of a pair, and
const HANG_TURN := 0.35          # their tops over the fight (the rim is at RISE)
const HANG_LOW := 3.6
const HANG_HIGH := 5.1
const HANG_RING := 5.0          # over a platform, where its four chains come together
const HANG_CHANCE := {"great": 0.7, "chasm": 0.7}      # how often a shared room gets some, where the vault can hold them
const SIGNS := ["opal", "sun", "eye", "dunes", "scarab", "worm", "mirror", "gate", "blade", "moon", "jar", "sentry"]
const EMBLEMS := ["queen", "eye", "mirror", "worm"]
const SIGN_ROOMS: Array[String] = []      # the rooms with signs on their walls: none "for now" (Drayton, Dec 22 2026)
const ISLAND := 7.2              # the island's radius
const LEDGE := 3.0               # the island room's ledges stand this far out from their doorways
const ABYSS := 28.0              # how far the stone round its abyss goes down (as a chasm hall's)
const SHORE := 12.3              # the crossing: its floor at either end starts this far from the middle
const SHORE_LEDGE := 3.4         # ... and a ledge at a doorway between them stands this far out
## A fallen arch is the top of the kit's great arch, turned about the underside of its crown, so the way through
## stays CROWN metres high however it lies.
const ARCH_SPRING := 4.01        # the kit arch: springing to the underside of its crown
const CROWN := Vector2(1.7, 1.88)
const TILT := Vector2(8.0, 15.0)      # sideways (degrees); never level (Drayton: "maybe not be so perfectly parallel with the ground")
const LEAN := Vector2(5.0, 12.0)
const LONE := {"nave": 0.6, "cavern": 0.7, "great": 0.5}     # how often a shared room has one, where it fits


static func build(b: RuinBuilder, s: Dictionary) -> void:
	match String(s.kind):
		"dune_bowl": _dune_bowl(b, s)
		"fallen_arches": _fallen_arches(b, s)
		"island": _island(b, s)
		"crossing": _crossing(b, s)


# ---------------- the rooms ----------------

static func _dune_bowl(b: RuinBuilder, s: Dictionary) -> void:
	const N := 84
	const SPRING := 6.0
	const VAULT := 4.5
	var c: Vector3 = s.center
	var up: float = s.door_up
	var w := b._wear
	var doors: Array = s.doors.map(func(d): return atan2(d.pos.z - c.z, d.pos.x - c.x))
	var axis := _hang_platforms(b, s, doors, SPRING, VAULT)
	_shell(b, s, up, SPRING, VAULT, 0.0, 7.4, [axis * 6.0, axis * -6.0])
	# the slope: a smooth way down in front of every doorway, wind-blown dunes between them
	var wind := FastNoiseLite.new()
	wind.seed = w.randi()
	wind.frequency = 0.16
	var rings: Array = []                          # of points, from the middle out
	for lip: Vector2 in [Vector2(0.0, -0.75), Vector2(0.14, -0.38), Vector2(0.45, -0.13), Vector2(0.95, -0.02), Vector2(1.6, 0.0), Vector2(2.7, 0.0), Vector2(4.0, 0.0), Vector2(BOWL_FOOT - SandPull.HOLE, 0.0)]:
		var flat := PackedVector3Array()
		for k in N:                                # (rounded over the hole's edge)
			flat.append(c + Vector3(cos(TAU * k / N), 0, sin(TAU * k / N)) * (SandPull.HOLE + lip.x) + Vector3.UP * lip.y)
		rings.append(flat)
	for r: float in [0.2, 0.4, 0.6, 0.8, 1.0, 1.15]:
		var ring := PackedVector3Array()
		for k in N:
			var a := TAU * k / N
			var o := Vector3(cos(a), 0, sin(a))
			var calm := smoothstep(0.12, 0.4, _angle_gap(a, doors))
			var p := c + o * (BOWL_FOOT + SLOPE * r)
			var dune := wind.get_noise_2d(p.x * 1.6, p.z * 1.6) * 1.15 * calm * sin(clampf(r, 0.0, 1.0) * PI)
			var brink := wind.get_noise_2d(p.x + 90.0, p.z) * 1.3 * calm * (1.0 if r > 0.5 and r < 1.1 else 0.0)
			ring.append(p + o * brink + Vector3.UP * (minf(r, 1.0) * up + dune))
		rings.append(ring)
	var edge := PackedVector3Array()
	for k in N:
		var a := TAU * k / N
		edge.append(c + Vector3(cos(a), 0, sin(a)) * (_reach(s.poly, _xz(c), Vector2.from_angle(a)) + 0.05) + Vector3.UP * up)
	rings.append(edge)
	_sheet(b, rings, Vector3.ZERO, "flow", c)
	_sand_fall(b, s, 0.75)
	var pull := SandPull.new()                     # it slides in to the middle, and carries you
	pull.rise = up
	pull.foot = BOWL_FOOT
	pull.slope = SLOPE
	pull.position = c
	b.solid.add_child(pull)
	for k in (s.poly as PackedVector2Array).size():
		if k % 2 == 0:
			_wall_column(b, s, k, up, SPRING, true)


## The hole in the middle of the bowl, down into the abyss, and the sand pouring over its edge all round: it thins out as
## it falls and is gone before the bottom. lip: how far under the floor it leaves the edge.
static func _sand_fall(b: RuinBuilder, s: Dictionary, lip: float) -> void:
	const N := 48
	const DEEP := 17.0                             # (no sand left by here)
	var c: Vector3 = s.center
	var at := func(k: int, r: float, y: float) -> Vector3: return c + Vector3(cos(TAU * k / N) * r, -y, sin(TAU * k / N) * r)
	for k in N:                                    # the shaft
		RuinBuilder.quad_out(b._s("wall"), at.call(k, SandPull.HOLE + 0.03, lip - 0.1), at.call(k + 1, SandPull.HOLE + 0.03, lip - 0.1),
				at.call(k + 1, SandPull.HOLE + 0.03, ABYSS), at.call(k, SandPull.HOLE + 0.03, ABYSS), at.call(k, 50.0, ABYSS * 0.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 2:                                # one sheet close to the stone, a thinner one further out
		var fall := [lip - 0.03, lip + 0.5, lip + 1.5, lip + 3.5, 8.0, DEEP]
		for m in fall.size() - 1:
			for k in N:
				for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var y: float = fall[m + q.y]
					var out := minf((y - lip) * 0.12, 0.22) * (1.0 + layer)
					st.set_uv(Vector2(TAU * (k + q.x) / N * SandPull.HOLE, y - lip))
					st.set_color(Color(float(layer), 0, 0))
					st.set_normal((Vector3.UP * 1.6 - (at.call(k + q.x, 1.0, 0.0) - c)).normalized())     # (it takes the light as the sand above does)
					st.add_vertex(at.call(k + q.x, SandPull.HOLE - out, y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = b._fall_mat(DEEP - lip)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.solid.add_child(mi)
	var hole := PackedVector2Array()               # the ground fog lies round it, not over it
	for k in 24:
		hole.append(_xz(at.call(k * 2, SandPull.HOLE + 0.2, 0.0)))
	s["floors"] = []
	for sd: float in [-1.0, 1.0]:                  # (in two halves: an outline can't have a hole in it)
		var half := PackedVector2Array([_xz(c) + Vector2(-60, 0), _xz(c) + Vector2(60, 0), _xz(c) + Vector2(60, 60 * sd), _xz(c) + Vector2(-60, 60 * sd)])
		for part in Geometry2D.intersect_polygons(s.poly, half):
			s.floors.append_array(Geometry2D.clip_polygons(part, hole))
	b.nospawn.append([_xz(c), SandPull.HOLE + 0.9])
	b._claim(c, SandPull.HOLE + 0.9)


## Platforms on chains over the slope: two pairs, across the room from each other. The low one of a pair is a jump from
## the rim or a pull-up from the slope, the high one a jump from the low one. From pair to pair is further than any
## jump, so you come down into the bowl on the way (Drayton: "spread out enough to force interaction with the bowl
## below"). The chest hangs on one of the high ones. Nothing else hangs there but the fires (Drayton: "way
## too much on the ceiling now. just some platforms and hanging lights will be fine").
## Returns the direction across the pairs, where the fires go.
static func _hang_platforms(b: RuinBuilder, s: Dictionary, doors: Array, spring: float, rise: float) -> Vector3:
	var c: Vector3 = s.center
	var w := b._wear
	var up: float = s.door_up
	# turn them so nobody sliding in from a doorway runs into a low one (you fit under the high ones)
	var best := -1.0
	var turn := 0.0
	var sides := [1.0, 1.0]
	var a0 := w.randf() * TAU
	for k in 72:
		for flip in 4:
			var sd := [1.0 if flip & 1 else -1.0, 1.0 if flip & 2 else -1.0]
			var a := a0 + TAU * k / 72.0
			var gap := minf(_angle_gap(a + HANG_TURN * sd[0], doors), _angle_gap(a + PI + HANG_TURN * sd[1], doors))
			if gap > best + 0.01:
				best = gap
				turn = a
				sides = sd
	var tops: Array = []
	var chest := w.randi() % 2
	for pair in 2:
		for high in 2:
			var a: float = turn + PI * pair + HANG_TURN * float(sides[pair]) * (-1.0 if high else 1.0)
			var top := c + Vector3(cos(a), 0, sin(a)) * HANG_R + Vector3.UP * (HANG_HIGH if high else HANG_LOW)
			tops.append(top)
			var has_chest: bool = high == 1 and pair == chest
			_platform(b, top, w.randf() * TAU, c.y + _vault_y(s, _flat(top - c), up, spring, rise), has_chest)
			if not high:
				b.nospawn.append([_xz(top), 1.8])
			if has_chest:
				b.chest_spots[b._group] = top
	s["platforms"] = tops
	return Vector3(cos(turn + PI * 0.5), 0, sin(turn + PI * 0.5))


## roof: how high the vault is over it (the world's y).
static func _platform(b: RuinBuilder, top: Vector3, turn: float, roof: float, still: bool = false) -> void:
	var p := HangingPlatform.new()
	p.still = still
	p.hang = roof - top.y
	b.hung.append(top)
	p.transform = Transform3D(Basis(Vector3.UP, turn), top)
	p.add_child(_part(b, "hang_slab", RuinBuilder.carried(b._mat("kit", "MONOLITH"))))   # (it swings: its stone moves with it)
	var frame := _part(b, "hang_frame", b._iron_kit_mat())
	frame.mesh = _frame_mesh(b)
	p.add_child(frame)
	# a strap down from the hoop round each end of the cross under the slab (hang_frame's bars hang clear of the hoop)
	for k in 4:
		var t := PI / 4.0 + PI * 0.5 * k
		var low := -0.47 if k % 2 == 1 else -0.44           # (the second bar sits 3 cm lower)
		var strap := BoxMesh.new()
		strap.size = Vector3(0.06, -0.25 - low + 0.02, 0.2)
		var d := Vector3(cos(t), 0, -sin(t))
		var mi := MeshInstance3D.new()
		mi.mesh = strap
		mi.material_override = b._iron_kit_mat()
		mi.transform = Transform3D(Basis(Vector3.UP, t), d * 1.53 + Vector3.UP * ((-0.25 + low - 0.02) * 0.5))
		p.add_child(mi)
	p.chains = Node3D.new()
	p.chains.top_level = true
	p.chains.position = top
	p.add_child(p.chains)
	# three chains up to a ring well over your head, and one from there to the vault
	var links: Array = []
	var ring := Vector3.UP * HANG_RING
	for k in 3:
		var a := turn + TAU * (k + 0.5) / 3.0
		var eye := Vector3(cos(a), 0, -sin(a)) * (HangingPlatform.RADIUS + 0.1) + Vector3.UP * 0.2
		var up := (ring - eye).normalized()
		var side := up.cross(Vector3(-sin(a), 0, -cos(a))).normalized()
		var n := roundi(eye.distance_to(ring))
		var step := eye.distance_to(ring) / n
		for m in n:
			links.append(Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3(1, step, 1)), eye + up * step * (m + 1)))
	b._kit_iron("brazier_anchor", Transform3D(Basis(), Vector3(top.x, roof, top.z)))
	var y := HANG_RING
	while top.y + y < roof - 0.1:                     # whole metres of chain, up into the vault
		y += 1.0
		links.append(Transform3D(Basis(), Vector3.UP * y))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = b._mesh("brazier_chain")
	mm.instance_count = links.size()
	for k in links.size():
		mm.set_instance_transform(k, links[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = b._iron_kit_mat()
	p.chains.add_child(mmi)
	b.solid.add_child(p)


## Platforms in the shared rooms (Drayton: "incorporated in other rooms, but do it carefully ... add flow, verticality,
## an decoration without being in weird spots or crowding the space ... useable for traversal and combat"). So only
## where there's a level to jump from and height over the fight:
##   great   two from the terrace out over the lower floor: over the fight, drop on it, or down onto a side gallery
##   chasm   three beside the bridge, a second way over the drop, on a side without a ledge path
## s.platforms: their tops. s.hang_routes: [where you start, the gap you jump, the top you land on] (tests jump them).
static func hang_shared(b: RuinBuilder, s: Dictionary) -> void:
	if not HANG_CHANCE.has(String(s.kind)):
		return
	var rail: Array = s.get("hang_rail", [])        # (the railing where you'd jump from, left out so far)
	var spots := _hang_spots(b, s)
	var c: Vector3 = s.center
	var spring: float = float(s.height) * 0.62
	if spots.any(func(p: Vector3): return _under_hole(b, s, p)):
		spots = []
	if spots.is_empty():
		for xf: Transform3D in rail:
			b._kit("balustrade", xf)
		return
	var ac := _dir(s, 0.0).cross(Vector3.UP)
	for p: Vector3 in spots:
		_platform(b, p, _hang_rng(b).randf() * TAU + p.x, c.y + spring + _hall_y(b, float(s.width), (p - c).dot(ac)))
		b.nospawn.append([_xz(p), 2.2])
		if s.kind == "great":
			b._claim(p, 1.6)
	s["platforms"] = spots
	var ax := _dir(s, 0.0)
	if s.kind == "great":
		var first: Vector3 = spots[0]
		var edge: Vector3 = c + ax * (float(s.length) * 0.5 - float(s.tier_depth) + 2.0) + ac * (first - c).dot(ac) + Vector3.UP * float(s.tier_h)
		s["hang_routes"] = [[edge, 2.7, spots[0]], [spots[0], 3.76, spots[1]]]
		# a fire beside them, or they're black shapes in the dark (the hall's own hang far up in its vault)
		var v := -signf((spots[1] - c).dot(ac)) * 2.0
		var fire: Vector3 = c + ax * ((spots[0] + spots[1]) * 0.5 - c).dot(ax) + ac * v
		if not _under_hole(b, s, fire):
			var apex := spring + _hall_y(b, float(s.width), v)
			b.braziers.append([fire + Vector3.UP * apex, apex - 8.0, b._group, true])
	else:
		var way := []
		for e: float in [-1.0, 1.0]:
			var on: Array = spots if e < 0.0 else [spots[2], spots[1], spots[0]]
			var lip: Vector3 = c + ax * e * (float(s.gap) * 0.5 + 2.5) + ac * ((spots[0] as Vector3) - c).dot(ac)
			way.append_array([[lip, 3.65, on[0]], [on[0], 3.65, on[1]]])
		s["hang_routes"] = way


static func _hang_rng(b: RuinBuilder) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()            # (its own, so floors keep their layout)
	r.seed = hash([b.g.rng.seed, b._group, "hang"])
	return r


## Where a shared room's platforms go, or [] if it gets none. The same answer however often it's asked.
static func _hang_spots(b: RuinBuilder, s: Dictionary) -> Array:
	var r := _hang_rng(b)
	if r.randf() > float(HANG_CHANCE[String(s.kind)]):
		return []
	var c: Vector3 = s.center
	var ax := _dir(s, 0.0)
	var ac := ax.cross(Vector3.UP)
	var sd := 1.0 if r.randf() < 0.5 else -1.0
	if s.kind == "great":
		var split := float(s.length) * 0.5 - float(s.tier_depth)
		var v := [0.0, 3.2] if String(s.stairs) == "twin" else [4.9, 1.7]      # (clear of the stairs, and of the piers)
		if s.has("bite") and absf(float(s.bite) - sd * float(v[0])) < 3.7:                    # (not where its edge has broken away)
			sd = -sd
			if absf(float(s.bite) - sd * float(v[0])) < 3.7:
				return []
		return [c + ax * (split - 4.25) + ac * sd * float(v[0]) + Vector3.UP * 4.2,
				c + ax * (split - 10.25) + ac * sd * float(v[1]) + Vector3.UP * 5.6]
	var ledges: Dictionary = s.get("chasm_ledges", {})
	if ledges.has(sd):
		sd = -sd
	if ledges.has(sd):
		return []
	var v := (float(s.width) * 0.5 + 2.0) * 0.5
	return [c - ax * 6.8 + ac * sd * v + Vector3.UP * 0.9, c + ac * sd * (v + 0.5) + Vector3.UP * 1.8, c + ax * 6.8 + ac * sd * v + Vector3.UP * 0.9]


## Would the railing at `at` on the chasm's edge stand where you jump to a platform?
static func hang_gate(b: RuinBuilder, s: Dictionary, at: Vector3) -> bool:
	var spots := _hang_spots(b, s)
	var ac := _dir(s, 0.0).cross(Vector3.UP)
	return not spots.is_empty() and absf((at - (spots[0] as Vector3)).dot(ac)) < 1.9


## Has the vault over `p` come down, so there's nothing to hang from? (Its ribs still stand.)
static func _under_hole(b: RuinBuilder, s: Dictionary, p: Vector3) -> bool:
	if b.heights:
		return RuinHeights.under_hole(b, p)
	var L: float = s.length
	var bay := L / ceilf(L / 4.2)
	var u := (p - Vector3(s.center)).dot(_dir(s, 0.0)) + L * 0.5
	return b._hang_broken_for(s.center).has(int(u / bay)) and absf(u - roundf(u / bay) * bay) > 0.3


static func _hall_y(b: RuinBuilder, W: float, v: float) -> float:
	return RuinHeights.hall_y(W, v) if b.heights else _barrel_y(W, v)


## How far a barrel vault W wide rises over its springing, `v` from its middle.
static func _barrel_y(W: float, v: float) -> float:
	var lo := 0.0
	var hi := 0.5
	for k in 20:
		var mid := (lo + hi) * 0.5
		if RuinBuilder.arch_pt(mid, W).x < -absf(v):
			lo = mid
		else:
			hi = mid
	return RuinBuilder.arch_pt(lo, W).y


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


static var _frame_cut: Mesh

## The platform's iron with three eyes, 120 degrees apart, for its three chains (Drayton, Dec 23 2026). The kit's
## hang_frame.glb still has four, 90 apart: this drops them and puts copies of the first one where the chains are.
## Once the kit is rebuilt (sandstone_build.py makes three), the glb's eyes are already there and nothing moves.
static func _frame_mesh(b: RuinBuilder) -> Mesh:
	if _frame_cut != null:
		return _frame_cut
	var src := b._mesh("hang_frame")
	var out := ArrayMesh.new()
	var eye_r := HangingPlatform.RADIUS + 0.045          # out past the hoop and its rivets
	var win := deg_to_rad(12.0)
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns = a[Mesh.ARRAY_NORMAL]
		var cs = a[Mesh.ARRAY_COLOR]
		var uvs = a[Mesh.ARRAY_TEX_UV]
		var idx = a[Mesh.ARRAY_INDEX]
		var order := PackedInt32Array(idx) if idx != null and (idx as PackedInt32Array).size() > 0 else PackedInt32Array(range(vs.size()))
		var o_v := PackedVector3Array()
		var o_n := PackedVector3Array()
		var o_c := PackedColorArray()
		var o_uv := PackedVector2Array()
		var n_eyes := 0
		for t in range(0, order.size(), 3):
			var cen := (vs[order[t]] + vs[order[t + 1]] + vs[order[t + 2]]) / 3.0
			var ang := atan2(-cen.z, cen.x)
			var eye := -1
			var far := 0.0                                   # (any corner past the hoop or over it: the eye's block
			var top := -INF                                  # reaches back into the hoop, and its back stood up over it)
			for j in 3:
				var q := vs[order[t + j]]
				far = maxf(far, Vector2(q.x, q.z).length())
				top = maxf(top, q.y)
			if far > eye_r or top > -0.04:
				for k in 4:
					if absf(angle_difference(ang, TAU * (k + 0.5) / 4.0)) < win:
						eye = k
			var turns: Array = [0.0] if eye < 0 else ([] if eye > 0 else [0, 1, 2].map(func(k): return TAU * (k + 0.5) / 3.0 - TAU / 8.0))
			if eye == 0:
				n_eyes += 1
			for turn: float in turns:
				var r := Basis(Vector3.UP, turn)
				for j in 3:
					var i := order[t + j]
					o_v.append(r * vs[i])
					if ns != null and (ns as PackedVector3Array).size() > i:
						o_n.append(r * (ns as PackedVector3Array)[i])
					if cs != null and (cs as PackedColorArray).size() > i:
						o_c.append((cs as PackedColorArray)[i])
					if uvs != null and (uvs as PackedVector2Array).size() > i:
						o_uv.append((uvs as PackedVector2Array)[i])
		if n_eyes == 0:
			return src                                       # (already rebuilt with its own eyes: use it as it is)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = o_v
		if o_n.size() == o_v.size():
			arr[Mesh.ARRAY_NORMAL] = o_n
		if o_c.size() == o_v.size():
			arr[Mesh.ARRAY_COLOR] = o_c
		if o_uv.size() == o_v.size():
			arr[Mesh.ARRAY_TEX_UV] = o_uv
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
	_frame_cut = out
	return _frame_cut


static func _part(b: RuinBuilder, piece: String, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b._mesh(piece)
	mi.material_override = mat
	return mi


static func _fallen_arches(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var w := b._wear
	b._floor_poly(s.poly, c.y)
	_shell(b, s, 0.0, 7.5, 4.0)
	for turn in 4:
		var out := _dir(s, turn * 0.25)
		var along := out.cross(Vector3.UP)
		_fallen_arch(b, c + out * 9.5 + along * w.randf_range(-0.5, 0.5), along, 1.5, true)
		# the pier that carried them, broken off at its own height in the cross's inner corner
		var p := c + (out + along) * (float(s.arm) - 0.3)
		var stump := w.randf_range(2.2, 5.0)
		b._kit("great_pier_base", Transform3D(Basis(Vector3.UP, -float(s.angle)), p), "none")
		b._kit("great_pier_shaft", Transform3D(Basis(Vector3.UP, -float(s.angle)) * Basis.from_scale(Vector3(1, stump, 1)), p + Vector3.UP * 1.1), "none")
		b._kit("great_pier_broken_" + "abc"[w.randi() % 3], Transform3D(Basis(Vector3.UP, w.randf() * TAU), p + Vector3.UP * (1.1 + stump)), "none")
		var col := CylinderShape3D.new()
		col.radius = 1.15
		col.height = stump + 2.2
		b._bodies.append([col, Transform3D(Basis(), p + Vector3.UP * col.height * 0.5)])
		b.fog_blockers.append([Vector2(p.x, p.z), 1.2])
		b._claim(p, 1.6)
		_pile(b, p - along * 2.0 + out * 0.3, 0.7)
		b._torch(p - (out + along).normalized() * 1.15, -(out + along))
		for sd: float in [-1.0, 1.0]:
			var at := c + out * float(s.half) + along * sd * (float(s.arm) - 1.6)
			if not b._near_door(s, Vector2(at.x, at.z), RuinGraph.DOOR_W * 0.5 + 0.8):
				b._torch(at, -out)


static func _island(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var low: float = c.y - RISE                    # (laid stones this far down, plain wall below)
	var deep: float = c.y - ABYSS
	var poly: PackedVector2Array = s.poly
	_shell(b, s, 0.0, 6.0, 4.5, -ABYSS)
	var isle := PackedVector2Array()               # round, a little uneven
	var lean := b._wear.randf() * TAU
	for k in 26:
		var a := TAU * k / 26.0
		isle.append(_xz(c) + Vector2.from_angle(a) * (ISLAND + 0.22 * sin(a * 2.0 + lean) + 0.12 * sin(a * 5.0 - lean)))
	s["floors"] = [isle]                           # (where its fog lies: not over the abyss)
	_block(b, isle, deep, c.y)
	_dress(b, isle, low, c.y)
	for ring: Vector2 in [Vector2(2.2, 0.8), Vector2(4.6, 0.7)]:       # worn paving let into its top
		var many := roundi(TAU * ring.x / 1.05)
		for k in many:
			if b._wear.randf() < 0.16:
				continue
			var a := lean + TAU * k / many
			var o := Vector3(cos(a), 0, sin(a))
			var turn := Basis(o.cross(Vector3.UP), Vector3.UP, -o) * Basis(Vector3.UP, b._wear.randf_range(-0.05, 0.05))
			RuinBlocks.block(b._s("block"), Transform3D(turn, c + o * ring.x + Vector3.DOWN * b._wear.randf_range(0.05, 0.09)), Vector3(TAU * ring.x / many - 0.05, 0.2, ring.y))
	var taken: Array = []                          # directions already used round the room
	for d in s.doors:
		var n: Vector3 = d.normal
		taken.append(atan2(d.pos.z - c.z, d.pos.x - c.x))
		var ledge := _landing(d, LEDGE)
		b.nospawn.append([_xz(d.pos - n * 2.5), 5.0])
		_ledge(b, poly, ledge, low, c.y, deep)
		s.floors.append(ledge)
	# two platforms over the abyss, a jump and a pull-up from the island: height over the fight, and a step on the way out
	s["platforms"] = []
	s["hang_routes"] = []
	var hung: Array = []
	for k in 2:
		var a := _free_angle(b, taken, hung, 1.9)      # (on different sides of the island)
		if _angle_gap(a, taken) < 0.42 or _angle_gap(a, hung) < 1.9:
			break
		taken.append(a)
		hung.append(a)
		var o := Vector3(cos(a), 0, sin(a))
		var top := c + o * 10.7 + Vector3.UP * 1.5
		_platform(b, top, b._wear.randf() * TAU, c.y + _vault_y(s, o * 10.7, 0.0, 6.0, 4.5))
		b.nospawn.append([_xz(top), 2.2])
		s.platforms.append(top)
		s.hang_routes.append([c + o * 4.5, 1.9, top])
	for k in 3:
		var a := _free_angle(b, taken)
		if _angle_gap(a, taken) < 0.42:            # (a stone is 2.8 m across, 11 m out)
			break
		taken.append(a)
		var o := Vector3(cos(a), 0, sin(a))
		var p := c + o * (_reach(isle, _xz(c), _xz(o)) + 4.3)
		_carved_pier(b, Vector3(p.x, deep, p.z), b._wear.randf_range(-0.3, 0.3) - a, ABYSS)
		b._claim(p, 2.0)
		b.nospawn.append([_xz(p), 2.6])
		if k == 0:
			b.chest_spots[b._group] = p            # (worth the hop)
	# columns standing out of the island's side
	for k in 9:
		var a := lean + TAU * k / 9.0
		var o := Vector3(cos(a), 0, sin(a))
		var p := Vector3(c.x, deep, c.z) + o * (_reach(isle, _xz(c), _xz(o)) - 0.1)
		if not b._occupied(p + o * 0.8, 0.5):
			b._pillar("column", p, ABYSS - 0.32, false, -a)
		var a2 := a + TAU / 18.0
		var o2 := Vector3(cos(a2), 0, sin(a2))
		var p2 := Vector3(c.x, low, c.z) + o2 * _reach(isle, _xz(c), _xz(o2))
		if k % 2 == 0 and not b._occupied(p2 + o2 * 0.8, 0.5):
			b._torch(p2, o2, 1.7)
	for k in poly.size():
		if k % 2 == 0:
			_wall_column(b, s, k, -ABYSS, 6.0, true)


## A round-fronted landing at doorway `d`, `out` m deep. (Its back runs into the wall.)
static func _landing(d: Dictionary, out: float) -> PackedVector2Array:
	var n: Vector3 = d.normal
	var t := n.cross(Vector3.UP)
	var ledge := PackedVector2Array([_xz(d.pos - t * 4.3 + n * 0.5), _xz(d.pos + t * 4.3 + n * 0.5)])
	for k in 11:
		var a := PI * k / 10.0
		ledge.append(_xz(d.pos + t * 4.3 * signf(cos(a)) * pow(absf(cos(a)), 0.75) - n * out * pow(sin(a), 0.6)))
	return ledge


## An abyss from wall to wall between a floor at either end (Drayton, Dec 23 2026: "mostly abyss floor with some hanging
## platforms to jump to"). The broken bridge's gap is a dash; three platforms on each side of it are running jumps, the
## middle ones in reach of the bridge's broken ends too. A doorway between the ends gets a ledge across from a platform.
static func _crossing(b: RuinBuilder, s: Dictionary) -> void:
	const HALF_W := 2.2
	var c: Vector3 = s.center
	var low: float = c.y - RISE                    # (laid stones this far down, plain wall below)
	var deep: float = c.y - ABYSS
	var w := b._wear
	var ax := _dir(s, 0.0)
	var ac := _dir(s, 0.25)
	var hw: float = float(s.width) * 0.5
	var spot := func(u: float, v: float) -> Vector2: return _xz(c + ax * u + ac * v)
	var bed := -1.0 if w.randf() < 0.5 else 1.0
	_shell(b, s, 0.0, 7.0, 5.0, -ABYSS, 6.5, [(ax * 3.4 + ac * bed * 6.9), (ax * -3.4 - ac * bed * 6.9)])      # (between two platforms)
	# the floors: one at each end, with a tongue out under the bridge's stair, and the ledges
	var shapes: Array = []
	for e: float in [-1.0, 1.0]:
		var front := PackedVector2Array([spot.call(e * 24.0, hw + 2.0), spot.call(e * 24.0, -hw - 2.0)])
		var v := -hw - 2.0
		var lean := w.randf() * TAU
		while v < hw + 2.1:
			if absf(v) > HALF_W + 0.9:
				front.append(spot.call(e * (SHORE + 0.3 * sin(v * 0.7 + lean) + 0.14 * sin(v * 1.9 - lean)), v))
			elif absf(v - 1.0) < 0.1 or absf(v + 1.0) < 0.1:
				var y := signf(v) * (HALF_W + 0.12)
				front.append_array([spot.call(e * (SHORE if v < 0.0 else 8.5), y), spot.call(e * (8.5 if v < 0.0 else SHORE), y)])
			v += 0.5
		shapes.append(front)
	for d in s.doors:
		var u: float = (d.pos - c).dot(ax)
		shapes.append(_landing(d, SHORE_LEDGE))
		if absf(u) > 5.0 and absf(u) < SHORE:      # near an end: a way along the wall to it
			var sd := signf((d.pos - c).dot(ac))
			var e := signf(u)
			var strip := PackedVector2Array()
			for q: Vector2 in [Vector2(u, hw + 0.5), Vector2(e * (SHORE + 1.0), hw + 0.5), Vector2(e * (SHORE + 1.0), hw - SHORE_LEDGE), Vector2(u, hw - SHORE_LEDGE)]:
				strip.append(spot.call(q.x, q.y * sd))
			shapes.append(strip)
		elif absf(u) <= 5.0:
			b.nospawn.append([_xz(d.pos - d.normal * 2.5), 5.0])
	s["floors"] = _joined(shapes)                  # (and where its fog lies: not over the abyss)
	for shape: PackedVector2Array in s.floors:
		_ledge(b, s.poly, shape, low, c.y, deep)
	for turn in 2:
		var o := _dir(s, turn * 0.5)
		var x := o.cross(Vector3.UP)
		_half_bridge(b, c, o, x, HALF_W)
		_stair(b, c + o * 8.5, o, HALF_W * 2.0, true)
		for k in 7:
			b._claim(c + o * (3.5 + k * 1.8), 2.6)
		b.nospawn.append([_xz(c + o * 6.0), 3.4])
		b.nospawn.append([_xz(c + o * 11.5), 3.6])
		_drift(b, c + o * 13.9 + x * 3.5, 1.3, 0.35)
		_drift(b, c + o * 14.2 - x * 3.4, 1.1, 0.3)
		for sd: float in [-1.0, 1.0]:
			b._torch(c + o * 8.3 + x * sd * HALF_W, x * sd, 2.2)
	# the platforms, and every jump there is to make (tests make them)
	s["platforms"] = []
	s["hang_routes"] = []
	for sd: float in [-1.0, 1.0]:
		var tops: Array = []
		for k in 3:
			var top: Vector3 = c + ax * (k - 1) * 6.7 + ac * sd * ((6.2 if k == 1 else 7.4) + w.randf_range(-0.2, 0.2)) + Vector3.UP * (1.5 if k == 1 else 0.7)
			_platform(b, top, w.randf() * TAU, c.y + _vault_y(s, _flat(top - c), 0.0, 7.0, 5.0))
			b.nospawn.append([_xz(top), 2.2])
			b._claim(top, 1.6)
			tops.append(top)
		s.platforms.append_array(tops)
		for e: float in [-1.0, 1.0]:
			var near: Vector3 = tops[1 + int(e)]
			var from: Vector3 = c + ax * e * (SHORE + 2.0) + ac * (near - c).dot(ac)
			s.hang_routes.append_array([[from, 3.3, near], [near, 3.6, tops[1]], [c + ax * e * 4.6 + ac * sd * 0.6 + Vector3.UP * RISE, 3.6, tops[1]]])
		for d in s.doors:
			if absf((d.pos - c).dot(ax)) <= 5.0 and (d.pos - c).dot(ac) * sd > 0.0:
				var on: Array = tops.duplicate()
				on.sort_custom(func(p, q): return _flat(p - d.pos).length() < _flat(q - d.pos).length())
				s.hang_routes.append([d.pos - d.normal * 1.2, 3.4, on[0]])
	for k in (s.poly as PackedVector2Array).size():
		_wall_column(b, s, k, -ABYSS, 7.0, true)


## Outlines, with those that touch made one.
static func _joined(shapes: Array) -> Array:
	var out: Array = []
	for shape: PackedVector2Array in shapes:
		if Geometry2D.is_polygon_clockwise(shape):
			shape.reverse()
		var k := 0
		while k < out.size():
			var both := Geometry2D.merge_polygons(shape, out[k])
			if both.size() == 1:
				shape = both[0]
				out.remove_at(k)
				k = 0
			else:
				k += 1
		out.append(shape)
	return out


## Half of a broken stone bridge over the abyss, from its stair (8.5 m from the middle) to where it gave way (about
## 3.5 m): what is left of one great arch springing from under the stair, its ring of stones, a moulding and railings
## along the deck, and a ragged end.
static func _half_bridge(b: RuinBuilder, c: Vector3, o: Vector3, x: Vector3, hw: float) -> void:
	const FROM := 8.5
	const RING := 0.42
	const CUTS := 9
	var w := b._wear
	var side := Basis(x, Vector3.UP, x.cross(Vector3.UP))        # across, up, and in toward the middle
	var at := func(u: float, y: float, v: float) -> Vector3: return c + o * u + Vector3.UP * y + x * v
	var under := func(u: float) -> float: return -4.4 + 6.5 * sqrt(maxf(1.0 - pow(u / 8.9, 2.0), 0.0))     # the arch's underside
	var curve := PackedVector2Array()              # along it, from the stair to the break
	for k in CUTS + 1:
		var u := lerpf(FROM, 3.6, k / float(CUTS))
		curve.append(Vector2(u, under.call(u)))
	# the arch's stones, right through from one side to the other, a little proud of the walls
	for k in CUTS:
		var way := curve[k + 1] - curve[k]
		var out := Vector2(way.y, -way.x).normalized()
		if out.y < 0.0:
			out = -out
		var mid := (curve[k] + curve[k + 1]) * 0.5 + out * RING * 0.5
		var turn := side * Basis(Vector3.RIGHT, -atan2(way.y, -way.x))
		var stone := Vector3(hw * 2.0 + w.randf_range(0.1, 0.22), RING, way.length() * 1.08)
		b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(turn, at.call(mid.x, mid.y, 0.0)), stone))
	# both walls, from the stair to the break
	var foot := curve[CUTS].y
	var ragged := [[foot, 3.6], [1.7, 3.35], [1.75, 3.65], [2.1, 3.45], [2.15, 3.8], [2.55, 3.6], [2.6, 3.35], [RISE, 3.5]]
	var ends: Array = []
	for sd: float in [-1.0, 1.0]:
		var end := PackedVector2Array()
		for e in ragged:
			end.append(Vector2(float(e[1]) + w.randf_range(-0.15, 0.15), e[0]))
		ends.append(end)
		var face := PackedVector2Array([Vector2(FROM, RISE)])
		face.append_array(curve.slice(0, CUTS))
		face.append_array(end)
		var idx := Geometry2D.triangulate_polygon(face)
		for k in range(0, idx.size(), 3):
			var p := face[idx[k]]
			var q := face[idx[k + 1]]
			var r := face[idx[k + 2]]
			RuinBuilder.tri_toward(b._s("wall"), at.call(p.x, p.y, sd * hw), at.call(q.x, q.y, sd * hw), at.call(r.x, r.y, sd * hw), at.call(6.0, 1.0, sd * 50.0))
	var toward: Vector3 = at.call(-50.0, 1.5, 0)
	for k in ragged.size() - 1:
		var l0: Vector2 = ends[0][k]
		var l1: Vector2 = ends[0][k + 1]
		var r0: Vector2 = ends[1][k]
		var r1: Vector2 = ends[1][k + 1]
		RuinBuilder.tri_toward(b._s("wall"), at.call(l0.x, l0.y, -hw), at.call(r0.x, r0.y, hw), at.call(r1.x, r1.y, hw), toward)
		RuinBuilder.tri_toward(b._s("wall"), at.call(l0.x, l0.y, -hw), at.call(r1.x, r1.y, hw), at.call(l1.x, l1.y, -hw), toward)
	_face(b, at.call(FROM, RISE, -hw), at.call(FROM, RISE, hw), at.call(ends[1][-1].x, RISE, hw), at.call(ends[0][-1].x, RISE, -hw), c + Vector3.UP * 50.0)
	# stones still hanging out of the break
	for y: float in [1.75, 2.25, 2.78]:
		for k in 3:
			if w.randf() < 0.75:
				var size := Vector3(w.randf_range(0.7, 1.3), w.randf_range(0.32, 0.46), w.randf_range(0.7, 1.1))
				var put: Vector3 = at.call(3.75 - w.randf_range(0.0, 0.35), minf(y, RISE - size.y * 0.5 - 0.02), (k - 1) * 1.4 + w.randf_range(-0.2, 0.2))
				b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(side * Basis(Vector3.UP, w.randf_range(-0.15, 0.15)) * Basis(Vector3.BACK, w.randf_range(-0.05, 0.05)), put), size))
	# what you walk on and bump into behind the drawn stone
	for part in [[3.5, FROM, 2.2, RISE], [3.6, 5.2, 1.7, 2.2], [5.2, FROM, 1.1, 2.2], [6.8, FROM, -0.2, 1.1]]:
		var box := BoxShape3D.new()
		box.size = Vector3(hw * 2.0, float(part[3]) - float(part[2]), float(part[1]) - float(part[0]))
		b._bodies.append([box, Transform3D(side, at.call((float(part[0]) + float(part[1])) * 0.5, (float(part[2]) + float(part[3])) * 0.5, 0.0))])
	for sd: float in [-1.0, 1.0]:
		var u := 8.4
		while u > 4.2:                                # a moulding under the deck's edge
			var run := w.randf_range(0.8, 1.25)
			if w.randf() < 0.9:
				RuinBlocks.block(b._s("block"), Transform3D(side * Basis(Vector3.UP, w.randf_range(-0.02, 0.02)), at.call(u - run * 0.5, 2.62, sd * (hw + 0.02))), Vector3(0.36, 0.24, run - 0.03))
			u -= run
		b._kit("balustrade", Transform3D(Basis(o, Vector3.UP, o.cross(Vector3.UP)), at.call(7.4, RISE, sd * (hw - 0.24))))


# ---------------- carved signs ----------------

## Carved signs, small and worn, on the walls of the rooms in SIGN_ROOMS: a column of three beside some doorways,
## and in Sandstone's own rooms a line on some of the walls and a few on what stands in them. Its own chance, so floors
## keep their layout.
static func carve_signs(b: RuinBuilder, s: Dictionary) -> void:
	if not SIGN_ROOMS.has(s.kind):
		return
	var w := RandomNumberGenerator.new()
	w.seed = hash([b.g.rng.seed, b._group, "signs"])
	var bag: Array = []                             # (all of them before one comes round again)
	var pick := func() -> String:
		if bag.is_empty():
			bag.append_array(SIGNS)
		return "rune_" + String(bag.pop_at(w.randi() % bag.size()))
	for d in s.doors:
		var t: Vector3 = Vector3(d.normal).cross(Vector3.UP).normalized()
		var sd := 1.0 if w.randf() < 0.5 else -1.0
		if w.randf() < 0.7:
			for k in 3:
				b.rune(d.pos + t * sd * 2.62 + Vector3.UP * (2.5 - k * 0.56), -d.normal, Vector3.UP, 0.4, pick.call())
	if not RuinGraph.BIOME_ROOMS.sandstone.has(s.kind):
		return
	var c: Vector3 = s.center
	var poly: PackedVector2Array = s.poly
	var emblems := EMBLEMS.duplicate()              # (each at most once in a room)
	for k in poly.size():
		var p := poly[k]
		var q := poly[(k + 1) % poly.size()]
		var way := (q - p).normalized()
		var mid := (p + q) * 0.5
		if p.distance_to(q) < 4.5 or w.randf() > 0.4 or s.doors.any(func(d): return _xz(d.pos).distance_to(mid) < 5.0):
			continue
		var out := Vector2(way.y, -way.x)
		if Geometry2D.is_point_in_polygon(mid - out, poly):
			out = -out
		if not Geometry2D.is_point_in_polygon(mid + out, poly):
			continue
		var on := _v(mid, c.y + float(s.get("door_up", 0.0)) + 2.3)
		var along := Vector3.UP.cross(_v(out, 0.0))
		var emblem := w.randf() < 0.35 and not emblems.is_empty()
		if emblem:
			b.rune(on, _v(out, 0.0), Vector3.UP, 1.3, "emblem_" + String(emblems.pop_at(w.randi() % emblems.size())))
		for m in [-2, -1, 1, 2] if emblem else [-2, -1, 0, 1, 2]:
			b.rune(on + along * (m * 0.62 + (signf(m) * 0.45 if emblem else 0.0)), _v(out, 0.0), Vector3.UP, 0.42, pick.call())
	if s.kind == "island":                          # on the drum's stones, and let into the paving round its top
		for k in 14:
			var o := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + w.randf()) / 14.0)
			b.rune(c + o * (ISLAND + 0.05) + Vector3.DOWN * (RISE - 0.5 - (RISE - 0.86) * (0.25 if w.randf() < 0.5 else 0.75)), o, Vector3.UP, 0.5, pick.call())
		for k in 18:
			var o := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + w.randf() * 0.5) / 18.0)
			b.rune(c + o * 4.6, Vector3.UP, o, 0.42, pick.call())


# ---------------- fallen arches ----------------

## In a shared Sandstone room: now and then one fallen arch, where there's open floor for it with a way round.
static func lone_arch(b: RuinBuilder, s: Dictionary) -> void:
	var w := b._wear
	if not LONE.has(String(s.kind)) or w.randf() > float(LONE[String(s.kind)]):
		return
	var c: Vector3 = s.center
	var ax := _dir(s, 0.0)
	var great: bool = s.kind == "great"
	var scale := 1.3 if great else (0.9 if s.kind == "cavern" else 1.0)
	var half := 3.9 * scale + 0.8
	for tries in 60:
		var mid := c
		var along: Vector3
		if s.kind == "cavern":
			along = ax.rotated(Vector3.UP, w.randf() * TAU)
			mid += ax.rotated(Vector3.UP, w.randf() * TAU) * w.randf_range(0.0, float(s.r) * 0.5)
		else:
			# a nave's lies along it, a great hall's across it: either way there's floor to walk past both ends
			along = (ax.cross(Vector3.UP) if great else ax).rotated(Vector3.UP, w.randf_range(-0.3, 0.3))
			var far := float(s.length) * 0.5
			mid += ax * w.randf_range(-far + 5.0, far - (float(s.get("tier_depth", 0.0)) + 11.0 if great else 5.0))
		if _fits(b, s, mid, along, half):
			_fallen_arch(b, mid, along, scale, great)
			b.nospawn.append([_xz(mid), 1.6])
			b.lone_arches.append(mid)
			return


static func _fits(b: RuinBuilder, s: Dictionary, mid: Vector3, along: Vector3, half: float) -> bool:
	var across := along.cross(Vector3.UP)
	var k := -half
	while k <= half:
		for v: float in [-1.2, 0.0, 1.2]:                          # (its own stones, and a run-up either side)
			var p := mid + along * k + across * v
			if not Geometry2D.is_point_in_polygon(_xz(p), s.poly) or not b._clear(p, 1.0) or b._occupied(p, 0.6):
				return false
		if _wall_dist(s.poly, mid + along * k) < 3.0:
			return false
		k += 0.8
	for v: float in [-3.6, -2.4, 2.4, 3.6]:
		if b._occupied(mid + across * v, 0.6):
			return false
	return true


## The top of a great arch lying where it fell, along `along`, tilted and half buried, its stones heaped at both
## ends. big: heaps to match an arch that spans the room.
static func _fallen_arch(b: RuinBuilder, mid: Vector3, along: Vector3, scale: float, big: bool) -> void:
	var w := b._wear
	var sgn := func() -> float: return -1.0 if w.randf() < 0.5 else 1.0
	var side := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	var turn := side * Basis(Vector3.UP, sgn.call() * w.randf_range(0.03, 0.15)) \
			* Basis(Vector3.BACK, sgn.call() * deg_to_rad(w.randf_range(TILT.x, TILT.y))) \
			* Basis(Vector3.RIGHT, sgn.call() * deg_to_rad(w.randf_range(LEAN.x, LEAN.y)))
	var size := Vector3(scale, scale, minf(scale, 1.25))
	var at := mid + Vector3.UP * w.randf_range(CROWN.x, CROWN.y) - turn * Vector3(0, ARCH_SPRING * scale, 0)
	b._kit("great_arch", Transform3D(turn * Basis.from_scale(size), at), "none")
	_solid(b, "great_arch", Transform3D(turn * Basis.from_scale(size), at))
	var reach := 3.4 * scale
	b.arch_slides.append([mid, side.z, b._group])
	b._cluster += 1                                # (all one fall)
	for e: float in [-1.0, 1.0]:
		var end := mid + along * e * reach
		_pile(b, end + side.z * 0.4, 1.3 if big else 0.95, false)
		_pile(b, end - along * e * 0.2 - side.z * 1.1 * minf(scale, 1.0), 0.8 if big else 0.55, false)
	var k := -reach
	while k <= reach:
		b._claim(mid + along * k, 1.3)
		k += 1.0


## A heap of an arch's stones, about `r` from its middle to its edge: the biggest sunk in the middle, one lying
## over them, smaller ones tumbled out round it. own: a fall of its own (false: part of the one before it).
static func _pile(b: RuinBuilder, at: Vector3, r: float, own := true) -> void:
	var w := b._wear
	if own:
		b._cluster += 1
	var n := roundi(r * 7.0)
	var a0 := w.randf() * TAU
	for i in n + 2:
		var inner := i >= n                         # (the last two: in the middle, one on the other)
		var a := a0 + TAU * i / n + w.randf_range(-0.3, 0.3)
		var size := w.randf_range(1.5, 1.9) * minf(r, 1.1) if inner else w.randf_range(0.7, 1.35)
		var piece: String = RuinBuilder.STONES[w.randi() % 3] if w.randf() < 0.8 else "rubble_slab"
		var p := at + Vector3(cos(a), 0, sin(a)) * (w.randf_range(0.0, 0.25) if inner else r * w.randf_range(0.55, 1.05))
		p.y += (0.45 * r if i == n + 1 else -0.12) if inner else w.randf_range(-0.2, -0.05)
		var lie := Basis(Vector3.UP, w.randf() * TAU) * Basis(Vector3.RIGHT, w.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, w.randf_range(-0.3, 0.3))
		b._debris(piece, Transform3D(lie * Basis.from_scale(Vector3.ONE * size), p), true)
	b._claim(at, r * 1.1 + 0.4)                    # (its outer stones lie half over the edge)


# ---------------- shared pieces ----------------

## Walls from `base` (against the doorways' floor) to `spring` over the doorways, a vault over them drawn in from
## the room's own outline, and a brazier hung `hang` over the fight at
## each of `fires` (from the middle).
static func _shell(b: RuinBuilder, s: Dictionary, up: float, spring: float, rise: float, base: float = 0.0, hang: float = 6.5, fires: Array = [Vector3.ZERO]) -> void:
	var lofty := _lofty(s, spring, rise)
	var plain := Vector2(spring, rise)
	spring = lofty.x
	rise = lofty.y
	var bands := [[0.0, 0.0], [up + RuinBuilder.DOOR_H, 0.0], [up + spring, 0.0]]
	if up > 0.0:
		bands.insert(1, [up, 0.0])
	if base < 0.0:
		bands.insert(0, [base, 0.0])
	b._walls(s, bands)
	var c: Vector3 = s.center
	var poly: PackedVector2Array = s.poly
	var prev := poly
	var prev_y := c.y + up + spring
	var rings := [Array(poly).map(func(v: Vector2) -> Vector3: return _v(v, prev_y))]
	for ri in range(1, 9):
		var t := ri / 8.0
		var ring := PackedVector2Array()
		for v in poly:
			ring.append(_xz(c) + (v - _xz(c)) * (1.0 - t))
		var y := c.y + up + spring + rise * sin(t * PI * 0.5)
		rings.append(Array(ring).map(func(v: Vector2) -> Vector3: return _v(v, y)))
		for k in poly.size() if not b.heights else 0:
			var j := (k + 1) % poly.size()
			RuinBuilder.quad(b._s("ceil"), _v(prev[k], prev_y), _v(prev[j], prev_y), _v(ring[j], y), _v(ring[k], y))
		prev = ring
		prev_y = y
	if b.heights:
		b._later.append(RuinHeights.dome.bind(b, s, rings))
		if s.has("lofty"):
			RuinHeights.round_windows(b, s, up, up + spring)
	for o: Vector3 in fires:
		var y := c.y + _vault_y(s, o, up, plain.x, plain.y)
		b.braziers.append([Vector3(c.x, y, c.z) + o, y - c.y - hang, b._group, true])


## A vault's springing and rise in this room: higher in the new look (RuinHeights.LOFTY).
static func _lofty(s: Dictionary, spring: float, rise: float) -> Vector2:
	return Vector2(spring + 4.0, rise * 1.35) if s.has("lofty") else Vector2(spring, rise)


## How high _shell's vault is over the floor at `o` from the middle.
static func _vault_y(s: Dictionary, o: Vector3, up: float, spring: float, rise: float) -> float:
	var lofty := _lofty(s, spring, rise)
	spring = lofty.x
	rise = lofty.y
	var flat := Vector2(o.x, o.z)
	var far := flat.length() / maxf(_reach(s.poly, _xz(s.center), flat.normalized()), 0.1) if flat != Vector2.ZERO else 0.0
	return up + spring + rise * sin((1.0 - minf(far, 1.0)) * PI * 0.5)


## A column against the wall in corner k, from `base` up to the vault, with a torch at doorway height if asked.
static func _wall_column(b: RuinBuilder, s: Dictionary, k: int, base: float, spring: float, torch: bool) -> void:
	spring = _lofty(s, spring, 0.0).x
	var c: Vector3 = s.center
	var v: Vector2 = s.poly[k]
	var inward := (c - Vector3(v.x, c.y, v.y)).normalized()
	var p := Vector3(v.x, c.y + base, v.y) + inward * 0.5
	if b._near_door(s, v, RuinGraph.DOOR_W * 0.5 + 0.9) or not b._clear(p, 0.5) or (base < 0.0 and b._occupied(p, 0.6)):
		return
	var floor_up: float = s.get("door_up", 0.0)
	var top := floor_up + spring - base
	b._pillar("column", p, top, b._wear.randf() < 0.2, atan2(-inward.z, inward.x))
	if torch:
		b._torch(Vector3(p.x, c.y + floor_up, p.z) + inward * 0.42, inward)


## A stair one level high: its top step under `top` (at the height of its foot), running down along `out`.
static func _stair(b: RuinBuilder, top: Vector3, out: Vector3, width: float, rails := false) -> void:
	b._straight_flight(top + out * FLIGHT, -out, (-out).cross(Vector3.UP), width, 15, rails)   # (turned the other way, its ramp faces down)


## An upright block on the outline `poly` from `lo` to `hi`: floor on top, wall stone round it.
static func _block(b: RuinBuilder, poly: PackedVector2Array, lo: float, hi: float) -> void:
	b._floor_poly(poly, hi)
	var mid := Vector2.ZERO
	for v in poly:
		mid += v / poly.size()
	for k in poly.size():
		var j := (k + 1) % poly.size()
		RuinBuilder.quad_out(b._s("wall"), _v(poly[k], lo), _v(poly[j], lo), _v(poly[j], hi), _v(poly[k], hi), _v(mid, (lo + hi) * 0.5))


## A landing out of the room's wall: the same, cut to the room's outline, and dressed in laid stones.
## Its walls go down to `deep`, the laid stones only to `lo`.
static func _ledge(b: RuinBuilder, room: PackedVector2Array, shape: PackedVector2Array, lo: float, hi: float, deep: float) -> void:
	for part in Geometry2D.intersect_polygons(shape, room):
		if Geometry2D.is_polygon_clockwise(part):
			part.reverse()
		_block(b, part, deep, hi)
		_dress(b, part, lo, hi, room)


## Laid stones over the face of a raised block: a foot course that stands out, two courses each a little out of
## line, and a coping round the top with a stone missing here and there. Drawn only; the block behind it is solid.
## Nothing goes where the outline runs along the room's own wall.
static func _dress(b: RuinBuilder, poly: PackedVector2Array, lo: float, hi: float, room := PackedVector2Array()) -> void:
	var w := b._wear
	var st := b._s("block")
	var round_: Array = [0.0]                      # how far along the outline each corner is
	for k in poly.size():
		round_.append(float(round_[-1]) + poly[k].distance_to(poly[(k + 1) % poly.size()]))
	var on := func(d: float) -> Array:             # the point there, and the way along
		var k := 0
		while k < poly.size() - 1 and float(round_[k + 1]) < d:
			k += 1
		var way := (poly[(k + 1) % poly.size()] - poly[k]).normalized()
		return [poly[k] + way * (d - float(round_[k])), way]
	var tall := hi - lo
	#            bottom, height, stands out, longest stone, missing
	for row in [[0.0, 0.5, 0.2, 1.7, 0.0], [0.5, (tall - 0.86) * 0.5, 0.03, 1.4, 0.06], [0.5 + (tall - 0.86) * 0.5, (tall - 0.86) * 0.5, 0.03, 1.4, 0.1], [tall - 0.36, 0.38, 0.2, 1.3, 0.1]]:
		var d := 0.0
		while d < float(round_[-1]) - 0.05:
			var run := minf(w.randf_range(0.55, 1.0) * float(row[3]), float(round_[-1]) - d)
			var p0: Vector2 = on.call(d + 0.01)[0]
			var p1: Vector2 = on.call(minf(d + run, float(round_[-1])) - 0.01)[0]
			d += run
			var mid := (p0 + p1) * 0.5
			if w.randf() < float(row[4]) or p0.distance_to(p1) < 0.2 or (not room.is_empty() and RuinGraph._poly_dist(room, mid) < 0.35):
				continue
			var way := (p1 - p0).normalized()
			var out := Vector2(way.y, -way.x)          # (the outlines run counter-clockwise)
			var deep := 0.5
			var proud := float(row[2]) + w.randf_range(0.0, 0.09)
			var at := mid + out * (proud - deep * 0.5)
			var turn := Basis(Vector3(way.x, 0, way.y), Vector3.UP, Vector3(way.x, 0, way.y).cross(Vector3.UP)) * Basis(Vector3.UP, w.randf_range(-0.03, 0.03))
			RuinBlocks.block(st, Transform3D(turn, _v(at, lo + float(row[0]) + float(row[1]) * 0.5)), Vector3(p0.distance_to(p1) - 0.015, float(row[1]) - 0.015, deep))


## A clustered pier with its carved capital, the vault it held long gone: 3 m wide on top, one level high.
static func _carved_pier(b: RuinBuilder, at: Vector3, yaw: float, tall: float) -> void:
	const K := 0.8
	var turn := Basis(Vector3.UP, yaw)
	b._kit("great_pier_base", Transform3D(turn * Basis.from_scale(Vector3.ONE * K), at), "none")
	b._kit("great_pier_shaft", Transform3D(turn * Basis.from_scale(Vector3(K, tall - 2.4 * K, K)), at + Vector3.UP * 1.1 * K), "none")
	b._kit("great_pier_capital", Transform3D(turn * Basis.from_scale(Vector3.ONE * K), at + Vector3.UP * (tall - 1.3 * K)), "none")
	var top := BoxShape3D.new()
	top.size = Vector3(2.96, 0.4, 2.96)
	b._bodies.append([top, Transform3D(turn, at + Vector3.UP * (tall - 0.2))])
	var body := CylinderShape3D.new()
	body.radius = 1.05
	body.height = tall - 0.4
	b._bodies.append([body, Transform3D(Basis(), at + Vector3.UP * body.height * 0.5)])
	b.fog_blockers.append([_xz(at), 1.2])


## Sand blown up against something: a low mound you walk over.
static func _drift(b: RuinBuilder, at: Vector3, r: float, h: float) -> void:
	const N := 14
	var w := b._wear
	var a0 := w.randf() * TAU
	var wide := w.randf_range(1.0, 1.35)
	var rings: Array = []
	for t: float in [0.02, 0.3, 0.55, 0.8, 1.0]:
		var ring := PackedVector3Array()
		for k in N:
			var a := TAU * k / N
			var far := r * t * (1.0 + 0.14 * sin(a * 3.0 + a0))
			var p := Vector3(cos(a) * wide, 0, sin(a) / wide).rotated(Vector3.UP, a0) * far
			ring.append(at + p + Vector3.UP * (h * (0.5 + 0.5 * cos(t * PI)) - 0.03))
		rings.append(ring)
	_sheet(b, rings, Vector3.UP)


## Sand as one smooth surface through rings of points, the inmost first. rim: the outer edge's own slope, to melt
## into the ground round it. kind "flow": sliding sand, in to `mid`.
static func _sheet(b: RuinBuilder, rings: Array, rim := Vector3.ZERO, kind := "floor", mid := Vector3.ZERO) -> void:
	var n: int = rings[0].size()
	var st := b._s(kind)
	var up: Array = []
	for r in rings.size():
		var row := PackedVector3Array()
		for k in n:
			var along: Vector3 = rings[r][(k + 1) % n] - rings[r][(k + n - 1) % n]
			var out: Vector3 = rings[mini(r + 1, rings.size() - 1)][k] - rings[maxi(r - 1, 0)][k]
			var normal := along.cross(out).normalized()
			row.append(rim if rim != Vector3.ZERO and r == rings.size() - 1 else normal if normal.y > 0.0 else -normal)
		up.append(row)
	for r in rings.size() - 1:
		for k in n:
			var j := (k + 1) % n
			for t in [[[r, k], [r, j], [r + 1, j]], [[r, k], [r + 1, j], [r + 1, k]]]:
				var a: Vector3 = rings[t[0][0]][t[0][1]]
				var flip: bool = (Vector3(rings[t[1][0]][t[1][1]]) - a).cross(Vector3(rings[t[2][0]][t[2][1]]) - a).y > 0.0
				for q in ([t[0], t[2], t[1]] if flip else t):                 # (Godot's front faces wind clockwise)
					st.set_normal(up[q[0]][q[1]])
					if kind == "flow":
						st.set_uv(_xz(rings[q[0]][q[1]] - mid))
					st.add_vertex(rings[q[0]][q[1]])


## A kit piece's own faces as its collision, whatever its size and turn.
static func _solid(b: RuinBuilder, piece: String, xf: Transform3D) -> void:
	var size := xf.basis.get_scale()               # (a stretched collision shape misbehaves: stretch its points)
	var faces := PackedVector3Array()
	for v: Vector3 in b._faces[piece]:
		faces.append(v * size)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	b._bodies.append([sh, Transform3D(xf.basis.orthonormalized(), xf.origin), piece])


static func _face(b: RuinBuilder, p: Vector3, q: Vector3, r: Vector3, t: Vector3, toward: Vector3) -> void:
	RuinBuilder.tri_toward(b._s("floor"), p, q, r, toward)
	RuinBuilder.tri_toward(b._s("floor"), p, r, t, toward)


## The room's outline drawn in to `r` from its middle at the corners.
static func _ring(s: Dictionary, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := _xz(s.center)
	for v: Vector2 in s.poly:
		out.append(c + (v - c).normalized() * r)
	return out


## The room's own direction `turn` (0 to 1, round it) from its angle.
static func _dir(s: Dictionary, turn: float) -> Vector3:
	var v := Vector2.from_angle(float(s.angle) + turn * TAU)
	return Vector3(v.x, 0, v.y)


## The direction furthest from all of `taken` (angles), with a little of the room's own chance in it.
## far: directions to stay at least `apart` from.
static func _free_angle(b: RuinBuilder, taken: Array, far: Array = [], apart: float = 0.0) -> float:
	var best := 0.0
	var best_gap := -1.0
	var a0 := b._wear.randf() * TAU
	for k in 48:
		var a := a0 + TAU * k / 48.0
		var gap := _angle_gap(a, taken)
		if gap > best_gap and _angle_gap(a, far) >= apart:
			best_gap = gap
			best = a
	return best


static func _angle_gap(a: float, taken: Array) -> float:
	var gap := INF
	for t: float in taken:
		gap = minf(gap, absf(angle_difference(a, t)))
	return gap


## How far the outline is from `c` along `dir`.
static func _reach(poly: PackedVector2Array, c: Vector2, dir: Vector2) -> float:
	for k in poly.size():
		var x = Geometry2D.segment_intersects_segment(c, c + dir * 100.0, poly[k], poly[(k + 1) % poly.size()])
		if x != null:
			return c.distance_to(x)
	return 0.0


## How far a point is inside the outline (negative outside).
static func _wall_dist(poly: PackedVector2Array, p: Vector3) -> float:
	var d := RuinGraph._poly_dist(poly, _xz(p))
	return d if Geometry2D.is_point_in_polygon(_xz(p), poly) else -d


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
