extends RefCounted
class_name RuinBuilder
## Layers 3 + 4 of the new generator: shapes every space of a RuinGraph and builds it as
## meshes (no grid, no tiles). Naves with clustered piers, arcades and ribbed pointed
## vaults; rotundas with a domed oculus; caverns where rock has swallowed the ruins; small
## chambers; hallways that curve, climb and turn to stairs where steep. Broken ceilings
## pour cold light into the dark. Materials are the floor theme's (PropMesh), mapped in
## world space, so nothing needs UVs.

const TORCH_SCENE := preload("res://scenes/world/torch.tscn")
const DOOR_H := 4.0
const HALL_SPRING := 4.0
const SHAFT_COL := Color(0.72, 0.8, 1.0)

var g: RuinGraph
var solid: Node3D        # under the navigation region: walls, floors, piers, rubble
var roof: Node3D         # outside it: ceilings (so their tops never bake as floor)
var props: Node3D        # torches, light shafts
var theme: Dictionary
var rng := RandomNumberGenerator.new()

var _floor := SurfaceTool.new()
var _wall := SurfaceTool.new()
var _dark := SurfaceTool.new()        # piers, ribs, frames, rubble
var _ceil := SurfaceTool.new()
var _steps := SurfaceTool.new()       # stair treads drawn over a smooth (collision) ramp
var _ramp := SurfaceTool.new()        # collision only
var shafts: Array = []                # [top Vector3, bottom Vector3, radius]


func build() -> void:
	rng.seed = g.rng.seed + 17
	for st in [_floor, _wall, _dark, _ceil, _steps, _ramp]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in g.spaces:
		match String(s.kind):
			"nave": _nave(s)
			"rotunda": _rotunda(s)
			"cavern": _cavern(s)
			_: _chamber(s)
		_door_frames(s)
	for l in g.links:
		_hall(l)
	CorridorBuilder._commit(solid, [[_floor, PropMesh.floor_stone, true], [_wall, PropMesh.stone, true],
		[_dark, PropMesh.stone_dark, true], [_steps, PropMesh.floor_stone, false], [_ramp, null, true]])
	CorridorBuilder._commit(roof, [[_ceil, PropMesh.ceiling, true]])
	for sh in shafts:
		_light_shaft(sh[0], sh[1], sh[2])


# ---------------- primitives ----------------

static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(st, a, b, c)
	tri(st, a, c, d)

static func box(st: SurfaceTool, center: Vector3, half: Vector3, basis: Basis = Basis()) -> void:
	var p := []
	for k in 8:
		p.append(center + basis * Vector3(half.x * (1 if k & 1 else -1), half.y * (1 if k & 2 else -1), half.z * (1 if k & 4 else -1)))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		quad(st, p[f[0]], p[f[1]], p[f[2]], p[f[3]])

## A prism from a to b (any direction): columns, fallen drums, colonnettes.
static func prism(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int = 8, caps: bool = true) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var w := axis.cross(u)
	var ra := []
	var rb := []
	for k in sides:
		var t := TAU * k / sides
		var o := (u * cos(t) + w * sin(t)) * r
		ra.append(a + o)
		rb.append(b + o)
	for k in sides:
		var j := (k + 1) % sides
		quad(st, ra[k], ra[j], rb[j], rb[k])
		if caps:
			tri(st, a, ra[j], ra[k])
			tri(st, b, rb[k], rb[j])

## A point on a pointed (gothic) arch of span w: u 0..1 runs left foot -> apex -> right foot.
## k = arc radius / span (0.5 = round, ~0.6-0.8 = pointed).
static func arch_pt(u: float, w: float, k: float = 0.62) -> Vector2:
	var R := w * k
	var xc := -w * 0.5 + R
	var ta := acos(clampf(-xc / R, -1.0, 1.0))
	var left := u <= 0.5
	var t := lerpf(PI, ta, (u if left else 1.0 - u) * 2.0)
	var p := Vector2(xc + R * cos(t), R * sin(t))
	if not left:
		p.x = -p.x
	return p

