extends RefCounted
class_name RuinBuilder
## Layers 3 + 4 of the new generator: shapes every space of a RuinGraph and builds it.
## Floors, walls, vaults and hallways are generated meshes; the architecture placed on them
## (piers, columns and their breaks, arcade arches, doorways, alcoves, vault bosses, fallen
## drums) comes from the gothic kit (assets/models/kit, built by tools/kit). Repeated kit
## pieces are drawn with one MultiMesh per piece and stone, so a floor stays cheap.
##
## Stone: every room picks a wall stone and a floor from the shared texture set
## (assets/textures/ruin); biomes differ by light, layout and props, not stone colour.
## All stone is mapped in world space (one repeat per 4 m), so nothing needs UVs and
## stretched pieces (pillar shafts) never smear.

const TORCH_SCENE := preload("res://scenes/world/torch.tscn")
const KIT := "res://assets/models/kit/"
const TEX := "res://assets/textures/ruin/"
const DOOR_H := 4.0
const HALL_SPRING := 4.0
const SHAFT_COL := Color(0.72, 0.8, 1.0)
const REPEAT_M := 4.0
const ARCH_H := 2.43        # the kit's arcade arch, springing line to crown (outer edge)
const TORCH_H := 2.3        # torches sit this high on whatever they're fixed to

## wall stones: [texture, weight]. Bricks076A is the main built wall; 100 is older rougher
## masonry; 095 is weathered and ruinous; 083 is pale and formal.
const WALLS := [["Bricks076A", 5.0], ["Bricks100", 2.0], ["Bricks095", 2.0], ["Bricks083", 1.0]]
const FLOORS := {
	"built": [["Ground103", 4.0], ["Ground102", 2.0], ["Ground107", 2.0], ["Ground104", 1.0], ["Ground065", 1.0]],
	"cave": [["Rock062", 4.0], ["Ground110", 2.0], ["Ground081", 2.0], ["Ground103", 1.0]],
}

var g: RuinGraph
var solid: Node3D        # under the navigation region: walls, floors, piers
var roof: Node3D         # outside it: ceilings (so their tops never bake as floor)
var props: Node3D        # torches, light shafts
var theme: Dictionary
var rng := RandomNumberGenerator.new()

var _st := {}             # "kind|texture" -> SurfaceTool (kinds: floor, wall, dark, ceil, rock)
var _iron := SurfaceTool.new()        # torch brackets
var _ramp := SurfaceTool.new()        # collision only
var _mats := {}
var _meshes := {}         # kit piece -> Mesh
var _faces := {}          # kit piece -> PackedVector3Array (for collision)
var _inst := {}           # "piece|texture" -> Array[Transform3D]
var _bodies: Array = []   # [shape, Transform3D]
var shafts: Array = []    # [top Vector3, bottom Vector3, radius]
var _room := {"wall": "Bricks076A", "floor": "Ground103"}
var _zones: Array = []    # the current room's doorway clear zones: [door xz, inward xz, across xz]
const CLEAR_DEPTH := 4.0  # how far into a room a doorway's way in stays clear
const CLEAR_HALF := 2.4   # half its width (a 3.2 m door plus room either side)
const ROCK_BAND := 1.0    # caverns: flat rock hugging each door frame's outline
const ROCK_EASE := 2.0    # ...then easing into full roughness over this distance
const ROCK_STRAIGHT := 4.4  # caverns: the outline runs straight this far either side of a doorway


func build() -> void:
	rng.seed = g.rng.seed + 17
	_ramp.begin(Mesh.PRIMITIVE_TRIANGLES)
	_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in g.spaces:
		var cave: bool = s.kind == "cavern"
		s.wall_tex = _pick(WALLS) if not cave else "Bricks095"
		s.floor_tex = _pick(FLOORS["cave" if cave else "built"])
		_use(s)
		match String(s.kind):
			"nave": _nave(s)
			"rotunda": _rotunda(s)
			"cavern": _cavern(s)
			_: _chamber(s)
		_doorways(s)
	for l in g.links:
		_use(g.spaces[l.a])
		_hall(l)
	_commit()
	for sh in shafts:
		_light_shaft(sh[0], sh[1], sh[2])


func _pick(table: Array) -> String:
	var total := 0.0
	for e in table:
		total += float(e[1])
	var r := rng.randf() * total
	for e in table:
		r -= float(e[1])
		if r <= 0.0:
			return String(e[0])
	return String(table[0][0])


func _use(s: Dictionary) -> void:
	_room = {"wall": s.wall_tex, "floor": s.floor_tex}
	_zones.clear()
	for d in s.doors:
		var n := Vector2(d.normal.x, d.normal.z)
		_zones.append([Vector2(d.pos.x, d.pos.z), -n, Vector2(-n.y, n.x)])


## Is the floor at p (with r of room round it) clear of every doorway's way in?
func _clear(p: Vector3, r: float) -> bool:
	var q := Vector2(p.x, p.z)
	for z in _zones:
		var d: Vector2 = q - z[0]
		var along: float = d.dot(z[1])
		var across: float = absf(d.dot(z[2]))
		if along > -1.0 and along < CLEAR_DEPTH + r and across < CLEAR_HALF + r:
			return false
	return true


func _s(kind: String) -> SurfaceTool:
	var tex: String = _room.floor if kind == "floor" else ("Rock030" if kind == "rock" else _room.wall)
	var key := kind + "|" + tex
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == "ceil":
			st.set_meta("smooth", [])                # vaults and domes shade smoothly, not in strips
		_st[key] = st
	return _st[key]


func _mat(kind: String, tex: String) -> StandardMaterial3D:
	var key := kind + "|" + tex
	if _mats.has(key):
		return _mats[key]
	var file := TEX + ("floor_" if kind == "floor" else ("rock_" if kind == "rock" else "wall_")) + tex + ".png"
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(file)
	var shade := {"floor": 0.95, "wall": 1.0, "rock": 1.3, "dark": 0.82, "ceil": 0.85, "kit": 1.0, "rib": 0.9}   # Rock030 is the darkest stone: lift it
	var v: float = shade.get(kind, 1.0)
	m.albedo_color = Color(v, v, v)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / REPEAT_M
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC   # stays sharp at a glancing angle
	m.roughness = 0.95
	var nfile := file.replace(".png", "_n.png")             # the stone's depth (joints, bevels)
	if ResourceLoader.exists(nfile):
		m.normal_enabled = true
		m.normal_texture = load(nfile)
		m.normal_scale = 0.6                                   # gentle: torchlight skims these walls
	if kind == "kit":
		m.vertex_color_use_as_albedo = true                  # the kit's baked crevice shading
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


