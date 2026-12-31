class_name RuinHub
extends RefCounted
## The stone of the hub (Drayton, Dec 24 2026): a round hall, and the movement course in a gallery of its own that runs all the
## way round it and ends where it began, so you can go round again (Drayton, Dec 23 2026). In and out by the
## hall's right-hand door only. Always the same: nothing here is rolled.
## Hub (scripts/World/hub.gd) puts the things you use in it.
##
## The course's own measure: `s` metres along its middle from its doorway (0) all the way round (LOOP), `off` metres outward.

const R := 15.5                  # the hall
const SIDES := 24
const SPRING := 6.2              # its wall, and the low walk round behind the arcade
const RING := 10.4               # the arcade: twelve columns this far out, holding the drum and its dome
const FEET := 3.2                # where its arches spring
const DRUM := Vector2(6.4, 8.8)
const DOME := 5.0
const EYE := 1.7                 # the round hole at the top of it
const DOOR := -30.0              # deg round (round_at): the way to the course and back
const IN := 24.0                 # the gallery's inner and outer wall
const OUT := 36.0
const MID := 30.0
const HIGH := 8.5                # its walls
const LOOP := TAU * MID
const START_LINE := 6.0          # the clock starts and stops as you cross these (s)
const FINISH_LINE := LOOP - 3.2                  # just behind it
const LOW := 1.5                 # the height most of it lies at
## What you land on: from s, to s, middle's off, half its width, its top. The floors (FLOORS) run from wall to wall.
const ISLES := [
	[13.4, 15.8, 1.8, 1.2, 0.5],       # three small stones, left and right
	[20.0, 22.4, -1.8, 1.2, 1.0],
	[26.4, 28.8, 1.7, 1.2, 1.5],
	[33.4, 36.8, 0.0, 2.4, 1.5],  
	[49.2, 52.6, 0.0, 1.8, 1.5],       # jump out of the slide
	[65.4, 69.6, 0.0, 2.4, 1.5],  
	[87.9, 91.4, 0.0, 2.4, 1.5],  
	[96.6, 100.2, -1.4, 2.2, 5.0],     # too high to jump or dash: kick off the wall beside the gap
	[105.4, 107.4, 0.0, 2.2, 1.1],     # (the foot of the slab)
	[145.4, 147.9, 0.0, 2.2, 1.5],
]
const BEGIN := 3.0               # a fall puts you back here (s), just before the start line
const FLOORS := [[116.4, 129.2], [LOOP - 4.8, LOOP + 8.2]]      # halfway round, and by the doorway: from s, to s
## Stones that shake and drop away under you (Hub makes them): s, off, how long, how wide, top. Five under the low
## stone, the landing of the long dash, then three climbing to the last leap, down to where you began.
const CRUMBLE := [
	[37.5, 0.0, 1.36, 2.6, 1.5], [38.9, 0.0, 1.36, 2.6, 1.5], [40.3, 0.0, 1.36, 2.6, 1.5], [41.7, 0.0, 1.36, 2.6, 1.5], [43.1, 0.0, 1.36, 2.6, 1.5],
	[81.3, 0.0, 3.2, 2.4, 1.5],
	[163.5, -0.6, 1.9, 2.4, 2.5], [168.0, 0.6, 1.9, 2.4, 3.5], [172.5, 0.0, 2.2, 2.4, 4.5]]
const GLIDE := [[133.9, 2.4, 2.6, 0.5], [140.4, 2.4, 2.6, 1.0]]      # stones gliding from side to side (HubGlide): s, how long, how wide, top
const RAMWAY := [151.0, 160.0]   # another walk, 2.4 m wide, stones slamming out across it (HubSlam):
const SLAM := [[152.3, 1.0], [155.4, -1.0], [158.4, 1.0]]      # s, and from the outer (1) or inner wall
const LINTEL := [38.2, 41.6]     # the low stone over them: slide
const BEAM := [52.4, 65.6]       # a walk 1.4 m wide between two isles, three stones swinging over it
const SWING := [55.6, 59.2, 62.8]
const FIN := [91.6, 97.2, 2.0, 3.1, 10.0]      # the wall you kick off: from s, to s, from off, to off, top
const SLAB := {"s": 100.0, "y": 5.02, "long": 7.7, "wide": 4.0, "pitch": 25.0}      # slide down it and leap
## Hall: a way up and round over the fight: [x, z, top]. The first is a pier, the rest hang.
const PIER := Vector3(-5.3, 2.2, 4.7)
const HUNG := [Vector3(-7.2, 3.4, -1.4), Vector3(-2.6, 4.3, -6.6), Vector3(4.6, 5.0, -5.4)]

