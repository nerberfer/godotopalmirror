class_name RuinMine
extends RefCounted
## The Amethyst Caverns in the new look: the mine the buried city was dug for (Drayton, Dec 24 2026: "i don't want grotto and caverns to just
## be green and purple reskins of sandstone"; picked the mine for floors 5 and 6 from mockups). Rough-cut rock for walls and roofs, timber
## props for piers and vaults, giant crystals across overhead, rails and lanterns, and through the broken walls the great shaft it all goes
## down (far_place.gdshader). Floor plans, ledges and jumps stay the shared rooms' own: only what they are built of changes.
## On when RuinBuilder.mine is.

const DOOR_TOP := 3.95           # a doorway is cut square, up to its lintel
const CELL := 1.3                # the rock's facets (m)
const BACK := 0.05               # how far in front of the wall the view out hangs
const TIMBER := Vector2(0.5, 0.5)
const SKIPPED := ["wall_alcove", "wall_alcove_triple", "window_tall"]      # the city's own carving: not down here
## kit pieces built in timber or rough stone instead: what they start with -> [what is made, its stuff]
const SWAPS := {
	"doorway": ["doorway", "wood"], "balustrade": ["rail", "wood"], "terrace_wall": ["cribbing", "wood"], "gallery_deck": ["deck", "wood"],
	"gallery_bracket": ["bracket", "wood"], "bridge_span": ["bridge", "wood"], "dais": ["stage", "wood"], "stair_rail": ["hand", "wood"],
	"stair_newel": ["newel", "wood"], "stair_tread": ["tread", "wood"], "arch_arcade": ["cap", "wood"], "great_arch": ["truss", "wood"],
	"great_pier_capital": ["bolster", "wood"], "drum_fallen": ["shard", "gem"], "rubble_": ["lump", ""], "pier_capital": ["lump", ""],
}

static var _made := {}
static var _wood: StandardMaterial3D = null
static var _gem: ShaderMaterial = null
static var _glass: StandardMaterial3D = null


# ---------------- rock ----------------

## How far the rock swells out at p, 0 to 1: one shape for the whole floor, so walls and roofs meet.
static func swell(b: RuinBuilder, p: Vector3) -> float:
	if b.mine_noise == null:
		b.mine_noise = FastNoiseLite.new()
		b.mine_noise.seed = int(b.g.rng.seed % 100000)
		b.mine_noise.frequency = 0.15
	return clampf(0.42 + b.mine_noise.get_noise_3dv(p) * 0.6 + b.mine_noise.get_noise_3dv(p * 7.3) * 0.95, 0.0, 1.0)


## A corner of the rock's facets shoved along the wall by up to `most`, so they come in all shapes: along `t`, and up.
static func _shove(b: RuinBuilder, p: Vector3, t: Vector3, most: float) -> Vector3:
	return t * clampf(b.mine_noise.get_noise_3dv(p * 6.1 + Vector3(90, 0, 0)) * 2.2, -1.0, 1.0) * most + Vector3.UP * clampf(b.mine_noise.get_noise_3dv(p * 6.1 + Vector3(0, 0, 70)) * 2.2, -1.0, 1.0) * most


## Four corners as two flat facets facing `to`, split one way or the other, each a little lighter or darker than the next.
static func facets(st: SurfaceTool, a: Vector3, e: Vector3, f: Vector3, g: Vector3, to: Vector3, flip: bool) -> void:
	for t in ([[a, e, g], [e, f, g]] if flip else [[a, e, f], [a, f, g]]):
		var m: Vector3 = t[0] + t[1] + t[2]
		var v := 0.52 + 0.48 * fposmod(sin(m.dot(Vector3(12.99, 78.23, 37.72))) * 437.5, 1.0)
		st.set_color(Color(v, v, v))
		RuinBuilder.tri_toward(st, t[0], t[1], t[2], to)
	st.set_color(Color(0.8, 0.8, 0.8))


## `cuts` with more between them, none further apart than `step`.
static func _filled(cuts: Array, step: float) -> Array:
	cuts.sort()
	var out := []
	for i in cuts.size():
		if not out.is_empty():
			var a: float = out[-1]
			var gap := float(cuts[i]) - a
			if gap < 0.04:
				continue
			var n := maxi(ceili(gap / step - 0.15), 1)
			for k in range(1, n):
				out.append(a + gap * k / n)
		out.append(float(cuts[i]))
	return out


## Where a room's walls are broken open onto the shaft: the great windows' places in the other biomes, worked out before the walls go up.
static func plan(b: RuinBuilder, s: Dictionary, spring: float) -> void:
	b.planned = []
	match String(s.kind):
		"nave": RuinHeights.nave_window(b, s, spring)
		"great", "chasm": RuinHeights.hall_windows(b, s, spring)
		"rotunda": RuinHeights.round_windows(b, s, 0.0, spring)
		"pit": RuinHeights.round_windows(b, s, RuinGraph.PIT_DEPTH, spring)
	s["breaks"] = b.planned
	b.planned = null
	s.erase("windowed")


## How near the middle of break `g` a point on its wall is: under 1 it is in the open.
static func _rim(b: RuinBuilder, g: Dictionary, u: float, y: float) -> float:
	var tall := (float(g.head) - float(g.sill)) * 0.5
	var q := Vector2(absf(u) / float(g.half), absf(y - float(g.sill) - tall) / tall)
	return pow(pow(q.x, 2.8) + pow(q.y, 2.8), 1.0 / 2.8) + b.mine_noise.get_noise_3d(u * 3.0 + g.at.x, y * 3.0, g.at.z) * 0.24


## The same for a point on the wall that faces `inward`: 9 where no break is.
static func _rim_at(b: RuinBuilder, s: Dictionary, p: Vector3, inward: Vector3) -> float:
	var best := 9.0
	for g: Dictionary in s.get("breaks", []):
		var d := p - Vector3(g.at)
		if absf(d.dot(g.out)) < 0.4 and inward.dot(g.out) < -0.7:
			best = minf(best, _rim(b, g, d.dot(Vector3.UP.cross(g.out)), d.y))
	return best


## A point on that wall, or if it is in a break the nearest one on its edge: so the edge runs ragged, not in the facets' steps.
static func _off_rim(b: RuinBuilder, s: Dictionary, p: Vector3, inward: Vector3) -> Vector3:
	var rim := _rim_at(b, s, p, inward)
	if rim >= 1.0:
		return p
	for g: Dictionary in s.breaks:
		var d := p - Vector3(g.at)
		if absf(d.dot(g.out)) < 0.4 and inward.dot(g.out) < -0.7:
			var mid := Vector3(g.at) + Vector3.UP * (float(g.sill) + float(g.head)) * 0.5
			return mid + (p - mid) / maxf(rim, 0.5)
	return p


## 0 at a doorway's frame, 1 well away from it: the rock is dressed flat round them. In a pit it stays nearly flat up the height of the
## climb out: hanging out over the platforms it left too little to stand on, and threw your kick off the wall aside.
static func _calm(s: Dictionary, p: Vector2, h: float) -> float:
	var best := 1.0
	for d in s.doors:
		var n := Vector2(d.normal.x, d.normal.z)
		var rel := p - Vector2(d.pos.x, d.pos.z)
		if absf(rel.dot(n)) > 2.6:
			continue
		var bot: float = d.pos.y - s.center.y
		var off := Vector2(maxf(absf(rel.dot(n.orthogonal())) - 2.0, 0.0), maxf(maxf(h - bot - DOOR_TOP - 0.4, bot - h - 0.3), 0.0))
		best = minf(best, smoothstep(0.1, 1.7, off.length()))
	for q: Vector2 in s.get("plain", []):
		best = minf(best, maxf(smoothstep(2.2, 3.2, p.distance_to(q)), smoothstep(2.7, 3.6, h)))
	if String(s.kind) == "pit":
		best = minf(best, lerpf(0.3, 1.0, maxf(1.0 - smoothstep(0.8, 2.0, h), smoothstep(RuinGraph.PIT_DEPTH + 3.0, RuinGraph.PIT_DEPTH + 5.0, h))))
	return best


## Up to four places along the walls worked flat, so the workbench has somewhere to stand (Dungeon._bench_wall).
static func _plain(s: Dictionary) -> Array:
	var spots := []
	var poly: PackedVector2Array = s.poly
	for k in poly.size():
		var a := poly[k]
		var e := poly[(k + 1) % poly.size()]
		var n := int((a.distance_to(e) - 1.6) / 2.4)
		for i in n:
			var p := a.lerp(e, (i + 0.5) / n)
			if s.doors.all(func(d: Dictionary) -> bool: return Vector2(d.pos.x, d.pos.z).distance_to(p) > 5.0):
				spots.append(p)
	var out := []
	for t in spots.size():
		var p: Vector2 = spots[(t * 7 + absi(int(s.center.x))) % spots.size()]
		if out.size() < 4 and out.all(func(q: Vector2) -> bool: return q.distance_to(p) > 7.0):
			out.append(p)
	return out


