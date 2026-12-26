class_name RuinWorks
extends RefCounted
## The Grotto in the new look: the waterworks that fed the buried city (Drayton, Dec 24 2026: "i don't want grotto and caverns to just be
## green and purple reskins of sandstone"; "the full waterworks vibe not just the ground"; after Noah's grotto picture). Everything is laid in
## big rough stones: walls, piers, round arches, vaults. Hallways are round conduits, great barred conduits open where the Sandstone has
## church windows, onto a drowned cave of aqueducts (far_place.gdshader), and water still runs. Floor plans, ledges and jumps stay the
## shared rooms' own; the stones are only to look at, a hand's breadth proud of the flat walls you touch.
## On when RuinBuilder.works is.

const COURSE := 1.12             # a course of wall stones (m)
const HIGH := 7.0                # over this, bigger and plainer stones
const RATIOS := [1.0, 1.7, 2.6]  # the stones' shapes: how long for their height
const KINDS := 3                 # how many of each
const COLLAR := 1.05             # the arch of stones round a conduit's mouth
const CUT := 0.5                 # ... and how far under its middle its sill is, in its radius (an arch, not a round hole: Drayton hates those)
const PIPE := Vector3(2.42, 2.2, 2.65)      # a hallway's round section: half its width at its widest, how high that is, its crown over that
const SKIPPED := ["wall_alcove", "wall_alcove_triple", "window_tall"]      # the city's own carving: not down here

static var _shapes := {}
static var _stuff := {}
static var _kit := {}
static var _ns: FastNoiseLite = null


# ---------------- stones ----------------

## A rough stone into `st`, `size` over all, turned and placed by `xf`: a box worn round and chipped, in cells of about `cell`. `open`: no back.
static func lump(st: SurfaceTool, xf: Transform3D, size: Vector3, worn: float, amp: float, sd: int, cell: float, open: bool) -> void:
	if _ns == null:
		_ns = FastNoiseLite.new()
		_ns.seed = 3
		_ns.frequency = 0.08
		_ns.fractal_octaves = 4
	var h := size * 0.5
	var off := Vector3(sd * 3.7, sd * 1.3, sd * 7.1)
	var least := minf(h.x, minf(h.y, h.z))
	var at := func(p: Vector3) -> Vector3:
		var x := p * p
		var ball := Vector3(p.x * sqrt(1.0 - x.y * 0.5 - x.z * 0.5 + x.y * x.z / 3.0), p.y * sqrt(1.0 - x.z * 0.5 - x.x * 0.5 + x.z * x.x / 3.0), p.z * sqrt(1.0 - x.x * 0.5 - x.y * 0.5 + x.x * x.y / 3.0))
		var q := p.lerp(ball * 1.12, worn) * h
		var way := (ball * Vector3.ONE.lerp(Vector3.ONE / h * least, 0.5)).normalized()
		var s := (q + off) * 9.0
		return xf * (q + way * (_ns.get_noise_3dv(s) * 2.2 + absf(_ns.get_noise_3dv(s * 2.7)) * -1.3) * amp)
	for a in 3:
		var u := (a + 1) % 3
		var v := (a + 2) % 3
		var nu := clampi(roundi(size[u] / cell), 1 if u == 2 and open else 2, 12)
		var nv := clampi(roundi(size[v] / cell), 1 if v == 2 and open else 2, 12)
		for sd2: float in ([1.0] if a == 2 and open else [-1.0, 1.0]):
			var rows := []
			for i in nu + 1:
				var row := []
				for j in nv + 1:
					var p := Vector3.ZERO
					p[a] = sd2
					p[u] = float(i) / nu * 2.0 - 1.0
					p[v] = float(j) / nv * 2.0 - 1.0
					row.append(at.call(p))
				rows.append(row)
			for i in nu:
				for j in nv:
					var c := [rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]]
					for t: int in ([0, 2, 1, 0, 3, 2] if sd2 > 0 else [0, 1, 2, 0, 2, 3]):
						st.set_smooth_group(0)
						st.set_color(Color.WHITE)
						st.add_vertex(c[t])


## One of the stones the walls are laid in, 1 m each way (it is stretched to its size): `ratio` of RATIOS, one of KINDS. plain: for high up.
static func _shape(key: String, ratio: int, kind: int, plain: bool, open: bool) -> ArrayMesh:
	if not _shapes.has(key):
		var size := Vector3(float(RATIOS[ratio]) * 1.1, 1.1, 0.9)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		lump(st, Transform3D(), size, 0.17 if open else 0.2, 0.085, 11 + kind * 7 + ratio * 31 + (5 if open else 0), 0.5 if plain else (0.31 if open else 0.27), open)
		st.generate_normals()
		var arr := st.commit_to_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in vs.size():
			vs[i] = vs[i] / size
			ns[i] = (ns[i] * size).normalized()
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_shapes[key] = m
	return _shapes[key]


## What a builder hands the drawing helpers, which only know the surface they draw into.
static func hand(b: RuinBuilder) -> Dictionary:
	var grp := b._group
	var y := INF
	for i: int in b.group_rooms.get(grp, []):
		y = minf(y, float(b.g.spaces[i].center.y))
	return {"laid": b.laid, "grp": grp, "y": y, "rng": b.look_rng}


## Lay a stone: `size` along `turn`'s axes, its middle at `at`. open: seen from its front (turn's z) only.
static func put(w: Dictionary, at: Vector3, turn: Basis, size: Vector3, open: bool, stuff := "block", tone := 1.0) -> void:
	var rng: RandomNumberGenerator = w.rng
	var best := 0
	for k in RATIOS.size():
		if absf(log(size.x / size.y / float(RATIOS[k]))) < absf(log(size.x / size.y / float(RATIOS[best]))):
			best = k
	if rng.randf() < 0.5:                                    # (upside down: twice as many kinds)
		turn = Basis(-turn.x, -turn.y, turn.z)
	var plain: bool = at.y - float(w.y) > HIGH
	var key := "%d%d%s%s" % [best, rng.randi() % KINDS, "p" if plain else "", "o" if open else ""]
	(w.laid as Dictionary).get_or_add("%s|%s|%s" % [w.grp, stuff, key], []).append([Transform3D(turn.scaled_local(size), at), tone * rng.randf_range(0.74, 1.14)])


