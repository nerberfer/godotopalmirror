extends RefCounted
## The flasks and the healing draught as models (Drayton, Dec 30 2026: the old ones "look kinda bad"; then of the first new ones,
## "they look too cartoonish"). of the next, "a bit too dirty now"). Used but looked after: clear old glass, dark liquid that stays
## level, aged metal with a little rust; muted colours, uneven shapes, soft highlights.
## Built here in code, so there is no .glb: a `Lathe` turns a side view into a smooth body, a `Tube` bends round it.
## Each hangs from its origin like the rest of the wares (WareModel), front +Z, about life size in metres.
## No class_name on purpose: its users preload it.

const GLASS := preload("res://shaders/flask/glass.gdshader")
const LIQUID := preload("res://shaders/flask/liquid.gdshader")
const SOLID := preload("res://shaders/flask/solid.gdshader")
const WALL := 0.0045              # glass between the liquid and the air
const SEGS := 40
## [dark, mid, bright] of each liquid, and how high it stands: [empty, full].
const LIQUIDS := {"potion": ["100102", "4e070a", "a8301c"], "flask_tonic": ["100102", "4a060a", "9c2a1a"],
	"flask_deep": ["0b0414", "331348", "7a4c98"], "flask_quick": ["050c12", "1d3d4e", "6d99a4"]}
const LEVELS := {"potion": [-0.24, -0.135], "flask_tonic": [-0.243, -0.146], "flask_deep": [-0.244, -0.13], "flask_quick": [-0.245, -0.072]}
## Side views, (radius, y) from the bottom up, rounded off between the points.
const SHAPES := {
	"potion": [[0.0, -0.246], [0.044, -0.25], [0.071, -0.241], [0.078, -0.215], [0.076, -0.165], [0.06, -0.13], [0.034, -0.112], [0.025, -0.095], [0.0235, -0.06]],
	"flask_tonic": [[0.0, -0.246], [0.036, -0.25], [0.069, -0.24], [0.083, -0.214], [0.08, -0.176], [0.062, -0.142], [0.037, -0.114], [0.024, -0.092], [0.02, -0.07], [0.021, -0.05]],
	"flask_deep": [[0.0, -0.246], [0.064, -0.25], [0.086, -0.238], [0.096, -0.205], [0.096, -0.165], [0.083, -0.127], [0.05, -0.102], [0.03, -0.09], [0.0265, -0.075], [0.0265, -0.05]],
	"flask_quick": [[0.0, -0.248], [0.02, -0.247], [0.032, -0.236], [0.0345, -0.215], [0.0335, -0.15], [0.0345, -0.085], [0.032, -0.066], [0.023, -0.055], [0.0205, -0.045], [0.0205, -0.034]],
	"flask_draught": [[0.0, -0.246], [0.052, -0.25], [0.076, -0.236], [0.09, -0.2], [0.089, -0.168], [0.074, -0.13], [0.046, -0.104], [0.03, -0.09], [0.026, -0.072], [0.031, -0.052], [0.0325, -0.047], [0.028, -0.044]]}
const CORK := ["3a2617", "7a5636", Vector3(150, 90, 150), 0.95]
const CORD := ["1e160e", "6a5538", Vector3(200, 200, 200), 0.95]
const LEATHER := ["120a06", "38231a", Vector3(80, 110, 80), 0.75]
const BRASS := ["2c1f10", "8a6634", Vector3(90, 90, 90), 0.5, 0.6]
const IRON := ["131214", "3e3b3a", Vector3(90, 70, 90), 0.62, 0.55]
const WAX := ["34080c", "5e1416", Vector3(60, 60, 60), 0.6]
const CLAY := ["42301f", "67503c", Vector3(110, 170, 110), 0.9]
const RUST := {"stain": Color("3a2014"), "stained": 0.22}
const VERDIGRIS := {"stain": Color("2a2a1e"), "stained": 0.12}

static var _made := {}            # name -> its parts: [name, mesh, place] (kept as data, so no node outlives the game)


## `name`: potion, or flask_<type>.
static func build(name: String) -> Node3D:
	if not _made.has(name):
		var made := _make(name)
		_made[name] = made.get_children().map(func(c): return [c.name, c.mesh, c.transform])
		made.free()
	var n := Node3D.new()
	n.name = name
	for part in _made[name]:
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = part[1]
		mi.transform = part[2]
		mi.set_surface_override_material(0, mi.mesh.surface_get_material(0).duplicate())
		if mi.name == "Liquid":
			mi.set_meta("of", name)
		n.add_child(mi)
	return n