## Emit a smooth surface's triangles with each corner's normal the average of the faces
## that share it (faces meeting at a sharp angle, over 50 degrees, keep their own).
static func _emit_smooth(st: SurfaceTool) -> void:
	var tris: Array = st.get_meta("smooth")
	# a ceiling is seen (and lit) from below: every face must face down into the room, or
	# torchlight stops dead at the springing line
	for t in tris:
		if t[3].y > 0.0:
			var tmp: Vector3 = t[1]
			t[1] = t[2]
			t[2] = tmp
			t[3] = -t[3]
	var sums := {}
	for t in tris:
		for v: Vector3 in [t[0], t[1], t[2]]:
			var key := Vector3i((v * 100.0).round())
			sums[key] = (sums.get(key, []) as Array) + [t[3]]
	for t in tris:
		var fn: Vector3 = t[3]
		for v: Vector3 in [t[0], t[1], t[2]]:
			var acc := Vector3.ZERO
			for nn: Vector3 in sums[Vector3i((v * 100.0).round())]:
				if nn.dot(fn) > 0.64:
					acc += nn
			st.set_normal(acc.normalized() if acc.length_squared() > 1e-8 else fn)
			st.add_vertex(v)


func _commit() -> void:
	var low := []
	var high := []
	for key: String in _st:
		var kind := key.get_slice("|", 0)
		var tex := key.get_slice("|", 1)
		if _st[key].has_meta("smooth"):
			_emit_smooth(_st[key])
		(high if kind == "ceil" or kind == "rib" else low).append([_st[key], _mat(kind, tex), true])
	low.append([_ramp, null, true])
	CorridorBuilder._commit(solid, low)
	CorridorBuilder._commit(roof, high)
	# kit pieces: one MultiMesh per piece and stone
	for key: String in _inst:
		var piece := key.get_slice("|", 0)
		var tex := key.get_slice("|", 1)
		var xs: Array = _inst[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(piece)
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat("kit", tex)
		solid.add_child(mmi)
	if not _bodies.is_empty():
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		solid.add_child(body)
		for b in _bodies:
			var cs := CollisionShape3D.new()
			cs.shape = b[0]
			cs.transform = b[1]
			body.add_child(cs)


# ---------------- kit pieces ----------------

func _mesh(piece: String) -> Mesh:
	if not _meshes.has(piece):
		var n: Node = (load(KIT + piece + ".glb") as PackedScene).instantiate()
		var mi := n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_meshes[piece] = mi.mesh
		_faces[piece] = mi.mesh.get_faces()
		n.free()
	return _meshes[piece]


## Place a kit piece. collide: "mesh" (exact, only for unscaled pieces), "none", or
## [Shape3D, local Transform3D].
func _kit(piece: String, xf: Transform3D, collide = "mesh") -> void:
	_mesh(piece)
	_inst.get_or_add(piece + "|" + String(_room.wall), []).append(xf)
	if collide is String and collide == "mesh":
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(_faces[piece])
		sh.backface_collision = true
		_bodies.append([sh, xf])
	elif collide is Array:
		_bodies.append([collide[0], xf * collide[1]])


static func _upright(at: Vector3, yaw: float = 0.0, sy: float = 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1, sy, 1)), at)


## A whole pillar from the kit, any height: base, stretched shaft, then a capital or a
## break. kind "pier" (clustered) or "column". top = the height of the capital's top.
func _pillar(kind: String, at: Vector3, top: float, broken: bool = false, yaw: float = 0.0) -> void:
	var r := 0.62 if kind == "pier" else 0.42
	var shaft_top := top - 0.58
	if broken:
		shaft_top = maxf(top - 1.2, 0.8)
	_kit(kind + "_base", _upright(at, yaw), "none")
	var shaft_h := shaft_top - 0.56
	if shaft_h > 0.05:
		_kit(kind + "_shaft", _upright(at + Vector3.UP * 0.56, yaw, shaft_h), "none")
	if broken:
		_kit(kind + "_broken_" + ["a", "b", "c"][rng.randi() % 3], _upright(at + Vector3.UP * shaft_top, rng.randf() * TAU), "none")
	else:
		_kit(kind + "_capital", _upright(at + Vector3.UP * shaft_top, yaw), "none")
	var h := shaft_top + (1.1 if broken else 0.58)
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	_bodies.append([cyl, Transform3D(Basis(), at + Vector3.UP * h * 0.5)])


## Fallen drums lying where a column toppled.
func _fallen(at: Vector3) -> void:
	var yaw := rng.randf() * TAU
	var dir := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	for k in rng.randi_range(2, 3):
		var p := at + dir * (k * 1.05) + dir.cross(Vector3.UP) * rng.randf_range(-0.25, 0.25)
		if not _clear(p, 0.6):
			continue
		# the drum lies along the kit's Y (Godot's -Z): turn it to lie along dir
		_kit("drum_fallen", Transform3D(Basis(Vector3.UP, yaw + PI * 0.5 + rng.randf_range(-0.2, 0.2)), p))


# ---------------- primitives ----------------

## One triangle. Godot's front face is wound clockwise as seen from its normal's side; our
## materials draw both sides and flip the normal on back faces, so normal and winding must
## agree or the face is lit as if it pointed the other way (dark, unlit walls). The normal
## is (b - a) x (c - a), so the vertices go in as a, c, b.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if st.has_meta("smooth"):                     # curved ceilings: normals averaged at commit
		(st.get_meta("smooth") as Array).append([a, c, b, n])
		return
	for v in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(st, a, b, c)
	tri(st, a, c, d)

## A quad facing away from `core` (whatever order its corners come in).
static func quad_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, core: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot((a + b + c + d) * 0.25 - core) < 0.0:
		quad(st, a, d, c, b)
	else:
		quad(st, a, b, c, d)


