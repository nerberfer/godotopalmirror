class_name RuinArena
extends RefCounted
## The stone of the practice arena (Practice): a twelve-sided fighting pit, bare in the middle, with a gallery of arches running
## round above its walls and a dome over that (Drayton, Dec 24 2026: "let's work on the visuals of the arena"). Built by
## RuinBuilder with Sandstone's pieces, always the same. What you use stands against its far walls; ArenaDecor dresses it.

const R := 16.0                  # to its corners
const SIDES := 12
const FACE := R * 0.96593        # to the middle of a wall (cos 15 deg)
const LOW := 4.6                 # the pit's wall, and the gallery's floor
const FEET := 6.5                # where the gallery's arches spring
const HIGH := 9.2                # its ceiling, and the foot of the dome
const BACK := 19.4               # the gallery's own wall (corners)
const DOME := 4.6
const EYE := 2.2                 # the round hole at the top of it
const WALL := 13.3               # how far out what you use stands
## You arrive looking at that wall, the way back in its middle; a fight starts from the other side.
const ARRIVE := Vector3(0, 1.15, -1.5)
const START := Vector3(0, 1.15, 9.0)
const FOES := Vector3(0, 0.05, -4.0)
const MIRROR := Vector3(0, 0.3, -WALL)


static func lessons() -> Vector3:
	return RuinHub.round_at(120.0, WALL)


static func enemies() -> Vector3:
	return RuinHub.round_at(60.0, WALL)


static func graph() -> RuinGraph:
	var g := RuinGraph.new()
	g.rng.seed = 31
	g.biome = "sandstone"
	var room := {"kind": "practice", "purpose": "fight", "center": Vector3.ZERO, "angle": 0.0, "doors": [], "r": R, "radius": R,
			"height": HIGH, "poly": _outline(R)}
	g.spaces = [room]
	g.cluster = [0]
	return g


static func _outline(r: float) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for k in SIDES:
		poly.append(Vector2.from_angle((k + 0.5) * TAU / SIDES) * r)
	return poly


static func build(b: RuinBuilder, s: Dictionary) -> void:
	s.wall_tex = "Bricks076A"
	b._use(s)
	b._floor_poly(s.poly, 0.0)
	b._walls(s, [[0.0, 0.0], [RuinBuilder.DOOR_H, 0.0], [LOW, 0.0]])
	for k in SIDES:
		RuinSandstone._wall_column(b, s, k, 0.0, LOW, k % 2 == 0)
	RuinHub._paving(b, Vector3.ZERO, [Vector2(13.0, 0.9)])
	for at: Vector3 in [lessons(), enemies()]:
		RuinHub._drum(b, at, 1.9, 0.15)
	RuinHub._drum(b, Vector3(MIRROR.x, 0, MIRROR.z), 2.1, 0.15)
	RuinHub._drum(b, Vector3(MIRROR.x, 0.15, MIRROR.z), 1.5, 0.15)
	_gallery(b, s)
	for deg: float in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		var at := RuinHub.round_at(deg, 8.6)
		b.braziers.append([at + Vector3.UP * dome_y(8.6), dome_y(8.6) - 5.9, b._group])
	for d: Vector3 in [Vector3(14, 14.9, 1.2), Vector3(196, 14.8, 1.0), Vector3(284, 14.9, 1.3), Vector3(164, 14.9, 0.9), Vector3(316, 14.8, 0.9)]:
		RuinSandstone._drift(b, RuinHub.round_at(d.x, d.y), d.z, 0.3)


## The walk above, two arches to a side, its own wall behind them, then the dome.
static func _gallery(b: RuinBuilder, s: Dictionary) -> void:
	var rim := _outline(R)
	var far := _outline(BACK)
	var up := func(v: Vector2, y: float) -> Vector3: return Vector3(v.x, y, v.y)
	var back := s.duplicate()
	back.poly = far
	b._walls(back, [[LOW, 0.0], [HIGH, 0.0]])
	for k in SIDES:
		var j := (k + 1) % SIDES
		var out := (up.call(rim[k] + rim[j], 0.0) as Vector3).normalized()
		RuinBuilder.quad_out(b._s("block"), up.call(rim[k], LOW), up.call(rim[j], LOW), up.call(far[j], LOW), up.call(far[k], LOW), Vector3.DOWN * 40.0)
		RuinBuilder.quad_out(b._s("ceil"), up.call(rim[k], HIGH), up.call(rim[j], HIGH), up.call(far[j], HIGH), up.call(far[k], HIGH), Vector3.UP * 60.0)
		var mid := (rim[k] + rim[j]) * 0.5
		b._pillar("column", up.call(rim[k], LOW), FEET - LOW, false, 0.0)
		b._pillar("column", up.call(mid, LOW), FEET - LOW, false, atan2(-out.z, out.x))
		b._torch(up.call((far[k] + far[j]) * 0.5, LOW), -out)
		_arch(b, up.call(rim[k], FEET), up.call(mid, FEET), out)
		_arch(b, up.call(mid, FEET), up.call(rim[j], FEET), out)
		var along := (up.call(rim[j] - rim[k], 0.0) as Vector3).normalized()
		for y: float in [LOW, HIGH]:                   # a course of stones standing out under each edge
			for i in 9:
				var at: Vector3 = up.call(rim[k].lerp(rim[j], (i + 0.5) / 9.0), y + b._wear.randf_range(-0.02, 0.02))
				RuinBlocks.block(b._s("block"), Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), at - out * 0.06), Vector3(rim[k].distance_to(rim[j]) / 9.0 - 0.02, 0.32, 0.5))
		for t in 8:                                    # the dome, open at the top
			var on := func(v: Vector2, i: int) -> Vector3:
				var p := v.normalized() * lerpf(R, EYE, i / 8.0)
				return up.call(p, dome_y(p.length()))
			RuinBuilder.quad_out(b._s("ceil"), on.call(rim[k], t), on.call(rim[j], t), on.call(rim[j], t + 1), on.call(rim[k], t + 1), out * 6.0 + Vector3.UP * 60.0)


## One arch between two columns' heads, and the wall over it, both faces.
static func _arch(b: RuinBuilder, p: Vector3, q: Vector3, out: Vector3) -> void:
	RuinBuilder.arch_band(b._s("rib"), p, q, 0.7, 0.36, 0.5, 12)
	var along := (q - p).normalized()
	var mid := (p + q) * 0.5
	var span := p.distance_to(q)
	for side: float in [-1.0, 1.0]:
		for i in 12:
			var e: Array[Vector3] = []
			for u: int in [i, i + 1]:
				var a := RuinBuilder.arch_pt(u / 12.0, span, 0.5)
				e.append(mid + along * a.x + out * side * 0.32 + Vector3.UP * (a.y + 0.08))
			RuinBuilder.quad_out(b._s("wall"), e[0], e[1], Vector3(e[1].x, HIGH, e[1].z), Vector3(e[0].x, HIGH, e[0].z), mid - out * side * 4.0)


static func dome_y(r: float) -> float:
	return HIGH + DOME * sin((1.0 - clampf(r / R, 0.0, 1.0)) * PI * 0.5)