## An arch-shaped band (an arch's stones) from foot a to foot b, standing up, `depth`
## thick across, `thick` deep from soffit to back.
static func arch_band(st: SurfaceTool, a: Vector3, b: Vector3, depth: float, thick: float, k: float = 0.62, n: int = 10) -> void:
	var w := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var along := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var across := along.cross(Vector3.UP) * depth * 0.5
	var mid := (a + b) * 0.5
	var prev_i := []
	for i in n + 1:
		var p := arch_pt(float(i) / n, w, k)
		var c := mid + along * p.x + Vector3.UP * p.y
		var outward := Vector3.UP * thick
		if i > 0 and i < n:
			outward = (along * p.x / maxf(absf(p.x) + p.y, 0.01) + Vector3.UP).normalized() * thick
		var inner := [c - across, c + across]
		var outer := [c - across + outward, c + across + outward]
		if i > 0:
			quad(st, prev_i[0], prev_i[1], inner[1], inner[0])        # soffit
			quad(st, prev_i[2], outer[0], outer[1], prev_i[3])         # back
			quad(st, prev_i[0], inner[0], outer[0], prev_i[2])         # faces
			quad(st, prev_i[1], prev_i[3], outer[1], inner[1])
		prev_i = [inner[0], inner[1], outer[0], outer[1]]


# ---------------- shared pieces ----------------

func _floor_poly(poly: PackedVector2Array, y: float) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var a := poly[idx[k]]
		var b := poly[idx[k + 1]]
		var c := poly[idx[k + 2]]
		tri(_floor, Vector3(a.x, y, a.y), Vector3(c.x, y, c.y), Vector3(b.x, y, b.y))


## Walls along an outline in bands: bands = [[height, inset], ...] from the floor up; inset
## leans the wall inward (caverns), jitter roughens it. Doorways leave the lowest band open.
func _walls(s: Dictionary, bands: Array, jitter: float = 0.0, seg: float = 1.0) -> Array:
	var poly: PackedVector2Array = s.poly
	var y0: float = s.center.y
	var c := Vector2(s.center.x, s.center.z)
	var pts := []          # boundary points, subdivided
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var n := maxi(int(ceil(a.distance_to(b) / seg)), 1)
		for m in n:
			pts.append(a.lerp(b, float(m) / n))
	var cols := []         # per boundary point: one 3D point per band
	for p: Vector2 in pts:
		var near_door := _near_door(s, p, RuinGraph.DOOR_W * 0.5 + 0.7)
		var inward := (c - p).normalized()
		var col := []
		for bi in bands.size():
			var h: float = bands[bi][0]
			var inset: float = bands[bi][1]
			var jx := 0.0
			if jitter > 0.0 and not (near_door and bi <= 1):
				jx = rng.randf_range(-jitter, jitter)
			var q: Vector2 = p + inward * (inset + jx)
			col.append(Vector3(q.x, y0 + h, q.y))
		cols.append(col)
	var np := pts.size()
	for k in np:
		var j := (k + 1) % np
		var mid: Vector2 = (pts[k] + pts[j]) * 0.5
		var open := _near_door(s, mid, RuinGraph.DOOR_W * 0.5)
		for bi in range(bands.size() - 1):
			if bi == 0 and open:
				continue
			quad(_wall, cols[k][bi], cols[j][bi], cols[j][bi + 1], cols[k][bi + 1])
	return cols


func _near_door(s: Dictionary, p: Vector2, r: float) -> bool:
	for d in s.doors:
		if Vector2(d.pos.x, d.pos.z).distance_to(p) < r:
			return true
	return false


## A pointed-arch frame on the room side of every doorway, with jambs.
func _door_frames(s: Dictionary) -> void:
	for d in s.doors:
		var n: Vector3 = d.normal
		var t := n.cross(Vector3.UP).normalized()
		var hw: float = d.width * 0.5
		var base: Vector3 = d.pos - n * 0.25
		for side: float in [-1.0, 1.0]:
			box(_dark, base + t * side * (hw + 0.3) + Vector3.UP * (DOOR_H - 1.0) * 0.5, Vector3(0.3, (DOOR_H - 1.0) * 0.5, 0.35),
				Basis.looking_at(n))
		arch_band(_dark, base - t * (hw + 0.3) + Vector3.UP * (DOOR_H - 1.0), base + t * (hw + 0.3) + Vector3.UP * (DOOR_H - 1.0),
			0.7, 0.35, 0.62, 8)