## A room's walls, floor to `top`: rock hewn by hand, swelling into the room by up to half a metre (less at your feet), flat round the
## doorways, broken right through where RuinMine.plan says so. It is solid as you see it.
static func walls(b: RuinBuilder, s: Dictionary, top: float) -> void:
	s["plain"] = _plain(s)
	var poly: PackedVector2Array = s.poly
	var y0: float = s.center.y
	var mid := Vector2(s.center.x, s.center.z)
	plan(b, s, top)
	swell(b, s.center)
	var pts := []                                         # [point on the outline, its edge]
	for k in poly.size():
		var a := poly[k]
		var len := a.distance_to(poly[(k + 1) % poly.size()])
		var t := (poly[(k + 1) % poly.size()] - a) / maxf(len, 0.001)
		var cuts := [0.0, len]
		for d in s.doors:
			var o := Vector2(d.pos.x, d.pos.z) - a
			if absf(o.dot(t.orthogonal())) < 0.3:
				for e: float in [-0.5, 0.5]:
					var at := o.dot(t) + e * RuinGraph.DOOR_W
					if at > 0.05 and at < len - 0.05:
						cuts.append(at)
		var step := CELL
		for g: Dictionary in s.breaks:
			var o := Vector2(g.at.x, g.at.z) - a
			if absf(o.dot(t.orthogonal())) < 0.4 and o.dot(t) > 0.0 and o.dot(t) < len and float(g.half) < 3.0:
				step = 0.6
		for at: float in _filled(cuts, step).slice(0, -1):
			pts.append(a + t * at)
	var rows := [0.0, top]
	for d in s.doors:
		for h: float in [d.pos.y - y0, d.pos.y - y0 + DOOR_TOP]:
			if h > 0.05 and h < top - 0.05:
				rows.append(h)
	rows = _filled(rows, CELL)
	var np := pts.size()
	var high := 0.6 if String(s.kind) in ["nave", "chamber"] else 1.25          # (over your head it hangs out further, but not where galleries run)
	var bare := func(k: int, r: int) -> Vector3: return Vector3(pts[k].x, y0 + float(rows[r]), pts[k].y)
	var face := []                                        # the rock's surface, and the plain wall behind it
	var flat := []
	var ways := []
	for k in np:
		var p: Vector2 = pts[k]
		var n0 := _inward(pts[(k + np - 1) % np], p, mid)
		var n1 := _inward(p, pts[(k + 1) % np], mid)
		var way := (n0 + n1) / (1.0 + n0.dot(n1))
		ways.append(Vector3(n1.x, 0, n1.y))
		var col := []
		var back := []
		for h: float in rows:
			var inn := Vector3(n1.x, 0, n1.y)
			var rim := _rim_at(b, s, Vector3(p.x, y0 + h, p.y), inn)
			var at := _off_rim(b, s, Vector3(p.x, y0 + h, p.y), inn)
			var out := lerpf(lerpf(0.14, 0.55, smoothstep(0.3, 2.6, h)), high, smoothstep(4.5, 7.5, h)) * swell(b, at)
			var calm := _calm(s, p, h)
			out = lerpf(out, 0.45 + 0.45 * swell(b, at * 1.7), 1.0 - smoothstep(1.0, 1.5, rim)) * calm
			var push := _shove(b, at, Vector3(-n1.y, 0, n1.x), 0.42) * calm if n0.dot(n1) > 0.999 and rim > 1.5 and h > 0.5 and h < top - 0.6 else Vector3.ZERO
			col.append(at + push + Vector3(way.x, 0, way.y) * out)
			back.append(at)
		face.append(col)
		flat.append(back)
	var st := b._s("rock")
	var open := func(k: int, r: int) -> bool:
		var m: Vector3 = (bare.call(k, r) + bare.call((k + 1) % np, r + 1)) * 0.5
		return _rim_at(b, s, m, ways[k]) < 1.0
	for k in np:
		var j := (k + 1) % np
		var inn: Vector3 = ways[k]
		var hole := b._hole_at(s, (pts[k] + pts[j]) * 0.5)
		for r in rows.size() - 1:
			var h: float = (rows[r] + rows[r + 1]) * 0.5
			if not hole.is_empty() and h > float(hole.bot) and h < float(hole.bot) + DOOR_TOP:
				continue
			if open.call(k, r):
				continue
			facets(st, face[k][r], face[j][r], face[j][r + 1], face[k][r + 1], (face[k][r] as Vector3) + inn * 4.0, (k + r) % 2 == 0)
			if s.breaks.is_empty():
				continue
			for q in [[(k + np - 1) % np, r, k, r, k, r + 1], [j, r, j, r, j, r + 1], [k, r - 1, k, r, j, r], [k, r + 1, k, r + 1, j, r + 1]]:      # its thickness, at a break
				if q[1] >= 0 and q[1] < rows.size() - 1 and open.call(q[0], q[1]):
					facets(st, face[q[2]][q[3]], face[q[4]][q[5]], (flat[q[4]][q[5]] as Vector3) - inn * 0.02, (flat[q[2]][q[3]] as Vector3) - inn * 0.02,
							((bare.call(q[0], q[1]) as Vector3) + bare.call((int(q[0]) + 1) % np, int(q[1]) + 1)) * 0.5 + inn * 0.3, false)
		# and on up behind the roof, so no crack is left where they meet
		var n := rows.size() - 1
		if not open.call(k, n - 1):
			facets(st, face[k][n], face[j][n], (flat[j][n] as Vector3) - inn * 0.1 + Vector3.UP * 0.7, (flat[k][n] as Vector3) - inn * 0.1 + Vector3.UP * 0.7, (face[k][n] as Vector3) + inn * 4.0 + Vector3.UP * 2.0, false)


static func _inward(a: Vector2, e: Vector2, mid: Vector2) -> Vector2:
	var n := (e - a).orthogonal().normalized()
	return n if n.dot(mid - a) > 0.0 else -n


## A long room's roof over its walls (RuinHeights.section): bare rock, hanging lower toward the middle, torn open at `holes`.
static func shell(b: RuinBuilder, kind: String, c: Vector3, ax: Vector3, ac: Vector3, L: float, sec: PackedVector2Array, holes: Array) -> void:
	var st := b._s("crag")
	var hull := b._s("hull")
	var ns := b.mine_noise
	var lo := sec[0].y
	var peak := sec[sec.size() / 2].y
	var nu := maxi(roundi((L + 1.0) / 1.15), 4)
	var ts := [0.0]
	for j in sec.size() - 1:
		ts.append(float(ts[j]) + sec[j].distance_to(sec[j + 1]))
	var gone := func(u: float, t: float) -> bool:
		for h in holes:
			if Vector2((u - float(h[0])) / float(h[2]), (t - float(h[1])) / float(h[3])).length() + ns.get_noise_2d(u * 3.0, t * 3.0) * 0.5 < 1.0:
				return true
		return false
	var at_edge := func(u: float, t: float) -> Vector2:                       # (as _off_rim)
		for h in holes:
			var d := Vector2((u - float(h[0])) / float(h[2]), (t - float(h[1])) / float(h[3]))
			var rim := d.length() + ns.get_noise_2d(u * 3.0, t * 3.0) * 0.5
			if rim < 1.0:
				return Vector2(u - float(h[0]), t - float(h[1])) * (1.0 / maxf(rim, 0.5) - 1.0)
		return Vector2.ZERO
	var grid := []
	var ways := []
	for j in sec.size():
		var tg := (sec[mini(j + 1, sec.size() - 1)] - sec[maxi(j - 1, 0)]).normalized()
		var n2 := Vector2(tg.y, -tg.x)                      # (into the room)
		if n2.dot(Vector2(0, lerpf(lo, peak, 0.4)) - sec[j]) < 0.0:
			n2 = -n2
		if j == 0 or j == sec.size() - 1:
			n2 = Vector2(-signf(sec[j].x), 0)
		ways.append(ac * n2.x + Vector3.UP * n2.y)
		var row := []
		for i in nu + 1:
			var u := lerpf(-L * 0.5 - 0.5, L * 0.5 + 0.5, float(i) / nu)
			var at := c + ax * u + ac * sec[j].x + Vector3.UP * sec[j].y
			var way: Vector3 = ways[j]
			var deep := lerpf(0.6 if kind == "nave" else 1.25, 1.7, smoothstep(0.0, 0.8, (sec[j].y - lo) / maxf(peak - lo, 1.0)))
			var to: Vector2 = at_edge.call(u, float(ts[j]))
			at += ax * to.x + (ac * tg.x + Vector3.UP * tg.y) * to.y
			row.append(at + way * deep * swell(b, at) + ax * clampf(ns.get_noise_3dv(at * 5.0) * 2.0, -1.0, 1.0) * 0.45)
		grid.append(row)
	var out_of := func(i: int, j: int) -> bool:
		return gone.call(lerpf(-L * 0.5 - 0.5, L * 0.5 + 0.5, (i + 0.5) / nu), (float(ts[j]) + float(ts[j + 1])) * 0.5)
	for j in sec.size() - 1:
		for i in nu:
			if out_of.call(i, j):
				continue
			var q := [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
			var to: Vector3 = q[0] + (ways[j] as Vector3) * 5.0
			facets(st, q[0], q[1], q[2], q[3], to, (i + j) % 2 == 0)
			RuinHeights._flat_quad(hull, q[0], q[1], q[2], q[3])
			if holes.is_empty():
				continue
			for e in [[i, j - 1, 0, 1], [i + 1, j, 1, 2], [i, j + 1, 2, 3], [i - 1, j, 3, 0]]:      # its thickness, round a hole
				if e[0] >= 0 and e[0] < nu and e[1] >= 0 and e[1] < sec.size() - 1 and out_of.call(e[0], e[1]):
					var back := -(ways[j] as Vector3) * 2.3
					var p0: Vector3 = q[e[2]]
					var p1: Vector3 = q[e[3]]
					facets(st, p0, p1, p1 + back, p0 + back, (p0 + p1) * 1.0 - ((q[0] as Vector3) + q[2]) * 0.5, false)
	for j: int in [0, sec.size() - 1]:                    # and down behind the walls' tops
		for i in nu:
			var out := -(ways[j] as Vector3)
			var a: Vector3 = grid[j][i]
			var e: Vector3 = grid[j][i + 1]
			facets(st, a, e, e + out * 0.7 + Vector3.DOWN * 0.7, a + out * 0.7 + Vector3.DOWN * 0.7, a - out * 4.0, false)


## The end wall over a long room's lower walls, up to its roof.
static func gable(b: RuinBuilder, s: Dictionary, c: Vector3, ax: Vector3, ac: Vector3, e: float, L: float, W: float, lo: float, sec: PackedVector2Array) -> void:
	var st := b._s("crag")
	var hull := b._s("hull")
	var inn := -ax * e
	var o := c + ax * e * L * 0.5
	var peak := sec[sec.size() / 2].y
	var nv := maxi(roundi(W / CELL), 4)
	var ny := maxi(roundi((peak + 0.4 - lo) / CELL), 1)
	var face := []
	var flat := []
	var bare := []
	for r in ny + 1:
		var row := []
		var back := []
		bare.append([])
		for i in nv + 1:
			var v := lerpf(-W * 0.5, W * 0.5, float(i) / nv)
			var y := minf(lerpf(lo, peak + 0.4, float(r) / ny), RuinHeights.height_at(sec, clampf(v, -W * 0.5 + 0.01, W * 0.5 - 0.01)) + 0.5)
			var plain := o + ac * v + Vector3.UP * y
			bare[r].append(plain)
			var at := _off_rim(b, s, plain, inn)
			var out := (0.6 if String(s.kind) == "nave" else 1.25) * swell(b, at)
			out = lerpf(out, 0.45 + 0.45 * swell(b, at * 1.7), 1.0 - smoothstep(1.0, 1.5, _rim_at(b, s, plain, inn)))
			var push := _shove(b, at, ac, 0.42) if i > 0 and i < nv and r > 0 and r < ny and _rim_at(b, s, plain, inn) > 1.5 else Vector3.ZERO
			row.append(at + push + inn * out)
			back.append(at)
		face.append(row)
		flat.append(back)
	var open := func(i: int, r: int) -> bool:
		return _rim_at(b, s, ((bare[r][i] as Vector3) + bare[r + 1][i + 1]) * 0.5, inn) < 1.0
	for r in ny:
		for i in nv:
			var q := [face[r][i], face[r][i + 1], face[r + 1][i + 1], face[r + 1][i]]
			RuinHeights._flat_quad(hull, bare[r][i], bare[r][i + 1], bare[r + 1][i + 1], bare[r + 1][i])
			if open.call(i, r):
				continue
			facets(st, q[0], q[1], q[2], q[3], (q[0] as Vector3) + inn * 4.0, (i + r) % 2 == 0)
			RuinHeights._flat_quad(hull, q[0], q[1], q[2], q[3])
			var k := [flat[r][i], flat[r][i + 1], flat[r + 1][i + 1], flat[r + 1][i]]
			for d in [[i, r - 1, 0, 1], [i + 1, r, 1, 2], [i, r + 1, 2, 3], [i - 1, r, 3, 0]]:
				if d[0] >= 0 and d[0] < nv and d[1] >= 0 and d[1] < ny and open.call(d[0], d[1]):
					facets(st, q[d[2]], q[d[3]], (k[d[3]] as Vector3) - inn * 0.02, (k[d[2]] as Vector3) - inn * 0.02, (q[d[2]] as Vector3) + q[d[3]] - ((q[0] as Vector3) + q[2]) * 0.5, false)


## A small room's ceiling: `poly` closed over at height y (absolute), sagging and rising.
static func lid(b: RuinBuilder, poly: PackedVector2Array, y: float) -> void:
	var st := b._s("crag")
	var mid := Vector2.ZERO
	for p in poly:
		mid += p / poly.size()
	var pts := []
	for k in poly.size():
		for i in 3:
			pts.append(poly[k].lerp(poly[(k + 1) % poly.size()], i / 3.0))
	var rings := []
	for t: float in [0.0, 0.3, 0.65, 1.0]:
		rings.append(pts.map(func(p: Vector2) -> Vector3:
			var q := p.lerp(mid, t)
			var at := Vector3(q.x, y, q.y)
			return at + Vector3.UP * (sin(minf(t * 1.6, 1.0) * PI * 0.5) * 0.9 - swell(b, at) * 0.9 * minf(t * 3.0, 1.0))))
	for r in 3:
		for k in pts.size():
			var j := (k + 1) % pts.size()
			facets(st, rings[r][k], rings[r][j], rings[r + 1][j], rings[r + 1][k], Vector3(mid.x, y - 5.0, mid.y), (k + r) % 2 == 0)
			RuinHeights._flat_quad(b._s("hull"), rings[r][k], rings[r][j], rings[r + 1][j], rings[r + 1][k])


## A big plain face of rock (a chasm's side) with its top edge a - e kept straight: a, e, f, g round it, `out` the way it looks.
static func cliff(b: RuinBuilder, a: Vector3, e: Vector3, f: Vector3, g: Vector3, out: Vector3) -> void:
	var st := b._s("rock")
	var nu := maxi(roundi(a.distance_to(e) / 1.4), 1)
	var nv := maxi(roundi(a.distance_to(g) / 1.4), 1)
	swell(b, a)
	var rows := []
	for j in nv + 1:
		rows.append(range(nu + 1).map(func(i: int) -> Vector3:
			var p := a.lerp(e, float(i) / nu).lerp(g.lerp(f, float(i) / nu), float(j) / nv)
			return p + out * (swell(b, p) - 0.35) * 1.5 * smoothstep(0.0, 3.0, a.distance_to(g) * j / nv)))
	for j in nv:
		for i in nu:
			facets(st, rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i], (rows[j][i] as Vector3) + out * 5.0, (i + j) % 2 == 0)


