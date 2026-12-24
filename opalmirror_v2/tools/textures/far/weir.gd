extends "res://mock/kit.gd"
# floors 3/4, "the waterworks", drawn after Noah's grotto picture: a great round conduit broken through a wall of rough blocks, roots and ivy round its mouth, a broken stair of mossy slabs up into it, wet cobbles, reeds, black water in the channel
var rough_mat := {}; var made := {}; var batch := {}
func wild(key: String, tex: String, p := {}):
	var m := ShaderMaterial.new(); m.shader = load("res://mock/wild.gdshader")
	m.set_shader_parameter("stone", load(T + tex + ".png")); m.set_shader_parameter("stone_n", load(T + tex + "_n.png"))
	m.set_shader_parameter("noise", load(T + "geode/split.png")); m.set_shader_parameter("moss_t", load(T + "growth/moss.png"))
	for q in p: m.set_shader_parameter(q, p[q])
	rough_mat[key] = m; add(key, m)
# a rough stone of about `size`: a box worn round, chipped and lumpy. Four of each shape are made and turned about
func rough(m: String, at: Vector3, size: Vector3, b := Basis.IDENTITY, round_ := 0.35, amp := 0.1):
	var shape := Vector3i((size * 2.0).round()).max(Vector3i.ONE); var key := "%s|%s|%d|%d|%d" % [m, shape, int(round_ * 10), int(amp * 100), rng.randi() % 4]
	if not made.has(key): made[key] = lump(Vector3(shape) * 0.5, round_, amp, rng.randi() % 999)
	var fit := size / (Vector3(shape) * 0.5)
	batch.get_or_add(key, []).append(Transform3D(b.scaled_local(fit), at))
func lump(size: Vector3, round_: float, amp: float, sd: int) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var h := size * 0.5; var off := Vector3(sd * 3.7, sd * 1.3, sd * 7.1)
	var at := func(p: Vector3) -> Vector3:
		var x := p * p; var ball := Vector3(p.x * sqrt(1.0 - x.y * 0.5 - x.z * 0.5 + x.y * x.z / 3.0), p.y * sqrt(1.0 - x.z * 0.5 - x.x * 0.5 + x.z * x.x / 3.0), p.z * sqrt(1.0 - x.x * 0.5 - x.y * 0.5 + x.x * x.y / 3.0))
		var q := p.lerp(ball * 1.12, round_) * h; var out_ := (ball * Vector3.ONE.lerp(Vector3.ONE / h * minf(h.x, minf(h.y, h.z)), 0.5)).normalized()
		var s := (q + off) * 9.0
		return q + out_ * (ns.get_noise_3dv(s) * 2.2 + absf(ns.get_noise_3dv(s * 2.7)) * -1.3) * amp
	for a in 3:
		var u := (a + 1) % 3; var v := (a + 2) % 3; var nu := clampi(int(size[u] / 0.2), 4, 14); var nv := clampi(int(size[v] / 0.2), 4, 14)
		for s: float in [-1.0, 1.0]:
			for i in nu:
				for j in nv:
					var c := []
					for e in [[0, 0], [1, 0], [1, 1], [0, 1]]:
						var p := Vector3.ZERO; p[a] = s; p[u] = (float(i + e[0]) / nu) * 2.0 - 1.0; p[v] = (float(j + e[1]) / nv) * 2.0 - 1.0; c.append(at.call(p))
					for t in ([[0, 2, 1], [0, 3, 2]] if s > 0 else [[0, 1, 2], [0, 2, 3]]):
						for k in t: st.set_smooth_group(0); st.set_color(Color.WHITE); st.add_vertex(c[k])
	st.generate_normals(); return st.commit()
func flush():
	for key in batch:
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = made[key]; mm.instance_count = batch[key].size()
		for i in batch[key].size(): mm.set_instance_transform(i, batch[key][i])
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; var mt: String = String(key).get_slice("|", 0)
		mi.material_override = rough_mat[mt]; w.add_child(mi)
		if mt == "leaf" and String(key).contains("small"): mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
# --- plants
func plant(kind: String, at: Vector3, size: float, b := Basis.IDENTITY):
	var key := "leaf|%s|%d" % [kind, rng.randi() % 5]
	if not made.has(key): made[key] = call("_" + kind)
	batch.get_or_add(key, []).append(Transform3D((b * Basis(Vector3.UP, rng.randf() * TAU)).scaled_local(Vector3.ONE * size), at))