func _torch(pos: Vector3) -> void:
	var tch = TORCH_SCENE.instantiate()
	props.add_child(tch)
	tch.global_position = pos
	(tch.get_node("OmniLight3D") as OmniLight3D).light_color = theme.torch
	(tch.get_node("Sprite3D") as Sprite3D).modulate = theme.flame


func _rubble(center: Vector3, spread: float, count: int) -> void:
	for k in count:
		var a := rng.randf() * TAU
		var p := center + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, spread)
		var h := Vector3(rng.randf_range(0.2, 0.7), rng.randf_range(0.15, 0.45), rng.randf_range(0.2, 0.6))
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.35))
		box(_dark, p + Vector3.UP * h.y * 0.7, h, b)


## A fallen column: drums lying where they toppled.
func _fallen_column(at: Vector3, r: float, length: float) -> void:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
	var p := at + Vector3.UP * r
	var drum := length / 3.0
	for k in 3:
		var off := dir.cross(Vector3.UP) * rng.randf_range(-0.2, 0.2)
		prism(_dark, p + dir * drum * k + off, p + dir * (drum * (k + 1) - 0.12) + off, r, 8)


func _broken_ceiling(top: Vector3, floor_y: float, r: float) -> void:
	shafts.append([top, Vector3(top.x, floor_y, top.z), r])
	_rubble(Vector3(top.x, floor_y, top.z), r * 1.3, rng.randi_range(6, 10))


# ---------------- spaces ----------------

func _nave(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var ax := Vector3.RIGHT.rotated(Vector3.UP, -s.angle)       # along the nave
	var ac := ax.cross(Vector3.UP)                               # across
	var L: float = s.length
	var W: float = s.width
	var spring: float = s.height * 0.62                          # where the vault starts
	_floor_poly(s.poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [spring, 0.0]])
	# piers: two arcades of clustered piers down the nave, arches between them
	var bay: float = s.bay
	var nb := int(floor((L - 2.0) / bay))
	var pier_h := spring - 2.6
	var off: float = W * 0.5 - s.aisle
	var tops := {}
	for side: float in [-1.0, 1.0]:
		var row := []
		for k in nb + 1:
			var p := c + ax * (-nb * bay * 0.5 + k * bay) + ac * side * off
			var broken := rng.randf() < 0.12
			var h := pier_h if not broken else pier_h * rng.randf_range(0.25, 0.55)
			box(_dark, p + Vector3.UP * 0.25, Vector3(0.75, 0.25, 0.75), Basis.looking_at(ax))          # plinth
			prism(_dark, p, p + Vector3.UP * h, 0.48, 8)
			for q in 4:
				var o := (ax if q % 2 == 0 else ac) * (0.5 if q < 2 else -0.5)
				prism(_dark, p + o, p + o + Vector3.UP * h, 0.17, 6, false)                           # colonnettes
			if not broken:
				box(_dark, p + Vector3.UP * (h + 0.2), Vector3(0.7, 0.2, 0.7), Basis.looking_at(ax))  # capital
				if rng.randf() < 0.35:
					_torch(p - ac * side * 0.62 + Vector3.UP * 2.3)
			else:
				_fallen_column(p + ac * side * -1.5, 0.45, rng.randf_range(2.5, 4.0))
			row.append([p, broken])
		for k in row.size() - 1:
			if not (row[k][1] or row[k + 1][1]):
				arch_band(_dark, row[k][0] + Vector3.UP * (pier_h + 0.4), row[k + 1][0] + Vector3.UP * (pier_h + 0.4), 0.8, 0.5, 0.62, 10)
		tops[side] = row
	# the vault: a pointed barrel vault across the full width, one section per bay,
	# with a rib at each bay line; one or two bays have caved in
	var n_arc := 12
	var sections := int(ceil(L / bay))
	var broken_bays := {}
	for k in rng.randi_range(1, 2):
		broken_bays[rng.randi_range(1, sections - 2)] = true
	var rise_k := 0.62
	var vault_y := y + spring
	for b in sections:
		var x0 := -L * 0.5 + b * (L / sections)
		var x1 := -L * 0.5 + (b + 1) * (L / sections)
		if broken_bays.has(b):
			var mid := c + ax * (x0 + x1) * 0.5
			_broken_ceiling(mid + Vector3.UP * (spring + arch_pt(0.5, W, rise_k).y), y, minf(W * 0.28, 3.2))
			# the broken edge: a few stones hanging on at the springing
			for side: float in [-1.0, 1.0]:
				box(_ceil, mid + ac * side * (W * 0.5 - 0.6) + Vector3.UP * (spring + 0.5), Vector3(0.6, 0.6, (x1 - x0) * 0.45), Basis.looking_at(ac))
			continue
		for i in n_arc:
			var p0 := arch_pt(float(i) / n_arc, W, rise_k)
			var p1 := arch_pt(float(i + 1) / n_arc, W, rise_k)
			var a0 := c + ac * p0.x + Vector3.UP * (spring + p0.y)
			var a1 := c + ac * p1.x + Vector3.UP * (spring + p1.y)
			quad(_ceil, a0 + ax * x0, a1 + ax * x0, a1 + ax * x1, a0 + ax * x1)
	for b in sections + 1:
		var x := -L * 0.5 + b * (L / sections)
		if broken_bays.has(b) or broken_bays.has(b - 1):
			continue
		var foot_l := c + ax * x - ac * W * 0.5 + Vector3.UP * spring
		var foot_r := c + ax * x + ac * W * 0.5 + Vector3.UP * spring
		arch_band(_ceil, foot_l, foot_r, 0.45, 0.4, rise_k, n_arc)
	# gable ends: fill the arch shape above the end walls
	for e: float in [-1.0, 1.0]:
		var base := c + ax * e * L * 0.5 + Vector3.UP * spring
		for i in n_arc:
			var p0 := arch_pt(float(i) / n_arc, W, rise_k)
			var p1 := arch_pt(float(i + 1) / n_arc, W, rise_k)
			tri(_wall, base, base + ac * p0.x + Vector3.UP * p0.y, base + ac * p1.x + Vector3.UP * p1.y)
	# a raised step at one end (the old altar dais): something to mantle and fight around
	var dais_c := c + ax * (L * 0.5 - 2.2)
	box(_dark, dais_c + Vector3.UP * 0.4, Vector3(1.8, 0.4, W * 0.32), Basis.looking_at(ac))
	_torch(c + ax * (L * 0.5 - 0.35) + ac * 2.0 + Vector3.UP * 2.4)
	_torch(c + ax * (L * 0.5 - 0.35) - ac * 2.0 + Vector3.UP * 2.4)