## One cut across a hallway (RuinBuilder._hall): its walls and roof hewn a little wider than the plan, never narrower. ease: 0 where it
## has to meet a doorway.
static func ring(b: RuinBuilder, cut: Dictionary, right: Vector3, ease: float) -> Array:
	var mid: Vector3 = cut.p + Vector3.UP * RuinBuilder.HALL_SPRING * 0.92
	var out := []
	var put := func(q: Vector3, way: Vector3, h: float) -> void:
		out.append(q + way * (0.1 + 0.38 * swell(b, q)) * ease * smoothstep(0.0, 1.3, h))
	for h: float in [-0.6, 0.0, 1.1, 2.1, 3.1]:
		put.call((cut.fl as Vector3) + Vector3.UP * h, -right, h)
	for k in range(0, cut.arc.size(), 2):
		put.call(cut.arc[k], ((cut.arc[k] as Vector3) - mid).normalized(), 4.0)
	for h: float in [3.1, 2.1, 1.1, 0.0, -0.6]:
		put.call((cut.fr as Vector3) + Vector3.UP * h, right, h)
	return out


## The rock from one cut across a hallway to the next.
static func tunnel(b: RuinBuilder, was: Array, now: Array, i: int) -> void:
	var st := b._s("rock")
	var mid: Vector3 = ((was[1] as Vector3) + was[-2] + now[1] + now[-2]) * 0.25 + Vector3.UP * 2.2
	for k in was.size() - 1:
		facets(st, was[k], now[k], now[k + 1], was[k + 1], mid, (i + k) % 2 == 0)


# ---------------- timber ----------------

## One timber from a to e, squared with an adze: a little uneven, its edges knocked off, the grain along it.
static func timber(st: SurfaceTool, a: Vector3, e: Vector3, thick: Vector2, rng: RandomNumberGenerator, tone: float = 1.0) -> void:
	var d := e - a
	var len := d.length()
	if len < 0.02:
		return
	d /= len
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(d)
	var ch := minf(thick.x, thick.y) * 0.14
	var hx := thick.x * 0.5
	var hy := thick.y * 0.5
	var shape := [Vector2(-hx + ch, -hy), Vector2(hx - ch, -hy), Vector2(hx, -hy + ch), Vector2(hx, hy - ch), Vector2(hx - ch, hy), Vector2(-hx + ch, hy), Vector2(-hx, hy - ch), Vector2(-hx, -hy + ch)]
	var rough := func(q: Vector2) -> Vector2: return q * Vector2(rng.randf_range(0.93, 1.05), rng.randf_range(0.93, 1.05))
	var from := shape.map(rough)
	var to := shape.map(rough)
	var v0 := rng.randf() * 7.0
	var u0 := rng.randf() * 7.0
	tone *= rng.randf_range(0.82, 1.1)
	for k in 8:
		var j := (k + 1) % 8
		var p0: Vector3 = a + side * from[k].x + up * from[k].y
		var p1: Vector3 = a + side * from[j].x + up * from[j].y
		var q0: Vector3 = e + side * to[k].x + up * to[k].y
		var q1: Vector3 = e + side * to[j].x + up * to[j].y
		var n := (q0 - p0).cross(p1 - p0).normalized()
		if n.dot(p0 + p1 - a * 2.0) < 0.0:
			n = -n
		var col := Color.WHITE * tone * (1.0 if n.y > 0.5 else (0.62 if n.y < -0.5 else 0.82))
		if k % 2 == 1:
			col *= 1.15
		var wide := (shape[k] as Vector2).distance_to(shape[j])
		_face(st, [p0, p1, q1, q0], [Vector2(u0, v0), Vector2(u0, v0 + wide), Vector2(u0 + len, v0 + wide), Vector2(u0 + len, v0)], n, col)
		v0 += wide
	for z in [[a, from, -d], [e, to, d]]:                 # its sawn ends
		for k in range(1, 7):
			var tri := [0, k, k + 1]
			var ps := tri.map(func(i: int) -> Vector3: return (z[0] as Vector3) + side * z[1][i].x + up * z[1][i].y)
			var us := tri.map(func(i: int) -> Vector2: return Vector2(z[1][i].x * 0.4 + 0.3, z[1][i].y + 0.2))
			_tri(st, ps, us, z[2], Color.WHITE * tone * 0.95)


static func _face(st: SurfaceTool, p: Array, uv: Array, n: Vector3, col: Color) -> void:
	_tri(st, [p[0], p[1], p[2]], [uv[0], uv[1], uv[2]], n, col)
	_tri(st, [p[0], p[2], p[3]], [uv[0], uv[2], uv[3]], n, col)


static func _tri(st: SurfaceTool, p: Array, uv: Array, n: Vector3, col: Color) -> void:
	var turn: bool = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(n) > 0.0          # (front faces wind clockwise)
	for i: int in ([0, 2, 1] if turn else [0, 1, 2]):
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uv[i])
		st.add_vertex(p[i])


## A timber's snapped end at `at`, splinters running on along d.
static func splinters(st: SurfaceTool, at: Vector3, d: Vector3, thick: float, rng: RandomNumberGenerator) -> void:
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(d)
	for k in 6:
		var o := (side * (k % 3 - 1) + up * (k / 3 - 0.5)) * thick * 0.33
		timber(st, at + o - d * 0.1, at + o + d * rng.randf_range(0.12, 0.75), Vector2.ONE * thick * rng.randf_range(0.2, 0.34), rng, 1.1)


## An upright prop on a stone foot, floor to `top`; broken: snapped off there. It leans a little. What you bump into is the caller's.
static func prop(b: RuinBuilder, at: Vector3, top: float, thick: float, broken: bool, yaw: float) -> void:
	var rng := b.look_rng
	var st := b._s("prop")
	var ex := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var head := at + Vector3(rng.randf_range(-0.05, 0.05), top, rng.randf_range(-0.05, 0.05))
	lump(b._s("block"), at + Vector3.UP * 0.1, Vector3(thick * 1.9, 0.36, thick * 1.9), rng)
	if broken:
		timber(st, at, head, Vector2.ONE * thick, rng)
		splinters(st, head, Vector3.UP, thick, rng)
		return
	timber(st, at, head - Vector3.UP * 0.3, Vector2.ONE * thick, rng)
	timber(st, head - ex * thick * 1.7 - Vector3.UP * 0.16, head + ex * thick * 1.7 - Vector3.UP * 0.16, Vector2(thick * 1.05, 0.34), rng)       # its headboard
	for sd: float in [-1.0, 1.0]:                          # wedges
		timber(st, at + ex * sd * thick * 0.62 + Vector3.UP * 0.2, at + ex * sd * thick * 0.5 + Vector3.UP * 0.62, Vector2(0.12, 0.3), rng)


## Uncut rock left standing to hold the roof: thick at foot and head, waisted between.
static func stack(b: RuinBuilder, at: Vector3, top: float, wide: float) -> void:
	var st := b._s("rock_look")
	var n := 10
	var nh := maxi(roundi(top / 0.9), 2)
	var rows := []
	swell(b, at)
	for j in nh + 1:
		var t := float(j) / nh
		var r := wide * 0.5 * (0.82 + 0.5 * pow(absf(t - 0.45) * 1.9, 2.2))
		rows.append(range(n).map(func(k: int) -> Vector3:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 0.5 * (j % 2)) / n)
			var p := at + Vector3.UP * top * t + way * r
			return p + way * (swell(b, p * 2.2) - 0.45) * wide * 0.34))
	for j in nh:
		for k in n:
			var to: Vector3 = ((rows[j][k] as Vector3) - at) * Vector3(4, 1, 4) + at
			facets(st, rows[j][k], rows[j][(k + 1) % n], rows[j + 1][(k + 1) % n], rows[j + 1][k], to, j % 2 == 1)


## A crib: four posts tied with logs laid crosswise, packed with waste rock. What carries a great hall. broken: its head has come off.
static func crib(b: RuinBuilder, at: Vector3, top: float, broken: bool) -> void:
	var rng := b.look_rng
	var st := b._s("prop")
	stack(b, at, top - (0.4 if broken else 0.0), 1.35)
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var foot := at + Vector3(q.x, 0, q.y) * 0.8
		var head := foot + Vector3.UP * (top + (rng.randf_range(-1.1, 0.4) if broken else 0.0))
		timber(st, foot, head, Vector2(0.4, 0.4), rng)
		if broken:
			splinters(st, head, Vector3.UP, 0.4, rng)
	var y := 0.5
	var k := 0
	while y < top - 0.8:
		var ex := Vector3.RIGHT if k % 2 == 0 else Vector3.BACK
		var ez := ex.cross(Vector3.UP)
		for sd: float in [-1.0, 1.0]:
			if rng.randf() > 0.06:
				timber(st, at + ez * sd * 0.98 - ex * 1.35 + Vector3.UP * y, at + ez * sd * 0.98 + ex * 1.35 + Vector3.UP * (y + rng.randf_range(-0.04, 0.04)), Vector2(0.26, 0.3), rng)
		y += 1.25 if k % 2 == 0 else 0.85
		k += 1


