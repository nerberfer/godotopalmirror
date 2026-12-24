extends RefCounted
class_name RuinGrotto
## The Grotto's own rooms, each built round one way of moving through the fight (Drayton, Dec 24 2026, from sketches;
## notes/world-movement.md, "Grotto's own rooms"). Plain stone so far, and only in the test rooms (F1 > World), not on floors.
##   swing       two stones on vines swing over a bridge across an abyss; walk round either end, or dash over
##   root_slide  in by a high doorway, slide down a great root and leap into the fight; low roots to slide under
##   stones      fights on two big stones in shallow water, small ones to hop between them
## Static: every function works on the RuinBuilder that is building the floor.

const SIZE := {"swing": Vector2(38, 30), "root_slide": Vector2(39, 28), "stones": Vector2(43, 31)}
const SPRING := 8.6              # over a high doorway's arch
const RISE := 4.0

const RIFT := Vector2(4.6, 10.4)  # half the abyss's width, and half its length across the room
const BRIDGE := 1.8              # half the bridge's width
const SWINGS := [-2.5, 2.5]      # where the stones swing, along the bridge
const SWING_REACH := 6.0
const SWING_PERIOD := 3.6
const VINE := 9.6

const HIGH := 4.0                # root_slide: the high doorway
const PITCH := 25.0
const LANDING := 3.2
const ROOT := 0.5                # a low root's radius; it leaves RuinSandstone.LOW under it
## Low roots: the ends and the middle of each, along the room and across it.
const LOW_ROOTS := [[Vector2(9, -10), Vector2(10.6, -6), Vector2(10.4, -1.8)], [Vector2(8.8, 3.2), Vector2(6.6, 8), Vector2(3, 11)],
		[Vector2(-2.5, -11.4), Vector2(-5.2, -9), Vector2(-6.4, -5)]]

const WATER := 0.6               # stones: the water's surface below the stones' tops, and its bed
const BED := 1.4
const BIG := [Vector3(-7, 1, 6.5), Vector3(9, -1, 6.3)]      # along, across, radius
## (6.4 m from one small stone to the next: a full running jump goes 6 m, so it lands on the stone and not past it)
const SMALL := [Vector3(-0.3, -8.3, 1.6), Vector3(5.2, -11.5, 1.6), Vector3(1, 9.3, 1.6), Vector3(7.2, 10.8, 1.6), Vector3(13.4, 9.2, 1.6)]
const SHORE := 3.4


static func build(b: RuinBuilder, s: Dictionary) -> void:
	match String(s.kind):
		"swing": _swing(b, s)
		"root_slide": _root_slide(b, s)
		"stones": _stones(b, s)


## Is a doorway whose way out is `out` the root slide's high one? (Those at the room's back end.)
static func is_high(s: Dictionary, out: Vector2) -> bool:
	return out.dot(Vector2.from_angle(float(s.angle))) < -0.7


static func at(s: Dictionary, u: float, v: float, y: float = 0.0) -> Vector3:
	return Vector3(s.center) + RuinSandstone._dir(s, 0.0) * u + RuinSandstone._dir(s, 0.25) * v + Vector3.UP * y


static func _flat(s: Dictionary, u: float, v: float) -> Vector2:
	return RuinSandstone._xz(at(s, u, v))