func _rotunda(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var R: float = s.r
	var spring: float = s.height * 0.62
	_floor_poly(s.poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [spring, 0.0]])
	var poly: PackedVector2Array = s.poly
	for k in poly.size():
		var p := Vector3(poly[k].x, y, poly[k].y)
		var inward := (c - p).normalized()
		if not _near_door(s, poly[k], RuinGraph.DOOR_W * 0.5 + 0.8):
			prism(_dark, p + inward * 0.35, p + inward * 0.35 + Vector3.UP * spring, 0.32, 6)   # pilasters
			if k % 3 == 0:
				_torch(p + inward * 0.75 + Vector3.UP * 2.3)
	# a low dome in rings, open at the top (an oculus); sometimes caved in wide
	var caved := rng.randf() < 0.5
	var hole := R * (0.55 if caved else 0.22)
	var rings := 5
	var dome_h := R * 0.55
	var prev := []
	for ri in rings + 1:
		var t := float(ri) / rings
		var rr := lerpf(R, hole, t)
		var hh := spring + dome_h * sin(t * PI * 0.5)
		var ring := []
		for k in poly.size():
			var p := poly[k]
			var dir := (p - Vector2(c.x, c.z)).normalized()
			ring.append(Vector3(c.x + dir.x * rr, y + hh, c.z + dir.y * rr))
		if ri > 0:
			for k in ring.size():
				var j := (k + 1) % ring.size()
				quad(_ceil, prev[k], prev[j], ring[j], ring[k])
		prev = ring
	_broken_ceiling(Vector3(c.x, y + spring + dome_h, c.z), y, hole)
	# the plinth of a lost statue in the middle: hop onto it, fight round it
	prism(_dark, c, c + Vector3.UP * 0.9, 2.2, 8)
	prism(_dark, c + Vector3.UP * 0.9, c + Vector3.UP * rng.randf_range(1.4, 2.6), 0.55, 6)