## The timber sets under a long room's roof: at each of `lines` a truss, and a post up each wall under its ends. Some have given way.
static func sets(b: RuinBuilder, s: Dictionary, c: Vector3, ax: Vector3, ac: Vector3, W: float, lo: float, hi: float, sec: PackedVector2Array, lines: Array, z: float, hu: float) -> void:
	var rng := b.look_rng
	for u: float in lines:
		var o := c + ax * u
		if absf(u - hu) > 3.0 and rng.randf() < 0.72:
			RuinHeights.truss(b, c, ax, ac, u, W, hi + 0.4, sec, 0.0 if rng.randf() < 0.75 else (1.0 if rng.randf() < 0.5 else -1.0), 1.2 * z)
		for sd: float in [-1.0, 1.0]:
			var foot := o + ac * sd * (W * 0.5 - 0.42)
			if hi - lo > 0.6:
				timber(b._s("timber"), foot + Vector3.UP * lo, foot + Vector3.UP * (hi + 0.5), Vector2(0.5, 0.5) * z, rng)


## A doorway's worth of plank or whatever `name` is, made once. [mesh, its boxes or none]
static func piece(what: String, box: AABB) -> Array:
	var key := what if what != "lump" else "lump %s" % box.size.snapped(Vector3.ONE * 0.05)
	if _made.has(key):
		return _made[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boxes := []
	var solid := func(at: Vector3, size: Vector3) -> void:
		var shape := BoxShape3D.new()
		shape.size = size
		boxes.append([shape, Transform3D(Basis(), at)])
	var beam := func(a: Vector3, e: Vector3, thick: Vector2) -> void: timber(st, a, e, thick, rng)
	match what:
		"doorway":
			for sd: float in [-1.0, 1.0]:
				beam.call(Vector3(sd * 1.83, -0.05, 0), Vector3(sd * 1.8, 3.72, 0), Vector2(0.44, 0.5))
				beam.call(Vector3(sd * 1.72, 3.0, 0), Vector3(sd * 1.05, 3.62, 0), Vector2(0.22, 0.26))
				beam.call(Vector3(sd * 1.86, -0.05, 0.38), Vector3(sd * 1.9, 3.6, 0.36), Vector2(0.24, 0.24))
				beam.call(Vector3(sd * 1.86, -0.05, -0.38), Vector3(sd * 1.9, 3.6, -0.36), Vector2(0.24, 0.24))
				solid.call(Vector3(sd * 1.85, 1.85, 0), Vector3(0.5, 3.7, 0.9))
			beam.call(Vector3(-2.4, 3.92, 0), Vector3(2.4, 3.96, 0), Vector2(0.56, 0.46))
			beam.call(Vector3(-2.2, 4.26, 0.2), Vector3(2.25, 4.24, 0.22), Vector2(0.3, 0.24))
			beam.call(Vector3(-2.25, 4.24, -0.22), Vector3(2.2, 4.26, -0.2), Vector2(0.3, 0.24))
			solid.call(Vector3(0, 3.98, 0), Vector3(4.6, 0.6, 0.9))
		"rail":
			for x: float in [-0.92, 0.9]:
				beam.call(Vector3(x, -0.1, 0), Vector3(x + rng.randf_range(-0.03, 0.03), 1.0, 0), Vector2(0.16, 0.16))
			beam.call(Vector3(-1.05, 0.97, 0), Vector3(1.05, 0.95, 0), Vector2(0.2, 0.14))
			beam.call(Vector3(-1.02, 0.52, 0.06), Vector3(1.02, 0.46, 0.06), Vector2(0.08, 0.17))
			solid.call(Vector3(0, 0.52, 0), Vector3(2.0, 1.04, 0.2))
		"cribbing":                                     # a terrace's face: logs held back by posts
			for k in 7:
				beam.call(Vector3(-2.14, 0.2 + k * 0.4, -0.14), Vector3(2.12, 0.2 + k * 0.4, -0.14), Vector2(0.4, 0.4))
			for x: float in [-1.8, 0.3]:
				beam.call(Vector3(x, 0, 0.1), Vector3(x, 2.9, 0.06), Vector2(0.34, 0.3))
			beam.call(Vector3(-2.12, 2.9, 0.02), Vector3(2.12, 2.9, 0.02), Vector2(0.44, 0.24))
			for k in 3:
				beam.call(Vector3(-2.1, 2.95, -0.3 - k * 0.22), Vector3(2.1, 2.95, -0.3 - k * 0.22), Vector2(0.21, 0.1))
		"deck":
			for k in 7:
				beam.call(Vector3(-2.1, -0.04, -1.03 + k * 0.345), Vector3(2.1, -0.04, -1.03 + k * 0.345), Vector2(0.33, 0.08))
			beam.call(Vector3(-2.1, -0.2, 1.2), Vector3(2.1, -0.2, 1.2), Vector2(0.24, 0.3))
			for x: float in [-1.6, -0.55, 0.55, 1.6]:
				beam.call(Vector3(x, -0.2, -1.2), Vector3(x, -0.2, 1.1), Vector2(0.2, 0.22))
		"bracket":
			beam.call(Vector3(0, -0.12, 0), Vector3(0, -0.12, 2.2), Vector2(0.26, 0.26))
			beam.call(Vector3(0, -1.7, 0), Vector3(0, -0.2, 1.8), Vector2(0.24, 0.24))
			beam.call(Vector3(0, -2.0, 0.12), Vector3(0, 0.0, 0.12), Vector2(0.26, 0.24))
		"bridge":
			for k in 18:
				if k in [5, 11]:
					continue
				beam.call(Vector3(-2.97 + k * 0.35, -0.05, -1.62 + rng.randf_range(-0.06, 0.06)), Vector3(-2.97 + k * 0.35, -0.05, 1.62 + rng.randf_range(-0.06, 0.06)), Vector2(0.32, 0.1))
			for z: float in [-1.15, 0.0, 1.15]:
				beam.call(Vector3(-3.0, -0.34, z), Vector3(3.0, -0.34, z), Vector2(0.34, 0.44))
			for z: float in [-1.42, 1.42]:
				for x: float in [-2.7, 0.0, 2.7]:
					beam.call(Vector3(x, -0.5, z), Vector3(x, 0.85, z), Vector2(0.18, 0.18))
				beam.call(Vector3(-3.05, 0.82, z), Vector3(3.05, 0.82, z), Vector2(0.18, 0.14))
				beam.call(Vector3(-3.05, 0.42, z), Vector3(3.05, 0.42, z), Vector2(0.09, 0.16))
				for sd: float in [-1.0, 1.0]:
					beam.call(Vector3(sd * 3.0, -2.7, z * 0.75), Vector3(sd * 0.9, -0.5, z * 0.75), Vector2(0.28, 0.28))
		"stage":
			for k in 8:
				beam.call(Vector3(-2.0, 0.75, -1.05 + k * 0.3), Vector3(2.0, 0.75, -1.05 + k * 0.3), Vector2(0.29, 0.1))
			beam.call(Vector3(-2.0, 0.56, 1.1), Vector3(2.0, 0.56, 1.1), Vector2(0.2, 0.26))
			for x: float in [-1.8, -0.6, 0.6, 1.8]:
				beam.call(Vector3(x, 0, 1.06), Vector3(x, 0.6, 1.06), Vector2(0.24, 0.24))
				beam.call(Vector3(x, 0.55, -1.1), Vector3(x, 0.55, 1.1), Vector2(0.2, 0.22))
			beam.call(Vector3(-1.95, 0.24, 1.0), Vector3(1.95, 0.24, 1.0), Vector2(0.1, 0.42))
			for z: float in [1.38, 1.7]:
				beam.call(Vector3(-1.72, 0.33, z), Vector3(1.72, 0.33, z), Vector2(0.32, 0.13))
			for x: float in [-1.5, 0.0, 1.5]:
				beam.call(Vector3(x, 0.14, 1.2), Vector3(x, 0.14, 1.84), Vector2(0.24, 0.28))
		"hand":                                          # (one step's worth: it climbs a step, 0.2 m, over its 0.4)
			beam.call(Vector3(0, 0.95, 0.03), Vector3(0, 1.15, -0.43), Vector2(0.17, 0.13))
			beam.call(Vector3(0, 0.46, 0.02), Vector3(0, 0.66, -0.42), Vector2(0.08, 0.13))
			beam.call(Vector3(0, -0.12, 0.02), Vector3(0, 0.08, -0.42), Vector2(0.16, 0.3))
			beam.call(Vector3(0, 0, -0.2), Vector3(0, 1.02, -0.2), Vector2(0.08, 0.08))
			solid.call(Vector3(0, 0.55, -0.2), Vector3(0.3, 1.1, 0.4))
		"newel":
			beam.call(Vector3(0, 0, 0), Vector3(0, 1.4, 0), Vector2(0.4, 0.4))
			beam.call(Vector3(-0.28, 1.45, 0), Vector3(0.28, 1.45, 0), Vector2(0.56, 0.14))
			lump(st, Vector3(0, 0.06, 0), Vector3(0.7, 0.24, 0.7), rng)
			solid.call(Vector3(0, 0.76, 0), Vector3(0.46, 1.52, 0.46))
		"tread":                                         # (stretched to a stair's width)
			beam.call(Vector3(-0.5, 0.14, -0.1), Vector3(0.5, 0.14, -0.1), Vector2(0.22, 0.12))
			beam.call(Vector3(-0.5, 0.14, -0.31), Vector3(0.5, 0.14, -0.31), Vector2(0.2, 0.12))
			beam.call(Vector3(-0.5, 0.04, -0.07), Vector3(0.5, 0.04, -0.07), Vector2(0.1, 0.1))
		"cap":                                           # a set's cap, over two props 4.2 m apart
			beam.call(Vector3(-2.7, 0.26, 0), Vector3(2.7, 0.24, 0), Vector2(0.5, 0.5))
			for sd: float in [-1.0, 1.0]:
				beam.call(Vector3(sd * 2.0, -1.1, 0), Vector3(sd * 0.95, 0.08, 0), Vector2(0.26, 0.28))
			solid.call(Vector3(0, 0.25, 0), Vector3(5.2, 0.5, 0.5))
		"truss":                                         # between two cribs 8.4 m apart, up to the roof's foot
			beam.call(Vector3(-4.4, 0.35, 0), Vector3(4.4, 0.35, 0), Vector2(0.66, 0.7))
			beam.call(Vector3(-4.4, 4.7, 0), Vector3(4.4, 4.7, 0), Vector2(0.6, 0.62))
			beam.call(Vector3(0, 0.5, 0), Vector3(0, 4.6, 0), Vector2(0.46, 0.46))
			for sd: float in [-1.0, 1.0]:
				beam.call(Vector3(sd * 4.0, 0.6, 0), Vector3(sd * 0.3, 4.4, 0), Vector2(0.44, 0.46))
				beam.call(Vector3(sd * 4.0, 0.5, 0), Vector3(sd * 4.0, 4.6, 0), Vector2(0.5, 0.5))
		"bolster":
			for z: float in [-0.8, 0.0, 0.8]:
				beam.call(Vector3(-1.75, 0.22, z), Vector3(1.75, 0.22, z), Vector2(0.46, 0.44))
			for x: float in [-0.95, 0.95]:
				beam.call(Vector3(x, 0.66, -1.5), Vector3(x, 0.66, 1.5), Vector2(0.44, 0.44))
			for z: float in [-0.55, 0.55]:
				beam.call(Vector3(-1.6, 1.08, z), Vector3(1.6, 1.08, z), Vector2(0.44, 0.42))
		"shard":                                         # a length of fallen crystal
			gem(st, Vector3(0, 0.33, -0.5), Vector3.BACK, 1.0, 0.36, 0.5, rng, true)
		"lump":
			lump(st, box.get_center(), box.size, rng)
	_made[key] = [st.commit(), boxes]
	return _made[key]


## [what it is made as, its stuff], or [] for a kit piece the mine leaves as it is.
static func swap_of(piece_name: String) -> Array:
	for k: String in SWAPS:
		if piece_name.begins_with(k):
			return SWAPS[k]
	return []


## Put the mine's own make in place of kit piece `name`, just loaded into the builder.
static func swap(b: RuinBuilder, name: String) -> void:
	var to := swap_of(name)
	if to.is_empty():
		return
	var made := piece(to[0], (b._meshes[name] as Mesh).get_aabb())
	b._meshes[name] = made[0]
	b._faces[name] = (made[0] as Mesh).get_faces()
	if not (made[1] as Array).is_empty():
		b._boxes[name] = made[1]


## Whether pieces of `name` are drawn in something other than the room's stone.
static func stuff(name: String) -> Material:
	var to: Array = {"mine_bucket": ["", "wood"], "mine_bracket": ["", "wood"], "mine_ore": ["", "gem"], "mine_glass": ["", "glass"]}.get(name, swap_of(name))
	if to.is_empty() or to[1] == "":
		return null
	if to[1] == "glass":
		return glass_mat()
	return wood_mat() if to[1] == "wood" else gem_mat()


## A rough stone, `size` over all.
static func lump(st: SurfaceTool, at: Vector3, size: Vector3, rng: RandomNumberGenerator) -> void:
	var n := 3
	var ns := FastNoiseLite.new()
	ns.seed = rng.randi() % 9999
	ns.frequency = 0.55
	var pt := func(axis: int, sd: float, i: int, j: int) -> Vector3:
		var q := Vector3.ZERO
		q[axis] = sd
		q[(axis + 1) % 3] = float(i) / n * 2.0 - 1.0
		q[(axis + 2) % 3] = float(j) / n * 2.0 - 1.0
		var r := q.lerp(q.normalized(), 0.34)                # (its corners worn)
		return at + r * size * 0.5 * (0.98 + 0.2 * ns.get_noise_3dv(q * 1.6))
	for axis in 3:
		for sd: float in [-1.0, 1.0]:
			for i in n:
				for j in n:
					var q := [pt.call(axis, sd, i, j), pt.call(axis, sd, i + 1, j), pt.call(axis, sd, i + 1, j + 1), pt.call(axis, sd, i, j + 1)]
					for t in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
						var a: Vector3 = q[t[0]]
						var e: Vector3 = q[t[1]]
						var f: Vector3 = q[t[2]]
						var nr := (e - a).cross(f - a).normalized()
						if nr.dot((a + e + f) / 3.0 - at) < 0.0:
							nr = -nr
						_tri(st, [a, e, f], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], nr, Color.WHITE * (1.0 if nr.y > 0.3 else (0.6 if nr.y < -0.4 else 0.82)))