## A triangle facing toward `toward`.
static func tri_toward(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, toward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot(toward - (a + b + c) / 3.0) < 0.0:
		tri(st, a, c, b)
	else:
		tri(st, a, b, c)


static func prism(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int = 8) -> void:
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
		tri(st, a, ra[j], ra[k])
		tri(st, b, rb[k], rb[j])

## A point on a pointed (gothic) arch of span w: u 0..1 runs left foot -> apex -> right foot.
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

## An arch-shaped band from foot a to foot b (vault ribs across any span).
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
			var core: Vector3 = (prev_i[0] + prev_i[1] + prev_i[2] + prev_i[3] + inner[0] + inner[1] + outer[0] + outer[1]) / 8.0
			quad_out(st, prev_i[0], prev_i[1], inner[1], inner[0], core)
			quad_out(st, prev_i[2], outer[0], outer[1], prev_i[3], core)
			quad_out(st, prev_i[0], inner[0], outer[0], prev_i[2], core)
			quad_out(st, prev_i[1], prev_i[3], outer[1], inner[1], core)
		prev_i = [inner[0], inner[1], outer[0], outer[1]]


# ---------------- shared pieces ----------------

func _floor_poly(poly: PackedVector2Array, y: float) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var a := poly[idx[k]]
		var b := poly[idx[k + 1]]
		var c := poly[idx[k + 2]]
		tri(_s("floor"), Vector3(a.x, y, a.y), Vector3(c.x, y, c.y), Vector3(b.x, y, b.y))


## Walls along an outline in bands: bands = [[height, inset], ...] from the floor up; inset
## leans the wall inward (caverns), jitter roughens it. Doorways leave the lowest band open.
func _walls(s: Dictionary, bands: Array, jitter: float = 0.0, seg: float = 1.0, kind: String = "wall") -> Array:
	var poly: PackedVector2Array = s.poly
	var y0: float = s.center.y
	var c := Vector2(s.center.x, s.center.z)
	var pts := []
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var len := a.distance_to(b)
		var t := (b - a) / maxf(len, 0.001)
		var cuts := []
		var n := maxi(int(ceil(len / seg)), 1)
		for m in n:
			cuts.append(len * m / n)
		var holes := []                            # [centre on the outline, half width]
		for d in s.doors:
			holes.append([Vector2(d.pos.x, d.pos.z), RuinGraph.DOOR_W * 0.5])
		for ins in s.get("insets", []):
			holes.append([ins[0], ins[1]])
		for hl in holes:                           # exact edges: each opening matches what fills it
			var o: Vector2 = hl[0]
			if absf((o - a).dot(Vector2(-t.y, t.x))) < 0.3:
				var al := (o - a).dot(t)
				for e in [al - hl[1], al + hl[1]]:
					if e > 0.05 and e < len - 0.05:
						cuts.append(e)
				for e in [al - hl[1] * 0.5, al, al + hl[1] * 0.5]:     # (so an arch's curve has points)
					if e > 0.05 and e < len - 0.05:
						cuts.append(e)
		cuts.sort()
		var last := -1.0
		for e: float in cuts:
			if e - last > 0.04:
				pts.append(a + t * e)
				last = e
	var cols := []
	for p: Vector2 in pts:
		var inward := (c - p).normalized()
		var col := []
		for bi in bands.size():
			var h: float = bands[bi][0]
			var inset: float = bands[bi][1]
			var q: Vector2 = p + inward * (inset + (rng.randf_range(-jitter, jitter) if jitter > 0.0 else 0.0))
			col.append(Vector3(q.x, y0 + h, q.y))
		cols.append(col)
	var np := pts.size()
	var st := _s(kind)
	for k in np:
		var j := (k + 1) % np
		var mid: Vector2 = (pts[k] + pts[j]) * 0.5
		var hole := _hole_at(s, mid)
		for bi in range(bands.size() - 1):
			if hole.is_empty():
				quad(st, cols[k][bi], cols[j][bi], cols[j][bi + 1], cols[k][bi + 1])
				continue
			# an opening: the wall comes down to what fills it (the door frame's arch, or the
			# top of an alcove panel), so no gap is left round the frame
			var lo_k := maxf(cols[k][bi].y, y0 + _hole_top(hole, pts[k]))
			var lo_j := maxf(cols[j][bi].y, y0 + _hole_top(hole, pts[j]))
			var hi_k: float = cols[k][bi + 1].y
			var hi_j: float = cols[j][bi + 1].y
			if lo_k >= hi_k - 0.001 and lo_j >= hi_j - 0.001:
				continue
			var bk := Vector3(cols[k][bi].x, minf(lo_k, hi_k), cols[k][bi].z)
			var bj := Vector3(cols[j][bi].x, minf(lo_j, hi_j), cols[j][bi].z)
			quad(st, bk, bj, cols[j][bi + 1], cols[k][bi + 1])
	return cols


## The opening (doorway or alcove) a wall point is in: {} if none, else {kind, o, t, top}.
func _hole_at(s: Dictionary, p: Vector2) -> Dictionary:
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		var t := Vector2(-n.y, n.x)
		if absf((p - o).dot(t)) < RuinGraph.DOOR_W * 0.5 and absf((p - o).dot(n)) < 0.5:
			return {"kind": "door", "o": o, "t": t}
	for ins in s.get("insets", []):
		var o: Vector2 = ins[0]
		var t: Vector2 = ins[2]
		if absf((p - o).dot(t)) < ins[1] and absf((p - o).dot(Vector2(-t.y, t.x))) < 0.5:
			return {"kind": "inset", "o": o, "t": t, "top": ins[3]}
	return {}


## How high an opening reaches at wall point p (above the room's floor).
func _hole_top(hole: Dictionary, p: Vector2) -> float:
	var u := absf((p - hole.o).dot(hole.t))
	if hole.kind == "inset":
		return hole.top
	return door_arch_y(u) - 0.06          # just inside the frame's soffit: hidden by the frame


## The kit doorway's opening: height of its pointed arch's underside at distance u from the
## door's centre line (matches kit_build.py's doorway: span 3.3, k 0.62, springing 2.56 m).
static func door_arch_y(u: float) -> float:
	var w := 3.3
	var rr := w * 0.62
	var xc := -w * 0.5 + rr
	var rise := 1.6 / (w * 0.62 * 0.98)
	var x := -minf(absf(u), w * 0.5)
	var z := sqrt(maxf(rr * rr - (x - xc) * (x - xc), 0.0)) * rise
	return 2.56 + z


func _door_dist(s: Dictionary, p: Vector2) -> float:
	var best := INF
	for d in s.doors:
		best = minf(best, Vector2(d.pos.x, d.pos.z).distance_to(p))
	return best


func _near_door(s: Dictionary, p: Vector2, r: float) -> bool:
	for d in s.doors:
		if Vector2(d.pos.x, d.pos.z).distance_to(p) < r:
			return true
	return false


## The kit's moulded pointed doorway in every doorway (jambs half in the room, half in the hall).
func _doorways(s: Dictionary) -> void:
	for d in s.doors:
		var n: Vector3 = d.normal
		var t := n.cross(Vector3.UP).normalized()
		_kit("doorway", Transform3D(Basis(t, Vector3.UP, t.cross(Vector3.UP)), d.pos))


## A torch fixed to a surface: `on` is a point on the surface (at floor level), `out` points
## away from it into the room. Torches are only recorded here; place_torches() puts them in
## once the level's collision exists, by casting a ray at the surface from the room side and
## fixing the torch (and its iron bracket) where the ray actually meets stone, so rough rock,
## pier shafts and alcoves can never swallow a torch or leave one floating.
var torches: Array = []      # [on, out, h]

func _torch(on: Vector3, out: Vector3, h: float = TORCH_H) -> void:
	out.y = 0.0
	torches.append([on, out.normalized(), h])


func place_torches(space: PhysicsDirectSpaceState3D) -> void:
	var placed: Array[Vector3] = []
	for t in torches:
		var on: Vector3 = t[0]
		var out: Vector3 = t[1]
		var h: float = t[2]
		var aim := on + Vector3.UP * h
		var surf := aim
		var q := PhysicsRayQueryParameters3D.create(aim + out * 2.5, aim - out * 1.5, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			surf = hit.position
			var n: Vector3 = hit.normal
			n.y = 0.0
			if n.length() > 0.3:
				out = n.normalized()
		var at := surf + out * 0.3
		var crowded := false
		for p in placed:
			if p.distance_to(at) < 1.6:
				crowded = true
		if crowded:
			continue
		placed.append(at)
		var tch = TORCH_SCENE.instantiate()
		props.add_child(tch)
		tch.global_position = at
		# these rooms are tall: the light carries up the walls and into the vault and fades out
		# gradually (a short range ends in a hard line partway up the wall)
		var lt := tch.get_node("OmniLight3D") as OmniLight3D
		lt.omni_range = 12.0
		lt.omni_attenuation = 1.9
		(tch.get_node("OmniLight3D") as OmniLight3D).light_color = theme.torch
		(tch.get_node("Sprite3D") as Sprite3D).modulate = theme.flame
		var side := out.cross(Vector3.UP)
		var wall := surf - Vector3.UP * 0.25
		_bar(wall, at - Vector3.UP * 0.12, side, 0.035)                          # the arm
		_bar(wall - Vector3.UP * 0.12, wall + Vector3.UP * 0.12 + out * 0.02, side, 0.05)   # the wall plate
	var mesh := _iron.commit()
	if mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = PropMesh.iron
		props.add_child(mi)


func _bar(a: Vector3, b: Vector3, side: Vector3, r: float) -> void:
	var d := (b - a).normalized()
	var u := side.normalized() * r
	var w := d.cross(side).normalized() * r
	var ca := [a - u - w, a + u - w, a + u + w, a - u + w]
	var cb := [b - u - w, b + u - w, b + u + w, b - u + w]
	for k in 4:
		var j := (k + 1) % 4
		quad(_iron, ca[k], ca[j], cb[j], cb[k])


## A vault bay that has partly fallen in: a ragged hole round the crown, the rest of the bay
## still standing, and the broken edge of the stone shell shown with its real thickness
## (so it reads as a collapse, not as a strip of missing ceiling).
func _caved_bay(c: Vector3, ax: Vector3, ac: Vector3, x0: float, x1: float, W: float, spring: float, rise_k: float, n_arc: int) -> void:
	const SUB := 6
	const SHELL := 0.45
	var arc_len := 0.0                             # the vault's length round its curve
	for ai in n_arc:
		arc_len += arch_pt(float(ai) / n_arc, W, rise_k).distance_to(arch_pt(float(ai + 1) / n_arc, W, rise_k))
	var hu := rng.randf_range(0.3, 0.42)           # hole size along the bay (fraction) ...
	var ht := clampf(hu * (x1 - x0) / arc_len * rng.randf_range(1.1, 1.6), 0.08, 0.3)   # ... and round the arch: a ragged, roughly round hole
	var cu := rng.randf_range(-0.1, 0.1)
	var hole := {}
	for si in SUB:
		for ai in n_arc:
			var u := (si + 0.5) / SUB - 0.5 - cu
			var t := (ai + 0.5) / n_arc - 0.5
			if pow(u / hu, 2) + pow(t / ht, 2) < 1.0 + rng.randf_range(-0.35, 0.35):
				hole[Vector2i(si, ai)] = true
	var corner := func(si: int, ai: int) -> Vector3:
		var p := arch_pt(float(ai) / n_arc, W, rise_k)
		return c + ax * lerpf(x0, x1, float(si) / SUB) + ac * p.x + Vector3.UP * (spring + p.y)
	var outward := func(ai: int) -> Vector3:            # away from the room, through the shell
		var p := arch_pt(clampf(float(ai) / n_arc, 0.0, 1.0), W, rise_k)
		var q := arch_pt(clampf(float(ai) / n_arc + 0.001, 0.0, 1.0), W, rise_k)
		var tg := (ac * (q.x - p.x) + Vector3.UP * (q.y - p.y)).normalized()
		var o := tg.cross(ax).normalized()
		return o if o.y > -0.01 else -o
	for si in SUB:
		for ai in n_arc:
			if hole.has(Vector2i(si, ai)):
				continue
			var a: Vector3 = corner.call(si, ai)
			var b2: Vector3 = corner.call(si, ai + 1)
			var c2: Vector3 = corner.call(si + 1, ai + 1)
			var d2: Vector3 = corner.call(si + 1, ai)
			quad(_s("ceil"), a, b2, c2, d2)
			var core := (a + b2 + c2 + d2) * 0.25
			# the broken edge, wherever this cell borders the hole
			for e in [[Vector2i(si - 1, ai), a, b2, ai, ai + 1], [Vector2i(si + 1, ai), d2, c2, ai, ai + 1],
					[Vector2i(si, ai - 1), a, d2, ai, ai], [Vector2i(si, ai + 1), b2, c2, ai + 1, ai + 1]]:
				if hole.has(e[0]):
					var e0: Vector3 = e[1]
					var e1: Vector3 = e[2]
					var o0: Vector3 = outward.call(e[3]) * SHELL
					var o1: Vector3 = outward.call(e[4]) * SHELL
					quad_out(_s("rib"), e0, e1, e1 + o1, e0 + o0, core)


var _sky: Texture2D = null

## A dim, overcast sky in coarse pixels (one texture shared by every opening).
func _sky_tex() -> Texture2D:
	if _sky == null:
		var nt := NoiseTexture2D.new()
		nt.width = 48
		nt.height = 48
		nt.seamless = true
		var fn := FastNoiseLite.new()
		fn.frequency = 0.06
		fn.fractal_octaves = 3
		nt.noise = fn
		var gr := Gradient.new()
		gr.set_color(0, Color(0.17, 0.19, 0.24))
		gr.set_color(1, Color(0.4, 0.43, 0.5))
		nt.color_ramp = gr
		_sky = nt
	return _sky


func _broken_ceiling(top: Vector3, floor_y: float, r: float) -> void:
	shafts.append([top, Vector3(top.x, floor_y, top.z), r])
	# beyond the hole: a pale, cold sky (unlit), so the opening reads as broken roof with dim
	# daylight beyond, not as a dark patch the same tone as the shadowed vault
	var sky := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(r * 7.0, r * 7.0)
	pm.flip_faces = true                         # seen from below
	sky.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = _sky_tex()
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.uv1_scale = Vector3(2, 2, 1)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sky.material_override = sm
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof.add_child(sky)
	sky.global_position = top + Vector3.UP * 4.0
	# what fell: a couple of toppled drums and a capital lying on its side
	var at := Vector3(top.x, floor_y, top.z)
	_fallen(at + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r * 0.5)
	if rng.randf() < 0.6:
		var yaw := rng.randf() * TAU
		var spot := at + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * maxf(r * 0.6, 1.0)
		if _clear(spot, 0.9):
			_kit("pier_capital", Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5), spot + Vector3.UP * 0.7))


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
	# shallow alcoves in the outer walls, in bays without a doorway: set into the wall (the
	# wall is cut away behind each panel, its face flush with the wall)
	var bay0: float = s.bay
	var nb0 := int(floor((L - 2.0) / bay0))
	var alcoves := []
	s.insets = []
	if spring >= 6.0:
		for side: float in [-1.0, 1.0]:
			for k in nb0:
				if rng.randf() > 0.35:
					continue
				var p := c + ax * (-nb0 * bay0 * 0.5 + (k + 0.5) * bay0) + ac * side * (W * 0.5)
				if _near_door(s, Vector2(p.x, p.z), RuinGraph.DOOR_W + 2.2):
					continue
				alcoves.append([p, -ac * side, rng.randf() < 0.6])
				s.insets.append([Vector2(p.x, p.z), 2.1, Vector2(ax.x, ax.z), 6.0])
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [spring, 0.0]])
	for al in alcoves:
		var p: Vector3 = al[0]
		var inward: Vector3 = al[1]
		var b := Basis(inward.cross(Vector3.UP), Vector3.UP, inward)
		_kit("wall_alcove" if al[2] else "wall_alcove_triple", Transform3D(b, p - inward * 0.3))
		if al[2]:
			_torch(p - inward * 0.3, inward, 1.1)          # a light set in the niche, above its sill
	# two arcades of clustered piers carrying the kit's moulded arches (one bay = 4.2 m,
	# the arch's own span, so nothing is stretched)
	var bay: float = s.bay
	var nb := int(floor((L - 2.0) / bay))
	var pier_top := spring - ARCH_H                              # the arch above reaches the springing
	var off: float = W * 0.5 - s.aisle
	var arch_basis := Basis(ax, Vector3.UP, ax.cross(Vector3.UP))
	for side: float in [-1.0, 1.0]:
		var row := []
		for k in nb + 1:
			var p := c + ax * (-nb * bay * 0.5 + k * bay) + ac * side * off
			if not _clear(p, 0.7):
				row.append([p, true])          # no pier here: the arches either side go too
				continue
			var broken := rng.randf() < 0.12
			_pillar("pier", p, pier_top, broken, -float(s.angle))   # square capitals line up with the arches
			if broken:
				_fallen(p + ac * side * -1.6)
			elif k % 2 == 1 and k < nb and pier_top > TORCH_H + 0.6:   # not the end piers: the end wall has its own pair
				_torch(p - ac * side * 0.62, -ac * side)       # matching pairs: the same piers on both arcades
			row.append([p, broken])
		for k in row.size() - 1:
			if not (row[k][1] or row[k + 1][1]):
				var mid: Vector3 = (row[k][0] + row[k + 1][0]) * 0.5
				_kit("arch_arcade", Transform3D(arch_basis, mid + Vector3.UP * pier_top))
	# the vault: a pointed barrel vault, one section per bay, ribs at the bay lines with a
	# carved boss at each rib's crown; a bay or two has caved in
	var n_arc := 18
	var sections := int(ceil(L / bay))
	var broken_bays := {}
	for k in rng.randi_range(1, 2):
		broken_bays[rng.randi_range(1, sections - 2)] = true
	var rise_k := 0.62
	var crown := arch_pt(0.5, W, rise_k).y
	for b in sections:
		var x0 := -L * 0.5 + b * (L / sections)
		var x1 := -L * 0.5 + (b + 1) * (L / sections)
		if broken_bays.has(b):
			var mid := c + ax * (x0 + x1) * 0.5
			_broken_ceiling(mid + Vector3.UP * (spring + crown), y, minf(W * 0.28, 3.2))
			_caved_bay(c, ax, ac, x0, x1, W, spring, rise_k, n_arc)
			continue
		for i in n_arc:
			var p0 := arch_pt(float(i) / n_arc, W, rise_k)
			var p1 := arch_pt(float(i + 1) / n_arc, W, rise_k)
			var a0 := c + ac * p0.x + Vector3.UP * (spring + p0.y)
			var a1 := c + ac * p1.x + Vector3.UP * (spring + p1.y)
			quad(_s("ceil"), a0 + ax * x0, a1 + ax * x0, a1 + ax * x1, a0 + ax * x1)
	for b in sections + 1:
		var x := -L * 0.5 + b * (L / sections)
		var foot_l := c + ax * x - ac * W * 0.5 + Vector3.UP * spring
		var foot_r := c + ax * x + ac * W * 0.5 + Vector3.UP * spring
		arch_band(_s("rib"), foot_l, foot_r, 0.45, -0.32, rise_k, n_arc)
		if b > 0 and b < sections:
			_kit("vault_boss", Transform3D(Basis(), c + ax * x + Vector3.UP * (spring + crown - 0.05)), "none")
	for e: float in [-1.0, 1.0]:                                 # gable ends above the end walls
		var base := c + ax * e * L * 0.5 + Vector3.UP * spring
		for i in n_arc:
			var p0 := arch_pt(float(i) / n_arc, W, rise_k)
			var p1 := arch_pt(float(i + 1) / n_arc, W, rise_k)
			tri_toward(_s("wall"), base, base + ac * p0.x + Vector3.UP * p0.y, base + ac * p1.x + Vector3.UP * p1.y, c + Vector3.UP * spring)
	# the kit's dais at one end (the old altar step): something to mantle and fight round
	for e: float in [1.0, -1.0]:
		var dais_c := c + ax * e * (L * 0.5 - 2.0)
		if not _clear(dais_c, 2.2):
			continue
		var to_mid := -ax * e
		_kit("dais", Transform3D(Basis(to_mid.cross(Vector3.UP), Vector3.UP, to_mid), dais_c))   # front step faces down the nave
		for sd: float in [-1.0, 1.0]:                       # a pair on the end wall, flanking the dais
			_torch(c + ax * e * L * 0.5 + ac * sd * 2.4, to_mid)
		break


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
		if not _near_door(s, poly[k], RuinGraph.DOOR_W * 0.5 + 0.9) and _clear(p + inward * 0.5, 0.5):
			var broken := rng.randf() < 0.15
			_pillar("column", p + inward * 0.5, spring, broken, atan2(-inward.z, inward.x))   # columns ring the walls, squared to the room
			if k % 2 == 0 and not broken:
				_torch(p + inward * 0.92, inward)                                      # every other column, facing the middle
	# a low dome in rings, open at the top (an oculus); sometimes caved in wide
	var caved := rng.randf() < 0.5
	var hole := R * (0.55 if caved else 0.22)
	var rings := 8
	var dome_h := R * 0.55
	var prev := []
	for ri in rings + 1:
		var t := float(ri) / rings
		var rr := lerpf(R, hole, t)
		var hh := spring + dome_h * sin(t * PI * 0.5)
		var ring := []
		for k in poly.size():
			var dir := (poly[k] - Vector2(c.x, c.z)).normalized()
			ring.append(Vector3(c.x + dir.x * rr, y + hh, c.z + dir.y * rr))
		if ri > 0:
			for k in ring.size():
				var j := (k + 1) % ring.size()
				quad(_s("ceil"), prev[k], prev[j], ring[j], ring[k])
		prev = ring
	_broken_ceiling(Vector3(c.x, y + spring + dome_h, c.z), y, hole)
	# the plinth of a lost statue in the middle (hop onto it), its stump still standing
	prism(_s("dark"), c, c + Vector3.UP * 0.9, 2.2, 8)
	_pillar("column", c + Vector3.UP * 0.9, rng.randf_range(2.5, 3.5), true)