func _cavern(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var H: float = s.height
	_floor_poly(s.poly, y)
	# rock: walls that lean in and roughen as they rise, closing into a jagged roof
	var cols := _walls(s, [[0.0, 0.0], [DOOR_H, 0.25], [H * 0.6, 1.6], [H * 0.85, 3.4]], 0.6, 1.6)
	var top := []
	for col in cols:
		top.append(col[col.size() - 1])
	var apex := c + Vector3.UP * (H + rng.randf_range(0.5, 2.0))
	var open := rng.randf() < 0.45
	var hole := 2.4
	for k in top.size():
		var j := (k + 1) % top.size()
		if open:
			var ik := apex.lerp(top[k], hole / maxf(Vector2(top[k].x - c.x, top[k].z - c.z).length(), 0.1))
			var ij := apex.lerp(top[j], hole / maxf(Vector2(top[j].x - c.x, top[j].z - c.z).length(), 0.1))
			quad(_ceil, top[k], top[j], ij, ik)
		else:
			tri(_ceil, top[k], top[j], apex)
	if open:
		_broken_ceiling(apex, y, hole)
	# the ruin the rock swallowed: a run of columns (some standing, some fallen), an arch
	# half-buried in the wall, boulders
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	var R: float = s.r
	for k in 4:
		var p := c + dir * (-R * 0.45 + k * R * 0.3) + dir.cross(Vector3.UP) * R * 0.25
		match rng.randi() % 3:
			0: prism(_dark, p, p + Vector3.UP * rng.randf_range(3.0, 5.5), 0.5, 8)
			1: prism(_dark, p, p + Vector3.UP * rng.randf_range(0.8, 1.8), 0.5, 8)
			2: _fallen_column(p, 0.45, rng.randf_range(2.5, 4.0))
	var wall_dir := -dir
	var arch_c := c + wall_dir * (R * 0.72)
	var t := wall_dir.cross(Vector3.UP)
	for side: float in [-1.0, 1.0]:
		prism(_dark, arch_c + t * side * 1.6, arch_c + t * side * 1.6 + Vector3.UP * 3.0, 0.4, 8)
	arch_band(_dark, arch_c - t * 1.6 + Vector3.UP * 3.0, arch_c + t * 1.6 + Vector3.UP * 3.0, 0.8, 0.5, 0.62, 10)
	_torch(arch_c + Vector3.UP * 2.2 - wall_dir * 0.2)
	for k in rng.randi_range(3, 6):
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(R * 0.2, R * 0.7)
		var h := Vector3(rng.randf_range(0.6, 1.4), rng.randf_range(0.4, 1.1), rng.randf_range(0.6, 1.3))
		box(_wall, p + Vector3.UP * h.y * 0.6, h, Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)))
	_torch(c + dir * R * 0.4 + Vector3.UP * 0.1 + Vector3.UP * 2.0)


func _chamber(s: Dictionary) -> void:
	var y: float = s.center.y
	var H: float = s.height
	_floor_poly(s.poly, y)
	var cols := _walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [H, 0.0]])
	var idx := Geometry2D.triangulate_polygon(s.poly)
	for k in range(0, idx.size(), 3):
		var a: Vector2 = s.poly[idx[k]]
		var b: Vector2 = s.poly[idx[k + 1]]
		var cc: Vector2 = s.poly[idx[k + 2]]
		tri(_ceil, Vector3(a.x, y + H, a.y), Vector3(b.x, y + H, b.y), Vector3(cc.x, y + H, cc.y))
	_torch(s.center + Vector3.UP * 2.3 + Vector3.RIGHT.rotated(Vector3.UP, s.angle) * (s.r - 0.5))
	_rubble(s.center, s.r * 0.6, rng.randi_range(2, 4))


# ---------------- hallways ----------------