func blade(st: SurfaceTool, foot: Vector3, out_: Vector3, tall: float, wide: float, bend: float, c0: Color, c1: Color, n := 6):
	var side := out_.cross(Vector3.UP).normalized(); var last := []
	for i in n + 1:
		var t := float(i) / n; var p := foot + Vector3.UP * tall * (t - bend * 0.35 * t * t * t) + out_ * tall * bend * t * t
		var hw := wide * (0.35 + 1.5 * t) * (1.0 - pow(t, 3.0)) * 0.7; var row := [p - side * hw, p + side * hw, c0.lerp(c1, t)]
		if i > 0:
			var nr := (Vector3.UP * 0.6 + out_ * -0.8).normalized()
			for q in [[last[0], last[2]], [last[1], last[2]], [row[1], row[2]], [last[0], last[2]], [row[1], row[2]], [row[0], row[2]]]: st.set_normal(nr); st.set_color(q[1]); st.add_vertex(q[0])
		last = row
func _reed() -> ArrayMesh:      # 1 m: a tuft of broad blades
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in rng.randi_range(9, 14):
		var a := rng.randf() * TAU; var o := Vector3(cos(a), 0, sin(a)); var tip := Color(0.14, 0.19, 0.075) if rng.randf() < 0.8 else Color(0.26, 0.15, 0.06)
		blade(st, o * rng.randf_range(0.02, 0.16), o, rng.randf_range(0.45, 1.0), rng.randf_range(0.018, 0.034), rng.randf_range(0.1, 0.75), Color(0.022, 0.034, 0.018), tip)
	return st.commit()
func _grass() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 26:
		var a := rng.randf() * TAU; var o := Vector3(cos(a), 0, sin(a))
		blade(st, o * rng.randf_range(0.02, 0.4), o, rng.randf_range(0.3, 1.0), 0.016, rng.randf_range(0.1, 0.6), Color(0.022, 0.034, 0.016), Color(0.13, 0.18, 0.06) * rng.randf_range(0.7, 1.4), 3)
	return st.commit()
func leaf(st: SurfaceTool, at: Vector3, out_: Vector3, up: Vector3, size: float, c: Color):      # an ivy leaf: two halves folded on the rib
	var side := out_.cross(up).normalized(); var tip := at + up * size; var fold := out_ * size * 0.16
	for s: float in [-1.0, 1.0]:
		var e := at + side * s * size * 0.46 + up * size * 0.32 + fold; var e2 := at + side * s * size * 0.26 + up * size * 0.7 + fold * 0.7; var n := (out_ + side * s * -0.35).normalized()
		for v in [at, e, e2, at, e2, tip]: st.set_normal(n); st.set_color(c * (1.0 if v != at else 0.6)); st.add_vertex(v)
func _small_clump() -> ArrayMesh:      # leaves on a mound 1 m wide
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 70:
		var a := rng.randf() * TAU; var r := sqrt(rng.randf()) * 0.55; var p := Vector3(cos(a) * r, rng.randf_range(0.03, 0.34) * (1.0 - r * 1.3), sin(a) * r)
		var o := (Vector3(cos(a), 0, sin(a)) * r * 1.6 + Vector3.UP).normalized(); leaf(st, p, o, o.cross(Vector3(sin(k * 2.1), 0.2, cos(k * 2.1))).normalized(), rng.randf_range(0.07, 0.15), Color(0.10, 0.19, 0.05).lerp(Color(0.2, 0.3, 0.07), rng.randf()))
	return st.commit()
func _small_strand() -> ArrayMesh:     # a hanging stem 1 m long with leaves down it
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var ph := rng.randf() * TAU
	for i in 14:
		var t := i / 13.0; var p := Vector3(sin(t * 5.0 + ph) * 0.05, -t, cos(t * 4.0 + ph) * 0.05); var q := Vector3(sin((t + 0.077) * 5.0 + ph) * 0.05, -t - 0.077, cos((t + 0.077) * 4.0 + ph) * 0.05)
		for v in [p, p + Vector3(0.007, 0, 0), q, q, p + Vector3(0.007, 0, 0), q + Vector3(0.007, 0, 0)]: st.set_normal(Vector3.BACK); st.set_color(Color(0.05, 0.05, 0.025)); st.add_vertex(v)
		for s in [-1, 1]:
			if rng.randf() < 0.8:
				var a := rng.randf() * TAU; leaf(st, p, Vector3(cos(a), 0.4, sin(a)).normalized(), Vector3(cos(a + 1.6 * s) * 0.6, -0.8, sin(a + 1.6 * s) * 0.6).normalized(), rng.randf_range(0.05, 0.1), Color(0.09, 0.17, 0.045).lerp(Color(0.18, 0.27, 0.06), rng.randf()))
	return st.commit()