func _cavern(s: Dictionary) -> void:
	var y: float = s.center.y
	var c: Vector3 = s.center
	var H: float = s.height
	_straighten(s)
	_floor_poly(s.poly, y)
	var top := _rock_walls(s, H * 0.85)
	var apex := c + Vector3.UP * (H + rng.randf_range(0.5, 2.0))
	var open := rng.randf() < 0.45
	var hole := 2.4
	for k in top.size():
		var j := (k + 1) % top.size()
		if open:
			var ik: Vector3 = apex.lerp(top[k], hole / maxf(Vector2(top[k].x - c.x, top[k].z - c.z).length(), 0.1))
			var ij: Vector3 = apex.lerp(top[j], hole / maxf(Vector2(top[j].x - c.x, top[j].z - c.z).length(), 0.1))
			quad(_s("rock"), top[k], top[j], ij, ik)
		else:
			tri(_s("rock"), top[k], top[j], apex)
	if open:
		_broken_ceiling(apex, y, hole)
	# the ruin the rock swallowed: a colonnade (standing, broken, fallen) and an arch still
	# standing against the wall
	var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	var R: float = s.r
	for k in 4:
		var p := c + dir * (-R * 0.45 + k * R * 0.3) + dir.cross(Vector3.UP) * R * 0.25
		if not _clear(p, 0.6):
			continue
		match rng.randi() % 3:
			0: _pillar("column", p, rng.randf_range(3.5, 5.5))
			1: _pillar("column", p, rng.randf_range(1.8, 3.0), true)
			2: _fallen(p)
	# the standing arch: turn round the room until its spot is clear of every doorway
	var wall_dir := -dir
	for tries in 8:
		var probe := c + wall_dir * (R * 0.5)
		if _clear(probe, 2.6):
			break
		wall_dir = wall_dir.rotated(Vector3.UP, TAU / 8.0)
	var arch_c := c + wall_dir * (R * 0.5)
	if _clear(arch_c, 2.6):
		var t := wall_dir.cross(Vector3.UP)
		for side: float in [-1.0, 1.0]:
			_pillar("column", arch_c + t * side * 2.1, 3.2, false, atan2(-t.z, t.x))
		_kit("arch_arcade", Transform3D(Basis(t, Vector3.UP, t.cross(Vector3.UP)), arch_c + Vector3.UP * 3.2))
		_torch(arch_c + t * 2.1 - wall_dir * 0.42, -wall_dir)          # on the arch's column, facing the room
	for d in s.doors:                                                  # a pair framing every doorway, on the flat rock
		var n: Vector3 = d.normal
		var tt := n.cross(Vector3.UP)
		for sd: float in [-1.0, 1.0]:
			_torch(d.pos + tt * sd * 2.7, -n)


