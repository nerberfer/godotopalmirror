extends RefCounted
class_name RuinHeights
## The upper half of a ruin's rooms, after Noah's pictures (Dec 24 2026; Drayton: "the top half of the rooms feel very different
## from the photos"): vaults of big squared slabs on heavy ribs, square piers carrying round arches with a railed gallery over
## the aisles, a stone bridge across, a hole broken through the vault's side with timbers left in it, and what hangs from it all.
## Only built when RuinBuilder.heights is on. Vaults and what hangs from them go outside the navigation region (RuinBuilder.roof).

const COURSE := 0.95             # a wall slab course (m)
const PIER := 1.1                # a square pier's shaft
const RIB := Vector2(1.05, 0.62) # a vault rib: across, deep
const K := 0.54                  # arches a touch off round
const SHELL := 0.55              # a vault's thickness, seen round a hole
const DECK := 0.42
const TOP := Color(1.0, 1.0, 1.0)
# as grand as the pictures (Drayton, Dec 24 2026): rooms higher than they are wide. Kind -> its height (the walls end at 0.62 of it)
const TALL := {"great": 33.5, "chasm": 31.0, "rotunda": 23.0}
const LOFTY := ["dune_bowl", "fallen_arches", "island", "crossing", "giant", "colonnade"]    # (their roofs are RuinSandstone._shell's)
const OVER_DECK := 6.6           # a nave's walls over its galleries
const CHANDELIER_UP := 3.0       # chandeliers hang this much higher, clear of a terrace or mezzanine under them

static var _iron: ArrayMesh = null
static var _rag_mat: StandardMaterial3D = null
static var _bark: StandardMaterial3D = null


# ---------------- stone ----------------

static func face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, core: Vector3, col: Color, lit := Vector3.ZERO) -> void:      # (lit: the way it takes light from, if not its own)
	var n := (b - a).cross(c - a) + (c - a).cross(d - a)
	if n.length_squared() < 1e-9:
		return
	n = n.normalized()
	var q := [a, b, c, a, c, d]
	if n.dot((a + b + c + d) * 0.25 - core) < 0.0:
		n = -n
	else:
		q = [a, c, b, a, d, c]
	if lit != Vector3.ZERO:
		n = lit
	for p: Vector3 in q:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(p)


