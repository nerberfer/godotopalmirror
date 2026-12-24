class_name RuinHub
extends RefCounted
## The stone of the hub (Drayton, Dec 24 2026): a round hall, and the movement course in a gallery of its own that bends round
## the back of it, out by the hall's right-hand door and back in by the left. Always the same: nothing here is rolled.
## Hub (scripts/World/hub.gd) puts the things you use in it.
##
## The course's own measure: `s` metres along its middle from the first doorway (0) to the last (END), `off` metres outward.

const R := 23.0                  # the hall
const SIDES := 24
const IN := 29.0                 # the gallery's inner and outer wall
const OUT := 41.0
const MID := 35.0
const END := PI * MID
const SPRING := 8.5
const START_LINE := 6.0          # the clock starts and stops as you cross these (s)
const FINISH_LINE := 101.5
## What you land on: from s, to s, middle's off, half its width, its top. The first and last run from wall to wall.
const ISLES := [
	[12.4, 17.0, 1.0, 2.5, 0.6],      # two running jumps
	[21.2, 25.6, -1.2, 2.5, 1.2],
	[29.4, 41.6, 0.0, 4.6, 1.2],      # slide under the arch, and jump out of the slide
	[46.8, 52.6, 0.0, 2.8, 1.2],
	[52.0, 57.4, 0.0, 2.8, 3.8],      # pull up
	[65.8, 70.4, 0.0, 2.6, 3.8],      # kick off the wall beside the gap, or dash
	[79.0, 82.8, 0.0, 2.6, 4.4],      # dash
	[87.0, 89.6, 0.0, 2.2, 0.55],     # (the foot of the fallen slab you slide down)
]
const ARCH_AT := 34.4
const FIN := [58.4, 64.8, 3.3, 4.4, 9.0]      # the wall you kick off: from s, to s, from off, to off, top
const SLAB := {"s": 82.4, "y": 4.42, "long": 7.7, "wide": 4.4, "pitch": 25.0}      # slide down it and jump
## Hall: a way up and round over the fight: [x, z, top]. The first is a pier, the rest hang.
const PIER := Vector3(-9.6, 2.4, 11.2)
const HUNG := [Vector3(-12.9, 3.2, 4.6), Vector3(-12.6, 4.2, -2.8), Vector3(-8.2, 5.0, -9.0)]

## Where the hall's things stand, all facing its middle (Hub sets them there).
const MIRROR := Vector3(0, 0.4, -19.0)
const TROPHY_H := 0.95
const STAND_H := 0.85


## A place in the hall, `deg` round from the right-hand door by way of the mirror.
static func round_at(deg: float, r: float) -> Vector3:
	return Vector3(cos(deg_to_rad(deg)) * r, 0, -sin(deg_to_rad(deg)) * r)


static func stand(i: int) -> Vector3:                    # the three weapon stands
	return round_at(211.5 - i * 8.5, 19.0)


static func trophy(i: int) -> Vector3:                   # the nine bosses, in the order you meet them
	return round_at(161.5 - i * 6.4, 20.4)


static func cracked() -> Vector3:                        # the sandbox mirror
	return round_at(28.0, 20.4)


static func book() -> Vector3:
	return round_at(-61.0, 18.8)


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
			"height": SPRING, "poly": PackedVector2Array()}
	for k in 22:                                       # (a wall's middle, not its corner, at each doorway)
		course.poly.append(Vector2.from_angle(deg_to_rad(165.0 + k * 10.0)) * OUT)
	for k in 22:
		course.poly.append(Vector2.from_angle(deg_to_rad(375.0 - k * 10.0)) * IN)
	g.spaces = [hall, course]
	g.cluster = [0, 0]
	for sd: float in [1.0, -1.0]:
		var li := g.links.size()
		var a := Vector3(sd * R * cos(PI / SIDES), 0, 0)
		var b := Vector3(sd * IN * cos(deg_to_rad(5.0)), 0, 0)
		var da := {"link": li, "pos": a, "normal": Vector3(sd, 0, 0), "width": RuinGraph.DOOR_W}
		var db := {"link": li, "pos": b, "normal": Vector3(-sd, 0, 0), "width": RuinGraph.DOOR_W}
		hall.doors.append(da)
		course.doors.append(db)
		var path := PackedVector3Array()
		for k in 7:
			path.append(a.lerp(b, k / 6.0))
		g.links.append({"a": 0, "b": 1, "da": da, "db": db, "path": path, "flights": []})
	return g


## A place on the course.
static func at(s: float, off: float = 0.0, y: float = 0.0) -> Vector3:
	var a := s / MID
	return Vector3(cos(a) * (MID + off), y, -sin(a) * (MID + off))


## The way on there.
static func way(s: float) -> Vector3:
	var a := s / MID
	return Vector3(-sin(a), 0, -cos(a))


## Where on the course a point is (s, off). Off it, in the hall, off is far below zero.
static func where(p: Vector3) -> Vector2:
	var a := atan2(-p.z, p.x)
	if a < -PI * 0.5:                                  # (past the last doorway, not before the first)
		a += TAU
	return Vector2(a * MID, Vector2(p.x, p.z).length() - MID)


static func build(b: RuinBuilder, s: Dictionary) -> void:
	if s.kind == "hub_hall":
		_hall(b, s)
	else:
		_course(b, s)