func strand(at: Vector3, length: float): 
	var key := "leaf|small_strand|%d" % (rng.randi() % 6)
	if not made.has(key): made[key] = _small_strand()
	batch.get_or_add(key, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(1.0 + length * 0.2, length, 1.0 + length * 0.2)), at))
func root(m: String, a: Vector3, way: Callable, steps: int, r: float, wander: float, col: Color, forks := 1):      # a root creeping: way(p) gives [direction, out of the surface]
	var pts := [a]; var rad := [r]; var turn := rng.randf_range(-0.6, 0.6); var p := a
	if steps < 3: return
	for i in steps:
		var q: Array = way.call(p); turn = clampf(turn + rng.randf_range(-0.55, 0.55), -1.1, 1.1); var side: Vector3 = (q[0] as Vector3).cross(q[1]).normalized()
		p += ((q[0] as Vector3) + side * turn * wander).normalized() * 0.26 + (q[1] as Vector3) * (sin(i * 1.3 + a.x * 9.0) * 0.02); pts.append(p); rad.append(r * (1.0 - 0.75 * i / steps))
		if forks > 0 and i > 2 and rng.randf() < 0.16: root(m, p, way, int((steps - i) * 0.8), r * 0.6, wander * 1.4, col, forks - 1)
	tube(m, pts, rad, 5, col)
func loop(a: Vector3, b: Vector3, sag: float, r: float):
	var pts := []; var rad := []
	for i in 13: var t := i / 12.0; pts.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t) + Vector3(0, sin(i * 2.3 + a.x * 5.0) * 0.03, sin(i * 1.7) * 0.05)); rad.append(r)
	tube("root", pts, rad, 4, Color(0.5, 0.45, 0.35))