## Caverns: give each doorway a straight stretch of wall (the outline's corners near it are
## pulled onto the door's line), so the flat band round the frame lies on one plane.
func _straighten(s: Dictionary) -> void:
	var poly: PackedVector2Array = s.poly
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		var t := Vector2(-n.y, n.x)
		for k in poly.size():
			var v := poly[k] - o
			var along := v.dot(t)
			if absf(along) < ROCK_STRAIGHT and absf(v.dot(n)) < 3.0:
				poly[k] = o + t * along
	s.poly = poly


## One continuous rock surface round a cavern: a fine grid along the outline and up the wall.
## Each point leans in (more with height) and is pushed about by layered noise, scaled by
## how far it is from the nearest door frame: flat for ROCK_BAND round the frame's outline
## (jambs and arch), easing into full roughness over ROCK_EASE. Doorway openings are cut on
## exact grid lines, so the hole always matches the frame. Returns the top ring.
func _rock_walls(s: Dictionary, top_h: float) -> Array:
	var poly: PackedVector2Array = s.poly
	var y0: float = s.center.y
	var c := Vector2(s.center.x, s.center.z)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.22
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.55
	# columns: points along the outline, ~0.6 m apart, plus exact door edges
	var pts := []            # [Vector2 point, inward Vector2]
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		var cuts := [0.0]
		var len := a.distance_to(b)
		var t := (b - a) / maxf(len, 0.001)
		for d in s.doors:
			var o := Vector2(d.pos.x, d.pos.z)
			var al := (o - a).dot(t)
			if absf((o - a).dot(Vector2(-t.y, t.x))) < 0.3:
				for e in [al - RuinGraph.DOOR_W * 0.5, al + RuinGraph.DOOR_W * 0.5]:
					if e > 0.05 and e < len - 0.05:
						cuts.append(e)
		var n := maxi(int(ceil(len / 0.6)), 1)
		for m in n:
			cuts.append(len * m / n)
		cuts.sort()
		var last := -1.0
		for e: float in cuts:
			if e - last > 0.04:
				pts.append(a + t * e)
				last = e
	# rows: exact door height, then up the wall
	var rows := [0.0, 1.0, 2.0, 3.0, DOOR_H]
	var hh := DOOR_H
	while hh < top_h - 0.5:
		hh += 1.0
		rows.append(minf(hh, top_h))
	if rows[rows.size() - 1] < top_h - 0.01:
		rows.append(top_h)
	var grid := []
	var flat := []           # per column: inside a doorway opening (for cutting)
	for p: Vector2 in pts:
		var inward := (c - p).normalized()
		var col := []
		for v: float in rows:
			var calm := clampf((_frame_dist(s, p, v) - ROCK_BAND) / ROCK_EASE, 0.0, 1.0)
			calm = calm * calm * (3.0 - 2.0 * calm)
			var f := v / top_h
			var lean := 3.6 * pow(f, 1.5)                                       # the walls close in overhead
			var wpos := Vector3(p.x, y0 + v, p.y)
			var rough := noise.get_noise_3dv(wpos) * 1.6 + noise.get_noise_3dv(wpos * 2.7) * 0.5
			if v < 0.6:
				rough = absf(rough) * 0.5                                       # meet the floor: only bulge inward
			var q := p + inward * (lean + rough) * calm
			col.append(Vector3(q.x, y0 + v, q.y))
		grid.append(col)
	var np := pts.size()
	var st := _s("rock")
	for k in np:
		var j := (k + 1) % np
		var mid: Vector2 = (pts[k] + pts[j]) * 0.5
		var in_door := _in_opening(s, mid)
		for r in rows.size() - 1:
			if in_door and rows[r + 1] <= DOOR_H + 0.001:
				continue
			quad(st, grid[k][r], grid[j][r], grid[j][r + 1], grid[k][r + 1])
	var top := []
	for col in grid:
		top.append(col[col.size() - 1])
	return top