## Where the hall's things stand: the opal mirror in the middle under the light, and behind it, as you arrive, the way to
## practice on its left and the sandbox on its right, as far out to either side. The rest is round the walls, facing in.
const ARRIVE := Vector3(0, 1.15, 8.4)
const MIRROR := Vector3(0, 0.4, 0)
const STEP := 0.15              # the low round step under the dummy and the cracked mirror
const TROPHY_H := 0.95


## A place in the hall, `deg` round from the right-hand door by way of the mirror.
static func round_at(deg: float, r: float) -> Vector3:
	return Vector3(cos(deg_to_rad(deg)) * r, 0, -sin(deg_to_rad(deg)) * r)


static func trophy(i: int) -> Vector3:                   # the nine bosses, in the order you meet them
	return round_at(195.0 - i * 7.1, 13.5)


static func cracked() -> Vector3:                        # the sandbox mirror
	return round_at(61.0, 12.2)


static func dummy() -> Vector3:                          # the way to the practice arena
	return round_at(119.0, 12.2)


static func book() -> Vector3:
	return round_at(-60.0, 12.4)


## The opal pool: a ring of water round the mirror's steps, from there to its rim, crossed by one stone way on the side you arrive
## (Drayton, Dec 31 2026, picked it from three mock-ups: the round basin beside the mirror was "kind of awkward").
const POOL := Vector2(2.6, 4.0)
const POOL_WAY := 0.95           # half the way's width


## The point of the water nearest `p`, never on the way over it.
static func pool_edge(p: Vector3) -> Vector3:
	var r := (POOL.x + POOL.y) * 0.5
	var a := atan2(p.x, p.z)                 # (0: straight toward where you arrive)
	var clear := asin((POOL_WAY + 0.55) / r)
	if absf(a) < clear:
		a = clear if a >= 0.0 else -clear
	return Vector3(sin(a), 0, cos(a)) * r


## Turned to face the hall's middle.
static func inward(p: Vector3) -> float:
	return atan2(-p.x, -p.z)


## The two rooms and the short hallways between them.
static func graph() -> RuinGraph:
	var g := RuinGraph.new()
	g.rng.seed = 24
	g.biome = "sandstone"
	var hall := {"kind": "hub_hall", "purpose": "start", "center": Vector3.ZERO, "angle": 0.0, "doors": [], "r": R, "radius": R,
			"height": SPRING, "poly": PackedVector2Array()}
	for k in SIDES:
		hall.poly.append(Vector2.from_angle((k + 0.5) * TAU / SIDES) * R)
	var course := {"kind": "hub_course", "purpose": "course", "center": Vector3.ZERO, "angle": 0.0, "doors": [], "radius": OUT,
			"height": HIGH, "poly": PackedVector2Array()}
	# (a wall's middle, not its corner, at each doorway. The ring is cut by a hair's breadth over the abyss, to be one outline)
	for k in WALLS + 1:
		course.poly.append(_corner(minf(k, WALLS - 0.004)) * OUT)
	for k in WALLS + 1:
		course.poly.append(_corner(minf(WALLS - k, WALLS - 0.004)) * IN)
	g.spaces = [hall, course]
	g.cluster = [0, 0]
	for deg: float in [DOOR]:
		var li := g.links.size()
		var out := round_at(deg, 1.0)
		var a := out * R * cos(PI / SIDES)
		var b := out * IN * cos(deg_to_rad(5.0))
		var da := {"link": li, "pos": a, "normal": out, "width": RuinGraph.DOOR_W}
		var db := {"link": li, "pos": b, "normal": -out, "width": RuinGraph.DOOR_W}
		hall.doors.append(da)
		course.doors.append(db)
		var path := PackedVector3Array()
		for k in 10:
			path.append(a.lerp(b, k / 9.0))
		g.links.append({"a": 0, "b": 1, "da": da, "db": db, "path": path, "flights": []})
	return g