static func _hall(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	b._floor_poly(s.poly, c.y)
	RuinSandstone._shell(b, s, 0.0, SPRING, 8.0, 0.0, 6.0, [Vector3(8, 0, -8), Vector3(-8, 0, -8), Vector3(8, 0, 8), Vector3(-8, 0, 8)])
	for k in SIDES:
		RuinSandstone._wall_column(b, s, k, 0.0, SPRING, true)
	_paving(b, c, [Vector2(1.4, 0.8), Vector2(3.4, 0.8), Vector2(5.6, 0.8), Vector2(8.2, 1.1)])
	_drum(b, c + Vector3(0, 0, -19.0), 3.7, 0.2)       # the mirror's steps
	_drum(b, c + Vector3(0, 0.2, -19.0), 2.7, 0.2)
	_drum(b, cracked(), 1.7, 0.15)
	for i in 3:
		plinth(b, stand(i), inward(stand(i)), Vector2(1.1, 0.9), STAND_H)
	for i in 9:
		plinth(b, trophy(i), inward(trophy(i)), Vector2(1.25, 1.0), TROPHY_H)
	plinth(b, book(), inward(book()), Vector2(0.7, 0.6), 1.05)
	RuinSandstone._carved_pier(b, Vector3(PIER.x, 0, PIER.z), 0.7, PIER.y)
	for p: Vector3 in HUNG:
		RuinSandstone._platform(b, p, atan2(p.x, p.z), RuinSandstone._vault_y(s, Vector3(p.x, 0, p.z), 0.0, SPRING, 8.0))
	RuinSandstone._fallen_arch(b, Vector3(12.6, 0, 7.2), Vector3(0.55, 0, 0.83).normalized(), 1.0, false)
	for p: Vector2 in [Vector2(2.6, 21.0), Vector2(-17.6, 12.8), Vector2(21.0, 3.9)]:
		RuinSandstone._drift(b, Vector3(p.x, 0, p.y), 1.3, 0.3)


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
	var c: Vector3 = s.center
	var w := b._wear
	var deep := -RuinSandstone.ABYSS
	var poly: PackedVector2Array = s.poly
	b._walls(s, [[deep, 0.0], [0.0, 0.0], [RuinBuilder.DOOR_H, 0.0], [SPRING, 0.0]])
	_vault(b, 4.0)
	for k in 22:
		for outer: bool in [true, false]:
			var a := deg_to_rad(165.0 + k * 10.0)
			var out := Vector3(cos(a), 0, sin(a)) * (-1.0 if outer else 1.0)
			var p := Vector3(cos(a), 0, sin(a)) * (OUT if outer else IN) + out * 0.5 + Vector3.UP * deep
			if b._near_door(s, Vector2(p.x, p.z), RuinGraph.DOOR_W * 0.5 + 0.9):
				continue
			b._pillar("column", p, SPRING - deep, false, atan2(-out.z, out.x))
			if (k % 2 == 0) == outer:                  # one side, then the other
				b._torch(Vector3(p.x, 1.2, p.z) + out * 0.42, out)
	s["floors"] = []                                   # (where its fog lies)
	for e: Array in [[-10.0, 8.2], [96.2, END + 10.0]]:
		_isle(b, s, _patch(e[0], e[1], -8.0, 8.0, w.randf() * TAU), 0.0, deep)
	for i: Array in ISLES:
		_isle(b, s, _patch(i[0], i[1], i[2] - i[3], i[2] + i[3], w.randf() * TAU), i[4], deep)
	RuinSandstone._fallen_arch(b, at(ARCH_AT, 0.0, 1.2), at(ARCH_AT).normalized(), 1.0, false)
	var fin := _patch(FIN[0], FIN[1], FIN[2], FIN[3], 0.0, 0.0)
	RuinSandstone._block(b, fin, deep, FIN[4])
	RuinSandstone._dress(b, fin, 2.0, FIN[4])
	b._bodies.append(RuinBlocks.ramp(b._s("block"), at(SLAB.s, 0.0, SLAB.y), way(SLAB.s + 3.5), SLAB.long, SLAB.wide, SLAB.pitch, 0.7))
	for line: Array in [[START_LINE, 4.6], [FINISH_LINE, 4.6]]:
		for sd: float in [-1.0, 1.0]:
			b._pillar("column", at(line[0], sd * line[1]), 4.4, false, line[0] / MID)
	for f: Vector2 in [Vector2(3, 5), Vector2(24, 4), Vector2(44, 3), Vector2(61, 2), Vector2(75, 2), Vector2(92, 4), Vector2(107, 5)]:
		b.braziers.append([at(f.x, 0.0, SPRING + 4.0), f.y, b._group, true])      # (over your head at the top of a jump)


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


## A round vault from wall to wall all the way along, and the wall over it at both ends.
static func _vault(b: RuinBuilder, rise: float) -> void:
	const N := 10
	var st := b._s("ceil")
	var on := func(k: int, t: int) -> Vector3:
		var a := deg_to_rad(165.0 + k * 10.0)
		var r := lerpf(IN, OUT, float(t) / N)
		return Vector3(cos(a) * r, SPRING + rise * sin(PI * t / N), sin(a) * r)
	for k in 21:
		var over := Vector3.UP * 60.0 + (on.call(k, 5) as Vector3)
		for t in N:
			RuinBuilder.quad_out(st, on.call(k, t), on.call(k + 1, t), on.call(k + 1, t + 1), on.call(k, t + 1), over)
	for k: int in [0, 21]:
		var inside: Vector3 = on.call(1 if k == 0 else 20, 5)
		for t in range(1, N - 1):
			RuinBuilder.tri_toward(b._s("wall"), on.call(k, 0), on.call(k, t), on.call(k, t + 1), inside)
		RuinBuilder.tri_toward(b._s("wall"), on.call(k, 0), on.call(k, N - 1), on.call(k, N), inside)