# ---------------- crystal ----------------

## One six-sided crystal from `base` along `axis`, r thick (UV and colours: mine_crystal.gdshader). cut: broken off square.
static func gem(st: SurfaceTool, base: Vector3, axis: Vector3, length: float, r: float, lit: float, rng: RandomNumberGenerator, cut: bool = false) -> void:
	axis = axis.normalized()
	var x := axis.cross(Vector3(0.3, 0.1, 0.9)).normalized()
	var z := x.cross(axis)
	var tip := base + axis * length + (x * rng.randf_range(-0.5, 0.5) + z * rng.randf_range(-0.5, 0.5)) * r * (0.2 if cut else 1.0)
	var turn := rng.randf() * TAU
	var id := rng.randf()
	var ring := []                                        # [way out, how far up its shoulder is]
	for k in 6:
		ring.append([(x * cos(turn + TAU * k / 6.0) + z * sin(turn + TAU * k / 6.0)) * rng.randf_range(0.78, 1.12), length - r * (rng.randf_range(0.0, 0.3) if cut else rng.randf_range(1.0, 2.4))])
	var size := Vector2(length, r)
	for k in 6:
		var o: Array = ring[k]
		var p: Array = ring[(k + 1) % 6]
		var a: Vector3 = base + (o[0] as Vector3) * r * 0.86
		var e: Vector3 = base + (p[0] as Vector3) * r * 0.86
		var f: Vector3 = base + axis * float(p[1]) + (p[0] as Vector3) * r
		var g: Vector3 = base + axis * float(o[1]) + (o[0] as Vector3) * r
		var shade: float = [1.0, 0.62, 0.85, 0.5, 0.95, 0.7][k]
		_gem_tri(st, [a, e, f], [Vector2(0, 0), Vector2(1, 0), Vector2(1, p[1])], size, (o[0] as Vector3) + p[0], Color(shade, lit, id))
		_gem_tri(st, [a, f, g], [Vector2(0, 0), Vector2(1, p[1]), Vector2(0, o[1])], size, (o[0] as Vector3) + p[0], Color(shade, lit, id))
		var end := Color(0.8, lit, id) if cut else Color(minf(shade * 1.15, 1.0), lit, id)
		var snap := [Vector2(0.5, length * 0.5), Vector2(0.5, length * 0.5 + r * 0.3), Vector2(0.5, length * 0.5 + r * 0.8)]          # (one plain broken face)
		_gem_tri(st, [g, f, tip], snap if cut else [Vector2(0, o[1]), Vector2(1, p[1]), Vector2(0.5, length)], size, (o[0] as Vector3) + p[0] + axis * 3.0, end)
		if cut:
			_gem_tri(st, [a, e, base], snap, size, -axis, Color(0.7, lit, id))


static func _gem_tri(st: SurfaceTool, p: Array, uv: Array, size: Vector2, out: Vector3, col: Color) -> void:
	var n: Vector3 = ((p[2] as Vector3) - p[0]).cross((p[1] as Vector3) - p[0]).normalized()
	if n.dot(out) < 0.0:
		n = -n
	for i in 3:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uv[i])
		st.set_uv2(size)
		st.add_vertex(p[i])


## A cluster grown out of `at`: one long point, others splayed round it.
static func cluster(st: SurfaceTool, at: Vector3, axis: Vector3, size: float, n: int, lit: float, rng: RandomNumberGenerator, stout: float = 1.0) -> void:
	axis = axis.normalized()
	var x := axis.cross(Vector3(0.21, 0.31, 0.93)).normalized()
	var z := x.cross(axis)
	for k in n:
		var spread := 0.0 if k == 0 else rng.randf_range(0.25, 0.85)
		var way := x * cos(k * 2.4) + z * sin(k * 2.4)
		var len := size * (1.0 if k == 0 else rng.randf_range(0.3, 0.75))
		gem(st, at + way * spread * size * 0.2 - axis * size * 0.12, axis + way * spread, len, len * rng.randf_range(0.09, 0.15) * stout, lit, rng)


## The giants: crystals right across a room overhead, wall to wall, never lower than `low`. spots: [foot on a wall, way].
static func _giant(b: RuinBuilder, foot: Vector3, way: Vector3, length: float, r: float) -> bool:
	way = way.normalized()
	for f in b.braziers:                                  # (clear of the chains the fires hang from)
		if f[2] == b._group:
			var near := Geometry3D.get_closest_points_between_segments(foot, foot + way * length, f[0], (f[0] as Vector3) + Vector3.DOWN * (float(f[1]) + 1.5))
			if near[0].distance_to(near[1]) < r + 1.1:
				return false
	gem(b._s("gem"), foot - way * 0.8, way, length + 0.8, r, 0.72, b.look_rng)
	cluster(b._s("gem_look"), foot + way * 0.3, way + Vector3.UP * 0.2, r * 3.4, 7, 0.8, b.look_rng)
	b.gem_lights.append([foot + way * minf(length * 0.35, 5.0) - Vector3.UP * (r + 0.9), r, b._group])
	return true


## A long room's giants. lo: the foot of what's overhead (its galleries' floor, or its walls' top), walk: no lower than this anywhere.
static func giants(b: RuinBuilder, s: Dictionary, c: Vector3, ax: Vector3, ac: Vector3, L: float, W: float, sec: PackedVector2Array, walk: float, z: float) -> void:
	var rng := b.look_rng
	var hi := RuinHeights.height_at(sec, 0.0)
	var n := maxi(roundi(L / (6.0 * z)), 3)
	for i in n:
		var u := ((i + rng.randf_range(0.25, 0.75)) / n - 0.5) * (L - 3.0)
		var sd := 1.0 if (i + int(s.center.x)) % 2 == 0 else -1.0
		var y := lerpf(walk, hi, rng.randf_range(0.02, 0.36))
		var way := ac * -sd + ax * rng.randf_range(-0.7, 0.7) + Vector3.UP * rng.randf_range(0.02, 0.55)
		_giant(b, c + ax * u + ac * sd * W * 0.5 + Vector3.UP * y, way, W * rng.randf_range(0.75, 1.15), rng.randf_range(0.6, 0.95) * z)


## What hangs under a round room's roof: two or three giants and the odd long timber, across and off its middle.
static func dome(b: RuinBuilder, s: Dictionary, rings: Array, hole: Vector3, wide: float) -> void:
	var rng := b.look_rng
	var c: Vector3 = s.center
	var n: int = rings[0].size()
	var foot: float = (rings[0][0] as Vector3).y
	var deep := RuinGraph.PIT_DEPTH + 4.6 if String(s.kind) == "pit" else 4.8        # (over your head, over a doorway)
	var turn := rng.randi() % n
	for i in 3:
		var k := (turn + i * n / 3 + rng.randi() % 2) % n
		var rim: Vector3 = rings[0][k]
		var to_mid := Vector3(c.x - rim.x, 0, c.z - rim.z)
		var y := minf(lerpf(c.y + deep, foot, rng.randf_range(0.35, 1.0)), foot)
		var at := Vector3(rim.x, y, rim.z)
		if b._near_door(s, Vector2(at.x, at.z), 3.0) and y < c.y + deep + 1.5:
			continue
		if wide > 0.0 and at.distance_to(hole) < wide + 1.5:
			continue
		_giant(b, at, to_mid.normalized().rotated(Vector3.UP, rng.randf_range(0.3, 0.75) * (1.0 if rng.randf() < 0.5 else -1.0)) + Vector3.UP * rng.randf_range(0.1, 0.6), to_mid.length() * rng.randf_range(1.1, 1.7), rng.randf_range(0.5, 0.8) * (1.2 if n > 0 and to_mid.length() > 12.0 else 1.0))
	if String(s.kind) == "cavern":
		return
	for i in 4:                                           # timbers wedged across it
		var a := TAU * (i / 3.0) + rng.randf()
		var way := Vector3(cos(a), 0, sin(a))
		var off := way.cross(Vector3.UP) * rng.randf_range(2.6, 4.2)
		var half := sqrt(maxf(pow(float(s.r), 2.0) - off.length_squared(), 1.0)) + 0.3
		var y := foot + 0.3 + i * 0.7
		var tilt := rng.randf_range(-0.5, 0.5)
		if wide > 0.0 and Geometry3D.get_closest_point_to_segment(hole, c + off - way * half, c + off + way * half).distance_to(hole) < 1.0:
			continue
		timber(b._s("timber"), Vector3(c.x, y - tilt, c.z) + off - way * half, Vector3(c.x, y + tilt, c.z) + off + way * half, Vector2(0.46, 0.5), rng)


