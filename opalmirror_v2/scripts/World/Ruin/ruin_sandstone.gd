extends RefCounted
class_name RuinSandstone
## Sandstone's own rooms (RuinGraph.BIOME_ROOMS), each built round one way of moving through the fight, and the
## fallen arches you slide under. Drayton picked them from test rooms, Dec 22 2026 (notes/world-movement.md,
## "Sandstone's own rooms"). Static: every function works on the RuinBuilder that is building the floor.
##   dune_bowl      slide down any side into the fight
##   fallen_arches  slide under a fallen arch to reach the middle
##   island         dash the dry moat to reach the fight, and again to leave
##   obelisk        kick off the great stone onto a block beside it, then drop on the fight
##   crossing       up a stair, dash the gap in the bridge over the fight, slide down, back through under it

const RISE := 3.0                # one level: 15 steps, or a 6.4 m slope at 25 degrees
const SLOPE := 6.4
const FLIGHT := 6.0
const LOW := 1.5                 # a way through you slide or crouch (you stand 2.3 m, and are 1.3 m low)
const BOWL_FOOT := 7.3
const ISLAND := 0.42             # the island's outline, as a share of the room's
const LEDGE := 3.0               # the island room's ledges stand this far out from their doorways
const BLOCK_TOP := 2.8           # the obelisk's fallen blocks: too high to pull up onto without a kick off the stone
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
		"obelisk": _obelisk(b, s)
		"crossing": _crossing(b, s)


# ---------------- the rooms ----------------