## The points of an arch's underside, from one foot to the other: x across, y up.
static func arch_path(span: float, rise: float, y: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var natural := RuinBuilder.arch_pt(0.5, span, K).y
	for i in n + 1:
		var p := RuinBuilder.arch_pt(float(i) / n, span, K)
		out.append(Vector2(p.x, y + p.y * rise / natural))
	return out


static func _outward(path: PackedVector2Array, i: int) -> Vector2:
	var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
	return Vector2(-t.y, t.x)


## An arch of separate stones: `path` is its underside in the plane of `ex` and up, `across` its width's direction.
## Its lower edges are cut back (`ch`), so a light catches them. from / to: which stones still stand.
static func stones(b: RuinBuilder, rng: RandomNumberGenerator, o: Vector3, ex: Vector3, across: Vector3, path: PackedVector2Array, width: float, depth: float, ch: float = 0.13, from: int = 0, to: int = 999, solid := true) -> void:
	var st := b._s("slab")
	if b.works:
		RuinWorks.voussoirs(b, st.get_meta("works"), o, ex, across, path, width, depth, from, to, solid)
		return
	var hull := b._s("hull")
	for i in range(maxi(from, 0), mini(to, path.size() - 1)):
		var out := rng.randf_range(-0.025, 0.03)
		var w := width * 0.5 + rng.randf_range(-0.02, 0.025)
		var ends := []
		for e in 2:
			var p := path[i + e]
			var n := _outward(path, i + e)
			var ring := []
			for q in [[-w, depth], [-w, ch], [-w + ch, 0.0], [w - ch, 0.0], [w, ch], [w, depth]]:
				var at := p + n * (float(q[1]) + out)
				ring.append(o + ex * at.x + Vector3.UP * at.y + across * float(q[0]))
			ends.append(ring)
		if solid:                                     # (its two sides and what faces the room, plain)
			for k in [[0, 2], [2, 3], [3, 5]]:
				_flat_quad(hull, ends[0][k[0]], ends[0][k[1]], ends[1][k[1]], ends[1][k[0]])
		var core := Vector3.ZERO
		for v: Vector3 in ends[0] + ends[1]:
			core += v / 12.0
		var tone := rng.randf_range(0.72, 1.0)
		for k in 5:
			var shade: float = [0.85, 1.0, 0.72, 1.0, 0.85][k] * tone
			face(st, ends[0][k], ends[0][k + 1], ends[1][k + 1], ends[1][k], core, Color(shade, shade, shade))
		for e in 2:
			var r: Array = ends[e]
			var c := Color(0.5, 0.5, 0.5) * tone
			face(st, r[0], r[1], r[4], r[5], core, c)
			face(st, r[1], r[2], r[3], r[4], core, c)


## The wall over an arch, up to `top`, seen from both sides (`half`: from the arch's plane to each face).
static func spandrel(b: RuinBuilder, o: Vector3, ex: Vector3, across: Vector3, path: PackedVector2Array, depth: float, reach: float, top: float, half: float) -> void:
	var st := b._s("rib")
	var pts := PackedVector2Array([Vector2(-reach, path[0].y)])
	for i in path.size():
		var p := path[i] + _outward(path, i) * depth * 0.8
		if p.x > pts[-1].x + 0.02 and p.x < reach:
			pts.append(p)
	pts.append(Vector2(reach, path[-1].y))
	if b.works:                                           # (stones laid over it, either side)
		var over := func(u: float) -> float:
			for i in path.size() - 1:
				if u - reach >= path[i].x and u - reach <= path[i + 1].x:
					return lerpf(path[i].y, path[i + 1].y, (u - reach - path[i].x) / maxf(path[i + 1].x - path[i].x, 0.001)) + depth
			return path[0].y - 0.3
		for sd: float in [-1.0, 1.0]:
			RuinWorks.courses(RuinWorks.hand(b), o + across * half * sd - ex * reach, ex, across * sd, reach * 2.0, path[0].y, top, [], [], over)
	for i in pts.size() - 1:
		var lo0 := pts[i].y
		var lo1 := pts[i + 1].y
		for sd: float in [-1.0, 1.0]:
			var f := o + across * half * sd
			RuinBuilder.quad_out(st, f + ex * pts[i].x + Vector3.UP * minf(lo0, top), f + ex * pts[i + 1].x + Vector3.UP * minf(lo1, top),
					f + ex * pts[i + 1].x + Vector3.UP * top, f + ex * pts[i].x + Vector3.UP * top, o + Vector3.UP * top)


## One block. What you can bump into or stand on goes in `into` (RuinBuilder._bodies) as a plain box.
static func block(st: SurfaceTool, at: Vector3, ex: Vector3, size: Vector3, into: Array = []) -> void:
	into.append(RuinBlocks.block(st, Transform3D(Basis(ex, Vector3.UP, ex.cross(Vector3.UP)), at), size))


static func _flat_quad(st: SurfaceTool, a: Vector3, e: Vector3, f: Vector3, g: Vector3) -> void:
	for v: Vector3 in [a, e, f, a, f, g]:
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.add_vertex(v)


## A heavy square pier: plinth, a shaft of big blocks with raised corners and a belt, and a stepped capital.
static func pier(b: RuinBuilder, at: Vector3, top: float, broken: bool, yaw: float) -> void:
	if b.works:
		RuinWorks.pier(b, at, top, broken, yaw)
		return
	var st := b._s("mass")
	var rng := b.look_rng
	var ex := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var ez := ex.cross(Vector3.UP)
	var end := maxf(top - 1.2, 0.9) if broken else top - 0.72
	block(st, at + Vector3.UP * 0.3, ex, Vector3(1.62, 0.6, 1.62))
	block(st, at + Vector3.UP * 0.7, ex, Vector3(1.38, 0.2, 1.38))
	var y := 0.8
	while y < end - 0.05:
		var h := minf(rng.randf_range(0.7, 1.05), end - y)
		if end - y - h < 0.35:
			h = end - y
		var o := Vector3(rng.randf_range(-0.015, 0.015), 0, rng.randf_range(-0.015, 0.015))
		block(st, at + o + Vector3.UP * (y + h * 0.5), ex, Vector3(PIER - 0.1, h - 0.012, PIER - 0.1))
		for cx: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				if rng.randf() < 0.06:
					continue                              # (a corner knocked off)
				block(st, at + o + ex * cx * (PIER * 0.5 - 0.12) + ez * cz * (PIER * 0.5 - 0.12) + Vector3.UP * (y + h * 0.5), ex, Vector3(0.26, h - 0.02, 0.26))
		y += h
	if broken:
		for k in 4:                                       # its torn top
			var h := rng.randf_range(0.15, 1.0)
			var q := Vector2(-1.0 if k % 2 == 0 else 1.0, -1.0 if k < 2 else 1.0) * PIER * 0.24
			block(st, at + ex * q.x + ez * q.y + Vector3.UP * (end + h * 0.5), ex.rotated(Vector3.UP, rng.randf_range(-0.08, 0.08)), Vector3(PIER * 0.47, h, PIER * 0.47))
	else:
		if end - 0.8 > 2.6:                               # a belt round a tall shaft
			block(st, at + Vector3.UP * (0.8 + (end - 0.8) * 0.62), ex, Vector3(PIER + 0.1, 0.16, PIER + 0.1))
		for q in [[0.0, 0.14, 1.2], [0.14, 0.2, 1.36], [0.34, 0.12, 1.26], [0.46, 0.26, 1.6]]:
			block(st, at + Vector3.UP * (end + float(q[0]) + float(q[1]) * 0.5), ex, Vector3(q[2], q[1], q[2]))


# ---------------- the vault ----------------

## A long room's cross-section over its lower walls: up one wall from `lo` to `hi`, over the vault, and down the other.
static func section(W: float, lo: float, hi: float, rise: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var nw := maxi(roundi((hi - lo) / COURSE), 1) if hi - lo > 0.2 else 0
	for i in nw:
		out.append(Vector2(-W * 0.5, lerpf(lo, hi, float(i) / nw)))
	var n := maxi(roundi(sqrt(W * W + 5.3 * rise * rise) / 1.05), 9)
	out.append_array(arch_path(W, rise, hi, n))
	for i in range(nw - 1, -1, -1):
		out.append(Vector2(W * 0.5, lerpf(lo, hi, float(i) / nw)))
	return out


## The vault's height over the room's floor, v m off its middle.
static func height_at(sec: PackedVector2Array, v: float) -> float:
	for i in sec.size() - 1:
		if sec[i + 1].x > sec[i].x and v >= sec[i].x and v <= sec[i + 1].x:
			return lerpf(sec[i].y, sec[i + 1].y, (v - sec[i].x) / (sec[i + 1].x - sec[i].x))
	return sec[sec.size() / 2].y


## Slabs in courses along the whole section, but for its holes: [[u, t, half along, half round], ...] with t measured
## round the section from its first point.
static func shell(b: RuinBuilder, c: Vector3, ax: Vector3, ac: Vector3, L: float, sec: PackedVector2Array, holes: Array) -> void:
	var st := b._s("slab")
	var rng := b.look_rng
	var ns := FastNoiseLite.new()
	ns.seed = rng.randi() % 1000
	ns.frequency = 0.42
	var gone := func(u: float, t: float) -> bool:
		for h in holes:
			var d := Vector2((u - float(h[0])) / float(h[2]), (t - float(h[1])) / float(h[3]))
			if d.length() + ns.get_noise_2d(u, t) * 0.55 < 1.0:
				return true
		return false
	var near := func(u: float, t: float) -> bool:
		for h in holes:
			if Vector2(maxf(absf(u - float(h[0])) - float(h[2]), 0.0), maxf(absf(t - float(h[1])) - float(h[3]), 0.0)).length() < 2.4:
				return true
		return false
	var mid := Vector2(0, (sec[0].y + sec[sec.size() / 2].y) * 0.5)
	var t0 := 0.0
	for j in sec.size() - 1:
		var p0 := sec[j]
		var p1 := sec[j + 1]
		var lt := p0.distance_to(p1)
		var tg := (p1 - p0) / lt
		var n2 := Vector2(-tg.y, tg.x)
		if n2.dot(mid - (p0 + p1) * 0.5) < 0.0:
			n2 = -n2
		var T := ac * tg.x + Vector3.UP * tg.y
		var N := ac * n2.x + Vector3.UP * n2.y
		var o := c + ac * p0.x + Vector3.UP * p0.y
		var u := -L * 0.5
		while u < L * 0.5 - 0.01:
			var lu := rng.randf_range(1.0, 2.3)
			if L * 0.5 - u - lu < 0.7:
				lu = L * 0.5 - u
			var d := rng.randf_range(-0.03, 0.05)
			var tone := rng.randf_range(0.66, 0.95)
			if near.call(u + lu * 0.5, t0 + lt * 0.5):             # broken smaller round a hole, and its full thickness showing
				var nu := maxi(roundi(lu / 0.5), 1)
				var nt := 2
				for a in nu:
					for e in nt:
						var uu := u + lu * (a + 0.5) / nu
						var tt := t0 + lt * (e + 0.5) / nt
						if gone.call(uu, tt):
							continue
						var open := []                           # its sides on the hole
						for y in 4:
							var q: Vector2 = [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][y]
							if gone.call(uu + q.x * lu / nu, tt + q.y * lt / nt):
								open.append(y)
						var edge := not open.is_empty()
						_slab(st, _rect(o + ax * (u + lu * a / nu) + T * lt * e / nt, ax * lu / nu, T * lt / nt), N, d + (rng.randf_range(-0.05, 0.05) if edge else 0.0), SHELL if edge else 0.28, tone, open)
			else:
				_slab(st, _rect(o + ax * u, ax * lu, T * lt), N, d, 0.12, tone)
			u += lu
		t0 += lt


## One slab: its corners in order on the vault's surface, `n` into the room. It stands d proud of its neighbours; `back` is how deep
## its sides show, `open` which of them stand in a hole: the others lie in joints, which daylight from outside would light up as thin lines.
static func _slab(st: SurfaceTool, q: Array, n: Vector3, d: float, back: float, tone: float, open: Array = [0, 1, 2, 3]) -> void:
	var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
	if st.has_meta("works"):
		RuinWorks.slab(st.get_meta("works"), q, n, d)
	var core := mid - n * back
	var col := Color(tone, tone, tone)
	var top := []
	var under := []
	var lap := 0.085 if back > 0.3 else 0.17                  # (and thicker round a hole, or its daylight showed where four corners meet)
	for p: Vector3 in q:
		var o := (p - mid).normalized()
		top.append(p - o * 0.017 + n * d)
		under.append(p + o * lap - n * (0.08 if back < 0.2 else 0.25))
	if not st.has_meta("works"):
		face(st, top[0], top[1], top[2], top[3], core, col)
	face(st, under[0], under[1], under[2], under[3], mid - n, Color(0.12, 0.12, 0.12))      # (the joints' bottom)
	for k in (4 if not st.has_meta("works") else 0):
		var a: Vector3 = top[k]
		var e: Vector3 = top[(k + 1) % 4]
		face(st, a, e, e - n * (back + d), a - n * (back + d), core, col * (0.8 if back > 0.3 and open.has(k) else 0.35), Vector3.ZERO if back > 0.3 and open.has(k) else n)


static func _rect(o: Vector3, du: Vector3, dt: Vector3) -> Array:
	return [o, o + du, o + du + dt, o + dt]


## What shows through the holes (sky_mat): a skin a little outside the vault.
static func sky(b: RuinBuilder, c: Vector3, ax: Vector3, ac: Vector3, sec: PackedVector2Array, holes: Array, drip: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in holes.size():
		var h: Array = holes[k]
		var t0 := 0.0
		for j in sec.size() - 1:
			var lt := sec[j].distance_to(sec[j + 1])
			if t0 + lt > float(h[1]) - float(h[3]) - 2.0 and t0 < float(h[1]) + float(h[3]) + 2.0:
				var q := []
				var lid := []
				for e in 2:
					var p := sec[j + e]
					var n := _outward(sec, j + e)
					if n.dot(p - Vector2(0, sec[0].y)) < 0.0:
						n = -n
					var on := p - n * 0.03
					p += n * (SHELL + 0.7 + k * 0.06)     # (each hole's skin its own depth: where the big hole's and a window's overlapped they flickered)
					for sd: float in [-1.0, 1.0]:
						lid.append(c + ax * (float(h[0]) + sd * (float(h[2]) * 1.3)) + ac * on.x + Vector3.UP * on.y)
						q.append(c + ax * (float(h[0]) + sd * (float(h[2]) + 2.0)) + ac * p.x + Vector3.UP * p.y)
				_flat_quad(b._s("pane"), lid[0], lid[1], lid[3], lid[2])
				_sky_quad(st, q[0], q[1], q[3], q[2], section3(c, ax, ac, sec, h), ac * signf(section_at(sec, h[1]).x), 1.0 if float(h[2]) > 1.5 else 0.55, drip if k == 0 else NAN)
			t0 += lt
	_put_sky(b, st)


## Heavy ribs over the vault at each of `lines`, standing on pilasters where the section has walls.
static func ribs(b: RuinBuilder, c: Vector3, ax: Vector3, ac: Vector3, W: float, lo: float, hi: float, rise: float, lines: Array, z: float = 1.0) -> void:
	var st := b._s("mass")
	var rib := RIB * z
	for u: float in lines:
		var o := c + ax * u
		var path := arch_path(W - rib.y * 2.0 + 0.1, rise - rib.y + 0.05, hi, 17)
		stones(b, b.look_rng, o, ac, ax, path, rib.x, rib.y + 0.1, 0.16)
		for sd: float in [-1.0, 1.0]:
			var foot := o + ac * sd * (W * 0.5 - rib.y * 0.5 + 0.05)
			if hi - lo > 0.6:
				block(st, foot + Vector3.UP * (lo + hi - 0.3) * 0.5, ac, Vector3(rib.y, hi - lo - 0.3, rib.x * 0.92), b._bodies)
				block(st, foot + Vector3.UP * (lo + 0.25), ac, Vector3(rib.y + 0.16, 0.5, rib.x + 0.1))
			for q in [[-0.34, 0.14, 0.1], [-0.2, 0.22, 0.26]]:
				block(st, foot + Vector3.UP * (hi + float(q[0]) + float(q[1]) * 0.5), ac, Vector3(rib.y + float(q[2]), q[1], rib.x + float(q[2])))


## The end walls' tops, from `lo` up to the vault, in the same slabs. openings: tall gaps in them, [v, half width, sill, head].
static func gable(b: RuinBuilder, c: Vector3, ax: Vector3, ac: Vector3, e: float, L: float, W: float, lo: float, sec: PackedVector2Array, openings: Array = [], rounds: Array = []) -> void:
	var st := b._s("slab")
	var rng := b.look_rng
	var o := c + ax * e * L * 0.5
	var peak := sec[sec.size() / 2].y
	var y := lo
	while y < peak - 0.1:
		var v := -W * 0.5
		var nxt := minf(y + COURSE, peak + 0.4)
		while v < W * 0.5 - 0.01:
			var lv := rng.randf_range(0.9, 2.0)
			if W * 0.5 - v - lv < 0.6:
				lv = W * 0.5 - v
			var cut := false
			for op in openings:                               # (slabs end at an opening's sides)
				for edge: float in [float(op[0]) - float(op[1]), float(op[0]) + float(op[1])]:
					if y + COURSE * 0.5 > float(op[2]) and y + COURSE * 0.5 < float(op[3]) and v < edge - 0.05 and v + lv > edge:
						lv = edge - v
				cut = cut or (y + COURSE * 0.5 > float(op[2]) and y + COURSE * 0.5 < float(op[3]) and absf(v + lv * 0.5 - float(op[0])) < float(op[1]))
			cut = cut or RuinWorks.bare(rounds, v + lv * 0.5, y, nxt - y)
			if not cut and y < maxf(height_at(sec, v), height_at(sec, v + lv)) + 0.2:
				_slab(st, _rect(o + ac * v + Vector3.UP * y, ac * lv, Vector3.UP * (nxt - y)), -ax * e, rng.randf_range(-0.03, 0.05), 0.5 if not openings.is_empty() else 0.12, rng.randf_range(0.66, 0.95))
			v += lv
		y = nxt
	for j in sec.size() - 1:
		if sec[j + 1].x > sec[j].x + 0.01:
			_flat_quad(b._s("hull"), o + ac * sec[j].x + Vector3.UP * lo, o + ac * sec[j + 1].x + Vector3.UP * lo, o + ac * sec[j + 1].x + Vector3.UP * sec[j + 1].y, o + ac * sec[j].x + Vector3.UP * sec[j].y)
	if openings.is_empty():
		return
	for op in openings:
		var arc := arch_path(float(op[1]) * 2.0, float(op[1]) * 1.25, float(op[3]) - float(op[1]) * 1.25 - 0.3, 8)
		var at := o - ax * e * 0.02 + ac * float(op[0])
		stones(b, rng, at + ax * e * 0.12, ac, ax, arc, 0.5, 0.3, 0.1, 0, 999, false)
		spandrel(b, at + ax * e * 0.2, ac, ax, arc, 0.3, float(op[1]) + 0.05, float(op[3]) + 0.3, 0.2)
	var sm := SurfaceTool.new()
	sm.begin(Mesh.PRIMITIVE_TRIANGLES)
	for op in openings:
		var q := []
		for h in [[-1.5, -1.0], [1.5, -1.0], [1.5, 1.0], [-1.5, 1.0]]:
			q.append(o + ax * e * 1.1 + ac * (float(op[0]) + h[0] * float(op[1])) + Vector3.UP * (lerpf(op[2], op[3], 0.5) + h[1] * (float(op[3]) - float(op[2]))))
		_sky_quad(sm, q[0], q[1], q[2], q[3], (q[0] + q[2]) * 0.5, ax * e, 0.55)
		var lid := []
		for h: Vector2 in [Vector2(-1.2, op[2]), Vector2(1.2, op[2]), Vector2(1.2, op[3]), Vector2(-1.2, op[3])]:
			lid.append(o - ax * e * 0.06 + ac * (float(op[0]) + h.x * float(op[1])) + Vector3.UP * h.y)
		_flat_quad(b._s("pane"), lid[0], lid[1], lid[2], lid[3])
	_put_sky(b, sm)


## Where sand falls through a hole `half` m wide to each side: metres along `out` x up from its middle, or NAN (only the Sandstone's do).
## In whole sixteenths, or its colour channel couldn't carry it exactly.
static func _drip(b: RuinBuilder, half: float) -> float:
	return NAN if b._biome() != "sandstone" else roundf(b.look_rng.randf_range(-0.6, 0.6) * half * 16.0) / 16.0


## A piece of what shows through the hole at `hole`, where `out` leads away from the room (the shader draws from these).
static func _sky_quad(st: SurfaceTool, a: Vector3, e: Vector3, f: Vector3, g: Vector3, hole: Vector3, out: Vector3, shade: float, drip: float = NAN) -> void:
	for v: Vector3 in [a, e, f, a, f, g]:
		st.set_normal(Vector3.UP)
		st.set_color(Color(shade, 0, 0) if is_nan(drip) else Color(shade, (128.0 - drip * 16.0) / 255.0, 1))
		st.set_uv(Vector2(hole.x, hole.z))
		st.set_uv2(Vector2(hole.y, atan2(out.x, out.z)))
		st.add_vertex(v)


## Where a hole's middle is.
static func section3(c: Vector3, ax: Vector3, ac: Vector3, sec: PackedVector2Array, h: Array) -> Vector3:
	var p := section_at(sec, h[1])
	return c + ax * float(h[0]) + ac * p.x + Vector3.UP * p.y


## What shows through a hole. Only to look at: the vault's hull runs across it, with a "pane" the hook glances off (RuinBuilder._commit).
static func _put_sky(b: RuinBuilder, st: SurfaceTool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = b.sky_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.roof.add_child(mi)


# ---------------- timber and iron ----------------

static func beam(st: SurfaceTool, a: Vector3, e: Vector3, thick: Vector2) -> void:
	var d := (e - a).normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	RuinBlocks.block(st, Transform3D(Basis(d, side.cross(d), side), (a + e) * 0.5), Vector3(a.distance_to(e), thick.y, thick.x))


## A roof truss across the room at u, its tie beam at height y. snapped: its tie has broken and one end hangs.
static func truss(b: RuinBuilder, c: Vector3, ax: Vector3, ac: Vector3, u: float, W: float, y: float, sec: PackedVector2Array, snapped_side: float, z: float = 1.0) -> void:
	var st := b._s("beam")
	var o := c + ax * u
	var at := func(v: float, h: float) -> Vector3:
		return o + ac * v + Vector3.UP * h
	var hw := W * 0.5 + 0.3
	var peak := height_at(sec, 0.0)
	var post := Vector2(0.34, 0.34) * z
	if snapped_side == 0.0:
		beam(st, at.call(-hw, y), at.call(hw, y), Vector2(0.44, 0.5) * z)
		beam(st, at.call(0.0, y - 0.35), at.call(0.0, peak + 0.4), post)
		for sd: float in [-1.0, 1.0]:
			beam(st, at.call(sd * hw * 0.62, y + 0.15), at.call(sd * 0.1, peak - 0.35), Vector2(0.3, 0.34) * z)
			beam(st, at.call(sd * W * 0.5, y - 1.5 * z), at.call(sd * (W * 0.5 - 1.7 * z), y - 0.1), Vector2(0.28, 0.3) * z)       # (braces off the wall)
	else:
		var s := snapped_side
		beam(st, at.call(-s * hw, y), at.call(s * hw * 0.12, y - 0.12), Vector2(0.44, 0.5) * z)
		beam(st, at.call(s * hw, y), at.call(s * hw * 0.45, y - 1.5 * z), Vector2(0.42, 0.46) * z)
		beam(st, at.call(-s * hw * 0.55, y + 0.15), at.call(s * 0.1, peak - 0.35), Vector2(0.3, 0.34) * z)
		beam(st, at.call(-s * W * 0.5, y - 1.5 * z), at.call(-s * (W * 0.5 - 1.7 * z), y - 0.1), Vector2(0.28, 0.3) * z)


## A chandelier's ironwork, hung from its origin: two rings, bars between them, spikes for candles.
static func chandelier() -> ArrayMesh:
	if _iron != null:
		return _iron
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := func(r: float, y: float, w: float, h: float, n: int) -> void:
		for k in n:
			var a := TAU * k / n
			var e := TAU * (k + 1) / n
			var q := []
			for t: float in [a, e]:
				for rr: float in [r - w, r]:
					for yy: float in [y - h * 0.5, y + h * 0.5]:
						q.append(Vector3(cos(t) * rr, yy, sin(t) * rr))
			var core := Vector3(cos((a + e) * 0.5), 0, sin((a + e) * 0.5)) * (r - w * 0.5) + Vector3.UP * y
			face(st, q[0], q[1], q[5], q[4], core, Color(0.7, 0.7, 0.7))
			face(st, q[2], q[3], q[7], q[6], core, TOP)
			face(st, q[1], q[3], q[7], q[5], core, TOP)
			face(st, q[0], q[2], q[6], q[4], core, Color(0.5, 0.5, 0.5))
	ring.call(1.0, -2.3, 0.1, 0.2, 20)
	ring.call(0.4, -1.1, 0.07, 0.13, 12)
	for k in 10:
		var a := TAU * (k + 0.5) / 10
		var out := Vector3(cos(a), 0, sin(a))
		beam(st, out * 0.97 + Vector3.UP * -2.52, out * 0.97 + Vector3.UP * -1.98, Vector2(0.09, 0.09))
		beam(st, out * 0.97 + Vector3.UP * -2.0, out * 0.97 + Vector3.UP * -1.93, Vector2(0.17, 0.17))
	for k in 4:
		var a := TAU * k / 4
		var out := Vector3(cos(a), 0, sin(a))
		beam(st, out * 0.94 + Vector3.UP * -2.2, out * 0.38 + Vector3.UP * -1.1, Vector2(0.055, 0.055))
		beam(st, out * 0.37 + Vector3.UP * -1.1, Vector3.ZERO, Vector2(0.05, 0.05))
		beam(st, out * 0.38 + Vector3.UP * -1.35, out * 0.38 + Vector3.UP * -0.78, Vector2(0.07, 0.07))
	beam(st, Vector3.UP * -2.0, Vector3.UP * 0.05, Vector2(0.07, 0.07))
	_iron = st.commit()
	return _iron


## What you bump into of a chandelier hung at xf: a box for each candle's stretch of the big ring, a drum for the small one.
static func _chandelier_solid(b: RuinBuilder, xf: Transform3D) -> void:
	var size := xf.basis.get_scale().x               # (a scaled collision shape misbehaves: size the shapes instead)
	var turn := xf.basis.orthonormalized()
	var part := BoxShape3D.new()
	part.size = Vector3(0.65, 0.6, 0.17) * size
	for k in 10:
		var a := TAU * (k + 0.5) / 10
		var out := Vector3(cos(a), 0, sin(a))
		b._bodies.append([part, Transform3D(turn * Basis(Vector3.UP.cross(out), Vector3.UP, out), xf.origin + turn * (out * 0.96 + Vector3.DOWN * 2.22) * size), "chandelier"])
	var drum := CylinderShape3D.new()
	drum.radius = 0.42 * size
	drum.height = 0.57 * size
	b._bodies.append([drum, Transform3D(turn, xf.origin + Vector3.DOWN * 1.07 * size), "chandelier"])


static func hang(b: RuinBuilder, from: Vector3, drop: float, what: String, z: float = 1.0) -> void:
	var y := from.y
	var to_y := from.y - drop
	var link := z if what == "ring" else 1.0
	while y > to_y:
		b._kit_iron("brazier_chain", Transform3D(Basis(Vector3.UP, 0.4).scaled(Vector3.ONE * link), Vector3(from.x, y, from.z)))
		y -= link
	if what == "ring":
		b._meshes["chain_ring"] = RuinIrons.ring()
		b._kit_iron("chain_ring", Transform3D(Basis(Vector3.UP, b.look_rng.randf() * TAU), Vector3(from.x, y, from.z)))
	if what == "chandelier" and b.mine:
		RuinMine.bucket(b, Vector3(from.x, y, from.z), z)
	elif what == "chandelier":
		b._meshes["chandelier"] = chandelier()
		var xf := Transform3D(Basis(Vector3.UP, b.look_rng.randf() * TAU).scaled(Vector3.ONE * z * b.look_rng.randf_range(0.95, 1.2)), Vector3(from.x, y, from.z))
		b._kit_iron("chandelier", xf)
		_chandelier_solid(b, xf)
	elif what == "bowl":
		b._kit_iron("brazier_bowl", Transform3D(Basis(Vector3.UP, b.look_rng.randf() * TAU), Vector3(from.x, y, from.z)))


## A chain hanging slack between two points.
static func slack(b: RuinBuilder, p: Vector3, q: Vector3, sag: float) -> void:
	var n := maxi(ceili((p.distance_to(q) + sag * 1.2)), 3)
	var last := p
	for i in range(1, n + 1):
		var t := float(i) / n
		var at := p.lerp(q, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		var d := last - at
		var up := d.normalized()
		var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
		b._kit_iron("brazier_chain", Transform3D(Basis(side, up * d.length(), side.cross(up)), last))
		last = at


# ---------------- what hangs off the stone ----------------

static func rag_mat() -> StandardMaterial3D:
	if _rag_mat == null:
		_rag_mat = StandardMaterial3D.new()
		_rag_mat.albedo_texture = load("res://assets/textures/ruin/rags.png")
		_rag_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_rag_mat.alpha_scissor_threshold = 0.4
		_rag_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		_rag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_rag_mat.roughness = 1.0
	return _rag_mat


static func _hang_rags(b: RuinBuilder, arches: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in arches:
		rags(b, st, a[0], a[1], a[2], a[3], a[4], 0.2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = rag_mat()
	b.roof.add_child(mi)
	b.details.get_or_add(b._group, []).append(mi)


## Ragged strips along an arch's edges, hanging where they caught.
static func rags(b: RuinBuilder, st: SurfaceTool, o: Vector3, ex: Vector3, across: Vector3, path: PackedVector2Array, half: float, amount: float) -> void:
	var rng := b.look_rng
	for i in range(1, path.size() - 2):
		for sd: float in [-1.0, 1.0]:
			if rng.randf() > amount:
				continue
			var a := path[i].lerp(path[i + 1], rng.randf())
			var w := rng.randf_range(0.45, 0.95)
			var h := rng.randf_range(0.7, 2.1)
			var u := (rng.randi() % 4) * 0.25
			var at := o + ex * a.x + Vector3.UP * (a.y + 0.12) + across * sd * (half + 0.03)
			var turn := ex.rotated(Vector3.UP, rng.randf_range(-0.35, 0.35))
			var slope := (path[mini(i + 1, path.size() - 1)] - path[i - 1]).normalized()
			var tilt := slope.y / maxf(absf(slope.x), 0.35) * (1.0 if slope.x >= 0.0 else -1.0)
			for q in [[-1.0, 0.0], [1.0, 0.0], [1.0, 1.0], [-1.0, 0.0], [1.0, 1.0], [-1.0, 1.0]]:
				var x: float = q[0] * w * 0.5
				st.set_normal(across * sd)
				st.set_uv(Vector2(u + (q[0] * 0.5 + 0.5) * 0.25, q[1]))
				st.add_vertex(at + turn * x + Vector3.UP * (clampf(x * tilt, -0.5, 0.5) * (1.0 - q[1]) - h * q[1]))


## A bent stem from point to point.
static func stem(st: SurfaceTool, pts: PackedVector3Array, r0: float, r1: float, col: Color) -> void:
	var prev := []
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(d)
		var r := lerpf(r0, r1, float(i) / (pts.size() - 1))
		var ring := []
		for k in 4:
			var a := TAU * k / 4
			ring.append(pts[i] + (side * cos(a) + up * sin(a)) * r)
		if i > 0:
			var core := (pts[i] + pts[i - 1]) * 0.5
			for k in 4:
				face(st, prev[k], prev[(k + 1) % 4], ring[(k + 1) % 4], ring[k], core, col)
		prev = ring


# ---------------- rooms ----------------

## A nave's upper half (after its floor and lower walls): two arcades of square piers, a railed gallery over each aisle, a
## bridge between them, and the vault. `standing`: Vector2i(side, line) -> true for each pier that carries its arches.
static func nave(b: RuinBuilder, s: Dictionary, spring: float, rows: Dictionary) -> void:
	var rng := b.look_rng
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	var ac := ax.cross(Vector3.UP)
	var L: float = s.length
	var W: float = s.width
	var bay: float = s.bay
	var nb := int(floor((L - 2.0) / bay))
	var off: float = W * 0.5 - float(s.aisle)
	var deck := spring
	var foot := pier_top(spring)
	var line := func(k: int) -> float:
		return -nb * bay * 0.5 + k * bay
	var arches := []                              # [origin, ex, across, path, half width]: what growth and rags hang from
	# the arcades, from one pier to the next (rows: true for a standing pier, false for a fallen one)
	var carried := {}
	for side: int in [-1, 1]:
		var ks := range(nb + 1).filter(func(k: int) -> bool: return rows.has(Vector2i(side, k)))
		for i in ks.size() - 1:
			var k: int = ks[i]
			var n: int = ks[i + 1] - k
			if n > 3:
				continue
			var span := bay * n - PIER
			var o: Vector3 = c + ax * (float(line.call(k)) + bay * 0.5 * n) + ac * side * off
			var cuts := 5 + 5 * n
			var arc := arch_path(span, minf(deck - DECK - 0.6 - foot, span * 0.62), foot, cuts)
			var ends := [rows[Vector2i(side, k)], rows[Vector2i(side, k + n)]]
			if ends[0] and ends[1]:
				stones(b, rng, o, ax, ac, arc, 0.94, 0.56)
				spandrel(b, o, ax, ac, arc, 0.56, bay * 0.5 * n, deck - DECK, 0.4)
				arches.append([o, ax, ac, arc, 0.47])
				for j in n:
					carried[Vector2i(side, k + j)] = true
			else:                                  # what's left of the arch, on whichever pier still stands
				var left := rng.randi_range(2, 1 + 2 * n)
				if ends[0]:
					stones(b, rng, o, ax, ac, arc, 0.94, 0.56, 0.13, 0, left)
				if ends[1]:
					stones(b, rng, o, ax, ac, arc, 0.94, 0.56, 0.13, cuts - left)
	# the outer walls: a cornice at the galleries' height, and pillars standing out of them under the vault's ribs
	for side: float in [-1.0, 1.0]:
		var face_v := side * (W * 0.5 - 0.12)
		var n := roundi(L / 1.6)
		for i in n:
			var at := c + ax * (L * ((i + 0.5) / n - 0.5)) + ac * face_v
			block(b._s("slab"), at + Vector3.UP * (deck - 0.16 + rng.randf_range(-0.015, 0.015)), ax, Vector3(L / n - 0.02, 0.3, 0.46))
			block(b._s("slab"), at + Vector3.UP * (deck - 0.38), ax, Vector3(L / n - 0.02, 0.16, 0.34))
		for k in range(1, nb, 2):
			var at: Vector3 = c + ax * float(line.call(k)) + ac * side * (W * 0.5 - 0.16)
			if b._near_door(s, Vector2(at.x, at.z), RuinGraph.DOOR_W * 0.5 + 0.9) or _by_inset(s, at, 2.7):
				continue
			var y := 0.0
			while y < deck - 0.32:
				var h := minf(rng.randf_range(0.8, 1.2), deck - 0.3 - y)
				if deck - 0.3 - y - h < 0.3:
					h = deck - 0.3 - y
				block(b._s("mass"), at + Vector3.UP * (y + h * 0.5), ac, Vector3(0.5 + (0.2 if y == 0.0 else 0.0), h - 0.012, 0.96 + (0.24 if y == 0.0 else 0.0)), b._bodies)
				y += h
	# the galleries over the aisles, railed toward the nave
	var aisle: float = float(s.aisle)
	for side: int in [-1, 1]:
		for k in nb:
			if not carried.has(Vector2i(side, k)):
				continue
			var u0: float = line.call(k)
			var mid := c + ac * side * (off + aisle * 0.5 - 0.2)
			for q in 3:
				var w := bay / 3.0
				block(b._s("mass"), mid + ax * (u0 + w * (q + 0.5)) + Vector3.UP * (deck - DECK * 0.5 + rng.randf_range(-0.02, 0.02)), ax, Vector3(w - 0.015, DECK, aisle + 0.75), b._bodies)
			for q in 2:
				if rng.randf() < 0.14:
					continue
				b._force_stage = 0 if rng.randf() < 0.55 else rng.randi_range(1, 3)
				b._kit("balustrade", Transform3D(Basis(ax, Vector3.UP, ax.cross(Vector3.UP)).scaled_local(Vector3(1.05, 1.0, 1.0)), c + ax * (u0 + bay * (0.25 + q * 0.5)) + ac * side * (off - 0.36) + Vector3.UP * deck), "none")
		# a low arch across the aisle at each pier
		for k in range(0, nb + 1):
			if not rows.get(Vector2i(side, k), false) or not (carried.has(Vector2i(side, k)) or carried.has(Vector2i(side, k - 1))):
				continue
			var span := aisle - PIER * 0.5
			var o: Vector3 = c + ax * float(line.call(k)) + ac * side * (off + PIER * 0.5 + span * 0.5)
			var low := arch_path(span, minf(span * 0.55, deck - DECK - 0.5 - foot), foot, 7)
			stones(b, rng, o, ac, ax, low, 0.74, 0.5)
			spandrel(b, o, ac, ax, low, 0.5, span * 0.5, deck - DECK, 0.32)
			block(b._s("mass"), o + ac * side * (span * 0.5 - 0.12) + Vector3.UP * (foot - 0.2), ac, Vector3(0.5, 0.5, 0.86))
			arches.append([o, ac, ax, low, 0.37])
	var ribs_at := []
	for k in range(1, nb, 2):
		ribs_at.append(line.call(k))
	var v := vault(b, s, deck, deck + OVER_DECK, W * 0.28, ribs_at, 1.0)
	arches.append_array(v.arches)
	var hu: float = v.u
	# the bridge, away from the hole
	var kb := -1
	for k in range(1, nb):
		if rows.get(Vector2i(-1, k), false) and rows.get(Vector2i(1, k), false) and absf(float(line.call(k)) - hu) > 5.0 and absf(float(line.call(k))) < L * 0.5 - 4.5:
			if kb < 0 or absf(float(line.call(k)) - hu) < absf(float(line.call(kb)) - hu):
				kb = k
	if kb >= 0:
		var o: Vector3 = c + ax * float(line.call(kb))
		var span := off * 2.0 - PIER
		var big := arch_path(span, deck - DECK - 0.62 - foot, foot, 15)
		stones(b, rng, o, ac, ax, big, 1.5, 0.62, 0.18)
		spandrel(b, o, ac, ax, big, 0.62, span * 0.5 + 0.3, deck - DECK, 0.66)
		arches.append([o, ac, ax, big, 0.75])
		for q in 6:
			var w := (off * 2.0 - 0.4) / 6.0
			block(b._s("mass"), o + ac * (-off + 0.2 + w * (q + 0.5)) + Vector3.UP * (deck - DECK * 0.5), ac, Vector3(w - 0.015, DECK, 1.9), b._bodies)
		for sd: float in [-1.0, 1.0]:
			var n := int((off * 2.0 - 0.6) / 2.0)
			for q in n:
				if rng.randf() < 0.12:
					continue
				b._force_stage = 0 if rng.randf() < 0.55 else rng.randi_range(1, 3)
				b._kit("balustrade", Transform3D(Basis(ac, Vector3.UP, ac.cross(Vector3.UP)).scaled_local(Vector3((off * 2.0 - 0.6) / (n * 2.0), 1.0, 1.0)), o + ac * (off * 2.0 - 0.6) * ((q + 0.5) / n - 0.5) + ax * sd * 0.78 + Vector3.UP * deck), "none")
	if b._biome() == "grotto":
		overgrow(b, s, arches, rows, foot, off, line, v.rim)
	else:
		_hang_rags(b, arches)


## A doorway in the wall facing `out`, within `reach` along the room of `u`.
static func _over_door(s: Dictionary, c: Vector3, ax: Vector3, out: Vector3, u: float, reach: float) -> bool:
	for d: Dictionary in s.get("doors", []):
		if Vector3(d.normal).dot(out) > 0.9 and absf((Vector3(d.pos) - c).dot(ax) - u) < reach:
			return true
	return false


static func _by_inset(s: Dictionary, p: Vector3, r: float) -> bool:
	return s.get("insets", []).any(func(ins): return (ins[0] as Vector2).distance_to(Vector2(p.x, p.z)) < r)


## A long room's vault from its walls' top (`lo`, the top of what's below it) to its crown, with everything in it: the hole, ribs on
## `ribs_at` (along from the middle), end walls, timbers, chandeliers and chains. z: how heavy it's built (a nave 1).
## Returns {u (the hole's place along the room), arches, rim}.
static func vault(b: RuinBuilder, s: Dictionary, lo: float, hi: float, rise: float, ribs_at: Array, z: float, fires: Array = []) -> Dictionary:
	var rng := b.look_rng
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	var ac := ax.cross(Vector3.UP)
	var L: float = s.length
	var W: float = s.width
	var green := b._biome() == "grotto"
	var arches := []
	var sec := section(W, lo, hi, rise)
	var round_m := 0.0
	for j in sec.size() - 1:
		round_m += sec[j].distance_to(sec[j + 1])
	# the hole: between two ribs, where nothing stands outside, on the side a wall's top can break
	var hung: Array = RuinSandstone._hang_spots(b, s) if RuinSandstone.HANG_CHANCE.has(String(s.kind)) and not green else []
	var best := [-INF, 0.0, 1.0, 0.0]
	for i in ribs_at.size() - 1:
		for side: float in [-1.0, 1.0]:
			var u: float = (float(ribs_at[i]) + float(ribs_at[i + 1])) * 0.5
			var free := outside(b, s, c + ax * u + ac * side * W * 0.5, ac * side)
			var score := free - absf(u) * 0.12 + rng.randf() * 0.5
			if _over_door(s, c, ax, ac * side, u, RuinGraph.DOOR_W * 0.5 + 5.7):
				score -= 6.0                                  # (its daylight would hang in the doorway below)
			for p: Vector3 in hung:
				if absf((p - c).dot(ax) - u) < 5.0 and (p - c).dot(ac) * side > 0.0:
					score -= 6.0                              # (nothing for its chain to hang from)
			if score > best[0]:
				best = [score, u, side, free]
	var hu: float = best[1]
	var hs: float = best[2]
	var wide_open: bool = best[3] > 5.0
	var wall := hi - lo
	var ht := (3.6 if wide_open else 6.0) if wall > 1.0 else (3.9 if wide_open else 5.0)   # (round the section from its foot)
	var half := Vector2(minf(3.7, (float(ribs_at[1]) - float(ribs_at[0])) * 0.44), 3.7 if wide_open else 2.6)
	var holes := [[hu, ht if hs < 0.0 else round_m - ht, half.x, half.y]]
	if wall > 1.0:                                        # and windows broken in the gallery's back wall, where they look out
		var n := int(L / 4.2)
		var skins := {-1.0: [[hu, half.x]] if hs < 0.0 else [], 1.0: [[hu, half.x]] if hs > 0.0 else []}      # [u, half along] of each skin (sky) on a side
		for k in n:
			var u := (k + 0.5 - n * 0.5) * 4.2
			for side: float in [-1.0, 1.0]:
				if absf(u - hu) < 4.5 and side == hs or rng.randf() < 0.5 or outside(b, s, c + ax * u + ac * side * W * 0.5, ac * side) < 3.0:
					continue
				if _over_door(s, c, ax, ac * side, u, RuinGraph.DOOR_W * 0.5 + 2.95):
					continue                                  # (its daylight hung in the doorway below: floor 1 seed 330054495)
				# none whose skin would overlap another's: each draws the floors above round its own middle, and
				# where two overlapped a line split the view through the window (Drayton, Dec 24 2026)
				if skins[side].any(func(o: Array) -> bool: return absf(u - float(o[0])) < float(o[1]) + 0.95 + 4.0):
					continue
				skins[side].append([u, 0.95])
				holes.append([u, 1.35 if side < 0.0 else round_m - 1.35, 0.95, 1.25])
	var open := not b.sealed()
	if not open:
		holes = []
		hu = INF
	if b.mine:
		RuinMine.shell(b, String(s.kind), c, ax, ac, L, sec, holes)
	else:
		shell(b, c, ax, ac, L, sec, holes)
	for j in sec.size() - 1:                              # what you bump into: the plain vault, whole, holes and all
		var p0 := c + ac * sec[j].x + Vector3.UP * sec[j].y
		var p1 := c + ac * sec[j + 1].x + Vector3.UP * sec[j + 1].y
		_flat_quad(b._s("hull"), p0 - ax * L * 0.5, p0 + ax * L * 0.5, p1 + ax * L * 0.5, p1 - ax * L * 0.5)
	var drip := _drip(b, half.x)
	sky(b, c, ax, ac, sec, holes, drip)
	if b.mine:
		RuinMine.sets(b, s, c, ax, ac, W, lo, hi, sec, ribs_at, minf(z, 1.2), hu)
	else:
		ribs(b, c, ax, ac, W, lo, hi, rise, ribs_at, z)
	for u: float in ribs_at:
		arches.append([c + ax * u, ac, ax, arch_path(W - RIB.y * z * 2.0 + 0.1, rise - RIB.y * z + 0.05, hi, 17), RIB.x * z * 0.5])
	for e: float in ([-1.0, 1.0] if b.mine else []):
		RuinMine.gable(b, s, c, ax, ac, e, L, W, lo, sec)
	for e: float in ([] if b.mine else [-1.0, 1.0]):      # the end walls: three lancets, one wide broken arch, or nothing
		var tall := []
		if not holes.is_empty() and not s.get("windowed", []).has(e) and outside(b, s, c + ax * e * L * 0.5, ax * e) > 3.0:
			var kind := rng.randf() if not b.works else 1.0      # (no church windows down here)
			if kind < 0.45:
				tall = [[rng.randf_range(-0.8, 0.8), 1.7 * z, hi - 1.8, hi + 1.9 * z]]
			elif kind < 0.8:
				tall = [[-2.6 * z, 0.62 * z, hi - 1.7, hi + 1.0 * z], [0.0, 0.7 * z, hi - 1.7, hi + 2.0 * z], [2.6 * z, 0.62 * z, hi - 1.7, hi + 1.0 * z]]
			for t in tall:
				t[2] = maxf(t[2], lo + 0.3)
			# none over a doorway: its hallway runs out behind the wall, and the window's daylight hung
			# in it while its roof showed through the window (floor 1 seed 330054495)
			for d: Dictionary in s.get("doors", []):
				if Vector3(d.normal).dot(ax * e) > 0.9:
					var dv := (Vector3(d.pos) - c).dot(ac)
					tall = tall.filter(func(t: Array) -> bool: return absf(float(t[0]) - dv) > RuinGraph.DOOR_W * 0.5 + float(t[1]) * 1.5 + 0.8)
		gable(b, c, ax, ac, e, L, W, lo, sec, tall, RuinWorks.mouths(s, c + ax * e * L * 0.5, ac, -ax * e) if b.works else [])
	var out := ac * hs
	if open:                                               # what fell
		var under := c + ax * hu + out * maxf(W * 0.5 - 4.4, 0.0)
		if not b._void_bands.any(func(v: Array) -> bool: return absf((under - v[0]).dot(v[1])) < float(v[2]) + 4.0):
			b.caved_spots.append([Vector2(under.x, under.z), 2.6, c.y])
			b._later.append(b._ceiling_debris.bind(under, 2.6))
		var at_hole := section_at(sec, holes[0][1])
		b.sky_holes.append({"at": c + ax * hu + ac * at_hole.x + Vector3.UP * at_hole.y, "out": out, "half": half, "group": b._group, "drip": drip,
				"to": c + ax * hu - out * 1.0, "size": W})
		# timbers left in it, chains and chandeliers
		if not green:
			var ty := hi + 0.5
			truss(b, c, ax, ac, hu - 1.7, W, ty, sec, 0.0, z)
			truss(b, c, ax, ac, hu + 2.1, W, ty, sec, hs, z)
			for k in 5:
				var u := hu + rng.randf_range(-2.6, 2.6)
				var p := section_at(sec, float(holes[0][1]) + rng.randf_range(-0.7, 0.7) * half.y)
				var q := section_at(sec, float(holes[0][1]) + (half.y + 0.8) * (1.0 if rng.randf() < 0.7 else -1.0) * (-hs))
				beam(b._s("beam"), c + ax * u + ac * (p.x * 1.02) + Vector3.UP * (p.y + 0.25), c + ax * (u + rng.randf_range(-0.5, 0.5)) + ac * q.x + Vector3.UP * (q.y + 0.3), Vector2(0.16, 0.2))
	var mids := []                                        # between the ribs, and between the end ones and the end walls
	for i in ribs_at.size() + 1:
		mids.append(((float(ribs_at[i - 1]) if i > 0 else -L * 0.5 + 0.5) + (float(ribs_at[i]) if i < ribs_at.size() else L * 0.5 - 0.5)) * 0.5)
	var by_hung := func(u: float) -> bool: return hung.any(func(p: Vector3) -> bool: return absf((p - c).dot(ax) - u) < 3.2 and absf((p - c).dot(ac)) < 3.4)
	if z > 1.0 or not open:                               # (a nave under a whole roof has nothing else to light it)
		if fires.is_empty():
			fires = mids.filter(func(u: float) -> bool: return absf(u - hu) > 1.0 and not by_hung.call(u))      # (platforms bring their own fire)
			fires.sort_custom(func(p: float, q: float) -> bool: return absf(p) < absf(q))
			fires.resize(mini(fires.size(), 2))
		for u: float in fires:
			if absf(u - hu) > 4.6:
				b.braziers.append([c + ax * u + Vector3.UP * (hi + rise), hi + rise - (8.0 if z > 1.0 else 6.0), b._group, true])
	for u: float in mids:
		if absf(u - hu) < 1.0 or green or fires.any(func(f: float) -> bool: return absf(f - u) < 3.0) or by_hung.call(u):
			continue
		var v := rng.randf_range(-0.8, 0.8)
		var top := height_at(sec, v) + 0.1
		hang(b, c + ax * u + ac * v + Vector3.UP * top, top - minf(lo, 9.0) - (0.0 if b.mine else CHANDELIER_UP) - rng.randf_range(0.6, 1.6), "chandelier", z)
	for k in (0 if green else 4):                         # heavy ones with a ring on the end, low enough to loom, off the middle
		var v := (rng.randf_range(0.16, 0.34) if z > 1.0 else rng.randf_range(0.05, 0.15)) * W * (1.0 if k % 2 == 0 else -1.0)
		var top := height_at(sec, v) + 0.1
		hang(b, c + ax * ((k + rng.randf_range(0.2, 0.8)) / 4.0 - 0.5) * L * 0.8 + ac * v + Vector3.UP * top, top - rng.randf_range(4.2, 5.8), "ring", 2.0)
	for k in 6:
		var v := rng.randf_range(-0.36, 0.36) * W
		var top := height_at(sec, v) + 0.1
		hang(b, c + ax * rng.randf_range(-0.42, 0.42) * L + ac * v + Vector3.UP * top, top - minf(lo, 9.0) - rng.randf_range(-0.6, 2.8), "")
	for k in 3:
		var i := rng.randi() % maxi(ribs_at.size() - 1, 1)
		var p := c + ax * float(ribs_at[i]) + out * (W * 0.5 - RIB.y * z) + Vector3.UP * hi
		var q := c + ax * float(ribs_at[mini(i + 1, ribs_at.size() - 1)]) - out * (W * 0.5 - RIB.y * z) * (1.0 if k < 2 else -1.0) + Vector3.UP * hi
		slack(b, p, q, rng.randf_range(0.8, 1.8) * z)
	if b.mine:
		RuinMine.giants(b, s, c, ax, ac, L, W, sec, lo + 2.8 if wall > 1.0 else 7.5, z)
	return {"u": hu, "arches": arches, "rim": _rim(c, ax, ac, sec, holes)}


## Is there a hole in the vault over p, so nothing can hang there?
static func under_hole(b: RuinBuilder, p: Vector3) -> bool:
	return b.sky_holes.any(func(h: Dictionary) -> bool: return h.group == b._group and Vector2(p.x - h.at.x, p.z - h.at.z).length() < 4.6)


# ---------------- great windows ----------------

## A pointed opening's outline: up its left side's curve and down the right one's (its straight sides are left out). The same curve as
## far_hall.gdshader's.
static func pointed(half: float, up: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var top := acos(1.0 / 3.0)                            # (each side's centre lies half of `half` past the middle, so it is 1.5 of it round)
	for i in n + 1:
		out.append(Vector2(half * 0.5 - half * 1.5 * cos(top * i / n), up + half * 1.5 * sin(top * i / n)))
	for i in range(n - 1, -1, -1):
		out.append(Vector2(-out[i].x, out[i].y))
	return out


## A great pointed window in the wall at `at` (its foot on the room's floor), `out` the way it looks: `half` its width to each side, from
## `sill` up to `head`. Beyond it a vast hall that isn't there (far_hall.gdshader), and iron bars; the wall behind it is whole.
static func window(b: RuinBuilder, at: Vector3, out: Vector3, half: float, sill: float, head: float, fire: bool) -> void:
	var rng := b.look_rng
	var up := head - half * sqrt(2.0)
	if up - sill < 1.0:
		return
	if b.planned != null:
		b.planned.append({"at": at, "out": out, "half": half, "sill": sill, "head": head})
		return
	if b.mine:
		RuinMine.window(b, at, out, half, sill, head)
		return
	if b.works:
		RuinWorks.window(b, at, out, half, sill, head)
		return
	var ex := Vector3.UP.cross(out)
	var inn := -out
	var mi := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector2(-half, 0), Vector2(half, 0), Vector2(half, head - sill), Vector2(-half, 0), Vector2(half, head - sill), Vector2(-half, head - sill)]:
		st.add_vertex(Vector3(v.x, v.y, 0.0))
	mi.mesh = st.commit()
	mi.material_override = b.far_mat(fire)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.roof.add_child(mi)
	mi.global_transform = Transform3D(Basis(ex, Vector3.UP, out), at + inn * 0.1 + Vector3.UP * sill)
	mi.set_instance_shader_parameter("shape", Vector4(half, up - sill, -1.2, float(rng.randi() % 2)))
	b.details.get_or_add(b._group, []).append(mi)
	# its frame: two orders of stones round the head, a shaft of blocks down each side, a sill to stand on
	var o := at + inn * 0.2
	stones(b, rng, o, ex, out, pointed(half + 0.02, up, 7), 0.62, 0.5, 0.16, 0, 999, false)
	stones(b, rng, o - inn * 0.04, ex, out, pointed(half + 0.54, up, 8), 0.4, 0.42, 0.1, 0, 999, false)
	var m := b._s("mass")
	for sd: float in [-1.0, 1.0]:
		var y := sill
		while y < up - 0.4:
			var h := minf(rng.randf_range(0.8, 1.3), up - 0.34 - y)
			if up - 0.34 - y - h < 0.35:
				h = up - 0.34 - y
			block(m, o + ex * sd * (half + 0.27) + Vector3.UP * (y + h * 0.5), ex, Vector3(0.5, h - 0.014, 0.62))
			block(m, o - inn * 0.04 + ex * sd * (half + 0.75) + Vector3.UP * (y + h * 0.5), ex, Vector3(0.42, h - 0.014, 0.4))
			y += h
		block(m, o + ex * sd * (half + 0.44) + Vector3.UP * (up - 0.17), ex, Vector3(1.06, 0.32, 0.8))
	var n := maxi(roundi((half * 2.0 + 2.0) / 1.5), 2)
	for i in n:
		var w := (half * 2.0 + 2.0) / n
		block(m, o + inn * 0.1 + ex * (w * (i + 0.5) - half - 1.0) + Vector3.UP * (sill - 0.19 + rng.randf_range(-0.015, 0.015)), ex, Vector3(w - 0.016, 0.38, 0.6), b._bodies)
		block(m, o + ex * (w * (i + 0.5) - half - 1.0) + Vector3.UP * (sill - 0.5), ex, Vector3(w - 0.016, 0.24, 0.5))
	var lid := []
	for q: Vector2 in [Vector2(-half, sill), Vector2(half, sill), Vector2(half, head), Vector2(-half, head)]:
		lid.append(at + inn * 0.12 + ex * q.x + Vector3.UP * q.y)
	_flat_quad(b._s("pane"), lid[0], lid[1], lid[2], lid[3])
	b.windows.append({"at": at + Vector3.UP * lerpf(sill, up, 0.6), "out": out, "fire": fire, "group": b._group, "tall": head - sill, "half": half})


## A nave's great window: in the end wall over its mezzanine, or over its dais.
static func nave_window(b: RuinBuilder, s: Dictionary, spring: float) -> void:
	var mezz := int(s.get("mezz", 0))
	end_window(b, s, float(mezz) if mezz != 0 else 1.0, RuinGraph.TIER_H if mezz != 0 else 0.8, minf(float(s.width) * 0.5 - float(s.aisle) - 1.2, 3.6),
			spring + OVER_DECK + 1.8, mezz != 0)


## A great or chasm hall's: one in each end wall.
static func hall_windows(b: RuinBuilder, s: Dictionary, spring: float) -> void:
	for e: float in [1.0, -1.0]:
		if String(s.kind) == "great":
			end_window(b, s, e, float(s.tier_h) if e > 0.0 else 0.0, minf(float(s.width) * 0.5 - float(s.aisle) - 1.9, 6.6), spring + 4.2, e > 0.0)
		else:
			end_window(b, s, e, 0.0, minf(float(s.width) * 0.5 - 3.4, 6.2), spring + 4.0, false)


## The window filling a long room's end wall (e: which end), over `base`, the floor there, or over the doorway in it.
static func end_window(b: RuinBuilder, s: Dictionary, e: float, base: float, half: float, head: float, fire: bool) -> void:
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	var at := c + ax * e * float(s.length) * 0.5
	var sill := base + 1.3
	for d: Dictionary in s.doors:
		if Vector3(d.normal).dot(ax * e) > 0.9 and absf((Vector3(d.pos) - at).dot(ax.cross(Vector3.UP))) < half + RuinGraph.DOOR_W * 0.5 + 1.4:
			sill = maxf(sill, float(d.pos.y) - c.y + RuinBuilder.DOOR_H + 1.1)
	if head - sill < half * 2.0:                          # (over a doorway in a low wall)
		half = (head - sill) * 0.42
	s["windowed"] = s.get("windowed", []) + [e]
	window(b, at, ax * e, half, sill, head, fire and b._biome() == "sandstone")


## Round rooms: up to three windows, in walls without a doorway, as far apart as they come.
static func round_windows(b: RuinBuilder, s: Dictionary, base: float, spring: float) -> void:
	var poly: PackedVector2Array = s.poly
	var c := Vector2(s.center.x, s.center.z)
	var sill := base + 4.4 if base == 0.0 else base + (3.0 if String(s.kind) == "pit" else 1.2)      # (a pit's is over your head on the climb out, or it stops the kick off the wall)
	var taken := []
	for k in 3:
		var best := [2.6, Vector2.ZERO, 0.0, Vector2.ZERO]
		for i in poly.size():
			var p := poly[i]
			var q := poly[(i + 1) % poly.size()]
			var m := (p + q) * 0.5
			var free := 1e3
			for d: Dictionary in s.doors:
				free = minf(free, m.distance_to(Vector2(d.pos.x, d.pos.z)))
			for t: Vector2 in taken:
				free = minf(free, m.distance_to(t) * 0.6)
			if free > best[0]:
				var out := (q - p).orthogonal().normalized()
				best = [free, m, p.distance_to(q), out if out.dot(m - c) > 0.0 else -out]
		if best[1] == Vector2.ZERO:
			return
		taken.append(best[1])
		var half := minf(float(best[2]) * 0.5 - 0.95, 2.6)
		if half > 0.7:
			window(b, Vector3(best[1].x, s.center.y, best[1].y), Vector3(best[3].x, 0, best[3].y), half, sill, spring - 0.8, false)


## How far a great or chasm hall's vault rises over its springing, v from its middle (what hangs in it is measured from this).
static func hall_y(W: float, v: float) -> float:
	return height_at(section(W, 0.0, 0.0, hall_rise(W)), v)


static func hall_rise(W: float) -> float:
	return W * 0.3


## A great or chasm hall's vault, from the top of its walls. `fires`: where fire bowls hang from it to light the fight (along from the
## middle, none under the hole), or [] for the two mid bays.
static func hall(b: RuinBuilder, s: Dictionary, spring: float, ribs_at: Array, fires: Array) -> void:
	var v := vault(b, s, spring, spring, hall_rise(s.width), ribs_at, 1.45, fires)
	if b._biome() == "grotto":
		overgrow(b, s, v.arches, {}, 0.0, 0.0, Callable(), v.rim)
	elif not b.mine:
		_hang_rags(b, v.arches)


## A room's roof over `rings` (its corners at each height, from the walls' top to the crown), broken open low on one side where nothing
## stands outside and nothing hangs, unless the room is sealed. `every`: ribs up from every so many corners (0 none). `cave`: raw rock, not slabs.
## Put it in b._later: what hangs from the roof has to be known.
static func dome(b: RuinBuilder, s: Dictionary, rings: Array, every: int = 0, cave: bool = false) -> void:
	var rng := b.look_rng
	var dark := cave and rng.randf() < 0.33                # (some caves stay dark, for the change)
	if b.mine:
		cave = true
		every = 0
	var c: Vector3 = s.center
	var n: int = rings[0].size()
	var foot := Vector3(c.x, (rings[0][0] as Vector3).y, c.z)
	var ns := FastNoiseLite.new()
	ns.seed = rng.randi() % 1000
	ns.frequency = 0.4
	var hung: Array = b.hung.duplicate()
	for f in b.braziers:
		if f[2] == b._group:
			hung.append(f[0])
	# the hole
	var wide := clampf(foot.distance_to(rings[0][0]) * 0.3, 2.4, 3.6)
	var best := [-INF, Vector3.ZERO]
	for k in n:
		var j := (k + 1) % n
		var m := maxi(int((rings[0][k] as Vector3).distance_to(rings[0][j]) / 5.0), 1)
		for i in m:
			var t := (i + 0.5) / m
			var p: Vector3 = (rings[0][k] as Vector3).lerp(rings[0][j], t)
			var q: Vector3 = (rings[2][k] as Vector3).lerp(rings[2][j], t)
			var free := outside(b, s, p, _flat(p - foot).normalized())
			var score := free + rng.randf() * 2.0
			for h: Vector3 in hung:
				if _flat(h - q).length() < wide + 1.2:
					score -= 12.0
			if score > best[0]:
				best = [score, q]
	var at: Vector3 = best[1]
	if best[0] < 3.0 or dark or b.sealed():
		wide = 0.0
	var gone := func(p: Vector3) -> bool:
		return wide > 0.0 and p.distance_to(at) / wide + ns.get_noise_3dv(p) * 0.55 < 1.0
	var drip := _drip(b, wide)
	var sm := SurfaceTool.new()
	sm.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulge := func(p: Vector3) -> Vector3:                                     # raw rock is lumpy (not where it meets the walls)
		return p + Vector3(0, (ns.get_noise_3dv(p * 1.3) * 1.5 + (ns.get_noise_3dv(p * 3.1) * 1.4 if b.mine else 0.0)) * clampf((p.y - foot.y) * 1.2, 0.0, 1.0), 0) if cave else p
	for ri in rings.size() - 1:
		var nt := maxi(roundi((rings[ri][0] as Vector3).distance_to(rings[ri + 1][0]) / 1.3), 1)      # (the same all round: no cracks)
		for k in n:
			var a: Vector3 = rings[ri][k]
			var e: Vector3 = rings[ri][(k + 1) % n]
			var f: Vector3 = rings[ri + 1][(k + 1) % n]
			var g: Vector3 = rings[ri + 1][k]
			if not cave:
				_flat_quad(b._s("hull"), a, e, f, g)
			var nu := maxi(roundi((rings[0][k] as Vector3).distance_to(rings[0][(k + 1) % n]) / 1.5 if cave else a.distance_to(e) / 1.5), 1)      # (rock: the same all the way up, or its lumps leave cracks from ring to ring)
			for i in nu:
				for j in nt:
					var q := _cell(a, e, f, g, float(i) / nu, float(i + 1) / nu, float(j) / nt, float(j + 1) / nt).map(bulge)
					var m: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
					var nr := (Vector3(q[2] - q[0])).cross(q[3] - q[1])
					if nr.length_squared() < 1e-6:
						continue
					nr = nr.normalized()
					if nr.dot(foot - m) < 0.0:
						nr = -nr
					if cave:
						_flat_quad(b._s("hull"), q[0], q[1], q[2], q[3])
					if wide == 0.0 or m.distance_to(at) > wide + 2.2:
						_roof_piece(b, q, nr, 0.12, cave, [])
						continue
					var w4 := q.map(func(v: Vector3) -> Vector3: return v - nr * (SHELL + 1.2) + (v - m) * 0.5)
					_sky_quad(sm, w4[0], w4[1], w4[2], w4[3], at, _flat(at - c).normalized(), 1.0, drip)      # sky behind it
					if m.distance_to(at) < wide + 1.0:
						_flat_quad(b._s("pane"), q[0] + nr * 0.04, q[1] + nr * 0.04, q[2] + nr * 0.04, q[3] + nr * 0.04)
					for x in 3:
						for z in 3:
							var w := _cell(q[0], q[1], q[2], q[3], x / 3.0, (x + 1) / 3.0, z / 3.0, (z + 1) / 3.0)
							var o: Vector3 = (w[0] + w[1] + w[2] + w[3]) * 0.25
							if gone.call(o):
								continue
							var open := []                                        # its sides on the hole
							for y in 4:
								var side: Vector3 = (w[y] + w[(y + 1) % 4]) * 0.5
								if gone.call(o + (side - o) * 2.0):
									open.append(y)
							_roof_piece(b, w, nr, SHELL if not open.is_empty() else 0.28, cave, open)
	if every > 0:
		for k in range(0, n, every):
			var dir := _flat(rings[0][k] - foot).normalized()
			var path := PackedVector2Array()
			for ri in rings.size() - 1:
				var p: Vector3 = rings[ri][k]
				var up: Vector3 = rings[ri + 1][k] - p
				var inn := Vector2(up.y, up.dot(dir)).normalized() * 0.36           # (in off the vault by the rib's depth)
				path.append(Vector2(-(p - foot).dot(dir) + inn.x, p.y - c.y + inn.y))
			stones(b, rng, c, -dir, dir.cross(Vector3.UP), path, 0.72, 0.42, 0.1)
	if b.mine:
		RuinMine.dome(b, s, rings, at, wide)
	if wide == 0.0:
		return
	_put_sky(b, sm)
	var out := _flat(at - c).normalized()
	b.sky_holes.append({"at": at, "out": out, "half": Vector2(wide, wide), "group": b._group, "drip": drip,
			"to": Vector3(c.x, c.y, c.z) + _flat(at - c) * 0.1, "size": foot.distance_to(rings[0][0]) * 1.6})
	if b._biome() == "grotto":
		var rim := []
		var across := out.cross(Vector3.UP)
		var up := (Vector3(c.x, at.y + 3.0, c.z) - at).normalized()
		for i in 12:
			rim.append([at + (across * cos(TAU * i / 12.0) + up * sin(TAU * i / 12.0)) * wide * 0.95, across])
		overgrow(b, s, [], {}, 0.0, 0.0, Callable(), rim)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## The part of quad a e f g from x0 to x1 along a-e and from y0 to y1 toward g-f.
static func _cell(a: Vector3, e: Vector3, f: Vector3, g: Vector3, x0: float, x1: float, y0: float, y1: float) -> Array:
	return [a.lerp(e, x0).lerp(g.lerp(f, x0), y0), a.lerp(e, x1).lerp(g.lerp(f, x1), y0), a.lerp(e, x1).lerp(g.lerp(f, x1), y1), a.lerp(e, x0).lerp(g.lerp(f, x0), y1)]


## One piece of a dome: a slab, or a patch of rock, its `open` sides broken off.
static func _roof_piece(b: RuinBuilder, q: Array, nr: Vector3, back: float, cave: bool, open: Array) -> void:
	if not cave:
		_slab(b._s("slab"), q, nr, b.look_rng.randf_range(-0.03, 0.05), back, b.look_rng.randf_range(0.66, 0.95), open)
		return
	var st := b._s("crag")
	var mid: Vector3 = (q[0] + q[2]) * 0.5
	if b.mine:
		RuinMine.facets(st, q[0], q[1], q[2], q[3], mid + nr * 4.0, fposmod(mid.x + mid.z, 2.6) < 1.3)
	else:
		RuinBuilder.tri_toward(st, q[0], q[1], q[2], mid + nr * 4.0)
		RuinBuilder.tri_toward(st, q[0], q[2], q[3], mid + nr * 4.0)
	for k: int in open:
		var a: Vector3 = q[k]
		var e: Vector3 = q[(k + 1) % 4]
		var away := (a + e) * 0.5 + ((a + e) * 0.5 - mid) * 4.0 - nr * 0.5
		RuinBuilder.tri_toward(st, a, e, e - nr * 1.1, away)
		RuinBuilder.tri_toward(st, a, e - nr * 1.1, a - nr * 1.1, away)


## Which of a nave's lines get a pier: every second one, under the vault's ribs, so the arches between are wide.
static func has_pier(k: int, nb: int) -> bool:
	return k % 2 == 1 or k == 0 or k == nb


static func pier_top(deck: float) -> float:
	return maxf(deck - 4.1, 3.2)


static func section_at(sec: PackedVector2Array, t: float) -> Vector2:
	for j in sec.size() - 1:
		var l := sec[j].distance_to(sec[j + 1])
		if t <= l:
			return sec[j].lerp(sec[j + 1], t / l)
		t -= l
	return sec[-1]


## How far out from a wall it is before another room's plan begins (m, 12 at most).
static func outside(b: RuinBuilder, s: Dictionary, p: Vector3, out: Vector3) -> float:
	for i in range(1, 13):
		var q := Vector2(p.x + out.x * i, p.z + out.z * i)
		for o: Dictionary in b.g.spaces:
			if o != s and Geometry2D.is_point_in_polygon(q, o.poly):
				return i - 1.0
	return 12.0


## Points round the upper edges of the holes: [point, the wall's direction there].
static func _rim(c: Vector3, ax: Vector3, ac: Vector3, sec: PackedVector2Array, holes: Array) -> Array:
	var out := []
	for h in holes:
		var n := 14 if float(h[2]) > 1.5 else 5
		for i in n:
			var a := TAU * i / n
			var u := float(h[0]) + cos(a) * float(h[2]) * 1.02
			var p := section_at(sec, float(h[1]) + sin(a) * float(h[3]) * 1.02)
			var low := section_at(sec, float(h[1])).y
			if p.y > low - 0.3:
				out.append([c + ax * u + ac * p.x * 0.985 + Vector3.UP * p.y, ax])
	return out


## The Grotto's: roots down the piers, stems tangled round the arches, leaves hanging off them.
static func overgrow(b: RuinBuilder, s: Dictionary, arches: Array, rows: Dictionary, foot: float, off: float, line: Callable, rim: Array) -> void:
	var rng := b.look_rng
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := {}
	for a in arches:
		var o: Vector3 = a[0]
		var ex: Vector3 = a[1]
		var across: Vector3 = a[2]
		var path: PackedVector2Array = a[3]
		var span := path[-1].x - path[0].x
		for sd: float in [-1.0, 1.0]:
			for k in rng.randi_range(3, 5) + int(span * 0.5):
				var pts := PackedVector3Array()
				var i0 := rng.randi_range(0, path.size() / 2)
				var i1 := rng.randi_range(i0 + 3, path.size() - 1)
				var w := float(a[4]) + rng.randf_range(-0.05, 0.12)
				var loose := rng.randf_range(0.0, 0.16) * span if rng.randf() < 0.6 else 0.05
				var n := (i1 - i0) * 3
				var ph := rng.randf() * TAU
				for i in n + 1:
					var f := i0 + (i1 - i0) * float(i) / n
					var p := path[int(f)].lerp(path[mini(int(f) + 1, path.size() - 1)], f - int(f))
					var t := float(i) / n
					var y := p.y - loose * absf(sin(t * PI * (1 + k % 3))) + 0.1 * sin(i * 0.9 + ph)
					pts.append(o + ex * (p.x * 0.985 + 0.08 * sin(i * 0.7 + ph * 2.0)) + Vector3.UP * y + across * sd * (w + 0.07 * sin(i * 1.1 + ph)))
				stem(st, pts, 0.018 + 0.05 * pow(rng.randf(), 2.5), 0.012, Color(0.045, 0.042, 0.03) if rng.randf() < 0.75 else Color(0.11, 0.07, 0.04))
			for k in int(span * (1.6 if span > 5.0 else 0.8)):
				var i := rng.randi_range(1, path.size() - 2)
				var turn := ex.rotated(Vector3.UP, rng.randf_range(-0.3, 0.3))
				leaves.get_or_add(rng.randi() % RuinGrowth.KINDS, []).append(Transform3D(Basis(turn * rng.randf_range(0.5, 0.95), Vector3.UP * rng.randf_range(0.7, 2.3), turn.cross(Vector3.UP) * 0.5), o + ex * path[i].x + Vector3.UP * (path[i].y + 0.15) + across * sd * float(a[4])))
	for p: Array in rim:                                      # and curtains hanging in at the holes in the vault
		for k in 2:
			var turn := (p[1] as Vector3).rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
			leaves.get_or_add(rng.randi() % RuinGrowth.KINDS, []).append(Transform3D(Basis(turn * rng.randf_range(0.6, 1.1), Vector3.UP * rng.randf_range(0.8, 2.6), turn.cross(Vector3.UP) * 0.6), (p[0] as Vector3) + turn * rng.randf_range(-0.4, 0.4)))
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
	var ac := ax.cross(Vector3.UP)
	for key: Vector2i in rows:                                # roots wander down each pier's faces
		if not rows[key]:
			continue
		var p: Vector3 = c + ax * float(line.call(key.y)) + ac * key.x * off
		for k in rng.randi_range(4, 8):
			var f := rng.randi() % 4
			var n := [ax, -ax, ac, -ac][f] as Vector3
			var side := n.cross(Vector3.UP)
			var v := rng.randf_range(-0.45, 0.45)
			var pts := PackedVector3Array()
			var y := foot + rng.randf_range(-0.4, 0.3)
			var low := rng.randf_range(0.0, foot * 0.5)
			var turn := rng.randf_range(-1.0, 1.0)
			while y > low:
				var push := (0.27 if y < 0.72 else (0.12 if y > foot - 0.75 else 0.03)) + (0.06 if b.works else 0.0)
				pts.append(p + n * (PIER * 0.5 + push) + side * v + Vector3.UP * y)
				y -= 0.28
				turn = clampf(turn + rng.randf_range(-0.7, 0.7), -1.0, 1.0)
				v = clampf(v + turn * 0.12, -0.58, 0.58)
			if pts.size() > 2:
				stem(st, pts, 0.02 + 0.05 * pow(rng.randf(), 2.0), 0.012, Color(0.13, 0.08, 0.045) if rng.randf() < 0.5 else Color(0.06, 0.05, 0.035))
	if _bark == null:
		_bark = StandardMaterial3D.new()
		_bark.vertex_color_use_as_albedo = true
		_bark.roughness = 0.9
		_bark.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _bark if not b.works else RuinWorks.bark_mat()
	b.roof.add_child(mi)
	b.details.get_or_add(b._group, []).append(mi)
	for kind: int in leaves:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = RuinGrowth._shape(kind)
		mm.instance_count = leaves[kind].size()
		for k in leaves[kind].size():
			mm.set_instance_transform(k, leaves[kind][k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = RuinGrowth._material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.roof.add_child(mmi)
		b.details.get_or_add(b._group, []).append(mmi)