## Everything laid, in one MultiMesh per room, stuff and shape.
static func commit(b: RuinBuilder) -> void:
	for key: String in b.laid:
		var grp := key.get_slice("|", 0)
		var shape := key.get_slice("|", 2)
		var xs: Array = b.laid[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _shape(shape, int(shape[0]), int(shape[1]), shape.contains("p"), shape.contains("o"))
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i][0])
			mm.set_instance_color(i, Color(xs[i][1], xs[i][1], xs[i][1], 0.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = stone(key.get_slice("|", 1))
		if shape.contains("o"):                              # (the wall behind them throws the shadow)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.roof.add_child(mmi)
		b.details.get_or_add(grp, []).append(mmi)
	b.laid.clear()


## A block of any size as stones: a heap of them if it is big, nothing if it is only a moulding (RuinBlocks.block).
static func heap(w: Dictionary, xf: Transform3D, size: Vector3) -> void:
	if minf(size.x, minf(size.y, size.z)) < 0.17:
		return
	var rng: RandomNumberGenerator = w.rng
	var turn := xf.basis.orthonormalized()
	var n := Vector3i(maxi(roundi(size.x / 1.9), 1), maxi(roundi(size.y / 1.2), 1), maxi(roundi(size.z / 1.9), 1))
	var part := size / Vector3(n)
	for i in n.x:
		for j in n.y:
			for k in n.z:
				var o := (Vector3(i, j, k) + Vector3.ONE * 0.5) * part - size * 0.5
				put(w, xf.origin + turn * o, turn * Basis(Vector3.UP, rng.randf_range(-0.03, 0.03)), part * Vector3(1.03, 1.02, 1.05), false)


## One of a vault's slabs (RuinHeights._slab): its corners, the way into the room, how far it stands proud.
static func slab(w: Dictionary, q: Array, n: Vector3, d: float) -> void:
	var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
	var x: Vector3 = (q[1] - q[0] + q[2] - q[3]) * 0.5
	var y: Vector3 = (q[3] - q[0] + q[2] - q[1]) * 0.5
	var ex := x.normalized()
	put(w, mid + n * (d - 0.06), Basis(ex, n.cross(ex), n), Vector3(x.length() + 0.02, y.length() + 0.02, 0.4), true)


## An arch of stones (RuinHeights.stones).
static func voussoirs(b: RuinBuilder, w: Dictionary, o: Vector3, ex: Vector3, across: Vector3, path: PackedVector2Array, width: float, depth: float, from: int, to: int, solid: bool) -> void:
	var rng: RandomNumberGenerator = w.rng
	var hull: SurfaceTool = b._s("hull") if solid else null
	var last := mini(to, path.size() - 1)
	var i := maxi(from, 0)
	while i < last:
		var e := i + 1
		while e < last and path[i].distance_to(path[e]) < 0.75:
			e += 1
		var p := path[i]
		var q := path[e]
		var tg := (q - p).normalized()
		var nr := Vector2(-tg.y, tg.x)
		var len := p.distance_to(q)
		var mid := (p + q) * 0.5 + nr * depth * 0.5
		var x := ex * tg.x + Vector3.UP * tg.y
		var y := ex * nr.x + Vector3.UP * nr.y
		put(w, o + ex * mid.x + Vector3.UP * mid.y + across * rng.randf_range(-0.05, 0.05), Basis(x, y, x.cross(y)), Vector3(len + depth * 0.12, depth * rng.randf_range(1.0, 1.18), width * rng.randf_range(1.0, 1.1)), false)
		if solid:
			for sd: float in [-1.0, 1.0]:
				var f := o + across * width * 0.5 * sd
				RuinHeights._flat_quad(hull, f + ex * p.x + Vector3.UP * p.y, f + ex * q.x + Vector3.UP * q.y, f + ex * (q.x + nr.x * depth) + Vector3.UP * (q.y + nr.y * depth), f + ex * (p.x + nr.x * depth) + Vector3.UP * (p.y + nr.y * depth))
			var s := across * width * 0.5
			RuinHeights._flat_quad(hull, o + ex * p.x + Vector3.UP * p.y - s, o + ex * p.x + Vector3.UP * p.y + s, o + ex * q.x + Vector3.UP * q.y + s, o + ex * q.x + Vector3.UP * q.y - s)
		i = e


## Courses of stones over a flat face from its foot `o`: `ex` along it (`len` m), `n` out of it, up to `top`. gaps: [u0, u1, y0, y1] left bare,
## rounds: [u, y, r, its sill] likewise; over: from what height at u it starts, if it isn't square.
static func courses(w: Dictionary, o: Vector3, ex: Vector3, n: Vector3, len: float, low: float, top: float, gaps: Array = [], rounds: Array = [], over: Callable = Callable()) -> void:
	var rng: RandomNumberGenerator = w.rng
	var turn := Basis(Vector3.UP.cross(n), Vector3.UP, n)
	var y := low
	while y < top - 0.1:
		var big := 1.0 if o.y + y - float(w.y) < HIGH else 1.4
		var h := COURSE * big * rng.randf_range(0.88, 1.12)
		if top - y - h < 0.5:
			h = top - y
		var u := -rng.randf() * 1.6
		while u < len - 0.05:
			var e := u + rng.randf_range(1.35, 2.7) * big
			if len - e < 0.6:
				e = len
			var runs := [[maxf(u, 0.0), e]]
			for g: Array in gaps:
				if y + h * 0.6 > float(g[2]) and y + h * 0.4 < float(g[3]):
					var left := []
					for r: Array in runs:
						if float(r[0]) < float(g[0]):
							left.append([r[0], minf(r[1], g[0])])
						if float(r[1]) > float(g[1]):
							left.append([maxf(r[0], g[1]), r[1]])
					runs = left
			for r: Array in runs:
				var l := float(r[1]) - float(r[0])
				var m := (float(r[0]) + float(r[1])) * 0.5
				if l < 0.22 or bare(rounds, m, y, h):
					continue
				if over.is_valid() and y + h * 0.3 < maxf(over.call(r[0]), over.call(r[1])):
					continue
				var proud := rng.randf_range(0.05, 0.19) - (0.12 if rng.randf() < 0.07 else 0.0)
				put(w, o + ex * m + Vector3.UP * (y + h * 0.5) + n * (proud - 0.32), turn * Basis(Vector3.BACK, rng.randf_range(-0.012, 0.012)), Vector3(l - 0.03, h - 0.03, 0.64), true)
			u = e
		y += h


# ---------------- a room ----------------

## The conduits planned in the wall through `o` that runs along `ex` and faces `inn`, as courses' `rounds`.
static func mouths(s: Dictionary, o: Vector3, ex: Vector3, inn: Vector3) -> Array:
	var out := []
	for g: Dictionary in s.get("breaks", []):
		var d := Vector3(g.at) - o
		if absf(d.dot(inn)) < 0.4 and inn.dot(g.out) < -0.7:
			var m := mouth(g.half, g.sill, g.head)
			out.append([d.dot(ex), d.y + m.y, m.x + 0.75, d.y + m.y - m.x * CUT - 0.45])
	return out


## Is a stone `h` tall, its middle at u and its foot at y, in one of those?
static func bare(rounds: Array, u: float, y: float, h: float) -> bool:
	return rounds.any(func(c: Array) -> bool: return y + h * 0.6 > float(c[3]) and Vector2(u - float(c[0]), y + h * 0.5 - float(c[1])).length() < float(c[2]))


## The stones over a room's flat walls (RuinBuilder._walls), up to `top`, clear of its doorways and of the conduits planned in it.
static func walls(b: RuinBuilder, s: Dictionary, top: float) -> void:
	RuinMine.plan(b, s, top)
	var w := hand(b)
	var poly: PackedVector2Array = s.poly
	var mid := Vector2(s.center.x, s.center.z)
	var y0: float = s.center.y
	for k in poly.size():
		var a := poly[k]
		var len := a.distance_to(poly[(k + 1) % poly.size()])
		if len < 0.2:
			continue
		var t := (poly[(k + 1) % poly.size()] - a) / len
		var inn := t.orthogonal() if t.orthogonal().dot(mid - a) > 0.0 else -t.orthogonal()
		var gaps := []
		for d in s.doors:
			var o := Vector2(d.pos.x, d.pos.z) - a
			if absf(o.dot(inn)) < 0.4 and o.dot(t) > -2.0 and o.dot(t) < len + 2.0:
				gaps.append([o.dot(t) - 2.12, o.dot(t) + 2.12, float(d.pos.y) - y0 - 0.1, float(d.pos.y) - y0 + 4.5])
		var foot := Vector3(a.x, y0, a.y)
		var rounds := mouths(s, foot, Vector3(t.x, 0, t.y), Vector3(inn.x, 0, inn.y)).filter(func(r: Array) -> bool: return float(r[0]) > 0.0 and float(r[0]) < len)
		courses(w, foot, Vector3(t.x, 0, t.y), Vector3(inn.x, 0, inn.y), len, -0.1, top, gaps, rounds)


## A square pier: rough blocks stacked, a wide one at its foot and its head (RuinHeights.pier).
static func pier(b: RuinBuilder, at: Vector3, top: float, broken: bool, yaw: float, wide: float = 1.24) -> void:
	var w := hand(b)
	var rng := b.look_rng
	var up := func(y: float, h: float, side: float, two: bool) -> void:
		var turn := Basis(Vector3.UP, yaw + rng.randf_range(-0.05, 0.05))
		var o := at + Vector3(rng.randf_range(-0.04, 0.04), y + h * 0.5, rng.randf_range(-0.04, 0.04))
		if not two:
			put(w, o, turn, Vector3(side, h + 0.03, side), false)
			return
		for sd: float in [-1.0, 1.0]:
			put(w, o + turn.x * sd * side * 0.25, turn, Vector3(side * 0.5, h + 0.03, side * rng.randf_range(0.94, 1.03)), false)
	var end := maxf(top - 0.7, 0.9) if broken else top - 0.6
	up.call(-0.1, 0.72, wide + 0.46, wide > 1.6)
	var y := 0.6
	var k := 0
	while y < end - 0.05:
		var h := minf(rng.randf_range(0.85, 1.35), end - y)
		if end - y - h < 0.45:
			h = end - y
		up.call(y, h, wide * rng.randf_range(0.94, 1.05), wide > 1.6 and k % 2 == 0)
		y += h
		k += 1
	if broken:
		for q in 3:
			var h := rng.randf_range(0.25, 0.9)
			var way := Vector3.RIGHT.rotated(Vector3.UP, yaw + TAU * q / 3.0)
			put(w, at + way * wide * 0.26 + Vector3.UP * (end + h * 0.4), Basis(Vector3.UP, rng.randf() * TAU), Vector3(wide * 0.55, h, wide * 0.5), false)
	else:
		up.call(end, 0.6, wide + 0.4, wide > 1.6)


# ---------------- conduits ----------------

## A great conduit's mouth in place of a window: [its radius, its middle's height].
static func mouth(half: float, sill: float, head: float) -> Vector2:
	var r := minf(half + 0.2, (head - sill) * 0.5)
	return Vector2(r, sill + r + 0.12 * (head - sill - r * 2.0))


## The conduit's mouth itself: a ring of great stones standing out of the wall, the drowned cave behind it, old bars across so it reads as
## closed, roots and leaves hanging in. Hooks glance off it (RuinHeights.window).
static func window(b: RuinBuilder, at: Vector3, out: Vector3, half: float, sill: float, head: float) -> void:
	var rng := b.look_rng
	var w := hand(b)
	var m := mouth(half, sill, head)
	var r := m.x
	var inn := -out
	var ex := Vector3.UP.cross(inn)
	var c := at + Vector3.UP * m.y
	var eye := c - Vector3.UP * r * 0.4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pane := b._s("pane")
	var n := 20
	for k in n:
		var p := c + ex * cos(TAU * k / n) * (r + 0.45) + Vector3.UP * maxf(sin(TAU * k / n) * (r + 0.45), -r * CUT - 0.3) + inn * 0.05
		var q := c + ex * cos(TAU * (k + 1) / n) * (r + 0.45) + Vector3.UP * maxf(sin(TAU * (k + 1) / n) * (r + 0.45), -r * CUT - 0.3) + inn * 0.05
		RuinHeights._sky_quad(st, c + inn * 0.05, p, q, q, eye, out, 1.0)
		RuinHeights._flat_quad(pane, c + inn * 0.12, p + inn * 0.07, q + inn * 0.07, q + inn * 0.07)
	show(b, st, far_mat(b), false)
	b.windows.append({"at": c, "out": out, "fire": false, "group": b._group, "tall": r * 2.0, "half": half})
	arch(b, w, c, ex, inn, r, 1.5)
	# its bars: rust, a few rotted through
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gap := clampf(r * 0.27, 0.55, 1.15)
	var thick := clampf(r * 0.032, 0.08, 0.17)
	var count := int(r / gap)
	for i in range(-count, count + 1):
		var x := i * gap
		var tall := sqrt(maxf(r * r - x * x, 0.0)) + 0.2
		var o := c + ex * x + inn * 0.32
		if rng.randf() < 0.2:                                # rusted through: a stump at top and bottom
			var bent := ex * rng.randf_range(-0.12, 0.12) + inn * rng.randf_range(0.0, 0.2)
			RuinHeights.beam(iron, o + Vector3.UP * tall, o + Vector3.UP * tall * rng.randf_range(0.25, 0.6) + bent, Vector2(thick, thick))
			RuinHeights.beam(iron, o - Vector3.UP * minf(tall, r * CUT + 0.1), o - Vector3.UP * r * rng.randf_range(0.1, 0.35) - bent, Vector2(thick, thick))
		else:
			RuinHeights.beam(iron, o - Vector3.UP * minf(tall, r * CUT + 0.1), o + Vector3.UP * tall, Vector2(thick, thick))
	for y: float in [-0.12, 0.45]:
		var wide := r * sqrt(1.0 - y * y) + 0.2
		RuinHeights.beam(iron, c + inn * 0.36 + Vector3.UP * y * r - ex * wide, c + inn * 0.36 + Vector3.UP * y * r + ex * wide, Vector2(thick * 0.8, thick * 1.7))
	show(b, iron, rust())


## The arch of stones round a mouth of radius `r` about `c`, in the plane of `ex` and up, standing `deep` out of the wall toward `inn`, on a
## sill of long stones the water runs over, broken rock heaped in its corners.
static func arch(b: RuinBuilder, w: Dictionary, c: Vector3, ex: Vector3, inn: Vector3, r: float, deep: float) -> void:
	var rng := b.look_rng
	var low := asin(CUT)
	var n := maxi(roundi((PI + low * 2.0) * (r + COLLAR * 0.5) / (COLLAR * 1.25)), 6)
	var solid := func(size: Vector3, turn: Basis, at: Vector3) -> void:
		var box := BoxShape3D.new()
		box.size = size
		b._bodies.append([box, Transform3D(turn, at)])
	for k in n:
		var a := -low + (PI + low * 2.0) * (k + 0.5) / n + rng.randf_range(-0.02, 0.02)
		var way := ex * cos(a) + Vector3.UP * sin(a)
		var x := inn.cross(way) * -1.0
		var turn := Basis(x, inn.cross(x), inn)
		var size := Vector3((PI + low * 2.0) * (r + COLLAR * 0.5) / n * 1.03, COLLAR * rng.randf_range(0.95, 1.2), deep)
		var at := c + way * (r + COLLAR * 0.5) + inn * (deep * 0.24 + rng.randf_range(-0.1, 0.1))
		put(w, at, turn, size, false)
		solid.call(Vector3(size.x, COLLAR, deep), turn, at)
	var half := r * cos(low) + COLLAR * 0.9
	var foot := c - Vector3.UP * r * CUT
	var m := maxi(roundi(half * 2.0 / 1.9), 2)
	var flat := Basis(Vector3.UP.cross(inn), Vector3.UP, inn)
	for k in m:
		var at := foot + ex * (-half + (k + 0.5) * half * 2.0 / m) - Vector3.UP * rng.randf_range(0.3, 0.38) + inn * (deep * 0.32 + rng.randf_range(-0.08, 0.1))
		put(w, at, flat * Basis(Vector3.BACK, rng.randf_range(-0.02, 0.02)), Vector3(half * 2.0 / m - 0.03, 0.72, deep + 0.15), false)
		solid.call(Vector3(half * 2.0 / m, 0.72, deep + 0.15), flat, at)
	for sd: float in [-1.0, 1.0]:                            # (its corners filled: from below it is a low arch, not a pipe)
		for k in rng.randi_range(2, 3):
			var big := r * rng.randf_range(0.16, 0.34)
			put(w, foot + ex * sd * (r * cos(low) - big * (0.1 + 0.7 * k)) + Vector3.UP * big * 0.16 + inn * rng.randf_range(0.45, 0.75), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), Vector3(big * 1.4, big, big), false, "rock")


## One cut across a hallway (RuinBuilder._hall), round: wider than the plan at its waist, never narrower. ease: 0 where it has to meet
## a doorway. Its foot is as wide as the floor.
static func ring(cut: Dictionary, right: Vector3, ease: float) -> Array:
	var out := []
	var p: Vector3 = cut.p
	var hw_l: float = (p - (cut.fl as Vector3)).length()
	var hw_r: float = (p - (cut.fr as Vector3)).length()
	var arc: Array = cut.arc
	var n: int = arc.size()
	for sd: float in [-1.0, 1.0]:
		var hw := hw_l if sd < 0.0 else hw_r
		var side := []
		for h: float in [-0.6, 0.0, 0.7, 1.5, 2.3, 3.2]:
			var wide := PIPE.x - 0.62 * pow(absf(PIPE.y - maxf(h, 0.0)) / PIPE.y, 2.0) if h < PIPE.y else PIPE.x * sqrt(1.0 - pow((h - PIPE.y) / PIPE.z, 2.0))
			side.append(p + right * sd * lerpf(hw, hw * wide / 1.8, ease) + Vector3.UP * h)
		if sd < 0.0:
			out.append_array(side)
			for k in range(1, n - 1):
				var a := PI - 0.39 - (PI - 0.78) * (float(k) / (n - 1))
				var q := p + right * cos(a) * PIPE.x * (hw_l if cos(a) < 0.0 else hw_r) / 1.8 + Vector3.UP * (PIPE.y + sin(a) * PIPE.z)
				out.append((arc[k] as Vector3).lerp(q, ease))
		else:
			side.reverse()
			out.append_array(side)
	return out


## A ring of stones lining the conduit: `cut` is one of ring's, `along` the way it runs, `wide` how much of it they cover.
static func line(w: Dictionary, cut: Array, along: Vector3, wide: float, proud: float) -> void:
	var rng: RandomNumberGenerator = w.rng
	var len := 0.0
	var at := [0.0]
	for i in range(1, cut.size() - 2):
		len += (cut[i] as Vector3).distance_to(cut[i + 1])
		at.append(len)
	var on := func(t: float) -> Vector3:
		for i in at.size() - 1:
			if t <= float(at[i + 1]) or i == at.size() - 2:
				return (cut[i + 1] as Vector3).lerp(cut[i + 2], clampf((t - float(at[i])) / maxf(float(at[i + 1]) - float(at[i]), 0.001), 0.0, 1.0))
		return cut[1]
	var n := maxi(roundi(len / 1.15), 6)
	var mid: Vector3 = ((cut[1] as Vector3) + cut[-2]) * 0.5 + Vector3.UP * 2.2
	var skew := rng.randf_range(-0.25, 0.25)
	for k in n:
		var a: Vector3 = on.call(clampf((k + skew) / n, 0.0, 1.0) * len)
		var e: Vector3 = on.call(clampf((k + 1 + skew) / n, 0.0, 1.0) * len if k < n - 1 else len)
		if k == 0:
			a = cut[1]
		var x := (e - a).normalized()
		var z := along.cross(x).normalized()
		if z.dot(mid - (a + e) * 0.5) < 0.0:
			z = -z
		put(w, (a + e) * 0.5 + z * (proud + rng.randf_range(-0.04, 0.05) - 0.22), Basis(x, z.cross(x), z), Vector3(a.distance_to(e) - 0.02, wide - 0.03, 0.5), true)


# ---------------- kit pieces ----------------

## Kit piece `name` in rough stone, as big as it was, or null for one that stays. What you bump into is still the piece's own.
static func kit(b: RuinBuilder, name: String) -> ArrayMesh:
	if _kit.has(name):
		return _kit[name]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var some := [false]
	var lay := func(at: Vector3, size: Vector3, turn := Basis.IDENTITY, cell := 0.24) -> void:
		some[0] = true
		lump(st, Transform3D(turn * Basis(Vector3.UP, rng.randf_range(-0.02, 0.02)), at), size, 0.2, minf(0.085, size[size.min_axis_index()] * 0.16), rng.randi() % 999, cell, false)
	var arch := func(path: PackedVector2Array, depth: float, width: float, top: float, reach: float) -> void:
		for i in path.size() - 1:
			var tg := (path[i + 1] - path[i]).normalized()
			var nr := Vector2(-tg.y, tg.x)
			var m := (path[i] + path[i + 1]) * 0.5 + nr * depth * 0.5
			lay.call(Vector3(m.x, m.y, 0), Vector3(path[i].distance_to(path[i + 1]) + depth * 0.14, depth, width), Basis(Vector3.BACK, tg.angle()), 0.3)
		var y := path[0].y
		while y < top - 0.2:
			var h := minf(0.72, top - y)
			var x := -reach
			while x < reach - 0.1:
				var l := minf(rng.randf_range(0.9, 1.5), reach - x)
				var clear := true
				for p in path:
					clear = clear and not (p.x > x - 0.1 and p.x < x + l + 0.1 and p.y + depth * 0.7 > y)
				if clear:
					lay.call(Vector3(x + l * 0.5, y + h * 0.5, 0), Vector3(l, h, width * 0.86), Basis.IDENTITY, 0.36)
				x += l
			y += h
	if name.begins_with("balustrade"):                       # a low wall of loose stones
		var worst := 2 if name.contains("collapsed") else (1 if name.contains("ruined") else 0)
		for i in 2:
			if worst < 2 or i == 1:
				lay.call(Vector3(-0.5 + i, 0.29, 0), Vector3(1.02, 0.6, 0.42), Basis.IDENTITY, 0.2)
		for i in 3:
			if worst == 0 or i == 2:
				lay.call(Vector3(-0.66 + i * 0.66, 0.79, 0), Vector3(0.69, 0.46, 0.4), Basis(Vector3.RIGHT, rng.randf_range(-0.04, 0.04)), 0.2)
	elif name == "stair_tread":                              # (stretched to a stair's width, 0.2 tall)
		for i in 2:
			lump(st, Transform3D(Basis(), Vector3(-0.25 + i * 0.5, 0.09, -0.2)), Vector3(0.52, 0.26, 0.5), 0.12, 0.022, 3 + i, 0.09, false)
		some[0] = true
	elif name == "great_arch":
		arch.call(RuinHeights.arch_path(6.5, 3.6, 0.0, 9), 0.95, 1.4, 4.9, 4.2)
	elif name.begins_with("great_pier_capital"):
		for i in 4:
			var q := Vector2(1 if i % 2 else -1, 1 if i > 1 else -1)
			lay.call(Vector3(q.x * 0.72, 0.34, q.y * 0.72), Vector3(1.45, 0.72, 1.45), Basis.IDENTITY, 0.32)
			lay.call(Vector3(q.x * 0.9, 0.98, q.y * 0.9), Vector3(1.82, 0.66, 1.82), Basis.IDENTITY, 0.34)
	elif name.begins_with("bridge_span"):
		for i in 5:
			lay.call(Vector3(-2.8 + i * 1.4, -0.24, 0), Vector3(1.42, 0.52, 3.3), Basis.IDENTITY, 0.3)
		for sd: float in [-1.0, 1.0]:
			for i in 6:
				lay.call(Vector3(-2.9 + i * 1.16, 0.4, sd * 1.45), Vector3(1.18, rng.randf_range(0.8, 1.0), 0.42), Basis.IDENTITY, 0.24)
			for i in 9:
				var a := PI * (i + 0.5) / 9.0
				lay.call(Vector3(cos(a) * 3.1, -2.5 + sin(a) * 1.75, sd * 1.05), Vector3(1.12, 0.6, 1.1), Basis(Vector3.BACK, a + PI * 0.5), 0.3)
	elif name == "gallery_bracket":
		lay.call(Vector3(0, -0.36, 1.05), Vector3(0.72, 0.72, 2.2), Basis.IDENTITY, 0.28)
		lay.call(Vector3(0, -1.05, 0.55), Vector3(0.66, 0.72, 1.2), Basis.IDENTITY, 0.28)
	elif name == "stair_rail":                               # (one step's worth: it climbs a step, 0.2 m, over its 0.4)
		for y: float in [0.25, 0.78]:
			lump(st, Transform3D(Basis(Vector3.RIGHT, atan2(0.2, 0.4)), Vector3(0, y, -0.2)), Vector3(0.62, 0.52, 0.5), 0.1, 0.025, 5 + int(y * 10.0), 0.16, false)
		some[0] = true
	elif name == "stair_newel":
		lay.call(Vector3(0, 0.45, 0), Vector3(0.86, 0.95, 0.86))
		lay.call(Vector3(0, 1.2, 0), Vector3(0.74, 0.66, 0.74))
	elif b._boxes.has(name) and (["arch_arcade", "doorway", "ledge_stone", "ledge_gallery", "rubble_", "gallery_deck", "dais", "terrace_wall", "drum_fallen", "pier_capital"]
			.any(func(k: String) -> bool: return name.begins_with(k))):      # one stone for each of its own
		for e: Array in b._boxes[name]:
			var size: Vector3 = (e[0] as BoxShape3D).size
			var xf: Transform3D = e[1]
			var n := Vector3i(maxi(roundi(size.x / 1.5), 1), maxi(roundi(size.y / 1.05), 1), maxi(roundi(size.z / 1.8), 1))
			var part := size / Vector3(n)
			for i in n.x:
				for j in n.y:
					for k in n.z:
						lay.call(xf * ((Vector3(i, j, k) + Vector3.ONE * 0.5) * part - size * 0.5), part * 1.04 + Vector3.ONE * 0.02, xf.basis)
	var made: ArrayMesh = null
	if some[0]:
		st.generate_normals()
		made = st.commit()
	_kit[name] = made
	return made


# ---------------- what it is made of ----------------

## The builder's material for its own surfaces: the flat walls are the dark mortar behind the stones.
static func mat(kind: String, tex: String) -> ShaderMaterial:
	if kind in ["wall", "ceil", "rib", "dark", "flow"]:
		return stone("mortar")
	if kind == "rock" or tex.begins_with("Rock") or kind == "crag":
		return stone("cave")
	return stone("block")


static func stone(what: String) -> ShaderMaterial:
	if not _stuff.has(what):
		var set_: Array = {
			"block": ["wall_Slab", {"tint": Vector3(0.55, 0.64, 0.56), "moss": 0.55, "moss_wall": 0.17, "wet": 0.9}],
			"mortar": ["wall_Slab", {"tint": Vector3(0.2, 0.24, 0.21), "moss": 0.5, "moss_wall": 0.3, "wet": 0.6}],
			"cave": ["rock_Rock030", {"tint": Vector3(1.0, 1.22, 1.08), "moss": 0.5, "moss_wall": 0.16, "wet": 0.9}],
			"rock": ["rock_Rock030", {"tint": Vector3(1.15, 1.4, 1.25), "moss": 0.62, "moss_wall": 0.2, "wet": 0.9}],
			"step": ["rock_Rock030", {"tint": Vector3(1.0, 1.2, 1.1), "moss": 0.36, "moss_wall": 0.05, "wet": 1.0}],
		}[what]
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/world/works_stone.gdshader")
		m.set_shader_parameter("stone", load("res://assets/textures/ruin/%s.png" % set_[0]))
		m.set_shader_parameter("stone_n", load("res://assets/textures/ruin/%s_n.png" % set_[0]))
		m.set_shader_parameter("noise", load("res://assets/textures/geode/split.png"))
		m.set_shader_parameter("moss_t", load("res://assets/textures/growth/moss.png"))
		for k: String in set_[1]:
			m.set_shader_parameter(k, set_[1][k])
		if what in ["mortar", "cave"]:
			m.set_meta("occludes", true)
		_stuff[what] = m
	return _stuff[what]


static func rust() -> StandardMaterial3D:
	if not _stuff.has("rust"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/ruin/wall_Slab.png")
		m.albedo_color = Color(0.3, 0.2, 0.13)
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.7
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		m.roughness = 0.55
		m.metallic = 0.2
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_stuff["rust"] = m
	return _stuff["rust"]


static func glass() -> StandardMaterial3D:
	if not _stuff.has("glass"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.7, 0.95, 0.42)
		_stuff["glass"] = m
	return _stuff["glass"]


## Which stuff pieces of kit `name` are, if not the room's blocks.
static func stuff_of(name: String) -> Material:
	return stone("step") if name.begins_with("stair_") or name.begins_with("dais") else null


static func show(b: RuinBuilder, st: SurfaceTool, m: Material, shadow := true, grp := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.roof.add_child(mi)
	b.details.get_or_add(b._group if grp == "" else grp, []).append(mi)
	return mi


## What a great conduit opens onto: the cave the water drained into, its aqueducts and falls.
static func far_mat(b: RuinBuilder) -> ShaderMaterial:
	return _place(b, "works_lake", 0.0, Vector3.ZERO)


## And up through a broken roof: a round cistern, ring over ring of arches, water still coming down it.
static func sky_mat(b: RuinBuilder) -> ShaderMaterial:
	return _place(b, "works_well", atan2(10.0, 10.0), Vector3(0, -1.0, -1.0))


static func _place(b: RuinBuilder, picture: String, tilt: float, stood: Vector3) -> ShaderMaterial:
	var m := RuinMine._place(b, picture, tilt, stood)
	m.set_shader_parameter("haze", Vector3(0.012, 0.034, 0.026))
	m.set_shader_parameter("bright", 0.85)
	return m


# ---------------- water ----------------

const GUTTER := 1.25             # how far a channel runs out from its wall
const FOAM := Color(0.075, 0.15, 0.12)      # falling water's own light


static func water() -> ShaderMaterial:
	if not _stuff.has("water"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/world/works_water.gdshader")
		m.set_shader_parameter("noise", load("res://assets/textures/geode/split.png"))
		_stuff["water"] = m
	return _stuff["water"]


static func falling() -> ShaderMaterial:
	if not _stuff.has("fall"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/world/works_fall.gdshader")
		m.set_shader_parameter("noise", load("res://assets/textures/geode/split.png"))
		_stuff["fall"] = m
	return _stuff["fall"]


## Water over a lip at `lip`, `wide` across `ex`, thrown out along `inn` and down `down` m. UV: across, metres along; UV2.x: its width.
static func pour(st: SurfaceTool, lip: Vector3, ex: Vector3, inn: Vector3, wide: float, down: float, tone: float, throw := 0.45) -> void:
	var n := 7 if down < 6.0 else 10
	var last := []
	for i in n + 1:
		var t := float(i) / n
		var p := lip + Vector3.DOWN * down * t * t + inn * throw * t
		var ww := wide * (1.0 + 0.18 * t) * 0.5
		var row := [p - ex * ww, p + ex * ww, down * t * t + throw * t]
		if i > 0:
			for x: Array in [[last[0], 0.0, last[2]], [last[1], 1.0, last[2]], [row[1], 1.0, row[2]], [last[0], 0.0, last[2]], [row[1], 1.0, row[2]], [row[0], 0.0, row[2]]]:
				st.set_normal(inn)
				st.set_color(FOAM * tone)
				st.set_uv(Vector2(x[1], x[2]))
				st.set_uv2(Vector2(wide, 1.0))
				st.add_vertex(x[0])
		last = row


## A sheet of still water: corners in order. UV: metres along the way it runs, and across.
static func pool(st: SurfaceTool, a: Vector3, e: Vector3, f: Vector3, g: Vector3) -> void:
	var l := a.distance_to(e)
	var w := a.distance_to(g)
	for x: Array in [[a, 0.0, 0.0], [e, l, 0.0], [f, l, w], [a, 0.0, 0.0], [f, l, w], [g, 0.0, w]]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x[1], x[2]))
		st.add_vertex(x[0])


## Everything that waits for the finished floor (RuinLook.dress): water, sluices, what grows.
static func furnish(b: RuinBuilder, g: RuinGraph, space: PhysicsDirectSpaceState3D) -> void:
	for i in g.spaces.size():
		var s: Dictionary = g.spaces[i]
		if (s.poly as PackedVector2Array).size() < 3:
			continue
		var grp := "s%d" % i
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([g.rng.seed, grp, "water"])
		var room := {"b": b, "s": s, "grp": grp, "rng": rng, "space": space, "y": float(s.center.y), "wet": [],
				"laid": {"laid": b.laid, "grp": grp, "y": float(s.center.y), "rng": rng}, "fall": SurfaceTool.new(), "still": SurfaceTool.new(), "iron": SurfaceTool.new(), "leaf": {}}
		for k: String in ["fall", "still", "iron"]:
			(room[k] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		b._group = grp
		if String(s.kind) in ["nave", "great", "chasm"]:
			_gutters(room)
		for w in b.windows:
			if w.group == grp:
				_overflow(room, w)
		for h in b.sky_holes:
			if h.group == grp:
				_leak(room, h)
		_grow(room)
		for k: Array in [["fall", falling()], ["still", water()], ["iron", rust()]]:
			var st: SurfaceTool = room[k[0]]
			if st.commit_to_arrays()[Mesh.ARRAY_VERTEX] != null and not (st.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
				show(b, st, k[1], k[0] == "iron", grp)
		_plant(b, room.leaf, grp)
	commit(b)


## The floor right under p, if it is the room's own (level with `y`) and nothing stands there: else NAN.
static func _bare(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.9, p + Vector3.DOWN * 0.4, 1))
	return not hit.is_empty() and absf((hit.position as Vector3).y - p.y) < 0.05 and (hit.normal as Vector3).y > 0.95


static func _door_near(s: Dictionary, p: Vector3, r: float) -> bool:
	return s.doors.any(func(d: Dictionary) -> bool: return Vector2(d.pos.x - p.x, d.pos.z - p.z).length() < r and absf(float(d.pos.y) - p.y) < 3.0)


## A shallow channel along the foot of a long room's side walls, water in it, a low kerb of stones, fed by small conduits in the wall.
static func _gutters(room: Dictionary) -> void:
	var s: Dictionary = room.s
	var rng: RandomNumberGenerator = room.rng
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	var ac := ax.cross(Vector3.UP)
	var hl := float(s.length) * 0.5
	var hw := float(s.width) * 0.5
	for side: float in [-1.0, 1.0]:
		var inn := -ac * side
		var wall := c + ac * side * hw
		var n := int((hl * 2.0 - 1.0) / 0.6)
		var run := []
		var spout := rng.randf_range(2.0, 5.0)
		for k in n + 1:
			var p := wall + ax * (-hl + 0.5 + (k + 0.5) * 0.6)
			var ok: bool = k < n and not _door_near(s, p, 2.7) and _bare(room.space, p + inn * 0.35) and _bare(room.space, p + inn * (GUTTER + 0.05))
			if ok:
				run.append(p)
				continue
			if run.size() > 5:
				var a: Vector3 = run[0] - ax * 0.3
				var e: Vector3 = run[-1] + ax * 0.3
				pool(room.still, a + Vector3.UP * 0.03, e + Vector3.UP * 0.03, e + inn * GUTTER + Vector3.UP * 0.03, a + inn * GUTTER + Vector3.UP * 0.03)
				(room.wet as Array).append([a + inn * GUTTER * 0.5, e + inn * GUTTER * 0.5, GUTTER * 0.5])
				_kerb(room, a + inn * (GUTTER + 0.1), e + inn * (GUTTER + 0.1), inn)
				var u := spout
				while u < a.distance_to(e) - 1.2:
					_spout(room, a + ax * u, ax, inn)
					u += rng.randf_range(6.5, 11.0)
				if rng.randf() < 0.75 and a.distance_to(e) > 8.0:
					_sluice(room, a + ax * rng.randf_range(0.35, 0.65) * a.distance_to(e), ax, inn)
			run = []


## A row of low stones from a to e.
static func _kerb(room: Dictionary, a: Vector3, e: Vector3, inn: Vector3) -> void:
	var rng: RandomNumberGenerator = room.rng
	var ex := (e - a).normalized()
	var len := a.distance_to(e)
	var u := 0.0
	while u < len - 0.2:
		var l := minf(rng.randf_range(0.7, 1.5), len - u)
		if rng.randf() > 0.08:
			put(room.laid, a + ex * (u + l * 0.5) + Vector3.UP * rng.randf_range(-0.05, 0.0), Basis(ex, Vector3.UP, ex.cross(Vector3.UP)) * Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), Vector3(l - 0.04, 0.34, 0.36), false, "step")
		u += l


## A small barred conduit in the wall at `p` (its foot), over head height, running into the channel under it.
static func _spout(room: Dictionary, p: Vector3, ex: Vector3, inn: Vector3) -> void:
	var b: RuinBuilder = room.b
	var rng: RandomNumberGenerator = room.rng
	var r := rng.randf_range(0.42, 0.62)
	var c := p + Vector3.UP * rng.randf_range(3.3, 4.0)
	for l: Array in b.lamps.get(room.grp, []):
		if ((l[0] as Transform3D).origin - c).length() < 2.2:
			return
	var hit := (room.space as PhysicsDirectSpaceState3D).intersect_ray(PhysicsRayQueryParameters3D.create(c + inn * 1.6, c - inn * 0.4, 1))
	if hit.is_empty() or absf(((hit.position as Vector3) - p).dot(inn)) > 0.12:
		return                                               # (a gallery or a pier in the way)
	var flat := Basis(Vector3.UP.cross(inn), Vector3.UP, inn)
	put(room.laid, c + Vector3.UP * (r + 0.2) + inn * 0.16, flat, Vector3(r * 2.0 + 1.1, 0.46, 0.95), false)
	put(room.laid, c - Vector3.UP * (r * 0.72 + 0.2) + inn * 0.26, flat, Vector3(r * 2.0 + 0.8, 0.42, 1.05), false)
	for sd: float in [-1.0, 1.0]:
		put(room.laid, c + ex * sd * (r + 0.2) + Vector3.UP * r * 0.14 + inn * 0.14, flat, Vector3(0.44, r * 1.75, 0.85), false)
	var dark := SurfaceTool.new()
	dark.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		dark.set_normal(inn)
		dark.set_color(Color.BLACK)
		dark.add_vertex(c + inn * 0.21 + (ex * a.x + Vector3.UP * a.y) * (r + 0.05))
	show(b, dark, _black(), false, room.grp)
	for k in 3:
		var x := ex * (k - 1) * r * 0.6 + inn * 0.4
		RuinHeights.beam(room.iron, c + x - Vector3.UP * r * 0.8, c + x + Vector3.UP * (r + 0.05), Vector2(0.06, 0.06))
	var lip := c + inn * 0.76 - Vector3.UP * r * 0.68
	var down := lip.y - p.y - 0.03
	for k in 2:
		pour(room.fall, lip + inn * 0.05 * k + ex * rng.randf_range(-0.1, 0.1), ex, inn, r * (1.25 if k == 0 else 0.7), down, 0.7 + 0.2 * k, 0.16 + 0.05 * k)
	_splash(room, Vector3(lip.x, p.y, lip.z) + inn * 0.2, r * 1.1)


static func _black() -> StandardMaterial3D:
	if not _stuff.has("black"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.006, 0.012, 0.01)
		m.roughness = 1.0
		m.metallic_specular = 0.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_stuff["black"] = m
	return _stuff["black"]


## Where falling water lands: foam running out from it in a low ring `r` wide.
static func _splash(room: Dictionary, at: Vector3, r: float) -> void:
	var st: SurfaceTool = room.fall
	var n := 14
	for k in n:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / n)
		var e := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / n)
		var u := Vector2(float(k) / n, float(k + 1) / n) * 0.5 + Vector2.ONE * 0.25      # (clear of the shader's ragged edges)
		for x: Array in [[a * 0.12, 0.16, u.x, 0.0], [e * 0.12, 0.16, u.y, 0.0], [e, 0.035, u.y, r], [a * 0.12, 0.16, u.x, 0.0], [e, 0.035, u.y, r], [a, 0.035, u.x, r]]:
			st.set_normal(Vector3.UP)
			st.set_color(FOAM * (0.9 if float(x[3]) == 0.0 else 0.15))
			st.set_uv(Vector2(x[2], float(x[3])))
			st.set_uv2(Vector2(TAU * r, 1.0))
			st.add_vertex(at + (x[0] as Vector3) * r + Vector3.UP * float(x[1]))


## A sluice over the channel at p: two posts and a beam, its gate half up, the wheel that raised it. Solid.
static func _sluice(room: Dictionary, p: Vector3, ex: Vector3, inn: Vector3) -> void:
	var b: RuinBuilder = room.b
	for l: Array in b.lamps.get(room.grp, []):
		if Vector2((l[0] as Transform3D).origin.x - p.x, (l[0] as Transform3D).origin.z - p.z).length() < 1.8:
			return
	var box := BoxShape3D.new()
	box.size = Vector3(1.7, 3.4, 1.2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	q.transform = Transform3D(Basis(inn, Vector3.UP, inn.cross(Vector3.UP)), p + inn * 1.0 + Vector3.UP * 2.0)
	if not (room.space as PhysicsDirectSpaceState3D).intersect_shape(q, 1).is_empty():
		return
	var st: SurfaceTool = room.iron
	var at := func(x: float, y: float, z: float) -> Vector3: return p + inn * x + Vector3.UP * y + ex * z
	for x: float in [0.12, 1.42]:
		RuinHeights.beam(st, at.call(x, -0.1, 0.0), at.call(x, 2.75, 0.0), Vector2(0.17, 0.2))
	RuinHeights.beam(st, at.call(-0.1, 2.68, 0.0), at.call(1.62, 2.68, 0.0), Vector2(0.24, 0.24))
	for k in 4:                                              # the gate: old planks strapped with iron
		RuinHeights.beam(st, at.call(0.3 + k * 0.31, 0.75, 0.0), at.call(0.3 + k * 0.31, 2.2, 0.0), Vector2(0.07, 0.29))
	for y: float in [0.95, 2.0]:
		RuinHeights.beam(st, at.call(0.16, y, 0.06), at.call(1.38, y, 0.06), Vector2(0.06, 0.12))
	RuinHeights.beam(st, at.call(0.77, 2.2, 0.0), at.call(0.77, 3.5, 0.0), Vector2(0.09, 0.09))
	for k in 14:
		var a := TAU * k / 14.0
		var e := TAU * (k + 1) / 14.0
		RuinHeights.beam(st, at.call(0.77 + cos(a) * 0.48, 3.35 + sin(a) * 0.48, 0.16), at.call(0.77 + cos(e) * 0.48, 3.35 + sin(e) * 0.48, 0.16), Vector2(0.07, 0.07))
		if k < 3:
			var o := PI * k / 3.0 + 0.3
			RuinHeights.beam(st, at.call(0.77 - cos(o) * 0.47, 3.35 - sin(o) * 0.47, 0.16), at.call(0.77 + cos(o) * 0.47, 3.35 + sin(o) * 0.47, 0.16), Vector2(0.045, 0.05))
	var hard := BoxShape3D.new()
	hard.size = Vector3(1.65, 3.0, 0.3)
	var cs := CollisionShape3D.new()
	cs.shape = hard
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(cs)
	b.solid.add_child(body)
	body.global_transform = Transform3D(Basis(inn, Vector3.UP, inn.cross(Vector3.UP)), p + inn * 0.75 + Vector3.UP * 1.5)
	b.nospawn.append([Vector2(p.x + inn.x, p.z + inn.z), 1.8])


## What runs out of a great conduit's mouth, down the wall to whatever is under it.
static func _overflow(room: Dictionary, w: Dictionary) -> void:
	var rng: RandomNumberGenerator = room.rng
	var inn := -Vector3(w.out)
	var ex := Vector3.UP.cross(inn)
	var r := float(w.tall) * 0.5
	var lip := Vector3(w.at) + inn * 1.12 - Vector3.UP * (r * CUT - 0.06)
	for d: Dictionary in room.s.doors:                       # (not over a doorway)
		if absf((Vector3(d.pos) - lip).dot(ex)) < 3.2 and absf((Vector3(d.pos) - lip).dot(inn)) < 2.0:
			return
	var hit := (room.space as PhysicsDirectSpaceState3D).intersect_ray(PhysicsRayQueryParameters3D.create(lip + inn * 0.35 + Vector3.DOWN * 1.3, lip + inn * 0.35 + Vector3.DOWN * 40.0, 1))
	if hit.is_empty():
		return
	var foot: Vector3 = hit.position
	var down := lip.y - foot.y
	var wide := r * rng.randf_range(0.5, 0.8)
	for k in 3:
		pour(room.fall, lip + inn * 0.06 * k + Vector3.UP * 0.12 + ex * rng.randf_range(-0.3, 0.3) * r, ex, inn, wide * [1.0, 0.55, 0.3][k], down + 0.1, [0.8, 1.05, 1.3][k], 0.4 + 0.1 * k)
	if (hit.normal as Vector3).y < 0.9:
		return
	var o := Vector3(lip.x, foot.y + 0.03, lip.z) - inn * 1.1
	var half := wide * 0.5 + r * 0.35 + 0.5
	pool(room.still, o - ex * half, o + ex * half, o + ex * half + inn * 2.2, o - ex * half + inn * 2.2)
	(room.wet as Array).append([o - ex * half + inn * 1.1, o + ex * half + inn * 1.1, 1.1])
	_kerb(room, o - ex * half + inn * 2.25 - Vector3.UP * 0.03, o + ex * half + inn * 2.25 - Vector3.UP * 0.03, inn)
	for k in 3:
		_splash(room, foot + inn * 0.1 + ex * (k - 1) * wide * 0.35, wide * 0.3)


## Water falling in through a hole in the roof, onto the floor under it.
static func _leak(room: Dictionary, h: Dictionary) -> void:
	var rng: RandomNumberGenerator = room.rng
	var out := Vector3(h.out)
	var side := out.cross(Vector3.UP)
	var from := Vector3(h.at) - out * 0.5 + side * rng.randf_range(-0.5, 0.5) * float((h.half as Vector2).x)
	var hit := (room.space as PhysicsDirectSpaceState3D).intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.DOWN * 0.8, from + Vector3.DOWN * 60.0, 1))
	var ends := from.y - (hit.position as Vector3).y if not hit.is_empty() else 40.0
	for k in 3:
		var ex := side.rotated(Vector3.UP, PI * k / 3.0)
		pour(room.fall, from + Vector3.UP * 2.0, ex, ex.cross(Vector3.UP), 0.55, ends + 2.0, 1.0, 0.0)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.9:
		return
	var at: Vector3 = hit.position
	var st: SurfaceTool = room.still
	var ring := []
	for k in 16:                                             # a puddle, no further than the floor is level
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 16)
		var far := 0.3
		while far < 1.9 * (0.7 + 0.3 * sin(k * 1.7 + at.x)) and _bare(room.space, at + way * (far + 0.2)):
			far += 0.2
		ring.append(at + way * far + Vector3.UP * 0.02)
	for k in 16:
		for p: Vector3 in [at + Vector3.UP * 0.02, ring[k], ring[(k + 1) % 16]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x, p.z))
			st.add_vertex(p)
	(room.wet as Array).append([at, at, 1.4])
	_splash(room, at, 0.7)