## Distance (along the wall and up it) from a wall point to the nearest door frame's outline:
## the frame's jambs and arch, taken as a round-topped shape 4.2 m wide, 4.7 m tall.
func _frame_dist(s: Dictionary, p: Vector2, v: float) -> float:
	var best := INF
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		var u := absf((p - o).dot(Vector2(-n.y, n.x)))
		var off := absf((p - o).dot(n))
		var hw := 2.1
		var spring := 4.7 - hw
		var dd: float
		if v <= spring:
			dd = maxf(u - hw, 0.0)
		else:
			dd = maxf(Vector2(u, v - spring).length() - hw, 0.0)
		best = minf(best, Vector2(dd, off).length())
	return best


func _in_opening(s: Dictionary, p: Vector2) -> bool:
	for d in s.doors:
		var o := Vector2(d.pos.x, d.pos.z)
		var n := Vector2(d.normal.x, d.normal.z)
		if absf((p - o).dot(Vector2(-n.y, n.x))) < RuinGraph.DOOR_W * 0.5 and absf((p - o).dot(n)) < 0.5:
			return true
	return false


func _chamber(s: Dictionary) -> void:
	var y: float = s.center.y
	var H: float = s.height
	_floor_poly(s.poly, y)
	_walls(s, [[0.0, 0.0], [DOOR_H, 0.0], [H, 0.0]])
	var idx := Geometry2D.triangulate_polygon(s.poly)
	for k in range(0, idx.size(), 3):
		var a: Vector2 = s.poly[idx[k]]
		var b: Vector2 = s.poly[idx[k + 1]]
		var cc: Vector2 = s.poly[idx[k + 2]]
		tri(_s("ceil"), Vector3(a.x, y + H, a.y), Vector3(b.x, y + H, b.y), Vector3(cc.x, y + H, cc.y))
	var poly: PackedVector2Array = s.poly
	var far_k := 0
	var far_d := -1.0
	for k in poly.size():
		var m := (poly[k] + poly[(k + 1) % poly.size()]) * 0.5
		var dd := _door_dist(s, m)
		if dd > far_d:
			far_d = dd
			far_k = k
	var wm := (poly[far_k] + poly[(far_k + 1) % poly.size()]) * 0.5
	var wpos := Vector3(wm.x, y, wm.y)
	_torch(wpos, (s.center - wpos))                                       # on the wall furthest from the doorways
	if rng.randf() < 0.5:
		_fallen(s.center + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)))     # (drums skip the clear zones)