static func _dune_bowl(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var poly: PackedVector2Array = s.poly
	var up: float = s.door_up
	var foot := _ring(s, BOWL_FOOT)
	var lip := _ring(s, BOWL_FOOT + SLOPE)
	b._floor_poly(foot, c.y)
	var sky := c + Vector3.UP * 50.0
	for k in poly.size():
		var j := (k + 1) % poly.size()
		_face(b, _v(foot[k], c.y), _v(foot[j], c.y), _v(lip[j], c.y + up), _v(lip[k], c.y + up), sky)
		_face(b, _v(lip[k], c.y + up), _v(lip[j], c.y + up), _v(poly[j], c.y + up), _v(poly[k], c.y + up), sky)
	_shell(b, s, up, 6.0, 4.5)
	for k in poly.size():
		if k % 2 == 0:
			_wall_column(b, s, k, up, 6.0, true)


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
	var low: float = c.y - float(s.moat)
	var poly: PackedVector2Array = s.poly
	b._floor_poly(poly, low)
	_shell(b, s, 0.0, 6.0, 4.5, low - c.y)
	var isle := PackedVector2Array()
	for v in poly:
		isle.append(_xz(c) + (v - _xz(c)) * ISLAND)
	_block(b, isle, low, c.y)
	var stairs: Array = []                         # points along the ledges' stairs so far
	var taken: Array = []                          # directions already used round the room
	for d in s.doors:
		var n: Vector3 = d.normal
		var t := n.cross(Vector3.UP)
		taken.append(atan2(d.pos.z - c.z, d.pos.x - c.x))
		_clip_block(b, poly, [d.pos - t * 4.0, d.pos + t * 4.0, d.pos + t * 4.0 - n * LEDGE, d.pos - t * 4.0 - n * LEDGE], low, c.y)
		# a stair out of the moat along the ledge's front, where its foot has the most room (2.6 m wide: enemies
		# can't find their way up a 2 m one)
		var front: Vector3 = d.pos - n * (LEDGE + 1.3)
		var top := front
		var down := t
		var best := -INF
		for sd: float in [-1.0, 1.0]:
			for off: float in [2.6, 1.6, 0.6, -0.4]:
				var room_left := off * 0.3                              # (further aside keeps the dash across clear)
				var worst := INF
				for q in [front + t * sd * off, front + t * sd * (off + 1.0 + FLIGHT * 0.6), front + t * sd * (off + 1.0 + FLIGHT + 1.2)]:
					worst = minf(worst, _wall_dist(poly, q))
					for v: Vector3 in stairs:
						worst = minf(worst, Vector3(q).distance_to(v) - 2.8)
					for other in s.doors:
						if other != d:
							worst = minf(worst, Vector3(q).distance_to(other.pos - other.normal * 1.5) - 3.5)
				if minf(worst, 3.0) + room_left > best:
					best = minf(worst, 3.0) + room_left
					top = front + t * sd * off
					down = t * sd
		b.nospawn.append([_xz(d.pos - n * 2.5), 5.0])
		if s.doors.any(func(o): return o != d and s.doors.find(o) < s.doors.find(d) and d.pos.distance_to(o.pos) < 7.6):
			continue                                # (one ledge with the doorway beside it: its stair does for both)
		_clip_block(b, poly, [top - t - n * 1.3, top + t - n * 1.3, top + t + n * 1.3, top - t + n * 1.3], low, c.y)
		_stair(b, Vector3(top.x, low, top.z) + down, down, 2.6)
		for k in 5:
			b._claim(top + down * k * 1.7, 1.6)
			stairs.append(top + down * k * 1.7)
		for run: float in [1.0, 4.0, 7.5]:
			var q := top + down * run - c
			taken.append(atan2(q.z, q.x))
	# two stairs up onto the island, and stones to hop between, each well clear of what's there already
	for k in 2:
		var a := _free_angle(b, taken)
		taken.append(a)
		var o := Vector3(cos(a), 0, sin(a))
		var edge := _reach(isle, _xz(c), _xz(o)) - 0.15
		_stair(b, Vector3(c.x, low, c.z) + o * edge, o, 3.6)
		b.nospawn.append([_xz(c + o * (edge + 1.0)), 2.0])
		b._claim(c + o * (edge + 3.0), 3.0)
	for k in 3:
		var a := _free_angle(b, taken)
		if _angle_gap(a, taken) < 0.42:            # (a stone is 2.8 m across, 11 m out)
			break
		taken.append(a)
		var o := Vector3(cos(a), 0, sin(a))
		var p := c + o * (_reach(isle, _xz(c), _xz(o)) + 4.3)
		var box := RuinBlocks.slab(b._s("block"), p, Vector3(2.8, float(s.moat) + 0.3, 2.8), c.y, b._wear.randf_range(-0.3, 0.3) - a)
		b._bodies.append(box)
		b._claim(p, 2.0)
		b.nospawn.append([_xz(p), 2.6])
		if k == 0:
			b.chest_spots[b._group] = p            # (worth the hop)
	for k in poly.size():
		if k % 2 == 0:
			_wall_column(b, s, k, float(low - c.y), 6.0, true)


static func _obelisk(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var w := b._wear
	b._floor_poly(s.poly, c.y)
	_shell(b, s, 0.0, 9.0, 5.0, 0.0, 10.5)
	# the stone: plumb so you can kick off it, broken off at a slant
	var turn := -float(s.angle)
	b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(Basis(Vector3.UP, turn), c + Vector3.UP * 4.1), Vector3(6.0, 8.8, 6.0)))
	b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.2), c + Vector3.UP * 8.3), Vector3(4.6, 1.6, 4.4)))
	b._claim(c, 4.6)
	b.fog_blockers.append([_xz(c), 3.2])
	# what broke off it, one length beside each face
	for k in 4:
		var out := _dir(s, k * 0.25)
		var at := c + out * 8.0
		b._torch(c + out * 3.0 + out.cross(Vector3.UP) * 2.3, out)      # (off the middle of the face, where you kick)
		var yaw := turn - k * PI / 2.0 + PI / 2.0 + w.randf_range(-0.05, 0.05)
		b._bodies.append(RuinBlocks.slab(b._s("block"), at, Vector3(6.0, BLOCK_TOP + 0.4, 2.4), c.y + BLOCK_TOP, yaw))
		var along := out.cross(Vector3.UP)
		for q in 5:
			b._claim(at + along * (q - 2) * 1.4, 1.5)
		_pile(b, at + along * (3.4 if w.randf() < 0.5 else -3.4) + out * 0.6, 0.8)
		if k == 0:
			b.chest_spots[b._group] = at + Vector3.UP * BLOCK_TOP
	for k in (s.poly as PackedVector2Array).size():
		_wall_column(b, s, k, 0.0, 9.0, true)