## The parts that get the game's black outline. (The glass draws its own.)
const LINED := ["Solid*"]


static func mats(item: Node3D) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		var m := mi.get_surface_override_material(0) as ShaderMaterial if mi.mesh.get_surface_count() > 0 else null
		if m and m.shader in [GLASS, LIQUID, SOLID]:
			out.append(m)
	return out


static func set_all(item: Node3D, what: String, value) -> void:
	for m in mats(item):
		m.set_shader_parameter(what, value)


## How full it stands, 0..1. A clay jug doesn't show it.
static func fill(item: Node3D, k: float) -> void:
	var liquid := item.find_child("Liquid", true, false) as MeshInstance3D
	if liquid:
		var l: Array = LEVELS[liquid.get_meta("of")]
		liquid.visible = k > 0.005
		(liquid.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter("level", lerpf(l[0], l[1], clampf(k, 0.0, 1.0)))


## Nothing left in it: the jug, which can't show that, is dull and stands open.
static func drain(item: Node3D) -> void:
	fill(item, 0.0)
	if item.find_child("Liquid", true, false) == null:
		set_all(item, "tint", Color(0.5, 0.48, 0.5))
		var cork := item.find_child("*Cork", true, false) as Node3D
		if cork:
			cork.visible = false


static func _make(name: String) -> Node3D:
	var root := Node3D.new()
	root.name = name
	var body := _round(SHAPES[name])
	var r_at := func(y: float) -> float:
		for i in body.size() - 1:
			if body[i].y <= y and y <= body[i + 1].y and body[i + 1].y > body[i].y:
				return lerpf(body[i].x, body[i + 1].x, (y - body[i].y) / (body[i + 1].y - body[i].y))
		return body[-1].x
	var top := body[-1].y
	var neck := body[-1].x
	if LIQUIDS.has(name):
		var inside := PackedVector2Array()
		for p in body:
			inside.append(Vector2(maxf(p.x - WALL, 0.0), maxf(p.y, body[0].y + WALL)))
		inside.append(Vector2(0, top))
		var c: Array = LIQUIDS[name]
		_part(root, "Liquid", [_lathe(inside)], _shader(LIQUID, {"dark": Color(c[0]), "mid": Color(c[1]), "bright": Color(c[2]), "level": LEVELS[name][1]}))
		var lip := _round([[neck, top - 0.004], [neck + 0.008, top], [neck + 0.0085, top + 0.006], [neck + 0.002, top + 0.009], [neck - 0.003, top + 0.008]])
		_part(root, "Glass", [_lathe(body), _lathe(lip)], _shader(GLASS, {"ends": Vector2(body[0].y, top)}))
		_cork(root, neck - 0.002, top - 0.012, top + 0.03)
	match name:
		"potion":                                    # sealed: wax over the cork and down the neck
			var wax := [_lathe(_round([[neck + 0.0095, top - 0.004], [neck + 0.0115, top + 0.004], [neck + 0.008, top + 0.012], [neck + 0.003, top + 0.028], [neck - 0.004, top + 0.036], [0.0, top + 0.037]]))]
			for d in [[0.5, 0.02], [2.9, 0.013], [4.4, 0.026]]:
				var u := Vector3(sin(d[0]), 0, cos(d[0]))
				wax.append(_tube([u * (neck + 0.007) + Vector3.UP * (top + 0.004), u * (neck + 0.006) + Vector3.UP * (top - d[1] * 0.5),
						u * (r_at.call(top - d[1]) + 0.002) + Vector3.UP * (top - d[1])], [0.005, 0.0042, 0.0052], 8))
			_part(root, "SolidWax", wax, _solid(WAX))
			root.find_child("*Cork", true, false).free()
		"flask_tonic":                               # cord round the neck, a worn brass token on it
			_cord(root, r_at, -0.104, 4)
			var hang: float = r_at.call(-0.15) + 0.004
			_part(root, "SolidToken", [_disc(0.0135, 0.0035)], _solid(BRASS, VERDIGRIS), Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, -0.146, hang + 0.002)))
			_part(root, "SolidString", [_tube([Vector3(0.006, -0.108, 0.026), Vector3(0.004, -0.12, r_at.call(-0.12) + 0.004), Vector3(0, -0.132, r_at.call(-0.132) + 0.004)], [0.0018, 0.0018, 0.0018], 6)], _solid(CORD))
		"flask_deep":                                # caged in iron straps, leather round the neck
			var iron := []
			for y in [-0.222, -0.142]:
				iron.append(_lathe(_band(r_at, y - 0.007, y + 0.007, 0.0045)))
			for i in 6:
				var a := TAU * (i + 0.5) / 6.0
				iron.append(_strap(r_at, a, -0.246, -0.094, 0.0075, 0.0035))
				for y in [-0.222, -0.142]:
					iron.append(_ball(Vector3(sin(a), 0, cos(a)) * (r_at.call(y) + 0.0045) + Vector3.UP * y, 0.0048))
			_part(root, "SolidIron", iron, _solid(IRON, RUST))
			_part(root, "SolidLeather", [_lathe(_band(r_at, -0.097, -0.062, 0.0045))], _solid(LEATHER))
			_part(root, "SolidCord", [_ring(neck + 0.006, -0.067, 0.0026), _ring(neck + 0.0075, -0.09, 0.0026)], _solid(CORD, {"twist": 60.0 * TAU}))
		"flask_quick":                               # a vial in a brass foot and collar, a wire wound round it
			var brass := [_lathe(_round([[0.0, -0.262], [0.012, -0.262], [0.03, -0.258], [0.034, -0.25], [0.029, -0.243], [0.037, -0.236], [0.0385, -0.226], [0.0355, -0.223]])),
				_lathe(_band(r_at, -0.078, -0.052, 0.003)), _ring(0.036, -0.08, 0.003)]
			var wire := []
			var wide := []
			for i in 73:
				var t := i / 72.0
				var y := lerpf(-0.224, -0.082, t)
				var a := t * TAU * 2.5 + 0.6
				wire.append(Vector3(sin(a), 0, cos(a)) * (r_at.call(y) + 0.0015) + Vector3.UP * y)
				wide.append(0.0024)
			brass.append(_tube(wire, wide, 6))
			_part(root, "SolidBrass", brass, _solid(BRASS, VERDIGRIS))
		"flask_draught":                             # stoneware, dipped in a dark ash glaze
			var clay := _solid(CLAY, {"dent": 0.2, "stained": 0.1, "glaze_y": -0.15, "glaze": Color("1c2418")})
			var loop := []
			for p in _smooth([Vector3(0.03, -0.068, 0), Vector3(0.062, -0.058, 0), Vector3(0.099, -0.078, 0), Vector3(0.115, -0.12, 0), Vector3(0.106, -0.158, 0), Vector3(0.082, -0.176, 0)], 5):
				loop.append(p)
			var thick := []
			for i in loop.size():
				thick.append(lerpf(0.0105, 0.0085, i / float(loop.size() - 1)))
			_part(root, "SolidJug", [_lathe(body), _tube(loop, thick, 12)], clay)
			_cork(root, 0.0265, -0.056, -0.018)
			_cord(root, r_at, -0.084, 3)
	return root