static func _swing(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var deep := c.y - RuinSandstone.ABYSS
	RuinSandstone._shell(b, s, 0.0, SPRING, RISE, 0.0, 6.5, [at(s, -10.5, 0) - c, at(s, 10.5, 0) - c])
	var rift := PackedVector2Array()               # a long uneven crack, square at the bridge's two ends
	var lean := b._wear.randf() * TAU
	for k in 40:
		var a := TAU * (k + 0.5) / 40.0
		var v := RIFT.y * sin(a)
		var u := RIFT.x * signf(cos(a)) * pow(absf(cos(a)), 0.45)
		if absf(v) > BRIDGE + 0.6:
			u += 0.35 * sin(v * 1.3 + lean)
		rift.append(_flat(s, u, v))
	if Geometry2D.is_polygon_clockwise(rift):
		rift.reverse()
	s["floors"] = []
	for e: float in [-1.0, 1.0]:                   # the floor, a half at a time (each cut by the abyss)
		var half := PackedVector2Array([_flat(s, 0, -30), _flat(s, e * 30, -30), _flat(s, e * 30, 30), _flat(s, 0, 30)])
		for part in Geometry2D.intersect_polygons(half, s.poly):
			for bit in Geometry2D.clip_polygons(part, rift):
				b._floor_poly(_ccw(bit), c.y)
				s.floors.append(_ccw(bit))
	for k in rift.size():
		var p := rift[k]
		var q := rift[(k + 1) % rift.size()]
		var mid := (p + q) * 0.5
		var behind := mid + (mid - RuinSandstone._xz(c)).normalized() * 3.0
		RuinBuilder.quad_out(b._s("wall"), RuinSandstone._v(p, deep), RuinSandstone._v(q, deep), RuinSandstone._v(q, c.y), RuinSandstone._v(p, c.y), RuinSandstone._v(behind, c.y - 4.0))
	var inside := rift.duplicate()
	inside.reverse()                               # (its laid stones stand out into the abyss)
	RuinSandstone._dress(b, inside, c.y - RuinSandstone.RISE, c.y)
	# the bridge, on a pier each side of the stones' ways
	var along := RuinSandstone._dir(s, 0.0)
	var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	for k in 4:
		var u := (k - 1.5) * 2.65
		b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(turn, at(s, u, 0, -0.29)), Vector3(2.64, 0.6, BRIDGE * 2.0)))
	b._pillar("pier", at(s, 0, 0, -RuinSandstone.ABYSS), RuinSandstone.ABYSS - 0.58, false, -float(s.angle))
	for k in 5:
		b._claim(at(s, (k - 2) * 2.0, 0), 2.4)
	b.nospawn.append([_flat(s, 0, 0), 7.5])
	for v: float in [-7.0, 7.0]:
		b.nospawn.append([_flat(s, 0, v), 6.0])
	for k in SWINGS.size():
		var sw = load("res://scripts/World/swing_stone.gd").new()    # (naming its class would load Sfx, and checks build floors without it)
		sw.length = VINE
		sw.reach = SWING_REACH
		sw.period = SWING_PERIOD
		sw.stone = 1.0
		sw.fells = true
		sw.throw = 6.5
		sw.hang(b, at(s, SWINGS[k], 0, VINE + 1.15), -float(s.angle) - PI * 0.5, SWING_PERIOD * 0.25 * k, true)
		b.props.add_child(sw)
	_columns(b, s)


static func _root_slide(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	# (a high doorway needs its own band of wall under it: _shell's `up` is for rooms with every doorway up there)
	RuinSandstone._shell(b, s, 0.0, SPRING, RISE, 0.0, 6.5, [at(s, 2, 0) - c])
	b._floor_poly(s.poly, c.y)
	s["floors"] = [s.poly]
	s["slides"] = []
	for d in s.doors:
		if d.pos.y < c.y + 1.0:
			continue
		var n: Vector3 = d.normal
		RuinSandstone._ledge(b, s.poly, RuinSandstone._landing(d, LANDING), c.y, d.pos.y, c.y)
		var top: Vector3 = d.pos - n * (LANDING + SILL)
		var run := HIGH / tan(deg_to_rad(PITCH))
		# its broad back, then a rounded flank either side
		_slope(b, "wood", d.pos - n * LANDING, -n, HIGH, 3.4, PITCH, 1.1)
		var side := n.cross(Vector3.UP)
		for e: float in [-1.0, 1.0]:
			var flank := PackedVector3Array()
			for k in 9:
				var f := k / 8.0
				flank.append(top - n * run * f * 1.06 + side * e * (1.75 + 0.3 * sin(f * 5.0 + e)) + Vector3.UP * (-HIGH * f * 1.06 - 0.34))
			_tube(b, flank, 0.52, 0.42)
		for k in 6:
			b._claim(top - n * run * k / 5.0, 2.2)
		b.nospawn.append([RuinSandstone._xz(top), 5.0])
		b.nospawn.append([RuinSandstone._xz(top - n * run), 4.0])
		s.slides.append([top, top - n * run + Vector3.DOWN * HIGH])
	for r: Array in LOW_ROOTS:
		var way := PackedVector3Array()
		for k in 15:
			var f := k / 14.0
			var p: Vector2 = (r[0] as Vector2).lerp(r[1], f).lerp((r[1] as Vector2).lerp(r[2], f), f)
			var lift := RuinSandstone.LOW + ROOT + 0.05
			way.append(at(s, p.x, p.y, lerpf(-0.3, lift, smoothstep(0.0, 0.2, minf(f, 1.0 - f)))))
		_tube(b, way, ROOT, ROOT)
		b._claim(way[0], 0.8)
		b._claim(way[14], 0.8)
		b.nospawn.append([RuinSandstone._xz(way[7]), 2.4])
	_columns(b, s)


static func _stones(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	RuinSandstone._shell(b, s, 0.0, SPRING, RISE, -BED, 6.5, [at(s, -7, 1) - c, at(s, 9, -1) - c])
	b._floor_poly(s.poly, c.y - BED)
	s["floors"] = []
	for d in s.doors:
		var shape := RuinSandstone._landing(d, SHORE)
		s.floors.append(shape)
		RuinSandstone._ledge(b, s.poly, shape, c.y - BED, c.y, c.y - BED)
		var t: Vector3 = d.normal.cross(Vector3.UP)
		_bank(b, d.pos + t * 2.2 - d.normal * (SHORE - 0.15), -d.normal)
		b.nospawn.append([RuinSandstone._xz(d.pos - d.normal * 2.0), 5.0])
	for k in BIG.size():
		var o: Vector3 = BIG[k]
		var shape := _round(s, o, 30, 0.02, b._wear.randf() * TAU)
		s.floors.append(shape)
		_stone(b, shape, c.y)
		var side := 1.0 if k == 0 else -1.0        # each has a bank down into the water, on its open side
		var out := RuinSandstone._dir(s, 0.25) * side
		_bank(b, at(s, o.x, o.y) + out * o.z, out)
	s["steps"] = []
	for o: Vector3 in SMALL:
		_stone(b, _round(s, o, 12, 0.05, b._wear.randf() * TAU), c.y)
		b.nospawn.append([_flat(s, o.x, o.y), 2.5])
		b._claim(at(s, o.x, o.y, 0), o.z)
		s.steps.append(at(s, o.x, o.y))
	b.chest_spots[b._group] = s.steps[-1]
	var pool := WaterPool.new()
	b.props.add_child(pool)
	pool.setup(s.poly, c.y - WATER)
	_columns(b, s, -BED)


static func _stone(b: RuinBuilder, shape: PackedVector2Array, y: float) -> void:
	RuinSandstone._block(b, shape, y - BED, y)
	RuinSandstone._dress(b, shape, y - BED, y)


const SILL := 0.45               # a slope's level top, over the laid stones that stand out from the edge under it

## A way down `fall` m from an edge at `edge`, along `out`: a level sill, then a slope.
static func _slope(b: RuinBuilder, kind: String, edge: Vector3, out: Vector3, fall: float, wide: float, pitch: float, thick: float) -> void:
	var up := Vector3.UP * 0.03
	b._bodies.append(RuinBlocks.block(b._s(kind), Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), edge + out * (SILL - 0.4) + up + Vector3.DOWN * 0.3), Vector3(0.9, 0.6, wide)))
	b._bodies.append(RuinBlocks.ramp(b._s(kind), edge + out * SILL + up, out, fall / sin(deg_to_rad(pitch)) + 0.4, wide, pitch, thick))