static func _crossing(b: RuinBuilder, s: Dictionary) -> void:
	const HALF_W := 2.2
	var c: Vector3 = s.center
	b._floor_poly(s.poly, c.y)
	_shell(b, s, 0.0, 7.0, 5.0)
	for turn in 2:
		var o := _dir(s, turn * 0.5)
		var x := o.cross(Vector3.UP)
		var side := Basis(x, Vector3.UP, x.cross(Vector3.UP))
		for part in [[3.5, 4.3, 0.0, LOW], [7.7, 8.5, 0.0, LOW], [3.5, 8.5, LOW, RISE]]:      # two legs and the deck
			var size := Vector3(HALF_W * 2.0, float(part[3]) - float(part[2]), float(part[1]) - float(part[0]))
			b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(side, c + o * (float(part[0]) + float(part[1])) * 0.5 + Vector3.UP * (float(part[2]) + float(part[3])) * 0.5), size))
		_stair(b, c + o * 8.5, o, HALF_W * 2.0)
		for k in 7:
			b._claim(c + o * (3.5 + k * 1.8), 2.6)
		b.nospawn.append([_xz(c + o * 6.0), 3.4])
		b.nospawn.append([_xz(c + o * 11.5), 3.6])
		_pile(b, c + o * 2.9 + x * 1.6, 0.6)
		for sd: float in [-1.0, 1.0]:                                  # by the way through under it
			b._torch(c + o * 8.1 + x * sd * HALF_W, x * sd, 2.2)
	for k in (s.poly as PackedVector2Array).size():
		_wall_column(b, s, k, 0.0, 7.0, true)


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
	var faces := PackedVector3Array()              # (a stretched collision shape misbehaves: stretch its points)
	for v: Vector3 in b._faces["great_arch"]:
		faces.append(v * size)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	b._bodies.append([sh, Transform3D(turn, at), "great_arch"])
	var reach := 3.4 * scale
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
	b._claim(at, r * 1.1)


# ---------------- shared pieces ----------------

## Walls from `base` (against the doorways' floor) to `spring` over the doorways, a vault over them drawn in from
## the room's own outline, and a brazier hung `hang` over the fight.
static func _shell(b: RuinBuilder, s: Dictionary, up: float, spring: float, rise: float, base: float = 0.0, hang: float = 6.5) -> void:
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
	for ri in range(1, 9):
		var t := ri / 8.0
		var ring := PackedVector2Array()
		for v in poly:
			ring.append(_xz(c) + (v - _xz(c)) * (1.0 - t))
		var y := c.y + up + spring + rise * sin(t * PI * 0.5)
		for k in poly.size():
			var j := (k + 1) % poly.size()
			RuinBuilder.quad(b._s("ceil"), _v(prev[k], prev_y), _v(prev[j], prev_y), _v(ring[j], y), _v(ring[k], y))
		prev = ring
		prev_y = y
	b.braziers.append([Vector3(c.x, prev_y, c.z), prev_y - c.y - hang, b._group, true])


## A column against the wall in corner k, from `base` up to the vault, with a torch at doorway height if asked.
static func _wall_column(b: RuinBuilder, s: Dictionary, k: int, base: float, spring: float, torch: bool) -> void:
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
static func _stair(b: RuinBuilder, top: Vector3, out: Vector3, width: float) -> void:
	b._straight_flight(top + out * FLIGHT, -out, (-out).cross(Vector3.UP), width, 15, false)   # (turned the other way, its ramp faces down)


## An upright block on the outline `poly` from `lo` to `hi`: floor on top, wall stone round it.
static func _block(b: RuinBuilder, poly: PackedVector2Array, lo: float, hi: float) -> void:
	b._floor_poly(poly, hi)
	var mid := Vector2.ZERO
	for v in poly:
		mid += v / poly.size()
	for k in poly.size():
		var j := (k + 1) % poly.size()
		RuinBuilder.quad_out(b._s("wall"), _v(poly[k], lo), _v(poly[j], lo), _v(poly[j], hi), _v(poly[k], hi), _v(mid, (lo + hi) * 0.5))


## The same, cut to the room's outline.
static func _clip_block(b: RuinBuilder, room: PackedVector2Array, corners: Array, lo: float, hi: float) -> void:
	var p := PackedVector2Array()
	for v: Vector3 in corners:
		p.append(_xz(v))
	for part in Geometry2D.intersect_polygons(p, room):
		if Geometry2D.is_polygon_clockwise(part):
			part.reverse()
		_block(b, part, lo, hi)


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
static func _free_angle(b: RuinBuilder, taken: Array) -> float:
	var best := 0.0
	var best_gap := -1.0
	var a0 := b._wear.randf() * TAU
	for k in 48:
		var a := a0 + TAU * k / 48.0
		var gap := _angle_gap(a, taken)
		if gap > best_gap:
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