# ---------------- hallways ----------------

func _hall(l: Dictionary) -> void:
	var path: PackedVector3Array = l.path
	var hw := RuinGraph.HALL_W * 0.5
	var n_arc := 12
	var prev := {}
	var walked := 0.0
	var next_torch := rng.randf_range(4.0, 7.0)
	var torch_side := 1.0
	# the doorways at either end: the hallway starts and ends square to them, so its floor and
	# walls meet the room's edge exactly (no wedge-shaped gap where the hallway curves away)
	var end_n := [Vector3.ZERO, Vector3.ZERO]
	for e in 2:
		var at: Vector3 = path[0] if e == 0 else path[path.size() - 1]
		for d in g.spaces[l.a if e == 0 else l.b].doors:
			if Vector3(d.pos).distance_to(at) < 0.05:
				end_n[e] = d.normal
	for i in path.size():
		var p := path[i]
		var tng: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)])
		tng.y = 0.0
		tng = tng.normalized()
		if i == 0 and end_n[0] != Vector3.ZERO:
			tng = Vector3(end_n[0].x, 0, end_n[0].z).normalized()
		elif i == path.size() - 1 and end_n[1] != Vector3.ZERO:
			tng = -Vector3(end_n[1].x, 0, end_n[1].z).normalized()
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
			if absf(rise) / maxf(run, 0.01) < 0.05:          # level floor; flights get kit steps (below)
				quad(_s("floor"), prev.fl, prev.fr, cur.fr, cur.fl)
			quad(_s("wall"), prev.fl + Vector3.DOWN * 0.6, cur.fl + Vector3.DOWN * 0.6, cur.wl, prev.wl)
			quad(_s("wall"), prev.fr + Vector3.DOWN * 0.6, prev.wr, cur.wr, cur.fr + Vector3.DOWN * 0.6)
			for k in n_arc:
				quad(_s("ceil"), prev.arc[k], prev.arc[k + 1], cur.arc[k + 1], cur.arc[k])
			walked += Vector3(p - prev.p).length()
			if walked > next_torch and i < path.size() - 2:
				_torch(p + r * torch_side * hw, -r * torch_side, 2.2)            # on the hallway wall
				torch_side = -torch_side
				next_torch = walked + rng.randf_range(8.0, 11.0)
			if i % 5 == 0:
				arch_band(_s("rib"), cur.wl, cur.wr, 0.5, -0.22, 0.6, n_arc)     # transverse ribs
		cur.p = p
		prev = cur
	for f in l.get("flights", []):
		_flight_in_hall(path, f, RuinGraph.HALL_W + 0.3)