const O := Vector3(0.0, 3.5, -12.0)      # the conduit's mouth
const R := 4.1
func path_y(z: float) -> float: return clampf((-5.2 - z) / 0.95, 0.0, 12.0) * 0.15 + clampf((-16.5 - z) / 1.0, 0.0, 30.0) * 0.12
func path_x(z: float) -> float: return 0.7 * sin((z + 3.0) * 0.16) + 0.35
func build():
	name_ = "weir"; rng.seed = 21
	air(Color(0.3, 0.46, 0.41), 0.2, 0.017, Color(0.74, 0.9, 0.82), Color(0.14, 0.3, 0.24), 0.02, Vector3(0.008, 0.021, 0.018))
	far_fog(Color(0.05, 0.125, 0.095), 0.016)
	env.ssr_enabled = true; env.ssr_max_steps = 96; env.ssr_fade_in = 0.05; env.ssr_fade_out = 2.0; env.ssr_depth_tolerance = 0.6
	wild("block", "ruin/wall_Slab", {"tint": Vector3(0.55, 0.64, 0.56), "moss": 0.42, "moss_wall": 0.1, "wet": 0.9})
	wild("rock", "ruin/rock_Rock030", {"tint": Vector3(1.15, 1.4, 1.25), "moss": 0.62, "moss_wall": 0.2, "wet": 0.9})
	wild("step", "ruin/rock_Rock030", {"tint": Vector3(1.0, 1.2, 1.1), "moss": 0.36, "moss_wall": 0.05, "wet": 1.0})
	wild("bank", "ruin/floor_Ground102", {"tint": Vector3(0.45, 0.42, 0.32), "moss": 0.62, "moss_wall": 0.4, "wet": 0.5})
	wild("far", "ruin/wall_Slab", {"tint": Vector3(0.7, 0.85, 0.75), "moss": 0.5, "moss_wall": 0.25, "rep": 6.0})
	stone("root", "ruin/rock_Rock030", Color(0.8, 0.52, 0.34), {"rep": 0.8, "rough": 0.6}); stone("iron", "ruin/wall_Slab", Color(0.24, 0.17, 0.11), {"rough": 0.5})
	var lm := ShaderMaterial.new(); lm.shader = load("res://mock/leaf.gdshader"); rough_mat["leaf"] = lm
	glow_mat("lamp", Color(1.0, 0.52, 0.2), 7.0); shade("fall", "fall", {}, false); shade("water", "water", {"wave": 0.045, "body": Vector3(0.004, 0.012, 0.009)})
	# --- the floor you fight on: level cobbles; the channel beside it
	var g = load("res://scripts/World/Ruin/ruin_look.gd").ground("cobble")
	plane(g, Vector3(-4.6, 0, -2), Vector2(17.2, 21)); plane(g, Vector3(12, 0, -2), Vector2(9, 21))
	plane(ms["water"].mat, Vector3(5.7, -0.34, -2), Vector2(4.2, 22))
	for i in 17:
		var z := 8.0 - i * 1.25
		for s in [-1, 1]: rough("step", Vector3(5.7 + s * 1.95 + rng.randf_range(-0.08, 0.08), -0.26 + rng.randf_range(-0.07, 0.05), z), Vector3(0.85, 0.75, 1.3), Basis(Vector3.UP, rng.randf_range(-0.07, 0.07)), 0.3, 0.07)
	# --- the great wall, laid in rough blocks round the mouth
	for row in 13:
		var y := -0.3 + row * 1.12; var x := -15.0 + (row % 2) * 0.9
		while x < 15.0:
			var l := rng.randf_range(1.5, 2.6); var c := Vector2(x + l * 0.5, y + 0.55); var d := (c - Vector2(O.x, O.y)).length()
			if d > R + 0.95 and not (Vector2(c.x - 5.9, c.y - 2.0).length() < 1.7): rough("block", Vector3(c.x, c.y, O.z - 0.4 + rng.randf_range(-0.16, 0.16) - (0.35 if rng.randf() < 0.08 else 0.0)), Vector3(l - 0.05, 1.08, 1.9), Basis(Vector3.BACK, rng.randf_range(-0.012, 0.012)), 0.16, 0.07)
			x += l
	for ring_ in 3:                                   # its throat: three rings going back, each a little broken
		var n := 17
		for i in n:
			var a := TAU * (i + 0.5 * (ring_ % 2)) / n
			if ring_ == 0 and i in [3, 4] : continue
			rough("block", O + Vector3(cos(a) * (R + 0.45), sin(a) * (R + 0.45), 0.35 - ring_ * 1.25 + rng.randf_range(-0.1, 0.1)), Vector3(1.1 + rng.randf_range(0.0, 0.25), 1.6, 1.3), Basis(Vector3.BACK, a), 0.22, 0.1)
	# a smaller conduit pouring into the channel, barred
	for i in 11:
		var a := TAU * i / 11.0; rough("block", Vector3(5.9 + cos(a) * 1.35, 2.0 + sin(a) * 1.35, O.z + 0.75), Vector3(0.62, 0.78, 1.0), Basis(Vector3.BACK, a), 0.25, 0.07)
	for i in 5: beam("iron", Vector3(5.1 + i * 0.4, 0.95 + absf(i - 2) * 0.12, O.z + 1.0), Vector3(5.1 + i * 0.4, 3.05 - absf(i - 2) * 0.12, O.z + 1.0), 0.07)
	for q in [[5.45, 0.5, 0.95], [5.9, 0.75, 1.0], [6.35, 0.4, 0.9]]: pour(Vector3(q[0], 1.2, O.z + 1.1), q[1], 1.55, Color(0.085, 0.15, 0.12) * float(q[2]))
	halo(Vector3(5.9, -0.1, O.z + 2.2), 1.5, Color(0.035, 0.07, 0.055))
	for i in 9: rough("rock", Vector3(5.9 + rng.randf_range(-1.6, 1.6), -0.35, O.z + 2.0 + rng.randf_range(-0.6, 0.8)), Vector3(0.7, 0.5, 0.6) * rng.randf_range(0.6, 1.3), Basis(Vector3.UP, rng.randf() * TAU), 0.6, 0.1)
	# a trickle runs down the stair, over the low side of each slab
	for i in 11:
		var z := -4.9 - i * 0.95
		for k in 3: pour(Vector3(path_x(z) + 0.5 + 0.3 * k + 0.2 * sin(i * 1.7 + k), path_y(z - 0.3) + 0.17, z + 0.5), 0.1 + 0.08 * absf(sin(i * 2.1 + k * 2.0)), 0.26, Color(0.09, 0.17, 0.135), 0.07)
	# a sluice: posts and a wheel over the channel
	for sx in [4.35, 7.05]: beam("iron", Vector3(sx, -0.6, -7.0), Vector3(sx, 3.4, -7.0), 0.2)
	beam("iron", Vector3(4.1, 3.3, -7.0), Vector3(7.3, 3.3, -7.0), 0.24); box("iron", Vector3(5.7, 1.75, -7.0), Vector3(2.5, 1.7, 0.1)); for k in 6: beam("iron", Vector3(4.65 + k * 0.42, 0.9, -6.92), Vector3(4.65 + k * 0.42, 2.6, -6.92), 0.08)
	beam("iron", Vector3(5.7, 2.6, -7.0), Vector3(5.7, 4.3, -7.0), 0.1); tube("iron", range(17).map(func(k): return Vector3(5.7 + cos(k * TAU / 16.0) * 0.62, 4.0 + sin(k * TAU / 16.0) * 0.62, -6.8)), range(17).map(func(_k): return 0.05), 5, Color.WHITE, false)
	for k in 3: beam("iron", Vector3(5.7 - cos(k * PI / 3) * 0.6, 4.0 - sin(k * PI / 3) * 0.6, -6.8), Vector3(5.7 + cos(k * PI / 3) * 0.6, 4.0 + sin(k * PI / 3) * 0.6, -6.8), 0.055)
	# --- great piers either side, near ones black against it
	for q in [[-6.4, -4.2, 2.5, 13], [8.7, -4.4, 2.5, 13], [-6.9, -9.6, 1.8, 13], [8.8, -9.6, 1.8, 13], [-9.5, 1.5, 2.6, 13]]:
		var y := 0.0; var side: float = q[2]
		rough("block", Vector3(q[0], 0.25, q[1]), Vector3(side + 0.9, 0.9, side + 0.9), Basis.IDENTITY, 0.18, 0.08)
		while y < float(q[3]):
			var h := rng.randf_range(0.95, 1.5); rough("block", Vector3(q[0] + rng.randf_range(-0.08, 0.08), y + h * 0.5 + 0.6, q[1] + rng.randf_range(-0.08, 0.08)), Vector3(side, h, side) * Vector3(rng.randf_range(0.93, 1.04), 1.0, rng.randf_range(0.93, 1.04)), Basis(Vector3.UP, rng.randf_range(-0.04, 0.04)), 0.16, 0.09); y += h * 0.98
	# arches from the near piers over your head
	for s in [-1, 1]:
		for i in 9:
			var a := lerpf(0.0, 1.35, i / 8.0); rough("block", Vector3(s * 7.4 + 1.1 - s * (1.0 - cos(a)) * 8.2, 8.4 + sin(a) * 4.2, -4.3), Vector3(1.5, 1.35, 2.3), Basis(Vector3.BACK, (a * 0.8 if s > 0 else PI - a * 0.8)), 0.16, 0.08)
	# --- the stair of broken slabs, up into the mouth and on
	for i in 30:
		var z := -4.6 - i * 0.95; var wide := rng.randf_range(2.9, 3.7) * (1.0 if i < 12 else 0.85); var y := path_y(z - 0.3)
		rough("step", Vector3(path_x(z) + rng.randf_range(-0.25, 0.25), y - 0.06, z), Vector3(wide, 0.5, 1.12), Basis(Vector3.UP, rng.randf_range(-0.09, 0.09)) * Basis(Vector3.RIGHT, rng.randf_range(-0.03, 0.03)), 0.3, 0.09)
	# --- the banks: earth, moss, boulders; low where you walk, high against the walls
	var ground := func(u: float, v: float) -> Vector3:
		var x := lerpf(-15, 15, u); var z := lerpf(-3.4, -40, v); var py := path_y(z); var off := absf(x - path_x(z)); var inside := z < -12.0
		var h := py - 0.12 + smoothstep(1.4, 5.0, off) * (1.7 if inside else 0.55) * (1.25 if x < 0 else 0.85) + ns.get_noise_2d(x * 4.0, z * 4.0) * 0.5 * smoothstep(1.2, 3.0, off)
		if not inside: h = lerpf(-0.08, h, smoothstep(-4.2, -8.5, z)); h = minf(h, 1.0)
		if absf(x - 5.7) < 2.4 and not inside: h = -0.9
		return Vector3(x, h, z)
	smooth_sheet("bank", 74, 90, ground)
	var on := func(x: float, z: float) -> Vector3: return (ground.call((x + 15.0) / 30.0, (z + 3.4) / -36.6) if z < -3.4 else Vector3(x, 0, z))
	# heaps of fallen stone at the feet of the piers and in the mouth
	for q in [[-3.7, -2.7, 1.2], [-4.6, -3.9, 1.6], [-3.3, -4.6, 0.8], [-5.0, -1.4, 1.4], [-3.8, -9.6, 1.5], [-5.2, -9.2, 1.9], [3.1, -9.8, 1.0], [2.9, -2.9, 0.75], [8.0, -1.0, 1.3], [-3.4, -14.5, 1.5], [-3.9, -17.0, 1.9], [3.6, -15.5, 1.2], [-3.1, -1.6, 0.7], [7.6, -2.8, 1.0]]:
		var s: float = q[2]; rough("rock", on.call(q[0], q[1]) + Vector3.UP * s * 0.22, Vector3(s * 1.35, s * 0.85, s), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)), 0.7, 0.16)
		for k in 3: var e := Vector2.from_angle(rng.randf() * TAU) * s * rng.randf_range(0.7, 1.1); rough("rock", on.call(q[0] + e.x, q[1] + e.y) + Vector3.UP * 0.05, Vector3(0.6, 0.4, 0.5) * rng.randf_range(0.6, 1.3), Basis(Vector3.UP, rng.randf() * TAU), 0.7, 0.1)
	# a fallen column lying on the left bank, and a leaning stone in the light
	var fall_b := Basis(Vector3.UP, -0.55) * Basis(Vector3.BACK, -0.32)
	for i in 5: rough("rock", Vector3(-3.9, 0.85, -6.2) + fall_b.x * (i - 2) * 0.86, Vector3(0.84, 0.86, 0.86), fall_b * Basis(Vector3.RIGHT, rng.randf()), 0.45, 0.08)
	var hill: Vector3 = on.call(2.6, -18.6); rough("rock", hill + Vector3(0, 0.95, 0), Vector3(1.5, 3.0, 1.1), Basis(Vector3.BACK, 0.12) * Basis(Vector3.UP, 0.3), 0.45, 0.16); rough("rock", hill + Vector3(-1.35, 0.55, 0.3), Vector3(2.0, 0.6, 1.2), Basis(Vector3.BACK, 0.42), 0.35, 0.12); rough("rock", hill + Vector3(1.4, 0.2, 0.2), Vector3(1.6, 1.0, 1.2), Basis(Vector3.BACK, -0.5), 0.6, 0.14)
	# --- what's beyond: the conduit has fallen in; an old aqueduct crosses in the haze, water coming down
	for s in [-1, 1]:
		for z in [-17.0, -23.0, -29.0]:
			for k in 11: rough("far", Vector3(s * (7.4 + rng.randf_range(-0.2, 0.2)), k * 1.3 + 0.3, z + rng.randf_range(-0.1, 0.1)), Vector3(2.4, 1.3, 2.6), Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), 0.2, 0.12)
	stone("arch", "ruin/wall_Ashlar", Color(0.5, 0.62, 0.55), {"sat": 0.3, "rep": 5.0, "moss": 0.42, "moss_c": Vector3(0.3, 0.4, 0.2)})
	arcade("arch", Vector3(-21, 1.5, -37), Vector3.RIGHT, Vector3.FORWARD, 6, 7.0, 9.0, 3.0, 5.2, 5.0, Color.WHITE, 0.5)
	fall("fall", Vector3(-3.4, 11.4, -34.0), Vector3.RIGHT, 1.5, 9.4, Color(0.17, 0.3, 0.24), 1.5); fall("fall", Vector3(3.9, 10.4, -35.0), Vector3.RIGHT, 0.7, 8.6, Color(0.13, 0.24, 0.19), 1.5); halo(Vector3(-3.4, 2.4, -33), 2.6, Color(0.05, 0.1, 0.08))
	var post: Vector3 = on.call(path_x(-27.0) + 0.1, -27.0); beam("iron", post, post + Vector3.UP * 2.3, 0.07); box("lamp", post + Vector3.UP * 2.45, Vector3(0.1, 0.2, 0.1)); omni(post + Vector3.UP * 2.5, Color(1.0, 0.55, 0.22), 1.6, 5.0, false, 0.6)
	lantern(Vector3(4.35, 2.3, -6.75), 1.3, 5.5, true, 0.3, 0.0)
	# --- everything that grows
	for i in 900:                                      # reeds and grass: thick at the edges, thin where you walk
		var x := rng.randf_range(-12, 12); var z := rng.randf_range(-32, 5.0); var off := absf(x - path_x(z)); var inside := z < -12.0
		if inside and off > 5.6 or absf(x - 5.7) < 2.0 and not inside: continue
		var clear := 1.9 if z < -4.0 else 2.9
		if off < clear or ns.get_noise_2d(x * 6.0, z * 6.0) + smoothstep(clear, clear + 2.2, off) * 0.55 < 0.24: continue
		plant("grass" if rng.randf() < 0.55 else "reed", on.call(x, z) - Vector3.UP * 0.03, rng.randf_range(0.45, 0.8) * (0.8 + 0.5 * smoothstep(2.0, 5.0, off)))
	for i in 26: plant("reed", Vector3(5.7 + (-1 if i % 2 else 1) * rng.randf_range(1.3, 1.75), -0.35, 6.0 - i * 0.68), rng.randf_range(0.7, 1.15))
	for q in [[-2.5, -1.9], [-2.1, -2.4], [-2.9, -2.4], [-2.6, -3.1], [-3.2, -3.3], [2.9, -2.0], [3.2, -2.6], [-1.9, -1.8], [3.0, -3.6], [-2.4, -3.9]]: plant("reed", Vector3(q[0], -0.02, q[1]), rng.randf_range(0.75, 1.1))
	for i in 260:
		var x := rng.randf_range(-6, 6); var z := rng.randf_range(-26, -7.0); var off := absf(x - path_x(z))
		if off < 1.8 or absf(x - 5.7) < 2.3 and z > -12.0 or ns.get_noise_2d(x * 5.0 + 90.0, z * 5.0) < -0.02 and i > 60: continue
		plant("small_clump", on.call(x, z), rng.randf_range(0.6, 1.4))
	for i in 22: var a := rng.randf_range(0.0, PI); plant("small_clump", hill + Vector3(cos(a) * 2.2, 0.0, sin(a) * 1.4), rng.randf_range(0.6, 1.1))
	# round the mouth: leaves in mats, stems hanging in, bare roots looped across
	for i in 80:
		var a := rng.randf_range(-0.5, PI + 0.5); var p := O + Vector3(cos(a) * (R + rng.randf_range(-0.15, 0.5)), sin(a) * (R + rng.randf_range(-0.15, 0.5)), 1.0 - rng.randf() * 1.6)
		plant("small_clump", p, rng.randf_range(0.4, 0.85), Basis(Vector3.RIGHT, 1.2))
		if sin(a) > 0.25: strand(p + Vector3(0, -0.1, 0), rng.randf_range(0.7, 1.4) + 2.4 * pow(rng.randf(), 4.0))
	for i in 46:
		var a := rng.randf_range(0.4, PI - 0.4); var c := clampf(a + rng.randf_range(-1.0, 1.0), 0.2, PI - 0.2); var z := rng.randf_range(-0.6, 1.2)
		loop(O + Vector3(cos(a) * R, sin(a) * R + 0.05, z) * 0.985, O + Vector3(cos(c) * R, sin(c) * R + 0.05, z + rng.randf_range(-0.2, 0.2)) * 0.985, rng.randf_range(0.2, 0.6) + absf(a - c) * 0.6, 0.014 + 0.05 * pow(rng.randf(), 2.0))
	for i in 22:      # roots down either side of it
		var s := -1.0 if i % 2 else 1.0; var a := Vector3(s * rng.randf_range(3.9, 5.4), rng.randf_range(5.0, 9.0), O.z + 0.72)
		root("root", a, func(_p): return [Vector3.DOWN, Vector3.BACK], rng.randi_range(16, 30), rng.randf_range(0.035, 0.085), 0.6, Color(0.9, 0.9, 0.9))
	for q in [[-6.4, -4.2, 1.32], [8.7, -4.4, 1.32], [-6.9, -9.6, 0.98], [8.8, -9.6, 0.98]]:      # and down the piers
		for i in 9:
			var into := -signf(q[0]); var front := rng.randf() < 0.5; var y0 := rng.randf_range(4.0, 9.5)
			var p := Vector3(q[0] + (rng.randf_range(-1.0, 1.0) if front else into * float(q[2])), y0, q[1] + (float(q[2]) if front else rng.randf_range(-1.0, 1.0))); var n := Vector3.BACK if front else Vector3(into, 0, 0)
			root("root", p, func(_p): return [Vector3.DOWN, n], int(y0 / 0.27), rng.randf_range(0.03, 0.075), 0.55, Color(1.0, 0.85, 0.75))
			if i % 2 == 0: plant("small_clump", p - Vector3.UP * rng.randf_range(0, 2), 0.7, Basis(n.cross(Vector3.UP).normalized(), -1.3))
	for i in 26: strand(Vector3(rng.randf_range(-8, 8), rng.randf_range(9.2, 12.0), rng.randf_range(-0.6, 1.2)), rng.randf_range(1.2, 3.6))
	flush()
	# --- light: it falls down a shaft behind the mouth and comes back toward you over the wet stone
	spot(Vector3(-7.5, 19, -28), Vector3(1.2, 1.0, -19.5), Color(0.6, 0.95, 0.76), 20.0, 34.0, 11.0, 1.7)
	spot(Vector3(-2.0, 13, -25), Vector3(-0.2, 0.0, -4.0), Color(0.62, 0.95, 0.82), 12.0, 44.0, 20.0, 0.22)
	spot(Vector3(-3.0, 8.0, -6.5), Vector3(-0.9, 0, -1.8), Color(0.66, 0.95, 0.86), 2.7, 18.0, 22.0, 0.1)
	spot(Vector3(2.4, 8.0, -7.0), Vector3(3.4, 0, -3.0), Color(0.6, 0.9, 0.8), 2.2, 16.0, 24.0, 0.1)
	spot(Vector3(-0.5, 9.0, -1.0), Vector3(-6.4, 3.5, -6.5), Color(0.5, 0.72, 0.6), 6.5, 18.0, 34.0, 0.0)
	spot(Vector3(2.5, 9.0, -1.0), Vector3(7.6, 3.0, -8.5), Color(0.5, 0.72, 0.6), 7.0, 18.0, 34.0, 0.0)
	spot(Vector3(-5.5, 11.5, -8.5), Vector3(-1.0, 7.0, -12.4), Color(0.45, 0.75, 0.6), 1.9, 14.0, 44.0, 0.0)
	spot(Vector3(5.6, 11.5, -8.0), Vector3(3.4, 4.0, -12.4), Color(0.45, 0.75, 0.6), 2.4, 16.0, 40.0, 0.0)
	omni(Vector3(0.5, 4.0, -21), Color(0.35, 0.8, 0.55), 1.4, 13.0, false, 0.4)
	halo(Vector3(-1.5, 7.5, -31), 13.0, Color(0.05, 0.13, 0.095))
	views = [[Vector3(0.1, 1.65, 0.1), Vector3(0.15, 2.75, -12), 66.0], [Vector3(-1.4, 1.65, -0.6), Vector3(2.6, 0.2, -6.0), 72.0]]