## Blades out of a chasm's deep, their points short of the floor so no jump meets one.
static func blades(b: RuinBuilder, c: Vector3, ax: Vector3, ac: Vector3, gh: float, hw: float) -> void:
	var rng := b.look_rng
	for sd: float in [-1.0, 1.0]:
		for i in 5:
			var foot := c + ax * gh * rng.randf_range(-0.8, 0.8) + ac * sd * lerpf(3.6, hw - 1.6, rng.randf()) + Vector3.DOWN * 27.0
			var way := (Vector3.UP + ax * rng.randf_range(-0.14, 0.14) + ac * rng.randf_range(-0.08, 0.08)).normalized()
			gem(b._s("gem_look"), foot, way, rng.randf_range(15.0, 24.0), rng.randf_range(0.7, 1.5), 1.0, rng)


# ---------------- rooms ----------------

## A nave over its floor: props (or uncut rock) where its piers stand, girders along them carrying a plank gallery over each aisle, a plank
## bridge across, ties overhead, and the rock roof. rows: RuinHeights.nave's.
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
	var under := deck - RuinHeights.DECK - 0.3             # the girders' middle
	var aisle: float = s.aisle
	var st := b._s("prop")
	var line := func(k: int) -> float:
		return -nb * bay * 0.5 + k * bay
	var solid := func(at: Vector3, size: Vector3, ex: Vector3) -> void:
		var box := BoxShape3D.new()
		box.size = size
		b._bodies.append([box, Transform3D(Basis(ex, Vector3.UP, ex.cross(Vector3.UP)), at)])
	var carried := {}
	for side: int in [-1, 1]:
		var ks := range(nb + 1).filter(func(k: int) -> bool: return rows.has(Vector2i(side, k)))
		for k: int in ks:
			if not rows[Vector2i(side, k)]:
				continue
			var at := c + ax * float(line.call(k)) + ac * side * off
			var top := under - 0.28
			if (k + side) % 3 == 0:
				stack(b, at, top, 1.25)
			else:
				prop(b, at, top, 0.6, false, -float(s.angle))
			solid.call(at + Vector3.UP * top * 0.5, Vector3(0.8, top, 0.8), ax)
			for sd: float in [-1.0, 1.0]:                  # its knees, along the arcade and out over the nave
				timber(st, at + ax * sd * 0.2 + Vector3.UP * (top - 1.7), at + ax * sd * 1.5 + Vector3.UP * (top + 0.05), Vector2(0.28, 0.3), rng)
			timber(st, at + ac * side * 0.2 + Vector3.UP * (top - 1.6), at + ac * side * minf(1.5, aisle * 0.6) + Vector3.UP * (top + 0.05), Vector2(0.26, 0.28), rng)
		for i in ks.size() - 1:
			var k: int = ks[i]
			var n: int = int(ks[i + 1]) - k
			if n > 3:
				continue
			var p := c + ax * float(line.call(k)) + ac * side * off + Vector3.UP * under
			var q := p + ax * bay * n
			var ends := [rows[Vector2i(side, k)], rows[Vector2i(side, k + n)]]
			if ends[0] and ends[1]:
				timber(b._s("timber"), p - ax * 0.35, q + ax * 0.35, Vector2(0.46, 0.56), rng)
				for j in n:
					carried[Vector2i(side, k + j)] = true
			else:                                          # what's left of the girder, on whichever still stands
				for z in [[ends[0], p, ax], [ends[1], q, -ax]]:
					if z[0]:
						var tip: Vector3 = z[1] + (z[2] as Vector3) * rng.randf_range(1.2, 2.6) + Vector3.DOWN * rng.randf_range(0.1, 0.5)
						timber(b._s("timber"), (z[1] as Vector3) - (z[2] as Vector3) * 0.35, tip, Vector2(0.46, 0.54), rng)
						splinters(st, tip, z[2], 0.46, rng)
	var ribs_at := []
	for k in range(1, nb, 2):
		ribs_at.append(line.call(k))
	for side: int in [-1, 1]:                             # the galleries: planks on joists
		for k in nb:
			if not carried.has(Vector2i(side, k)):
				continue
			var u0: float = line.call(k)
			var mid := c + ac * side * (off + aisle * 0.5 - 0.2)
			var wide := aisle + 0.75
			solid.call(mid + ax * (u0 + bay * 0.5) + Vector3.UP * (deck - RuinHeights.DECK * 0.5), Vector3(bay, RuinHeights.DECK, wide), ax)
			for q in 2:
				var j := mid + ax * (u0 + bay * (0.25 + q * 0.5)) + Vector3.UP * (deck - 0.24)
				timber(st, j - ac * wide * 0.5, j + ac * wide * 0.5, Vector2(0.22, 0.28), rng)
			var np := roundi(wide / 0.4)
			for q in np:
				var v := ac * (wide * ((q + 0.5) / np - 0.5)) + Vector3.UP * (deck - 0.05 + rng.randf_range(-0.012, 0.012))
				var gone := rng.randf_range(0.6, 1.4) if rng.randf() < 0.1 else 0.0           # (a plank broken short)
				timber(st, mid + ax * (u0 + gone * 0.5) + v, mid + ax * (u0 + bay - 0.02 - gone * 0.5) + v, Vector2(wide / np - 0.03, 0.09), rng)
			for q in 2:
				if rng.randf() < 0.14:
					continue
				b._force_stage = 0
				b._kit("balustrade", Transform3D(Basis(ax, Vector3.UP, ax.cross(Vector3.UP)).scaled_local(Vector3(1.05, 1.0, 1.0)), c + ax * (u0 + bay * (0.25 + q * 0.5)) + ac * side * (off - 0.36) + Vector3.UP * deck), "none")
				solid.call(c + ax * (u0 + bay * (0.25 + q * 0.5)) + ac * side * (off - 0.36) + Vector3.UP * (deck + 0.52), Vector3(bay * 0.5, 1.04, 0.2), ax)
	var v := RuinHeights.vault(b, s, deck, deck + RuinHeights.OVER_DECK, W * 0.28, ribs_at, 1.0)
	var hu: float = v.u
	for i in 2:                                           # crystal grown out of the wall under one gallery, up over the nave and past the other
		var sd := 1.0 if (i + nb) % 2 == 0 else -1.0
		var u := clampf(L * (0.2 if i == 0 else -0.24) + rng.randf_range(-2.0, 2.0), -L * 0.5 + 5.0, L * 0.5 - 5.0)
		if not RuinHeights._over_door(s, c, ax, ac * sd, u, RuinGraph.DOOR_W * 0.5 + 2.0):
			_giant(b, c + ax * u + ac * sd * W * 0.5 + Vector3.UP * 4.4, ac * -sd + ax * rng.randf_range(-0.35, 0.35) + Vector3.UP * rng.randf_range(0.6, 0.72), W * rng.randf_range(1.05, 1.25), rng.randf_range(0.75, 0.95))
	var kb := -1                                          # the bridge, away from the hole
	for k in range(1, nb):
		if rows.get(Vector2i(-1, k), false) and rows.get(Vector2i(1, k), false) and absf(float(line.call(k)) - hu) > 5.0 and absf(float(line.call(k))) < L * 0.5 - 4.5:
			if kb < 0 or absf(float(line.call(k)) - hu) < absf(float(line.call(kb)) - hu):
				kb = k
	for k in range(1, nb):
		if not (rows.get(Vector2i(-1, k), false) and rows.get(Vector2i(1, k), false)):
			continue
		var o: Vector3 = c + ax * float(line.call(k))
		if k != kb:                                       # a tie from prop to prop, or its two ends
			if rng.randf() < 0.75:
				timber(b._s("timber"), o - ac * (off + 0.5) + Vector3.UP * (under + 0.1), o + ac * (off + 0.5) + Vector3.UP * (under + 0.1), Vector2(0.5, 0.5), rng)
			else:
				for sd: float in [-1.0, 1.0]:
					var tip := o + ac * sd * off * rng.randf_range(0.25, 0.5) + Vector3.UP * (under - rng.randf_range(0.1, 0.8))
					timber(b._s("timber"), o + ac * sd * (off + 0.5) + Vector3.UP * (under + 0.1), tip, Vector2(0.5, 0.48), rng)
					splinters(st, tip, -ac * sd, 0.48, rng)
			continue
		var span := off * 2.0 - 0.4
		solid.call(o + Vector3.UP * (deck - RuinHeights.DECK * 0.5), Vector3(span, RuinHeights.DECK, 1.9), ac)
		for sd: float in [-1.0, 1.0]:
			timber(st, o - ac * (off + 0.4) + ax * sd * 0.6 + Vector3.UP * (deck - 0.36), o + ac * (off + 0.4) + ax * sd * 0.6 + Vector3.UP * (deck - 0.36), Vector2(0.38, 0.5), rng)
			for e: float in [-1.0, 1.0]:                  # struts up to it from the props
				timber(st, o + ac * e * (off - 0.2) + ax * sd * 0.3 + Vector3.UP * (under - 2.6), o + ac * e * (off * 0.45) + ax * sd * 0.6 + Vector3.UP * (deck - 0.6), Vector2(0.3, 0.32), rng)
			var n := int((off * 2.0 - 0.6) / 2.0)
			for q in n:
				if rng.randf() < 0.12:
					continue
				var at := o + ac * (off * 2.0 - 0.6) * ((q + 0.5) / n - 0.5) + ax * sd * 0.78 + Vector3.UP * deck
				b._force_stage = 0
				b._kit("balustrade", Transform3D(Basis(ac, Vector3.UP, ac.cross(Vector3.UP)).scaled_local(Vector3((off * 2.0 - 0.6) / (n * 2.0), 1.0, 1.0)), at), "none")
				solid.call(at + Vector3.UP * 0.52, Vector3((off * 2.0 - 0.6) / n, 1.04, 0.2), ac)
		var np := roundi(span / 0.36)
		for q in np:
			if rng.randf() > 0.07:
				var at := o + ac * span * ((q + 0.5) / np - 0.5) + Vector3.UP * (deck - 0.05)
				timber(st, at - ax * rng.randf_range(0.9, 1.0), at + ax * rng.randf_range(0.9, 1.0), Vector2(span / np - 0.03, 0.09), rng)