const WALLS := 36                # corners along each of the gallery's two walls, 10 deg apart

static func _corner(k: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(55.0 + k * 10.0))


## A place on the course.
static func at(s: float, off: float = 0.0, y: float = 0.0) -> Vector3:
	var a := turn(s)
	return Vector3(cos(a) * (MID + off), y, -sin(a) * (MID + off))


static func turn(s: float) -> float:
	return deg_to_rad(DOOR) + s / MID


## The way on there.
static func way(s: float) -> Vector3:
	var a := turn(s)
	return Vector3(-sin(a), 0, -cos(a))


## Where on the course a point is (s, off), s from just past the finish round to it. In the hall off is far below zero.
static func where(p: Vector3) -> Vector2:
	var from := (FINISH_LINE - LOOP) / MID
	var a := wrapf(atan2(-p.z, p.x) - turn(0.0), from, from + TAU)
	return Vector2(a * MID, Vector2(p.x, p.z).length() - MID)


static func build(b: RuinBuilder, s: Dictionary) -> void:
	s.wall_tex = "Bricks076A"                          # (not rolled: a change to its rooms once turned the course to rubble)
	b._use(s)
	if s.kind == "hub_hall":
		_hall(b, s)
	else:
		_course(b, s)


static func _hall(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	b._floor_poly(s.poly, c.y)
	b._walls(s, [[0.0, 0.0], [RuinBuilder.DOOR_H, 0.0], [SPRING, 0.0]])
	for k in SIDES:
		RuinSandstone._wall_column(b, s, k, 0.0, SPRING, k % 2 == 0)
	_arcade(b)
	_paving(b, c, [Vector2(RING, 1.0)])
	_drum(b, Vector3(MIRROR.x, 0, MIRROR.z), 2.6, 0.2)       # the mirror's steps
	_drum(b, Vector3(MIRROR.x, 0.2, MIRROR.z), 1.9, 0.2)
	_drum(b, cracked(), 1.6, STEP)
	_drum(b, dummy(), 1.6, STEP)
	for i in 9:
		plinth(b, trophy(i), inward(trophy(i)), Vector2(1.25, 1.0), TROPHY_H)
	plinth(b, book(), inward(book()), Vector2(0.7, 0.6), 1.05)
	RuinSandstone._carved_pier(b, Vector3(PIER.x, 0, PIER.z), 0.7, PIER.y)
	for p: Vector3 in HUNG:
		RuinSandstone._platform(b, p, atan2(p.x, p.z), dome_y(Vector2(p.x, p.z).length()))
	for f: Vector2 in [Vector2(28, 5.2), Vector2(205, 5.2), Vector2(290, 5.2)]:
		var y := dome_y(f.y)
		b.braziers.append([round_at(f.x, f.y) + Vector3.UP * y, y - 6.6, b._group])
	for d: Vector3 in [Vector3(262, 15.0, 1.1), Vector3(197, 14.9, 0.9), Vector3(8, 15.0, 1.2), Vector3(72, 14.9, 1.0)]:
		RuinSandstone._drift(b, round_at(d.x, d.y), d.z, 0.3)
	# one column came down long ago, by the wall that is kept free
	b._drum_line(round_at(32.0, 13.2), round_at(122.0, 1.0), 3, 0.12)


## How high the dome is `r` m from the middle.
static func dome_y(r: float) -> float:
	return DRUM.y + DOME * sin((1.0 - clampf(r / RING, 0.0, 1.0)) * PI * 0.5)


## Twelve columns with arches between them, the walk's ceiling behind, the drum and dome over the middle.
static func _arcade(b: RuinBuilder) -> void:
	const N := 12
	const HALF := 0.4
	var foot: Array[Vector3] = []
	for k in N:
		var p := round_at(k * 30.0 + 15.0, RING)
		foot.append(p)
		b._pillar("column", p, FEET, false, deg_to_rad(k * 30.0 + 15.0))
		if k % 2 == 0:
			b._torch(p.normalized() * (RING - 0.42), -p.normalized())
	for k in N:
		var p := foot[k]
		var q := foot[(k + 1) % N]
		var up := Vector3.UP * FEET
		RuinBuilder.arch_band(b._s("rib"), p + up, q + up, HALF * 2.0, 0.42, 0.52, 14)
		# the wall over the arch, both faces, then the drum on it
		var along := (q - p).normalized()
		var out := ((p + q) * 0.5).normalized()
		var span := p.distance_to(q)
		var mid := (p + q) * 0.5
		for side: float in [-1.0, 1.0]:
			var core := mid - out * side * 4.0 + up
			for i in 14:
				var e: Array[Vector3] = []
				for u: int in [i, i + 1]:
					var a := RuinBuilder.arch_pt(u / 14.0, span, 0.52)
					e.append(mid + along * a.x + out * side * HALF * 0.9 + Vector3.UP * (FEET + a.y + 0.1))
				var t0 := Vector3(e[0].x, DRUM.x, e[0].z)
				var t1 := Vector3(e[1].x, DRUM.x, e[1].z)
				RuinBuilder.quad_out(b._s("wall"), e[0], e[1], t1, t0, core)
		var i0 := p - out * HALF * 0.9
		var i1 := q - out * HALF * 0.9
		RuinBuilder.quad_out(b._s("wall"), i0 + Vector3.UP * DRUM.x, i1 + Vector3.UP * DRUM.x, i1 + Vector3.UP * DRUM.y, i0 + Vector3.UP * DRUM.y, mid + out * 4.0 + Vector3.UP * 7.0)
		for y: float in [DRUM.x, DRUM.y]:              # a course of stones standing out under it and under the dome
			for j in 5:
				var at := p.lerp(q, (j + 0.5) / 5.0) - out * (HALF * 0.9 + 0.08) + Vector3.UP * (y + b._wear.randf_range(-0.02, 0.02))
				RuinBlocks.block(b._s("block"), Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), at), Vector3(span / 5.0 - 0.02, 0.3, 0.36))
		# the dome, open at the top
		for t in 8:
			var r0 := lerpf(RING, EYE, t / 8.0)
			var r1 := lerpf(RING, EYE, (t + 1) / 8.0)
			RuinBuilder.quad(b._s("ceil"), p / RING * r0 + Vector3.UP * dome_y(r0), q / RING * r0 + Vector3.UP * dome_y(r0),
					q / RING * r1 + Vector3.UP * dome_y(r1), p / RING * r1 + Vector3.UP * dome_y(r1))
		var lip := Vector3.UP * dome_y(EYE)            # (the hole's own thickness)
		RuinBuilder.quad(b._s("ceil"), p / RING * EYE + lip, q / RING * EYE + lip, q / RING * EYE + lip + Vector3.UP * 1.2, p / RING * EYE + lip + Vector3.UP * 1.2)
	for k in SIDES:                                    # the walk's ceiling, a shallow vault
		var a := (k + 0.5) * 360.0 / SIDES
		var c := a + 360.0 / SIDES
		for t in 4:
			var ring := func(deg: float, i: int) -> Vector3:
				var inner := RING * cos(PI / N) / maxf(cos(deg_to_rad(wrapf(deg, -15.0, 15.0))), 0.9)
				return round_at(deg, lerpf(R, inner, i / 4.0)) + Vector3.UP * (SPRING + 0.7 * sin(PI * i / 4.0))
			RuinBuilder.quad(b._s("ceil"), ring.call(a, t), ring.call(c, t), ring.call(c, t + 1), ring.call(a, t + 1))