func _hall(l: Dictionary) -> void:
	var path: PackedVector3Array = l.path
	var hw := RuinGraph.HALL_W * 0.5
	var n_arc := 8
	var prev := {}
	var walked := 0.0
	var next_torch := rng.randf_range(4.0, 7.0)
	var torch_side := 1.0
	for i in path.size():
		var p := path[i]
		var tng: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)])
		tng.y = 0.0
		tng = tng.normalized()
		var r := tng.cross(Vector3.UP).normalized()
		var cur := {"fl": p - r * hw, "fr": p + r * hw,
			"wl": p - r * hw + Vector3.UP * HALL_SPRING, "wr": p + r * hw + Vector3.UP * HALL_SPRING, "arc": []}
		for k in n_arc + 1:
			var a := arch_pt(float(k) / n_arc, RuinGraph.HALL_W, 0.6)
			cur.arc.append(p + r * a.x + Vector3.UP * (HALL_SPRING + a.y))
		if i > 0:
			var rise: float = p.y - prev.p.y
			var run := Vector2(p.x - prev.p.x, p.z - prev.p.z).length()
			quad(_ramp, prev.fl, prev.fr, cur.fr, cur.fl)                  # what you walk on
			if absf(rise) / maxf(run, 0.01) > 0.16:
				_stairs(prev.p, p, r, hw)
			else:
				quad(_floor, prev.fl, prev.fr, cur.fr, cur.fl)
			# walls go a little below the floor so stairs never show a gap
			quad(_wall, prev.fl + Vector3.DOWN * 0.6, cur.fl + Vector3.DOWN * 0.6, cur.wl, prev.wl)
			quad(_wall, prev.fr + Vector3.DOWN * 0.6, prev.wr, cur.wr, cur.fr + Vector3.DOWN * 0.6)
			for k in n_arc:
				quad(_ceil, prev.arc[k], prev.arc[k + 1], cur.arc[k + 1], cur.arc[k])
			walked += Vector3(p - prev.p).length()
			if walked > next_torch and i < path.size() - 2:
				_torch(p + r * torch_side * (hw - 0.22) + Vector3.UP * 2.2)
				torch_side = -torch_side
				next_torch = walked + rng.randf_range(8.0, 11.0)
			if i % 5 == 0:
				arch_band(_dark, cur.wl, cur.wr, 0.5, 0.3, 0.6, n_arc)     # transverse ribs
		cur.p = p
		prev = cur


## Treads and risers between two hallway points (drawn only; you walk the ramp under them).
func _stairs(a: Vector3, b: Vector3, r: Vector3, hw: float) -> void:
	var rise := b.y - a.y
	var n := maxi(int(ceil(absf(rise) / 0.22)), 1)
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var p0 := a.lerp(b, t0)
		var p1 := a.lerp(b, t1)
		var lo := minf(p0.y, p1.y)
		var hi := maxf(p0.y, p1.y)
		var front := p0 if rise > 0 else p1
		var back := p1 if rise > 0 else p0
		var fy := Vector3(front.x, hi, front.z)
		var by := Vector3(back.x, hi, back.z)
		quad(_steps, fy - r * hw, fy + r * hw, by + r * hw, by - r * hw)                       # tread
		quad(_steps, Vector3(front.x, lo, front.z) - r * hw, Vector3(front.x, lo, front.z) + r * hw, fy + r * hw, fy - r * hw)   # riser


# ---------------- light ----------------

## Cold daylight through a broken roof: a spotlight and a faint shaft of dusty air.
func _light_shaft(top: Vector3, bottom: Vector3, r: float) -> void:
	var h := top.y - bottom.y
	var sl := SpotLight3D.new()
	sl.light_color = SHAFT_COL
	sl.light_energy = 3.0
	sl.spot_range = h + 4.0
	sl.spot_angle = clampf(rad_to_deg(atan(r * 1.6 / maxf(h, 1.0))) + 6.0, 14.0, 50.0)
	sl.shadow_enabled = false
	props.add_child(sl)
	sl.global_position = top + Vector3.UP * 1.5
	sl.rotation_degrees = Vector3(-90, 0, 0)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.9
	cm.bottom_radius = r * 1.35
	cm.height = h
	cm.radial_segments = 10
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(SHAFT_COL.r, SHAFT_COL.g, SHAFT_COL.b, 0.07)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	cm.material = m
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(mi)
	mi.global_position = (top + bottom) * 0.5