## A flight of kit steps up a hallway (the hall's ramp under them is what you walk on).
## Each step is one stair_step block, scaled to the hall's width and down to the flight's
## foot, set along the curve and facing up the climb.
func _flight_in_hall(path: PackedVector3Array, f: Dictionary, width: float) -> void:
	var length: float = f.steps * f.run
	var foot: float = f.y0 if f.dir > 0 else f.y0 - f.steps * RuinGraph.STEP_RISE
	for k in int(f.steps):
		# step k counted from the bottom of the flight
		var s_front: float = f.s0 + k * f.run if f.dir > 0 else f.s0 + length - k * f.run
		var s_mid: float = s_front + f.run * 0.5 * f.dir
		var at := _along(path, s_front)
		var mid := _along(path, s_mid)
		var up_dir: Vector3 = (mid[0] - at[0])
		up_dir.y = 0.0
		up_dir = up_dir.normalized() if up_dir.length() > 0.001 else Vector3(mid[1]) * f.dir
		var right := up_dir.cross(Vector3.UP).normalized()
		var top := foot + (k + 1) * RuinGraph.STEP_RISE
		var base := foot - 0.3                                   # sink a little under the floor
		var tread := top - RuinGraph.STEP_RISE
		# the block under the step (stretched to the flight's foot), then the chamfered tread on top
		_kit("stair_step", Transform3D(Basis(right * width, Vector3.UP * (tread - base), -up_dir * 1.12), Vector3(at[0].x, base, at[0].z)), "none")
		_kit("stair_tread", Transform3D(Basis(right * width, Vector3.UP, -up_dir), Vector3(at[0].x, tread, at[0].z)), "none")


## Position and level tangent at a distance along a path (measured on the ground plan).
static func _along(path: PackedVector3Array, sd: float) -> Array:
	var done := 0.0
	for i in range(1, path.size()):
		var a := Vector2(path[i - 1].x, path[i - 1].z)
		var b := Vector2(path[i].x, path[i].z)
		var d := a.distance_to(b)
		if done + d >= sd or i == path.size() - 1:
			var t := clampf((sd - done) / maxf(d, 0.0001), 0.0, 1.0)
			var tg := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
			return [path[i - 1].lerp(path[i], t), tg]
		done += d
	return [path[0], Vector3.FORWARD]


# ---------------- light ----------------

## Cold daylight through a broken roof: soft, wide light with no edge to it (no beam, no
## cone): a broad glow just under the opening and a fainter one lower down, so the area
## under a hole is gently brighter and cooler rather than spotlit.
func _light_shaft(top: Vector3, bottom: Vector3, r: float) -> void:
	var h := top.y - bottom.y
	for k in 2:
		var ol := OmniLight3D.new()
		ol.light_color = SHAFT_COL
		ol.light_energy = 1.1 if k == 0 else 0.6
		ol.omni_range = maxf(h * 0.9, r * 3.0) + 3.0
		ol.omni_attenuation = 1.6                 # gentle falloff: no visible boundary
		ol.shadow_enabled = false
		ol.light_specular = 0.2
		props.add_child(ol)
		ol.global_position = top.lerp(bottom, 0.25 if k == 0 else 0.65)