## A wall torn open onto the shaft, where another biome has a great window: the view hangs flat on the wall behind the rock's broken edge,
## and old shoring stands across it, so it reads as closed. Hooks glance off it.
static func window(b: RuinBuilder, at: Vector3, out: Vector3, half: float, sill: float, head: float) -> void:
	var rng := b.look_rng
	var ex := Vector3.UP.cross(out)
	var inn := -out
	var eye := at + Vector3.UP * (sill + minf((head - sill) * 0.5, 3.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q := []
	for v: Vector2 in [Vector2(-half - 0.9, sill - 0.6), Vector2(half + 0.9, sill - 0.6), Vector2(half + 0.9, head + 0.9), Vector2(-half - 0.9, head + 0.9)]:
		q.append(at + inn * BACK + ex * v.x + Vector3.UP * v.y)
	RuinHeights._sky_quad(st, q[0], q[1], q[2], q[3], eye, out, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = far_mat(b)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.roof.add_child(mi)
	b.details.get_or_add(b._group, []).append(mi)
	RuinHeights._flat_quad(b._s("pane"), q[0] + inn * 0.06, q[1] + inn * 0.06, q[2] + inn * 0.06, q[3] + inn * 0.06)
	b.windows.append({"at": at + Vector3.UP * lerpf(sill, head, 0.5), "out": out, "fire": false, "group": b._group, "tall": head - sill, "half": half})
	# the shoring: posts from sill to head, each leaning its own way, a rail across at your chest, braces
	var tim := b._s("timber")
	var thick := clampf(half * 0.1, 0.26, 0.52)
	var n := maxi(roundi(half * 2.0 / 3.4), 2)
	var o := at + inn * 0.42
	var xs := []
	for i in n:
		xs.append(half * 2.0 * ((i + 0.5) / n - 0.5) + rng.randf_range(-0.3, 0.3))
		timber(tim, o + ex * xs[i] + Vector3.UP * (sill - 0.6), o + ex * (xs[i] + rng.randf_range(-0.07, 0.07) * (head - sill)) + Vector3.UP * (head + 0.6), Vector2(thick, thick), rng)
	var y := sill + 0.85
	while y < head - 1.5:
		var tilt := rng.randf_range(-0.05, 0.05) * half
		timber(tim, o + inn * thick * 0.8 - ex * (half + 0.5) + Vector3.UP * (y - tilt), o + inn * thick * 0.8 + ex * (half + 0.5) + Vector3.UP * (y + tilt), Vector2(thick * 0.7, thick * 0.9), rng)
		y += maxf(half * 1.15, 2.8) * rng.randf_range(0.9, 1.15)
	for i in n - 1:                                       # (a brace between each pair)
		var up := rng.randf() < 0.5
		var y0 := sill + rng.randf_range(0.0, 0.3) * (head - sill)
		var y1 := y0 + minf(half * 1.5, (head - sill) * 0.6)
		timber(tim, o + inn * thick * 1.45 + ex * float(xs[i]) + Vector3.UP * (y0 if up else y1), o + inn * thick * 1.45 + ex * float(xs[i + 1]) + Vector3.UP * (y1 if up else y0), Vector2(thick * 0.6, thick * 0.7), rng)


# ---------------- what it is made of ----------------

static func wood_mat() -> StandardMaterial3D:
	if _wood == null:
		_wood = StandardMaterial3D.new()
		_wood.albedo_texture = load("res://assets/textures/props/wood.png")
		_wood.albedo_color = Color(0.74, 0.6, 0.5)
		_wood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
		_wood.roughness = 0.92
		_wood.vertex_color_use_as_albedo = true
		_wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _wood


static func gem_mat() -> ShaderMaterial:
	if _gem == null:
		_gem = ShaderMaterial.new()
		_gem.shader = preload("res://shaders/world/mine_crystal.gdshader")
		_gem.set_shader_parameter("noise", load("res://assets/textures/geode/split.png"))
	return _gem


## The view out of a broken wall: the great shaft, its hoist and the lamps down it.
static func far_mat(b: RuinBuilder) -> ShaderMaterial:
	return _place(b, "mine_shaft", 0.0, Vector3.ZERO)


## And up through a broken roof: a stope, worked out along its seam and propped.
static func sky_mat(b: RuinBuilder) -> ShaderMaterial:
	return _place(b, "mine_stope", atan2(10.0, 10.0), Vector3(0, -1.0, -1.0))


static func _place(b: RuinBuilder, picture: String, tilt: float, stood: Vector3) -> ShaderMaterial:
	if not b._mats.has(picture):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/world/far_place.gdshader")
		m.set_shader_parameter("picture", load("res://assets/textures/far/%s.jpg" % picture))
		m.set_shader_parameter("deep", load("res://assets/textures/far/%s_deep.png" % picture))
		m.set_shader_parameter("tilt", tilt)
		m.set_shader_parameter("stood", stood)
		m.set_shader_parameter("bright", 1.25)
		m.set_shader_parameter("haze", Vector3(0.018, 0.008, 0.05))
		b._mats[picture] = m
	return b._mats[picture]


## An ore bucket on the end of a hoist chain, crystal in it.
static func bucket(b: RuinBuilder, at: Vector3, z: float) -> void:
	var key := "ore bucket"
	if not _made.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 9:                                       # staves
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 9)
			timber(st, way * 0.4 + Vector3.DOWN * 1.7, way * 0.54 + Vector3.DOWN * 0.72, Vector2(0.37, 0.09), rng)
		for k in 3:
			timber(st, Vector3(-0.36, -1.66, (k - 1) * 0.26), Vector3(0.36, -1.66, (k - 1) * 0.26), Vector2(0.26, 0.08), rng)
		for sd: float in [-1.0, 1.0]:                      # its bail
			timber(st, Vector3(sd * 0.55, -0.85, 0), Vector3(0, 0, 0), Vector2(0.07, 0.07), rng)
		var load_ := SurfaceTool.new()
		load_.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 6:
			gem(load_, Vector3(rng.randf_range(-0.25, 0.25), -1.1, rng.randf_range(-0.25, 0.25)), Vector3(rng.randf_range(-0.6, 0.6), 1, rng.randf_range(-0.6, 0.6)), rng.randf_range(0.45, 0.85), rng.randf_range(0.09, 0.16), 0.9, rng)
		_made[key] = [st.commit(), load_.commit()]
	b._meshes["mine_bucket"] = _made[key][0]
	b._meshes["mine_ore"] = _made[key][1]
	var xf := Transform3D(Basis(Vector3.UP, b.look_rng.randf() * TAU).scaled(Vector3.ONE * z * b.look_rng.randf_range(0.95, 1.2)), at)
	b._kit_of("mine_bucket", xf, "WOOD")
	b._kit_of("mine_ore", xf, "WOOD")


## A timber set in a hallway at p: a post up each side, let into the rock so the way stays as wide as it was, a cap over them, lagging on it.
static func hall_set(b: RuinBuilder, p: Vector3, right: Vector3, left_w: float, right_w: float) -> void:
	var rng := b.look_rng
	var st := b._s("prop")
	var h := RuinBuilder.HALL_SPRING + 0.22
	var a := p - right * (left_w + 0.08)
	var e := p + right * (right_w + 0.08)
	for at: Vector3 in [a, e]:
		timber(st, at - Vector3.UP * 0.1, at + Vector3.UP * (h - 0.16), Vector2(0.34, 0.34), rng)
	timber(st, a - right * 0.3 + Vector3.UP * h, e + right * 0.3 + Vector3.UP * h, Vector2(0.38, 0.38), rng)
	var on := right.cross(Vector3.UP)
	for k in 3:
		if rng.randf() < 0.7:
			var x := p + right * lerpf(-1.2, 1.2, k / 2.0) + Vector3.UP * (h + 0.26)
			timber(st, x - on * rng.randf_range(0.6, 1.6), x + on * rng.randf_range(0.6, 1.6), Vector2(0.3, 0.08), rng)


## What stands on a round room's plinth: the crystal they dug all this for, still in the rock.
static func prize(b: RuinBuilder, at: Vector3, tall: float) -> void:
	var rng := b.look_rng
	var st := b._s("gem_look")
	gem(st, at - Vector3.UP * 0.4, Vector3(rng.randf_range(-0.08, 0.08), 1, rng.randf_range(-0.08, 0.08)), tall + 0.6, 0.46, 0.9, rng)
	for k in 7:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 7 + rng.randf_range(-0.2, 0.2))
		gem(st, at + way * rng.randf_range(0.25, 0.5) - Vector3.UP * 0.2, way * rng.randf_range(0.35, 0.8) + Vector3.UP, rng.randf_range(0.7, 1.7), rng.randf_range(0.12, 0.24), 0.8, rng)
	b._claim(at, 0.9)
	var col := CylinderShape3D.new()
	col.radius = 0.46
	col.height = tall
	b._bodies.append([col, Transform3D(Basis(), at + Vector3.UP * tall * 0.5)])


static func glass_mat() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glass.albedo_color = Color(3.4, 1.75, 0.62)
	return _glass


## A lantern's parts, its glass's middle at the origin: [ironwork, glass].
static func lantern() -> Array:
	if not _made.has("lantern"):
		var iron := SurfaceTool.new()
		iron.begin(Mesh.PRIMITIVE_TRIANGLES)
		for y: float in [-0.2, 0.2]:
			RuinHeights.beam(iron, Vector3(-0.15, y, 0), Vector3(0.15, y, 0), Vector2(0.3, 0.045))
		RuinHeights.beam(iron, Vector3(-0.09, 0.25, 0), Vector3(0.09, 0.25, 0), Vector2(0.18, 0.06))
		for x: float in [-0.12, 0.12]:
			for z: float in [-0.12, 0.12]:
				RuinHeights.beam(iron, Vector3(x, -0.2, z), Vector3(x, 0.2, z), Vector2(0.032, 0.032))
		for sd: float in [-1.0, 1.0]:                      # its handle
			RuinHeights.beam(iron, Vector3(sd * 0.1, 0.26, 0), Vector3(sd * 0.05, 0.4, 0), Vector2(0.025, 0.025))
		RuinHeights.beam(iron, Vector3(-0.055, 0.4, 0), Vector3(0.055, 0.4, 0), Vector2(0.025, 0.025))
		var glass := SurfaceTool.new()
		glass.begin(Mesh.PRIMITIVE_TRIANGLES)
		RuinHeights.beam(glass, Vector3(0, -0.15, 0), Vector3(0, 0.15, 0), Vector2(0.17, 0.17))
		_made["lantern"] = [iron.commit(), glass.commit()]
	return _made["lantern"]


## The arm a lantern hangs from on a wall or a prop: the wall at the origin, +Z out of it, its hook at (0, 0, 0.5).
static func bracket() -> ArrayMesh:
	if not _made.has("arm"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		timber(st, Vector3(0, 0.08, -0.3), Vector3(0, 0.08, 0.62), Vector2(0.12, 0.13), rng)
		timber(st, Vector3(0, -0.38, -0.1), Vector3(0, 0.04, 0.36), Vector2(0.08, 0.09), rng)
		_made["arm"] = st.commit()
	return _made["arm"]


## A fire of RuinBuilder's as a lantern: hung on an arm off the stone at `surf`, `out` the way it faces, or (no `out`) stood on what is
## under it. Its light sits in the glass.
static func light_up(b: RuinBuilder, tch: Node3D, surf: Vector3, out: Vector3, grp: String) -> void:
	var at := surf + Vector3.UP * 0.2
	if out != Vector3.ZERO:
		at = surf + out * 0.5 + Vector3.DOWN * 0.42
		b.lamps.get_or_add(grp, []).append([Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), surf + Vector3.UP * 0.02), true])
	b.lamps.get_or_add(grp, []).append([Transform3D(Basis(Vector3.UP, b.look_rng.randf() * TAU), at), false])
	tch.global_position = at
	(tch.get_node("Sprite3D") as Sprite3D).visible = false
	var lt := tch.get_node("OmniLight3D") as OmniLight3D
	lt.position = Vector3.ZERO
	lt.omni_range = 11.0
	lt.omni_attenuation = 1.5