# ---------------- what grows ----------------

static func _tri(st: SurfaceTool, p: Array, n: Vector3, c: Array) -> void:
	for i in 3:
		st.set_normal(n)
		st.set_color(c[i])
		st.add_vertex(p[i])


static func _blade(st: SurfaceTool, foot: Vector3, out: Vector3, tall: float, wide: float, bend: float, c0: Color, c1: Color, n: int) -> void:
	var side := out.cross(Vector3.UP).normalized()
	var nr := (Vector3.UP * 0.6 - out * 0.8).normalized()
	var last := []
	for i in n + 1:
		var t := float(i) / n
		var p := foot + Vector3.UP * tall * (t - bend * 0.35 * t * t * t) + out * tall * bend * t * t
		var hw := wide * (0.35 + 1.5 * t) * (1.0 - pow(t, 3.0)) * 0.7
		var row := [p - side * hw, p + side * hw, c0.lerp(c1, t)]
		if i > 0:
			_tri(st, [last[0], last[1], row[1]], nr, [last[2], last[2], row[2]])
			_tri(st, [last[0], row[1], row[0]], nr, [last[2], row[2], row[2]])
		last = row


static func _leaf(st: SurfaceTool, at: Vector3, out: Vector3, up: Vector3, size: float, c: Color) -> void:
	var side := out.cross(up).normalized()
	for s: float in [-1.0, 1.0]:                             # two halves, folded on the rib
		var e := at + side * s * size * 0.46 + up * size * 0.32 + out * size * 0.16
		var n := (out - side * s * 0.35).normalized()
		_tri(st, [at, e, at + up * size], n, [c * 0.6, c, c])