## Rings of worn stones let into the floor: [radius, how deep a stone is].
static func _paving(b: RuinBuilder, c: Vector3, rings: Array) -> void:
	for ring: Vector2 in rings:
		var many := roundi(TAU * ring.x / 1.05)
		for k in many:
			if b._wear.randf() < 0.1:
				continue
			var a := TAU * k / many
			var o := Vector3(cos(a), 0, sin(a))
			var turn := Basis(o.cross(Vector3.UP), Vector3.UP, -o) * Basis(Vector3.UP, b._wear.randf_range(-0.05, 0.05))
			RuinBlocks.block(b._s("block"), Transform3D(turn, c + o * ring.x + Vector3.DOWN * b._wear.randf_range(0.05, 0.09)),
					Vector3(TAU * ring.x / many - 0.05, 0.2, ring.y))


## A low round step, with stones laid round its edge.
static func _drum(b: RuinBuilder, c: Vector3, r: float, h: float) -> void:
	var poly := PackedVector2Array()
	for k in 24:
		poly.append(Vector2(c.x, c.z) + Vector2.from_angle(TAU * k / 24.0) * r)
	RuinSandstone._block(b, poly, c.y - 0.2, c.y + h)
	_paving(b, c + Vector3.UP * h, [Vector2(r - 0.42, 0.9), Vector2(r - 1.5, 0.8)])