# ---------------------------------------------------------------- parts

static func _cork(root: Node3D, r: float, from: float, to: float) -> void:
	_part(root, "SolidCork", [_lathe(PackedVector2Array([Vector2(r * 0.88, from), Vector2(r * 1.04, to - 0.003), Vector2(r * 0.96, to), Vector2(0, to)]))], _solid(CORK))


## Cord wound `n` times round the neck, up from y, knotted at the front with its ends hanging.
static func _cord(root: Node3D, r_at: Callable, y: float, n: int) -> void:
	var parts := []
	for i in n:
		var h := y + i * 0.0052
		parts.append(_ring(r_at.call(h) + 0.002, h, 0.0031))
	_part(root, "SolidCord", parts, _solid(CORD, {"twist": 40.0 * TAU}))
	var z: float = r_at.call(y) + 0.006
	_part(root, "SolidKnot", [_ball(Vector3(0.006, y + 0.006, z), 0.0062),
		_tube([Vector3(0.006, y + 0.005, z), Vector3(0.017, y - 0.006, z + 0.006), Vector3(0.022, y - 0.022, r_at.call(y - 0.022) + 0.002)], [0.0026, 0.0026, 0.0032], 6)], _solid(CORD))


static func _solid(m: Array, more := {}) -> ShaderMaterial:
	var p := {"low": Color(m[0]), "high": Color(m[1]), "grain": m[2], "rough": m[3], "metal": m[4] if m.size() > 4 else 0.0}
	p.merge(more, true)
	return _shader(SOLID, p)