## Plants 1 m tall, a few of each: "reed", "grass", "clump" (ivy on a mound 1 m wide, facing up), "strand" (a stem hanging 1 m, leaves down it).
static func _green(kind: String, k: int) -> ArrayMesh:
	var key := "%s%d" % [kind, k]
	if _shapes.has(key):
		return _shapes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"reed":
			for i in rng.randi_range(8, 12):
				var a := rng.randf() * TAU
				var o := Vector3(cos(a), 0, sin(a))
				var tip := Color(0.2, 0.28, 0.1) if rng.randf() < 0.8 else Color(0.34, 0.2, 0.08)
				_blade(st, o * rng.randf_range(0.02, 0.16), o, rng.randf_range(0.45, 1.0), rng.randf_range(0.018, 0.034), rng.randf_range(0.1, 0.75), Color(0.022, 0.034, 0.018), tip, 5)
		"grass":
			for i in 18:
				var a := rng.randf() * TAU
				var o := Vector3(cos(a), 0, sin(a))
				_blade(st, o * rng.randf_range(0.02, 0.4), o, rng.randf_range(0.3, 1.0), 0.018, rng.randf_range(0.1, 0.6), Color(0.022, 0.034, 0.016), Color(0.18, 0.25, 0.08) * rng.randf_range(0.7, 1.4), 2)
		"clump":
			for i in 60:
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf()) * 0.55
				var p := Vector3(cos(a) * r, rng.randf_range(0.03, 0.34) * (1.0 - r * 1.3), sin(a) * r)
				var o := (Vector3(cos(a), 0, sin(a)) * r * 1.6 + Vector3.UP).normalized()
				_leaf(st, p, o, o.cross(Vector3(sin(i * 2.1), 0.2, cos(i * 2.1))).normalized(), rng.randf_range(0.08, 0.16), Color(0.1, 0.19, 0.05).lerp(Color(0.2, 0.3, 0.07), rng.randf()))
		"strand":
			var ph := rng.randf() * TAU
			var on := func(t: float) -> Vector3: return Vector3(sin(t * 5.0 + ph) * 0.05, -t, cos(t * 4.0 + ph) * 0.05)
			for i in 13:
				var t := i / 13.0
				var p: Vector3 = on.call(t)
				var q: Vector3 = on.call(t + 0.077)
				var stem := Color(0.05, 0.05, 0.025)
				_tri(st, [p, p + Vector3(0.008, 0, 0), q], Vector3.BACK, [stem, stem, stem])
				for s: float in [-1.0, 1.0]:
					if rng.randf() < 0.8:
						var a := rng.randf() * TAU
						_leaf(st, p, Vector3(cos(a), 0.4, sin(a)).normalized(), Vector3(cos(a + 1.6 * s) * 0.6, -0.8, sin(a + 1.6 * s) * 0.6).normalized(), rng.randf_range(0.05, 0.1), Color(0.09, 0.17, 0.045).lerp(Color(0.18, 0.27, 0.06), rng.randf()))
	_shapes[key] = st.commit()
	return _shapes[key]