## A stand of laid stone to set something on: `size` its cap, its top at `h`.
static func plinth(b: RuinBuilder, p: Vector3, yaw: float, size: Vector2, h: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	for part in [[Vector3(size.x + 0.22, 0.2, size.y + 0.22), 0.1], [Vector3(size.x - 0.14, h - 0.38, size.y - 0.14), 0.2 + (h - 0.38) * 0.5],
			[Vector3(size.x, 0.18, size.y), h - 0.09]]:
		b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(turn, p + Vector3.UP * float(part[1])), part[0]))
	b._claim(p, maxf(size.x, size.y) * 0.6)


# ---------------------------------------------------------------- the course

static func _course(b: RuinBuilder, s: Dictionary) -> void:
	var w := b._wear
	var deep := -RuinSandstone.ABYSS
	var poly: PackedVector2Array = s.poly
	for r: float in [OUT, IN]:
		var ring := s.duplicate()
		ring.poly = PackedVector2Array()
		for k in WALLS:
			ring.poly.append(_corner(k if r == OUT else WALLS - 1 - k) * r)
		b._walls(ring, [[deep, 0.0], [0.0, 0.0], [RuinBuilder.DOOR_H, 0.0], [HIGH, 0.0]])
	_vault(b, 4.0)
	for k in WALLS:
		for outer: bool in [true, false]:
			var dir := Vector3(_corner(k).x, 0, _corner(k).y)
			var out := dir * (-1.0 if outer else 1.0)
			var p := dir * (OUT if outer else IN) + out * 0.5 + Vector3.UP * deep
			if b._near_door(s, Vector2(p.x, p.z), RuinGraph.DOOR_W * 0.5 + 0.9):
				continue
			var here := where(p).x
			if SLAM.any(func(r: Array): return (r[1] > 0.0) == outer and absf(here - float(r[0])) < 1.8):
				continue                               # (a stone slams out there)
			b._pillar("column", p, HIGH - deep, false, atan2(-out.z, out.x))
			if (k % 2 == 0) == outer:                  # one side, then the other
				b._torch(Vector3(p.x, 1.2, p.z) + out * 0.42, out)
	s["floors"] = []                                   # (where its fog lies)
	for e: Array in FLOORS:
		_isle(b, s, _patch(e[0], e[1], -8.0, 8.0, w.randf() * TAU), 0.0, deep)
	for i: Array in ISLES:
		_isle(b, s, _patch(i[0], i[1], i[2] - i[3], i[2] + i[3], w.randf() * TAU), i[4], deep)
	# the low stone you slide under: a fallen lintel, too tall to climb
	for k in 3:
		var at0 := lerpf(LINTEL[0], LINTEL[1], (k + 0.5) / 3.0)
		b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(_square(at0), at(at0, 0.0, LOW + 1.5 + 1.9)), Vector3((LINTEL[1] - LINTEL[0]) / 3.0 - 0.03, 3.8, 5.0)))
	for sd: float in [-1.0, 1.0]:
		b._pillar("pier", at(40.5, sd * 2.6, deep), HIGH - deep, false, turn(40.5))
	# the narrow walks
	for walk: Array in [[BEAM, 5, 1.4], [RAMWAY, 3, 2.4]]:
		var n: int = walk[1]
		var long: float = (walk[0][1] - walk[0][0]) / n
		for k in n:
			var m: float = walk[0][0] + (k + 0.5) * long
			b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(_square(m), at(m, 0.0, LOW - 0.25)), Vector3(long + 0.02, 0.5, walk[2])))
			if k < n - 1:
				b._pillar("column", at(walk[0][0] + (k + 1) * long, 0.0, deep), LOW - 0.5 - deep, false, turn(m))
	# a frame in the wall round each stone that slams out
	for r: Array in SLAM:
		var off: float = (OUT if r[1] > 0.0 else IN) * cos(deg_to_rad(2.5)) - MID
		for part: Array in [[Vector3(0, LOW + 2.2, 0), Vector3(2.5, 0.4, 0.7)], [Vector3(0, LOW - 0.25, 0), Vector3(2.5, 0.4, 0.7)],
				[Vector3(-1.05, LOW + 0.98, 0), Vector3(0.4, 2.06, 0.6)], [Vector3(1.05, LOW + 0.98, 0), Vector3(0.4, 2.06, 0.6)]]:
			var turn_ := _square(r[0])
			RuinBlocks.block(b._s("block"), Transform3D(turn_, at(r[0], off) + turn_ * (part[0] as Vector3)), part[1])
	var fin := _patch(FIN[0], FIN[1], FIN[2], FIN[3], 0.0, 0.0)
	RuinSandstone._block(b, fin, deep, FIN[4])
	RuinSandstone._dress(b, fin, 0.8, FIN[4])          # (its foot course, which stands out, stays under your feet)
	b._bodies.append(RuinBlocks.ramp(b._s("block"), at(SLAB.s, 0.0, SLAB.y), way(SLAB.s + 3.5), SLAB.long, SLAB.wide, SLAB.pitch, 0.7))
	for line: float in [START_LINE, FINISH_LINE]:
		for sd: float in [-1.0, 1.0]:
			b._pillar("column", at(line, sd * 4.6), 4.4, false, turn(line))
	for f: Vector2 in [Vector2(3, 5), Vector2(23, 4), Vector2(48, 3), Vector2(74, 3), Vector2(89, 2), Vector2(111, 3), Vector2(122, 5), Vector2(137, 3), Vector2(149, 3), Vector2(161, 3), Vector2(177, 3)]:
		b.braziers.append([at(f.x, 0.0, HIGH + 4.0), f.y, b._group, true])      # (over your head at the top of a jump)