## Put all of them up.
static func hang_lamps(b: RuinBuilder) -> void:
	for grp: String in b.lamps:
		var arms: Array = b.lamps[grp].filter(func(l: Array) -> bool: return l[1]).map(func(l: Array) -> Transform3D: return l[0])
		var cans: Array = b.lamps[grp].filter(func(l: Array) -> bool: return not l[1]).map(func(l: Array) -> Transform3D: return l[0])
		if not arms.is_empty():
			RuinIrons.put(b, bracket(), arms, grp, wood_mat() if b.mine else RuinWorks.rust())
		RuinIrons.put(b, lantern()[0], cans, grp)
		RuinIrons.put(b, lantern()[1], cans, grp, glass_mat() if b.mine else RuinWorks.glass())


## A cluster 1 m tall for RuinCrystals to grow along the walls, one of a few.
static func shape(kind: int) -> ArrayMesh:
	var key := "cluster %d" % kind
	if not _made.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 70 + kind
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		cluster(st, Vector3.ZERO, Vector3.UP, 1.0, 8 + kind, 0.8, rng, 1.35)
		_made[key] = st.commit()
	return _made[key]


# ---------------- light, and what the miners left ----------------

const GEM_LIGHT := Color(0.68, 0.42, 1.0)

## The giants' own light on the rock round them.
static func shine(b: RuinBuilder) -> void:
	for g in b.gem_lights:
		var l := OmniLight3D.new()
		l.light_color = GEM_LIGHT
		l.light_energy = 1.6 + float(g[1])
		l.light_specular = 0.3
		l.light_volumetric_fog_energy = 0.12
		l.omni_range = 9.0 + float(g[1]) * 5.0
		l.omni_attenuation = 1.2
		l.distance_fade_enabled = true
		l.distance_fade_begin = 40.0
		l.distance_fade_length = 10.0
		b.props.add_child(l)
		l.global_position = g[0]
		b.details.get_or_add(String(g[2]), []).append(l)


## Rails and what stands on them, once the floor is finished: down a nave's side, along a great hall's lower floor, out to a chasm's
## edge, and through the level hallways.
static func furnish(b: RuinBuilder, g: RuinGraph, space: PhysicsDirectSpaceState3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([g.rng.seed, "rails"])
	for i in g.spaces.size():
		var s: Dictionary = g.spaces[i]
		var kind := String(s.kind)
		if not kind in ["nave", "great", "chasm"]:
			continue
		var c: Vector3 = s.center
		var ax := Vector3.RIGHT.rotated(Vector3.UP, -float(s.angle))
		var ac := ax.cross(Vector3.UP)
		var hl := float(s.length) * 0.5
		var hw := float(s.width) * 0.5
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var grp := "s%d" % i
		match kind:
			"nave":
				var v := side * (hw - float(s.aisle)) * 0.42
				_track(b, rng, grp, space, [c + ax * (-hl + 0.9) + ac * v, c + ax * (hl - 0.9) + ac * v], c.y, true)
			"great":
				var v := side * (hw - float(s.aisle) - 2.6)
				_track(b, rng, grp, space, [c + ax * (-hl + 0.9) + ac * v, c + ax * (hl - float(s.tier_depth) - 0.8) + ac * v], c.y, true)
			"chasm":
				for e: float in [-1.0, 1.0]:
					var v := side * e * hw * 0.48
					_track(b, rng, grp, space, [c + ax * e * (hl - 0.9) + ac * v, c + ax * e * (float(s.gap) * 0.5 - 0.6) + ac * v], c.y, true)
	for li in g.links.size():
		var l: Dictionary = g.links[li]
		var path: PackedVector3Array = l.path
		if l.get("flights", []).is_empty() and path.size() > 3 and rng.randf() < 0.75:
			_track(b, rng, "l%d" % li, space, Array(path), NAN, false)


## One line of rails along `way`, wherever the floor (level at `floor_y`, or any gentle slope if NAN) is clear under it; a sleeper or a rail missing
## here and there. `cart`: an ore cart may stand near its start.
static func _track(b: RuinBuilder, rng: RandomNumberGenerator, grp: String, space: PhysicsDirectSpaceState3D, way: Array, floor_y: float, cart: bool) -> void:
	var line := []                                        # [point on the floor, along], every 0.85 m
	var carry := 0.4
	for i in way.size() - 1:
		var a: Vector3 = way[i]
		var e: Vector3 = way[i + 1]
		var len := a.distance_to(e)
		while carry < len:
			line.append([a.lerp(e, carry / len), (e - a) / maxf(len, 0.001)])
			carry += 0.85
		carry -= len
	var ok := []
	for q in line:
		var side := (q[1] as Vector3).cross(Vector3.UP).normalized()
		var clear := true
		for x: float in [-0.95, -0.4, 0.4, 0.95]:
			var from: Vector3 = q[0] + side * x + Vector3.UP * 1.5
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.2, 1))
			clear = clear and not hit.is_empty() and absf((hit.position as Vector3).y - (q[0] as Vector3).y) < (0.04 if not is_nan(floor_y) else 0.12) and (hit.normal as Vector3).y > 0.94
		ok.append(clear)
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := SurfaceTool.new()
	iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var some := false
	for k in line.size():
		if not ok[k]:
			continue
		var at: Vector3 = line[k][0]
		var d: Vector3 = line[k][1]
		var side := d.cross(Vector3.UP).normalized()
		if rng.randf() > 0.07:
			var skew := side.rotated(Vector3.UP, rng.randf_range(-0.08, 0.08))
			timber(wood, at - skew * 0.92 + Vector3.UP * 0.02, at + skew * 0.92 + Vector3.UP * 0.02, Vector2(0.26, 0.11), rng, 0.9)
			some = true
		if k + 1 < line.size() and ok[k + 1]:
			var e: Vector3 = line[k + 1][0]
			var s1 := (line[k + 1][1] as Vector3).cross(Vector3.UP).normalized()
			for x: float in [-0.56, 0.56]:
				if rng.randf() > 0.03:
					RuinHeights.beam(iron, at + side * x + Vector3.UP * 0.12, e + s1 * x + Vector3.UP * 0.12, Vector2(0.075, 0.1))
	if not some:
		return
	for z in [[wood, wood_mat()], [iron, b._iron_kit_mat()]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (z[0] as SurfaceTool).commit()
		mi.material_override = z[1]
		b.solid.add_child(mi)
		b.details.get_or_add(grp, []).append(mi)
	if not cart:
		return
	for k: int in [2, 3, 4, 5, 6]:                        # by the wall it starts from, out of the way of the fight
		if k + 2 < line.size() and ok[k - 1] and ok[k] and ok[k + 1] and _cart(b, rng, grp, space, line[k][0], line[k][1]):
			return


## An ore cart, if there is room for it at p. You can stand on it.
static func _cart(b: RuinBuilder, rng: RandomNumberGenerator, grp: String, space: PhysicsDirectSpaceState3D, p: Vector3, along: Vector3) -> bool:
	var s: Dictionary = b.g.spaces[int(grp.substr(1))]
	for d in s.doors:
		if Vector2(d.pos.x - p.x, d.pos.z - p.z).length() < 4.4:
			return false
	var chest = b.chest_spots.get(grp)
	if chest != null and Vector2(chest.x - p.x, chest.z - p.z).length() < 3.0:
		return false
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.1, 2.7)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	var turn := Basis(along.cross(Vector3.UP).normalized(), Vector3.UP, -along)
	q.transform = Transform3D(turn, p + Vector3.UP * 0.8)
	if not space.intersect_shape(q, 1).is_empty():
		return false
	if not _made.has("cart"):
		var r2 := RandomNumberGenerator.new()
		r2.seed = 5
		var wood := SurfaceTool.new()
		wood.begin(Mesh.PRIMITIVE_TRIANGLES)
		var iron := SurfaceTool.new()
		iron.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 3:                                       # its sides flare
			var y := 0.52 + k * 0.26
			var w := 0.5 + k * 0.06
			for sd: float in [-1.0, 1.0]:
				timber(wood, Vector3(sd * w, y, -0.92 - k * 0.04), Vector3(sd * w, y, 0.92 + k * 0.04), Vector2(0.09, 0.25), r2)
				timber(wood, Vector3(-w, y, sd * (0.9 + k * 0.04)), Vector3(w, y, sd * (0.9 + k * 0.04)), Vector2(0.09, 0.25), r2)
		for k in 4:
			timber(wood, Vector3(-0.42 + k * 0.28, 0.42, -0.92), Vector3(-0.42 + k * 0.28, 0.42, 0.92), Vector2(0.27, 0.08), r2)
		for sd: float in [-1.0, 1.0]:
			timber(wood, Vector3(sd * 0.34, 0.33, -1.15), Vector3(sd * 0.34, 0.33, 1.15), Vector2(0.14, 0.14), r2)
			for z: float in [-0.62, 0.62]:
				RuinHeights.beam(iron, Vector3(sd * 0.6, 0.42, z), Vector3(sd * 0.68, 1.2, z), Vector2(0.04, 0.08))
				for k in 10:                               # wheels
					var a := TAU * k / 10
					var e := TAU * (k + 1) / 10
					RuinHeights.beam(iron, Vector3(sd * 0.56, 0.36 + sin(a) * 0.17, z + cos(a) * 0.17), Vector3(sd * 0.56, 0.36 + sin(e) * 0.17, z + cos(e) * 0.17), Vector2(0.09, 0.07))
				for k in 3:
					var a := PI * k / 3.0
					RuinHeights.beam(iron, Vector3(sd * 0.56, 0.36 - sin(a) * 0.16, z - cos(a) * 0.16), Vector3(sd * 0.56, 0.36 + sin(a) * 0.16, z + cos(a) * 0.16), Vector2(0.04, 0.05))
		for y: float in [0.46, 1.16]:
			var w := 0.55 + (y - 0.46) * 0.17
			for sd: float in [-1.0, 1.0]:
				RuinHeights.beam(iron, Vector3(sd * w, y, -0.98), Vector3(sd * w, y, 0.98), Vector2(0.07, 0.07))
				RuinHeights.beam(iron, Vector3(-w, y, sd * 0.98), Vector3(w, y, sd * 0.98), Vector2(0.07, 0.07))
		var ore := SurfaceTool.new()
		ore.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 13:
			gem(ore, Vector3(r2.randf_range(-0.42, 0.42), 0.8, r2.randf_range(-0.75, 0.75)), Vector3(r2.randf_range(-0.8, 0.8), 1, r2.randf_range(-0.8, 0.8)), r2.randf_range(0.4, 0.78), r2.randf_range(0.08, 0.17), 0.9, r2)
		_made["cart"] = [wood.commit(), iron.commit(), ore.commit()]
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	b.solid.add_child(body)
	body.global_transform = Transform3D(turn, p + Vector3.UP * 0.02)
	var mats := [wood_mat(), b._iron_kit_mat(), gem_mat()]
	for k in (3 if rng.randf() < 0.75 else 2):
		var mi := MeshInstance3D.new()
		mi.mesh = _made["cart"][k]
		mi.material_override = mats[k]
		body.add_child(mi)
	var hard := BoxShape3D.new()
	hard.size = Vector3(1.36, 1.2, 2.06)
	var cs := CollisionShape3D.new()
	cs.shape = hard
	cs.position.y = 0.6
	body.add_child(cs)
	b.nospawn.append([Vector2(p.x, p.z), 1.7])
	return true