static func _shader(s: Shader, p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = s
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m


static func _part(root: Node3D, name: String, shapes: Array, mat: ShaderMaterial, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for s in shapes:
		var base := v.size()
		for q: Vector3 in s[0]:                       # nothing was made true: bulged, and leaning a little
			var a := atan2(q.x, q.z)
			var k := 1.0 + 0.02 * sin(a * 2.0 + 0.7 + q.y * 14.0) + 0.013 * sin(a * 3.0 + 2.0 - q.y * 31.0)
			v.append(Vector3(q.x * k + (q.y + 0.25) * 0.045, q.y, q.z * k) if at == Transform3D.IDENTITY else q)
		n.append_array(s[1])
		uv.append_array(s[2])
		for i in s[3]:
			idx.append(base + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.transform = at
	root.add_child(mi)
	return mi


# ---------------------------------------------------------------- shapes: [vertices, normals, uvs, indices]

## A smooth curve through the points.
static func _smooth(p: Array, steps: int) -> Array:
	var out := []
	for i in p.size() - 1:
		for s in steps:
			out.append(p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], s / float(steps)))
	out.append(p[-1])
	return out


static func _round(p: Array) -> PackedVector2Array:
	return PackedVector2Array(_smooth(p.map(func(q): return Vector2(q[0], q[1])), 5))


## A band hugging the body from y0 to y1, `out` proud of it.
static func _band(r_at: Callable, y0: float, y1: float, out: float) -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(r_at.call(y0) - 0.001, y0)])
	for i in 7:
		var y := lerpf(y0, y1, i / 6.0)
		p.append(Vector2(r_at.call(y) + out * (0.75 if i in [0, 6] else 1.0), y))
	p.append(Vector2(r_at.call(y1) - 0.001, y1))
	return p


