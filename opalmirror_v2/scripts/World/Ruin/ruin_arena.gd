class_name RuinArena
extends RefCounted
## The stone of the practice arena (Practice): one round room as wide as a boss's pit, bare in the middle, a dome over it. Built by
## RuinBuilder with Sandstone's pieces, always the same. What you use stands along its far wall.

const R := 16.0
const SIDES := 24
const HIGH := 7.0                # its wall
const DOME := 5.0
const EYE := 2.2                 # the round hole at the top of it
const WALL := 13.6               # how far out what you use stands
## You arrive looking at that wall; a fight starts from the other side.
const ARRIVE := Vector3(0, 1.15, -6.0)
const START := Vector3(0, 1.15, 9.0)
const FOES := Vector3(0, 0.05, -4.0)
const BOARD := Vector3(0, 0, -WALL)
const MIRROR := Vector3(5.0, 0.15, -12.3)


static func graph() -> RuinGraph:
	var g := RuinGraph.new()
	g.rng.seed = 31
	g.biome = "sandstone"
	var room := {"kind": "practice", "purpose": "fight", "center": Vector3.ZERO, "angle": 0.0, "doors": [], "r": R, "radius": R,
			"height": HIGH, "poly": PackedVector2Array()}
	for k in SIDES:
		room.poly.append(Vector2.from_angle((k + 0.5) * TAU / SIDES) * R)
	g.spaces = [room]
	g.cluster = [0]
	return g


static func build(b: RuinBuilder, s: Dictionary) -> void:
	s.wall_tex = "Bricks076A"
	b._use(s)
	b._floor_poly(s.poly, 0.0)
	b._walls(s, [[0.0, 0.0], [RuinBuilder.DOOR_H, 0.0], [HIGH, 0.0]])
	for k in SIDES:
		RuinSandstone._wall_column(b, s, k, 0.0, HIGH, k % 2 == 0)
	RuinHub._paving(b, Vector3.ZERO, [Vector2(12.6, 1.0), Vector2(5.0, 0.8)])
	RuinHub.plinth(b, BOARD, 0.0, Vector2(1.5, 0.7), 1.0)
	RuinHub._drum(b, Vector3(MIRROR.x, 0, MIRROR.z), 1.6, 0.15)
	var on := func(k: int, t: int) -> Vector3:
		var v := Vector2.from_angle((k + 0.5) * TAU / SIDES) * lerpf(R, EYE, t / 8.0)
		return Vector3(v.x, dome_y(v.length()), v.y)
	for k in SIDES:
		for t in 8:
			RuinBuilder.quad_out(b._s("ceil"), on.call(k, t), on.call(k + 1, t), on.call(k + 1, t + 1), on.call(k, t + 1), (on.call(k, 4) as Vector3) + Vector3.UP * 60.0)
	for deg: float in [45.0, 135.0, 225.0, 315.0]:
		var at := RuinHub.round_at(deg, 9.0)
		b.braziers.append([at + Vector3.UP * dome_y(9.0), dome_y(9.0) - 5.2, b._group])
	for d: Vector3 in [Vector3(20, 15.3, 1.2), Vector3(200, 15.2, 1.0), Vector3(290, 15.3, 1.3), Vector3(155, 15.2, 0.9)]:
		RuinSandstone._drift(b, RuinHub.round_at(d.x, d.y), d.z, 0.3)


static func dome_y(r: float) -> float:
	return HIGH + DOME * sin((1.0 - clampf(r / R, 0.0, 1.0)) * PI * 0.5)
