class_name RuinHookRooms
extends RefCounted
## Two rooms built round the grappling hook, on floors of every biome (Drayton, Dec 31 2026, picked from a list; one a floor,
## RuinGraph.HOOK_ROOMS). Everyone can fight in and cross them; only the hook makes the most of them.
##   giant      one huge pillar with the fight all round it: a lap on the rope sweeps through everyone
##   colonnade  a floor at either end of an abyss, columns standing out of it to swing across by, and a bridge along one side
## Their columns wear an iron band: the hook's end slides round it (group "RopeRing", Player._ring_r), so the rope never winds up.
## Static: every function works on the RuinBuilder that is building the floor.

const SPRING := 7.0
const VAULT := 5.0
const GIANT := 2.5               # the huge pillar's radius
const COLUMN := 0.95             # a colonnade column's
const COLUMN_UP := [5.0, 7.5]    # over the floor
## Where they stand (along the room, across it), 8 m or so apart: a circle round one brings you to the next.
const COLUMNS := [Vector2(-4.3, 1.2), Vector2(4.1, -1.6), Vector2(-3.9, -7.0), Vector2(4.5, -9.6)]
const SHORE := 9.4               # the floors at the ends start this far from the middle
const LEDGE := 3.6               # a way along the wall, from a doorway between them
const BRIDGE_AT := 7.0           # the bridge's middle, across the room...
const BRIDGE := 1.9              # ...and half its width


static func build(b: RuinBuilder, s: Dictionary) -> void:
	match String(s.kind):
		"giant": _giant(b, s)
		"colonnade": _colonnade(b, s)