## A grid of points as a surface; a corner sharper than about 50 degrees along the rows stays sharp.
static func _grid(rows: Array, normals: Array, uvs: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var w: int = rows[0].size()
	for j in rows.size():
		v.append_array(rows[j])
		n.append_array(normals[j])
		uv.append_array(uvs[j])
	for j in range(0, rows.size(), 2):
		for i in w - 1:
			var a := j * w + i
			for t: Array in [[a, a + 1, a + w], [a + 1, a + w + 1, a + w]]:
				# (wound to face the way the normals do; Godot's front is clockwise)
				var f := (v[t[1]] - v[t[0]]).cross(v[t[2]] - v[t[0]])
				if f.dot(n[t[0]] + n[t[1]] + n[t[2]]) > 0.0:
					t.reverse()
				if f.length_squared() > 1e-18:
					idx.append_array(PackedInt32Array(t))
	return [v, n, uv, idx]


static func _lathe(p: PackedVector2Array) -> Array:
	var seg: Array[Vector2] = []                      # each piece's own outward normal
	for i in p.size() - 1:
		var d := p[i + 1] - p[i]
		seg.append(Vector2(d.y, -d.x).normalized() if d.length() > 1e-7 else (seg[-1] if not seg.is_empty() else Vector2.DOWN))
	var rows := []
	var nrm := []
	var uvs := []
	for i in seg.size():
		for e in 2:                                   # (a row at each end of every piece, so corners can stay sharp)
			var q := p[i + e]
			var o: Vector2 = seg[clampi(i + (1 if e else -1), 0, seg.size() - 1)]
			var m := (seg[i] + o).normalized() if seg[i].dot(o) > 0.64 else seg[i]
			var row := PackedVector3Array()
			var rn := PackedVector3Array()
			var ru := PackedVector2Array()
			for s in SEGS + 1:
				var a := TAU * (s % SEGS) / SEGS
				row.append(Vector3(sin(a) * q.x, q.y, cos(a) * q.x))
				rn.append(Vector3(sin(a) * m.x, m.y, cos(a) * m.x))
				ru.append(Vector2(s / float(SEGS), q.y))
			rows.append(row)
			nrm.append(rn)
			uvs.append(ru)
	return _grid(rows, nrm, uvs)


static func _tube(path: Array, radii: Array, sides: int, closed := false) -> Array:
	var rings := []
	var rn := []
	var ru := []
	var side := Vector3.ZERO
	var n := path.size()
	for i in n:
		var d: Vector3 = (path[(i + 1) % n if closed else mini(i + 1, n - 1)] - path[(i - 1 + n) % n if closed else maxi(i - 1, 0)]).normalized()
		side = side - d * side.dot(d)
		if side.length() < 0.01:
			side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(d)
		var row := PackedVector3Array()
		var nn := PackedVector3Array()
		var uu := PackedVector2Array()
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var o := side * cos(a) + up * sin(a)
			row.append(path[i] + o * radii[i])
			nn.append(o)
			uu.append(Vector2(i / float(n), s / float(sides)))
		rings.append(row)
		rn.append(nn)
		ru.append(uu)
	if closed:
		rings.append(rings[0])
		rn.append(rn[0])
		var last: PackedVector2Array = ru[0].duplicate()
		for s in last.size():
			last[s].x = 1.0
		ru.append(last)
	else:                                             # rounded ends
		for e in 2:
			var i := 0 if e == 0 else rings.size() - 1
			var d: Vector3 = (path[0] - path[1] if e == 0 else path[-1] - path[-2]).normalized()
			var c: Vector3 = path[0] if e == 0 else path[-1]
			var r: float = radii[0] if e == 0 else radii[-1]
			for cap: Array in [[0.7, 0.7], [0.0, 1.0]]:
				var row := PackedVector3Array()
				var nn := PackedVector3Array()
				for s in sides + 1:
					var o: Vector3 = rn[i][s] if cap[0] == 0.7 else (rn[0][s] if e == 0 else rn[-1][s])
					row.append(c + (o * cap[0] + d * cap[1]) * r)
					nn.append((o * cap[0] + d * cap[1]).normalized())
				if e == 0:
					rings.push_front(row); rn.push_front(nn); ru.push_front(ru[0])
				else:
					rings.append(row); rn.append(nn); ru.append(ru[-1])
	var rows := []
	var nrm := []
	var uvs := []
	for i in rings.size() - 1:
		for e in 2:
			rows.append(rings[i + e]); nrm.append(rn[i + e]); uvs.append(ru[i + e])
	return _grid(rows, nrm, uvs)


static func _ring(r: float, y: float, thick: float) -> Array:
	var path := []
	var w := []
	for i in 32:
		var a := TAU * i / 32.0
		path.append(Vector3(sin(a) * r, y, cos(a) * r))
		w.append(thick)
	return _tube(path, w, 8, true)


static func _ball(at: Vector3, r: float) -> Array:
	var p := PackedVector2Array()
	for i in 9:
		var a := PI * i / 8.0
		p.append(Vector2(sin(a) * r, -cos(a) * r))
	var s := _lathe(p)
	for i in s[0].size():
		s[0][i] += at
	return s


## A coin facing +Z.
static func _disc(r: float, thick: float) -> Array:
	var h := thick * 0.5
	var s := _lathe(PackedVector2Array([Vector2(0, -h), Vector2(r * 0.9, -h), Vector2(r, -h * 0.5), Vector2(r, h * 0.5), Vector2(r * 0.94, h), Vector2(r * 0.8, h), Vector2(r * 0.74, h * 0.55), Vector2(0, h * 0.55)]))
	var turn := Basis(Vector3.RIGHT, PI / 2)
	for i in s[0].size():
		s[0][i] = turn * s[0][i]
		s[1][i] = turn * s[1][i]
	return s


## A strap down the side at angle a.
static func _strap(r_at: Callable, a: float, y0: float, y1: float, half: float, out: float) -> Array:
	var rows := []
	var nrm := []
	var uvs := []
	var u := Vector3(sin(a), 0, cos(a))
	var t := Vector3(cos(a), 0, -sin(a))
	var n := 24
	var line := []
	for i in n + 1:
		var y := lerpf(y0, y1, i / float(n))
		line.append(u * r_at.call(y) + Vector3.UP * y)
	for i in n:
		for e in 2:
			var k := i + e
			var d: Vector3 = (line[mini(k + 1, n)] - line[maxi(k - 1, 0)]).normalized()
			var face := t.cross(d)
			if face.dot(u) < 0.0:
				face = -face
			var c: Vector3 = line[k]
			var o := face * out
			rows.append(PackedVector3Array([c - t * half - o * 0.5, c - t * half + o * 0.7, c - t * half + o * 0.7, c - t * half * 0.7 + o, c + t * half * 0.7 + o, c + t * half + o * 0.7, c + t * half + o * 0.7, c + t * half - o * 0.5]))
			nrm.append(PackedVector3Array([-t, -t, (face - t).normalized(), face, face, (face + t).normalized(), t, t]))
			uvs.append(PackedVector2Array([Vector2(), Vector2(), Vector2(), Vector2(), Vector2(), Vector2(), Vector2(), Vector2()]))
	return _grid(rows, nrm, uvs)