## Turned with x along the course.
static func _square(s: float) -> Basis:
	return Basis(way(s), Vector3.UP, way(s).cross(Vector3.UP))


static func _isle(b: RuinBuilder, s: Dictionary, shape: PackedVector2Array, y: float, deep: float) -> void:
	RuinSandstone._ledge(b, s.poly, shape, y - RuinSandstone.RISE, y, deep)
	if y < 0.01:
		s.floors.append(shape)


## A piece of the ring with rounded, uneven sides, in the builder's winding.
static func _patch(s0: float, s1: float, o0: float, o1: float, lean: float, rough: float = 0.16) -> PackedVector2Array:
	const N := 32
	var out := PackedVector2Array()
	for k in N:
		var t := TAU * (k + 0.5) / N
		var c := cos(t)
		var n := sin(t)
		var u := signf(c) * pow(absf(c), 0.4)
		var v := signf(n) * pow(absf(n), 0.4)
		var r := 1.0 - rough * 0.5 * (1.0 + sin(t * 3.0 + lean)) * 0.35
		var p := at((s0 + s1) * 0.5 - v * (s1 - s0) * 0.5 * r, (o0 + o1) * 0.5 + u * (o1 - o0) * 0.5 * r)
		out.append(Vector2(p.x, p.z))
	return out


## A round vault from wall to wall, all the way round.
static func _vault(b: RuinBuilder, rise: float) -> void:
	const N := 10
	var st := b._s("ceil")
	var on := func(k: int, t: int) -> Vector3:
		var r := lerpf(IN, OUT, float(t) / N)
		return Vector3(_corner(k).x * r, HIGH + rise * sin(PI * t / N), _corner(k).y * r)
	for k in WALLS:
		var over := Vector3.UP * 60.0 + (on.call(k, 5) as Vector3)
		for t in N:
			RuinBuilder.quad_out(st, on.call(k, t), on.call(k + 1, t), on.call(k + 1, t + 1), on.call(k, t + 1), over)