## From the edge of a stone down to the water's bed.
static func _bank(b: RuinBuilder, edge: Vector3, out: Vector3) -> void:
	_slope(b, "block", edge, out, BED, 3.0, 24.0, 0.6)


static func _round(s: Dictionary, o: Vector3, n: int, rough: float, lean: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n:
		var a := TAU * k / n
		var r := o.z * (1.0 + rough * sin(a * 3.0 + lean))
		out.append(_flat(s, o.x + cos(a) * r, o.y + sin(a) * r))
	return _ccw(out)


static func _ccw(p: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	return p


static func _columns(b: RuinBuilder, s: Dictionary, base: float = 0.0) -> void:
	for k in (s.poly as PackedVector2Array).size():
		RuinSandstone._wall_column(b, s, k, base, SPRING, true)


## A root lying through `way`, `r0` thick at its start and `r1` at its end. Solid all round.
static func _tube(b: RuinBuilder, way: PackedVector3Array, r0: float, r1: float) -> void:
	const N := 9
	var st := b._s("wood")
	var rings: Array = []
	for k in way.size():
		var dir := (way[mini(k + 1, way.size() - 1)] - way[maxi(k - 1, 0)]).normalized()
		var x := dir.cross(Vector3.UP).normalized()
		var y := x.cross(dir)
		var ring := PackedVector3Array()
		for i in N:
			var a := TAU * i / N
			ring.append((x * cos(a) + y * sin(a)) * lerpf(r0, r1, k / float(way.size() - 1)))
		rings.append(ring)
	for k in way.size() - 1:
		for i in N:
			var j := (i + 1) % N
			var q := [[k, i], [k, j], [k + 1, j], [k + 1, i]]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var p: Array = t.map(func(m): return way[q[m][0]] + rings[q[m][0]][q[m][1]])
				var n: Vector3 = rings[q[t[0]][0]][q[t[0]][1]]
				if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0:      # (Godot's front faces wind clockwise)
					t = [t[0], t[2], t[1]]
				for m: int in t:
					var o: Vector3 = rings[q[m][0]][q[m][1]]
					st.set_normal(o.normalized())
					st.set_color(Color.WHITE * lerpf(0.55, 1.0, o.normalized().y * 0.5 + 0.5))
					st.add_vertex(way[q[m][0]] + o)