static func leaves() -> ShaderMaterial:
	if not _stuff.has("leaf"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/world/works_leaf.gdshader")
		_stuff["leaf"] = m
	return _stuff["leaf"]


static func _plant(b: RuinBuilder, all: Dictionary, grp: String) -> void:
	for key: String in all:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _green(key.left(-1), int(key.right(1)))
		mm.instance_count = all[key].size()
		for i in all[key].size():
			mm.set_instance_transform(i, all[key][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = leaves()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.roof.add_child(mmi)
		b.details.get_or_add(grp, []).append(mmi)


static func _sprout(room: Dictionary, kind: String, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var rng: RandomNumberGenerator = room.rng
	(room.leaf as Dictionary).get_or_add("%s%d" % [kind, rng.randi() % 4], []).append(Transform3D((turn * Basis(Vector3.UP, rng.randf() * TAU)).scaled_local(size), at))


## Reeds by the water and along the walls, grass in patches, ivy where water runs down stone, stems hanging in at every mouth.
static func _grow(room: Dictionary) -> void:
	var b: RuinBuilder = room.b
	var s: Dictionary = room.s
	var rng: RandomNumberGenerator = room.rng
	var space: PhysicsDirectSpaceState3D = room.space
	var poly: PackedVector2Array = s.poly
	var y: float = room.y
	var ns := FastNoiseLite.new()
	ns.seed = b.g.rng.seed % 1000
	ns.frequency = 0.16
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	for _k in int((hi.x - lo.x) * (hi.y - lo.y) * 4.2):
		var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		var patch := ns.get_noise_2d(p.x, p.y)
		if not Geometry2D.is_point_in_polygon(p, poly):
			continue
		var near := clampf(1.0 - RuinLook._from_wall(poly, p) / 3.0, 0.0, 1.0)
		if patch + near * 0.75 < 0.3:
			continue
		var p3 := Vector3(p.x, y, p.y)
		var wet := false
		for w: Array in room.wet:
			var d := Geometry3D.get_closest_point_to_segment(p3, w[0], w[1]).distance_to(p3)
			wet = wet or d < float(w[2]) - 0.1
		if wet and rng.randf() < 0.86:
			continue
		var gy := RuinLook._ground(space, p, y)
		if not is_finite(gy):
			continue
		var way: bool = _door_near(s, p3, 2.6)               # (nothing tall to look or walk through in a doorway)
		if way and rng.randf() < 0.6:
			continue
		var tall := rng.randf_range(0.32, 0.6) + (0.85 * near * rng.randf() if not way else -0.15)
		if rng.randf() < 0.18 + near * 0.12:
			_sprout(room, "clump", Vector3(p.x, gy, p.y), Vector3.ONE * rng.randf_range(0.5, 1.1))
		else:
			_sprout(room, "reed" if wet or not way and rng.randf() < 0.1 + near * 0.75 else "grass", Vector3(p.x, gy - 0.02, p.y), Vector3.ONE * tall * (1.35 if wet else 1.0))
	_creep(room)
	for w in b.windows:
		if w.group != room.grp:
			continue
		var inn := -Vector3(w.out)
		var ex := Vector3.UP.cross(inn)
		var r := float(w.tall) * 0.5
		var c := Vector3(w.at)
		for k in int(r * 13.0):                              # round it: mats of leaves, stems hanging in from its upper half
			var a := rng.randf_range(-0.6, PI + 0.6)
			var way := ex * cos(a) + Vector3.UP * sin(a)
			var p := c + way * (r + rng.randf_range(0.0, 1.3)) + inn * rng.randf_range(0.75, 1.0)
			_sprout(room, "clump", p, Vector3.ONE * rng.randf_range(0.7, 1.5), Basis(ex, 1.25))
			if sin(a) > 0.25:
				var l := rng.randf_range(0.5, 1.3) + r * 0.5 * pow(rng.randf(), 3.0)
				_sprout(room, "strand", c + way * r * 0.99 + inn * rng.randf_range(0.2, 0.95), Vector3(1.0 + l * 0.35, l, 1.0 + l * 0.35))
		var bark := SurfaceTool.new()
		bark.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in int(r * 5.0):                               # bare roots looped across its top, and down either side
			var a := rng.randf_range(0.35, PI - 0.35)
			var e := clampf(a + rng.randf_range(-1.0, 1.0), 0.15, PI - 0.15)
			var z := rng.randf_range(0.3, 1.0)
			var p0 := c + (ex * cos(a) + Vector3.UP * sin(a)) * r + inn * z
			var p1 := c + (ex * cos(e) + Vector3.UP * sin(e)) * r + inn * (z + rng.randf_range(-0.2, 0.2))
			var sag := (rng.randf_range(0.05, 0.14) + absf(a - e) * 0.13) * r
			var pts := PackedVector3Array()
			for i in 12:
				var t := i / 11.0
				pts.append(p0.lerp(p1, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t) + ex * 0.04 * sin(i * 2.3 + a * 9.0))
			RuinHeights.stem(bark, pts, 0.02 + 0.06 * pow(rng.randf(), 2.0), 0.014, Color(0.06, 0.045, 0.028))
		for k in int(r * 4.0):
			var x := (r + rng.randf_range(0.2, 2.6)) * (1.0 if k % 2 == 0 else -1.0)
			_root(bark, rng, c + ex * x + Vector3.UP * r * rng.randf_range(0.2, 1.5) + inn * (0.26 if absf(x) > r + 1.1 else 1.0), ex, r * rng.randf_range(0.8, 1.9), rng.randf_range(0.035, 0.09), 1)
		show(b, bark, bark_mat(), false, room.grp)


## Up the walls: roots that split the stones, stems hanging from where they come through, a few stones shaken loose at their foot.
static func _creep(room: Dictionary) -> void:
	var b: RuinBuilder = room.b
	var s: Dictionary = room.s
	var rng: RandomNumberGenerator = room.rng
	var space: PhysicsDirectSpaceState3D = room.space
	var poly: PackedVector2Array = s.poly
	var mid := Vector2(s.center.x, s.center.z)
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in poly.size():
		var a := poly[k]
		var e := poly[(k + 1) % poly.size()]
		var inn := (e - a).orthogonal().normalized()
		if inn.dot(mid - a) < 0.0:
			inn = -inn
		var n3 := Vector3(inn.x, 0, inn.y)
		var u := rng.randf_range(0.0, 3.0)
		while u < a.distance_to(e):
			var p := a.move_toward(e, u)
			u += rng.randf_range(1.2, 4.2)
			var up := rng.randf_range(2.4, 9.0)
			var from := Vector3(p.x, room.y + up, p.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + n3 * 1.8, from - n3 * 1.0, 1))
			if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.35 or _door_near(s, Vector3(p.x, s.doors[0].pos.y, p.y) if not s.doors.is_empty() else from, 2.4):
				continue
			var out := Vector3(hit.normal.x, 0, hit.normal.z).normalized()
			var ex := Vector3.UP.cross(out)
			var at: Vector3 = hit.position + out * 0.17
			for q in rng.randi_range(1, 4):
				_root(bark, rng, at + ex * rng.randf_range(-0.5, 0.5) + Vector3.UP * rng.randf_range(-0.6, 0.6), ex, minf(up - 0.2, rng.randf_range(1.6, 6.5)), rng.randf_range(0.02, 0.075), 2)
			if rng.randf() < 0.6:
				for q in rng.randi_range(2, 6):
					_sprout(room, "clump", at + ex * rng.randf_range(-0.7, 0.7) + Vector3.UP * rng.randf_range(-0.5, 0.5) - out * 0.06, Vector3.ONE * rng.randf_range(0.5, 1.2), Basis(ex, 1.35))
				for q in rng.randi_range(2, 7):
					var l := rng.randf_range(0.5, 1.9)
					_sprout(room, "strand", at + ex * rng.randf_range(-0.7, 0.7) + Vector3.UP * rng.randf_range(-0.3, 0.3) + out * 0.04, Vector3(1.0 + l * 0.3, l, 1.0 + l * 0.3))
			for q in rng.randi_range(0, 4):                          # (too low to stumble over)
				var o := Vector2(p.x, p.y) + (e - a).normalized() * rng.randf_range(-0.8, 0.8) + inn * rng.randf_range(0.2, 0.75)
				var gy := RuinLook._ground(space, o, room.y)
				if is_finite(gy):
					var size := Vector3(rng.randf_range(0.35, 0.75), rng.randf_range(0.28, 0.42), rng.randf_range(0.3, 0.6))
					put(room.laid, Vector3(o.x, gy + size.y * 0.12, o.y), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), size, false, "rock")
	if not (bark.commit_to_arrays()[Mesh.ARRAY_VERTEX] is PackedVector3Array):
		return
	show(b, bark, bark_mat(), false, room.grp)


## A root creeping down a wall from p, `len` m, forking.
static func _root(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, ex: Vector3, len: float, r: float, forks: int) -> void:
	var pts := PackedVector3Array([p])
	var turn := rng.randf_range(-0.6, 0.6)
	var n := int(len / 0.28)
	if n < 3:
		return
	for i in n:
		turn = clampf(turn + rng.randf_range(-0.55, 0.55), -1.1, 1.1)
		p += (Vector3.DOWN + ex * turn * 0.6).normalized() * 0.28
		pts.append(p)
		if forks > 0 and i > 2 and rng.randf() < 0.16:
			_root(st, rng, p, ex, len * (1.0 - float(i) / n) * 0.8, r * 0.6, forks - 1)
	RuinHeights.stem(st, pts, r, r * 0.3, Color(0.085, 0.055, 0.034) if rng.randf() < 0.45 else Color(0.045, 0.038, 0.026))


static func bark_mat() -> StandardMaterial3D:
	if not _stuff.has("bark"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(2.6, 2.6, 2.6)
		m.albedo_texture = load("res://assets/textures/ruin/rock_Rock030.png")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.3
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.roughness = 0.8
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_stuff["bark"] = m
	return _stuff["bark"]