static func _giant(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var ax := RuinSandstone._dir(s, 0.0)
	RuinSandstone._shell(b, s, 0.0, SPRING, VAULT, 0.0, 6.5, [ax * 8.6, ax * -8.6])
	b._floor_poly(s.poly, c.y)
	s["floors"] = [s.poly]
	var up := RuinSandstone._vault_y(s, Vector3.ZERO, 0.0, SPRING, VAULT) + 0.6
	drum(b, c, up, GIANT, true)
	b._claim(c, GIANT + 0.5)
	b.nospawn.append([RuinSandstone._xz(c), GIANT + 0.6])
	b.fog_blockers.append([RuinSandstone._xz(c), GIANT])
	for k in 4:
		var o := RuinSandstone._dir(s, 0.125 + k * 0.25)
		b._torch(c + o * GIANT, o, 3.4)
	for k in (s.poly as PackedVector2Array).size():
		if k % 2 == 0:
			RuinSandstone._wall_column(b, s, k, 0.0, SPRING, k % 4 == 0)


static func _colonnade(b: RuinBuilder, s: Dictionary) -> void:
	var c: Vector3 = s.center
	var low: float = c.y - RuinSandstone.RISE
	var deep: float = c.y - RuinSandstone.ABYSS
	var w := b._wear
	var ax := RuinSandstone._dir(s, 0.0)
	var ac := RuinSandstone._dir(s, 0.25)
	var hl: float = float(s.length) * 0.5
	var hw: float = float(s.width) * 0.5
	var spot := func(u: float, v: float) -> Vector2: return RuinSandstone._xz(c + ax * u + ac * v)
	RuinSandstone._shell(b, s, 0.0, SPRING, VAULT, -RuinSandstone.ABYSS, 6.5, [ax * 12.5, ax * -12.5, ac * -4.2])      # (the last among the columns)
	# the bridge goes along the side with more doorways between the floors: their ways along the wall are there anyway
	var lean := 0.0
	for d in s.doors:
		if absf((d.pos - c).dot(ax)) < SHORE:
			lean += signf((d.pos - c).dot(ac))
	var sd := signf(lean) if lean != 0.0 else (1.0 if w.randf() < 0.5 else -1.0)
	s["bridge_side"] = sd
	var shapes: Array = []
	for e: float in [-1.0, 1.0]:
		var front := PackedVector2Array([spot.call(e * (hl + 2.0), hw + 2.0), spot.call(e * (hl + 2.0), -hw - 2.0)])
		var v := -hw - 2.0
		var turn := w.randf() * TAU
		while v < hw + 2.1:
			front.append(spot.call(e * (SHORE + 0.3 * sin(v * 0.7 + turn) + 0.14 * sin(v * 1.9 - turn)), v))
			v += 0.5
		shapes.append(front)
	for d in s.doors:
		var u: float = (d.pos - c).dot(ax)
		if absf(u) >= SHORE + 2.4:
			continue
		shapes.append(RuinSandstone._landing(d, LEDGE))
		var side := signf((d.pos - c).dot(ac))
		var e := signf(u) if u != 0.0 else 1.0
		var strip := PackedVector2Array()
		for q: Vector2 in [Vector2(u - e * 1.6, hw + 0.5), Vector2(e * (SHORE + 1.0), hw + 0.5), Vector2(e * (SHORE + 1.0), hw - LEDGE), Vector2(u - e * 1.6, hw - LEDGE)]:
			strip.append(spot.call(q.x, q.y * side))
		shapes.append(strip)
		b.nospawn.append([RuinSandstone._xz(d.pos - d.normal * 2.0), 5.0])
	s["floors"] = RuinSandstone._joined(shapes)
	for shape: PackedVector2Array in s.floors:
		RuinSandstone._ledge(b, s.poly, shape, low, c.y, deep)
	# the bridge: flat slabs on two piers out of the deep
	var turn := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	var n := 8
	var long := (SHORE * 2.0 + 0.9) / n
	for k in n:
		var at := c + ax * (k - (n - 1) * 0.5) * long + ac * sd * BRIDGE_AT
		b._bodies.append(RuinBlocks.block(b._s("block"), Transform3D(turn, at + Vector3.DOWN * 0.3), Vector3(long - 0.012, 0.6, BRIDGE * 2.0 + w.randf_range(0.0, 0.12))))
		b._claim(at, BRIDGE + 0.4)
		b.nospawn.append([RuinSandstone._xz(at), BRIDGE + 1.0])
	for u: float in [-3.6, 3.6]:
		drum(b, c + ax * u + ac * sd * BRIDGE_AT + Vector3.DOWN * RuinSandstone.ABYSS, RuinSandstone.ABYSS - 0.6, 1.2, false)
	# the columns: whole ones and broken ones, all high enough to hold the hook
	s["columns"] = []
	for q: Vector2 in COLUMNS:
		var foot := c + ax * (q.x + w.randf_range(-0.25, 0.25)) + ac * sd * (q.y + w.randf_range(-0.25, 0.25))
		drum(b, foot + Vector3.DOWN * RuinSandstone.ABYSS, RuinSandstone.ABYSS + w.randf_range(COLUMN_UP[0], COLUMN_UP[1]), COLUMN, true, RuinSandstone.ABYSS)
		b.fog_blockers.append([RuinSandstone._xz(foot), COLUMN])
		s.columns.append(foot)
		for e: float in [-1.0, 1.0]:                   # lit both ways: you have to see them to use them
			b._torch(foot + ax * e * COLUMN, ax * e, 3.0)
	for k in (s.poly as PackedVector2Array).size():
		RuinSandstone._wall_column(b, s, k, -RuinSandstone.ABYSS, SPRING, true)


## A round pillar of laid stone (of uncut rock in the mine), `up` high from `foot`. `ring`: a rope slides round it, and it wears an iron
## band to say so, `floor_up` over its foot being the floor it is swung from.
static func drum(b: RuinBuilder, foot: Vector3, up: float, r: float, ring: bool, floor_up: float = 0.0) -> void:
	var w := b._wear
	var end := floor_up + up if floor_up == 0.0 else up
	if b.mine:
		RuinMine.stack(b, foot, end, r * 1.8)
	else:
		var st := b._s("mass")
		var n := maxi(roundi(TAU * r / 1.25), 5)
		var y := 0.0
		var k := 0
		while y < end - 0.05:
			var h := w.randf_range(0.85, 1.15) if y > floor_up - 5.0 else 2.0
			if end - y - h < 0.5:
				h = end - y
			var out := 0.22 if end - y - h < 0.05 and ring else w.randf_range(-0.03, 0.03)      # (its head stands out a little)
			var wide := TAU * (r + out) / n
			for i in n:
				var a := TAU * (i + 0.5 * (k % 2)) / n + w.randf_range(-0.015, 0.015)
				var o := Vector3(cos(a), 0, sin(a))
				var deep := minf(1.0, r)
				RuinBlocks.block(st, Transform3D(Basis(o.cross(Vector3.UP), Vector3.UP, -o), foot + o * (r + out - deep * 0.5) + Vector3.UP * (y + h * 0.5)),
						Vector3(wide + 0.05, h - 0.014, deep))
			y += h
			k += 1
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = end
	if not ring:
		b._bodies.append([cyl, Transform3D(Basis(), foot + Vector3.UP * end * 0.5)])
		return
	var body := StaticBody3D.new()                 # (its own body: the hook asks what it hit)
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("RopeRing")
	body.set_meta("r", r)
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	cs.position.y = end * 0.5
	body.add_child(cs)
	b.solid.add_child(body)
	body.global_position = foot
	for y: float in [1.6, 2.5]:
		var band := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.radial_segments = 24
		m.rings = 1
		m.cap_top = false
		m.cap_bottom = false
		m.top_radius = r * (1.0 if not b.mine else 1.06) + 0.09
		m.bottom_radius = m.top_radius
		m.height = 0.22
		band.mesh = m
		band.material_override = b._iron_kit_mat()
		b.solid.add_child(band)
		band.global_position = foot + Vector3.UP * (floor_up + y)
		b.details.get_or_add(b._group, []).append(band)