func pour(lip: Vector3, wide: float, down: float, c: Color, throw := 0.45):      # water over a lip: out, then down
	var last := []
	for i in 9:
		var t := i / 8.0; var p := lip + Vector3(0, -down * t * t, throw * t); var ww := wide * (1.0 - 0.12 * sin(t * PI)); var row := [p - Vector3.RIGHT * ww * 0.5, p + Vector3.RIGHT * ww * 0.5, down * t * t + throw * t]
		if i > 0:
			var q: M = ms["fall"]
			for x in [[last[0], 0, last[2]], [last[1], 1, last[2]], [row[1], 1, row[2]], [last[0], 0, last[2]], [row[1], 1, row[2]], [row[0], 0, row[2]]]:
				q.v.append(x[0]); q.n.append(Vector3.BACK); q.c.append(c); q.u.append(Vector2(x[1], x[2])); q.u2.append(Vector2(wide, 1.0))
		last = row
func smooth_sheet(m: String, nu: int, nv: int, fn: Callable):
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(0); st.set_color(Color.WHITE)
	for i in nu + 1:
		for j in nv + 1: st.set_color(Color.WHITE); st.set_smooth_group(0); st.add_vertex(fn.call(float(i) / nu, float(j) / nv))
	for i in nu:
		for j in nv:
			var a := i * (nv + 1) + j
			for k in [a, a + nv + 2, a + nv + 1, a, a + 1, a + nv + 2]: st.add_index(k)
	st.generate_normals(); var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = rough_mat[m]; w.add_child(mi)
