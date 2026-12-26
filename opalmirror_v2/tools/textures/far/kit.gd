extends SceneTree
# mock scenes for the deeper places: everything built in code from the game's textures and shaders, at the game's own pixels and finish
const T := "res://assets/textures/"
class M:                                  # one material's triangles
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var u := PackedVector2Array(); var u2 := PackedVector2Array()
	var mat: Material; var shadow := true
var ms := {}
var w: Node3D; var env: Environment; var cam: Camera3D; var dither: ShaderMaterial; var vp: SubViewport
var rng := RandomNumberGenerator.new(); var ns := FastNoiseLite.new()
const HALF := 2.75; var BAKE := OS.get_environment("BAKE") != ""; var f := 0; var k := -1; var views := []; var name_ := "x"

func _initialize():
	rng.seed = 7; ns.seed = 3; ns.frequency = 0.08; ns.fractal_octaves = 4
	var box := SubViewportContainer.new(); box.stretch = true; box.size = Vector2(960, 540); box.scale = Vector2(.5, .5); root.add_child(box)
	dither = ShaderMaterial.new(); dither.shader = load("res://shaders/world/dither.gdshader"); box.material = dither
	vp = SubViewport.new(); vp.size = Vector2i(960, 540); box.add_child(vp)
	if BAKE: box.stretch = false; box.material = null; vp.size = Vector2i(1832, 1144); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	w = Node3D.new(); vp.add_child(w)
	env = Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color.BLACK; env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.glow_enabled = true; env.glow_intensity = 0.8; env.glow_bloom = 0.05; env.glow_hdr_threshold = 1.0
	env.ssao_enabled = true; env.ssao_radius = 1.4; env.ssao_intensity = 2.0
	env.volumetric_fog_enabled = true; env.volumetric_fog_length = 64.0; env.volumetric_fog_anisotropy = 0.35; env.volumetric_fog_ambient_inject = 0.5
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we)
	cam = Camera3D.new(); cam.fov = 78; cam.far = 600; w.add_child(cam); cam.make_current()
	var t := Time.get_ticks_msec()
	build()
	var tris := 0
	for key in ms:
		var m: M = ms[key]
		if m.v.is_empty(): continue
		var a := []; a.resize(Mesh.ARRAY_MAX); a[0] = m.v; a[1] = m.n; a[3] = m.c; a[4] = m.u; a[5] = m.u2
		var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new(); mi.mesh = am; mi.material_override = m.mat; w.add_child(mi); tris += m.v.size() / 3
		if not m.shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("BUILT ", tris, " tris in ", Time.get_ticks_msec() - t, " ms")
func build(): pass
func _process(_d):
	f += 1
	if BAKE: return bake()
	if f % 14 == 1:
		if k >= 0: vp.get_parent().get_viewport().get_texture().get_image().save_png("/tmp/noah/%s_%d.png" % [name_, k])
		k += 1
		if k >= views.size(): quit(); return true
		cam.look_at_from_position(views[k][0], views[k][1], Vector3.UP); if views[k].size() > 2: cam.fov = views[k][2]
	return false

func bake():
	if f == 1:
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.glow_enabled = false
		cam.keep_aspect = Camera3D.KEEP_WIDTH; cam.fov = rad_to_deg(atan(HALF)) * 2.0; cam.look_at_from_position(views[0][0], views[0][1], Vector3.UP)
	if f == 14:
		vp.get_texture().get_image().save_png("/tmp/noah/%s_colour.png" % name_)
		env.fog_enabled = false; env.volumetric_fog_enabled = false; env.ssao_enabled = false; env.ssr_enabled = false
		var q := QuadMesh.new(); q.size = Vector2(2, 2); q.flip_faces = true; var sh := Shader.new()
		sh.code = "shader_type spatial; render_mode unshaded, fog_disabled, depth_test_disabled, cull_disabled, shadows_disabled; uniform sampler2D dt : hint_depth_texture, filter_nearest; void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); } void fragment() { float z = textureLod(dt, SCREEN_UV, 0.0).r; vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0); ALBEDO = vec3(4.0 / (4.0 - v.z / v.w)); }"
		var m := ShaderMaterial.new(); m.shader = sh; m.render_priority = 127; var mi := MeshInstance3D.new(); mi.mesh = q; mi.material_override = m; mi.extra_cull_margin = 9999.0; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; cam.add_child(mi); mi.position.z = -1
	if f == 18:
		vp.get_texture().get_image().save_png("/tmp/noah/%s_depth.png" % name_); quit(); return true
	return false
# --- air and materials
func air(ambient: Color, amb_e: float, haze: float, haze_c: Color, emit: Color, emit_e: float, shadow: Vector3):
	env.ambient_light_color = ambient; env.ambient_light_energy = amb_e; env.volumetric_fog_density = haze; env.volumetric_fog_albedo = haze_c
	env.volumetric_fog_emission = emit; env.volumetric_fog_emission_energy = emit_e; dither.set_shader_parameter("shadow", shadow)
func far_fog(c: Color, density: float):
	env.fog_enabled = true; env.fog_light_color = c; env.fog_light_energy = 1.0; env.fog_density = density; env.fog_sky_affect = 0.0
func stone(key: String, tex: String, tint: Color, p := {}):
	var m := ShaderMaterial.new(); m.shader = load("res://mock/stone.gdshader")
	m.set_shader_parameter("stone", load(T + tex + ".png"))
	if ResourceLoader.exists(T + tex + "_n.png"): m.set_shader_parameter("stone_n", load(T + tex + "_n.png"))
	else: m.set_shader_parameter("bump", 0.0)
	m.set_shader_parameter("noise", load(T + "geode/split.png")); m.set_shader_parameter("moss_t", load(T + "growth/moss.png"))
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	for q in p: m.set_shader_parameter(q, p[q])
	add(key, m)
func shade(key: String, file: String, p := {}, shadow := true):
	var m := ShaderMaterial.new(); m.shader = load("res://mock/%s.gdshader" % file); m.set_shader_parameter("noise", load(T + "geode/split.png"))
	for q in p: m.set_shader_parameter(q, p[q])
	add(key, m, shadow)
func glow_mat(key: String, c: Color, e: float):
	var m := StandardMaterial3D.new(); m.albedo_color = Color.BLACK; m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = e; m.cull_mode = BaseMaterial3D.CULL_DISABLED; add(key, m, false)
func add(key: String, m: Material, shadow := true):
	var q := M.new(); q.mat = m; q.shadow = shadow; ms[key] = q

# --- shapes
func tri(m: String, a: Vector3, b: Vector3, c: Vector3, col := Color.WHITE, n = null, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, u2 := Vector2.ONE):
	var q: M = ms[m]
	if n == null: n = (c - a).cross(b - a).normalized()
	for x in [[a, ua], [b, ub], [c, uc]]:
		q.v.append(x[0]); q.n.append(n); q.c.append(col); q.u.append(x[1]); q.u2.append(u2)
func quad(m: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col := Color.WHITE, n = null):
	tri(m, a, b, c, col, n); tri(m, a, c, d, col, n)
func out(m: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, core: Vector3, col := Color.WHITE):      # a quad facing away from core
	var n := (c - a).cross(b - a).normalized()
	if n.dot((a + b + c + d) * 0.25 - core) < 0.0: n = -n
	quad(m, a, b, c, d, col, n)
func hexa(m: String, p: Array, col := Color.WHITE):      # 8 corners: bottom ring 0-3, top ring 4-7
	var core := Vector3.ZERO
	for q in p: core += q / 8.0
	for s in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]: out(m, p[s[0]], p[s[1]], p[s[2]], p[s[3]], core, col)
func box(m: String, at: Vector3, size: Vector3, b := Basis.IDENTITY, col := Color.WHITE, jit := 0.0, top := 1.0):
	var p := []
	for y in [-0.5, 0.5]:
		for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			var s: float = 0.5 * (top if y > 0 else 1.0)
			p.append(at + b * (Vector3(q[0] * s * size.x, y * size.y, q[1] * s * size.z) + Vector3(rng.randf_range(-jit, jit), rng.randf_range(-jit, jit), rng.randf_range(-jit, jit))))
	hexa(m, p, col)
func beam(m: String, a: Vector3, b: Vector3, thick: float, col := Color.WHITE, flat_ := 1.0):      # a timber from a to b
	var y := (b - a).normalized(); var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	box(m, (a + b) * 0.5, Vector3(thick * flat_, a.distance_to(b), thick), Basis(x, y, x.cross(y)), col, thick * 0.06)
func tube(m: String, pts: Array, radii: Array, n := 8, col := Color.WHITE, smooth := true, squash := 1.0, side := Vector3.ZERO):
	var rings := []
	for i in pts.size():
		var y: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var x := side if side != Vector3.ZERO else y.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		var z := x.cross(y).normalized(); var ring := []
		for j in n:
			var a := TAU * j / n; ring.append([pts[i] + (x * cos(a) + z * sin(a) * squash) * radii[i], (x * cos(a) + z * sin(a)).normalized()])
		rings.append(ring)
	for i in rings.size() - 1:
		for j in n:
			var a = rings[i][j]; var b = rings[i][(j + 1) % n]; var c = rings[i + 1][(j + 1) % n]; var d = rings[i + 1][j]
			if smooth: smooth_quad(m, a, b, c, d, col)
			else: out(m, a[0], b[0], c[0], d[0], (pts[i] + pts[i + 1]) * 0.5, col)
	for e in [0, rings.size() - 1]:
		for j in n: tri(m, rings[e][j][0], rings[e][(j + 1) % n][0], pts[e], col, (pts[e] - pts[1 if e == 0 else e - 1]).normalized())
func smooth_quad(m: String, a, b, c, d, col := Color.WHITE):
	var q: M = ms[m]
	for x in [a, b, c, a, c, d]:
		q.v.append(x[0]); q.n.append(x[1]); q.c.append(col); q.u.append(Vector2.ZERO); q.u2.append(Vector2.ONE)
func lathe(m: String, at: Vector3, prof: Array, n := 14, col := Color.WHITE):
	for i in prof.size() - 1:
		var p: Vector2 = prof[i]; var q: Vector2 = prof[i + 1]; var t := (q - p).normalized(); var nr := Vector2(t.y, -t.x)
		for j in n:
			var a := TAU * j / n; var b := TAU * (j + 1) / n
			var da := Vector3(cos(a), 0, sin(a)); var db := Vector3(cos(b), 0, sin(b))
			smooth_quad(m, [at + da * p.x + Vector3.UP * p.y, (da * nr.x + Vector3.UP * nr.y)], [at + db * p.x + Vector3.UP * p.y, (db * nr.x + Vector3.UP * nr.y)],
				[at + db * q.x + Vector3.UP * q.y, (db * nr.x + Vector3.UP * nr.y)], [at + da * q.x + Vector3.UP * q.y, (da * nr.x + Vector3.UP * nr.y)], col)
func sheet(m: String, nu: int, nv: int, fn: Callable, keep = null, col = null, inside = null):      # flat facets over fn(u, v)
	var g := []
	for i in nu + 1:
		var row := []
		for j in nv + 1: row.append(fn.call(float(i) / nu, float(j) / nv))
		g.append(row)
	for i in nu:
		for j in nv:
			if keep != null and not keep.call((i + 0.5) / nu, (j + 0.5) / nv, (g[i][j] + g[i + 1][j + 1]) * 0.5): continue
			var c: Color = Color.WHITE if col == null else col.call((i + 0.5) / nu, (j + 0.5) / nv, (g[i][j] + g[i + 1][j + 1]) * 0.5)
			var t := [[g[i][j], g[i + 1][j], g[i + 1][j + 1]], [g[i][j], g[i + 1][j + 1], g[i][j + 1]]] if (i + j) % 2 == 0 else [[g[i][j], g[i + 1][j], g[i][j + 1]], [g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]]]
			for q in t:
				var n: Vector3 = (q[2] - q[0]).cross(q[1] - q[0]).normalized()
				if inside != null and n.dot(inside - q[0]) < 0.0: n = -n
				tri(m, q[0], q[1], q[2], c, n)
func crystal(m: String, base: Vector3, axis: Vector3, length: float, r: float, lit := 1.0, sides := 6):
	axis = axis.normalized(); var x := axis.cross(Vector3(0.3, 0.1, 0.9)).normalized(); var z := x.cross(axis)
	var tip := base + axis * length + (x * rng.randf_range(-0.5, 0.5) + z * rng.randf_range(-0.5, 0.5)) * r
	var tw := rng.randf() * TAU; var id := rng.randf(); var sh := []; var wid := []
	for j in sides: sh.append(length - r * rng.randf_range(1.0, 2.4)); wid.append(rng.randf_range(0.78, 1.12))
	for j in sides:
		var j1 := (j + 1) % sides
		var u0: Vector3 = (x * cos(tw + TAU * j / sides) + z * sin(tw + TAU * j / sides)) * wid[j]; var u1: Vector3 = (x * cos(tw + TAU * (j + 1) / sides) + z * sin(tw + TAU * (j + 1) / sides)) * wid[j1]
		var a := base + u0 * r * 0.8; var b := base + u1 * r * 0.8; var c: Vector3 = base + axis * sh[j1] + u1 * r; var d: Vector3 = base + axis * sh[j] + u0 * r
		var n := (c - a).cross(b - a).normalized(); if n.dot(u0 + u1) < 0: n = -n
		var col := Color([1.0, 0.62, 0.85, 0.5, 0.95, 0.7, 0.8, 0.6][j % 8], lit, id); var u2 := Vector2(length, r)
		tri(m, a, b, c, col, n, Vector2(0, 0), Vector2(1, 0), Vector2(1, sh[j1]), u2); tri(m, a, c, d, col, n, Vector2(0, 0), Vector2(1, sh[j1]), Vector2(0, sh[j]), u2)
		n = (tip - d).cross(c - d).normalized(); if n.dot(u0 + u1) < 0: n = -n
		tri(m, d, c, tip, Color(col.r * 1.15, lit, id), n, Vector2(0.0, sh[j]), Vector2(1.0, sh[j1]), Vector2(0.5, length), u2)
func cluster(m: String, at: Vector3, axis: Vector3, size: float, n := 7, spread := 0.8, lit := 1.0):
	axis = axis.normalized(); var x := axis.cross(Vector3(0.21, 0.31, 0.93)).normalized(); var z := x.cross(axis)
	for j in n:
		var s := 0.0 if j == 0 else rng.randf_range(0.25, spread); var way := x * cos(j * 2.4) + z * sin(j * 2.4); var l := size * (1.0 if j == 0 else rng.randf_range(0.3, 0.75))
		crystal(m, at + way * s * size * 0.2 - axis * size * 0.12, axis + way * s, l, l * rng.randf_range(0.09, 0.15), lit)
# a wall of round (or square-headed) arches: from `at` along du, thick along dn
func arcade(m: String, at: Vector3, du: Vector3, dn: Vector3, bays: int, bay: float, high: float, thick: float, open: float, spring: float, col := Color.WHITE, ring := 0.0, broken = null, segs := 10):
	var r := open * 0.5; var up := Vector3.UP
	for b in bays:
		var o := at + du * bay * b; var mid := bay * 0.5; var hi := high
		if broken != null:
			hi = broken.call(b)
			if hi <= 0.0: continue
		var whole := hi > spring + r + 0.1
		for side: float in [0.0, 1.0]:
			var p := o + dn * thick * side; var n := dn * (side * 2.0 - 1.0)
			quad(m, p, p + du * (mid - r), p + du * (mid - r) + up * minf(hi, spring), p + up * minf(hi, spring), col, n)
			quad(m, p + du * (mid + r), p + du * bay, p + du * bay + up * minf(hi, spring), p + du * (mid + r) + up * minf(hi, spring), col, n)
			if whole:
				quad(m, p + up * spring, p + du * (mid - r) + up * spring, p + du * (mid - r) + up * hi, p + up * hi, col, n)
				quad(m, p + du * (mid + r) + up * spring, p + du * bay + up * spring, p + du * bay + up * hi, p + du * (mid + r) + up * hi, col, n)
				for s in segs:
					var a := PI - PI * s / segs; var c := PI - PI * (s + 1) / segs
					var q0 := p + du * (mid + cos(a) * r) + up * (spring + sin(a) * r); var q1 := p + du * (mid + cos(c) * r) + up * (spring + sin(c) * r)
					quad(m, q0, q1, p + du * (mid + cos(c) * r) + up * hi, p + du * (mid + cos(a) * r) + up * hi, col, n)
					if ring > 0.0:
						var e := n * 0.08 * ring; var o0 := (q0 - (p + du * mid + up * spring)) * (1.0 + ring / r); var o1 := (q1 - (p + du * mid + up * spring)) * (1.0 + ring / r); var cc := p + du * mid + up * spring
						quad(m, q0 + e, q1 + e, cc + o1 + e, cc + o0 + e, col * (1.25 if s % 2 == 0 else 1.05), n)
		quad(m, o + du * (mid - r), o + du * (mid - r) + dn * thick, o + du * (mid - r) + dn * thick + up * minf(hi, spring), o + du * (mid - r) + up * minf(hi, spring), col, du)
		quad(m, o + du * (mid + r), o + du * (mid + r) + dn * thick, o + du * (mid + r) + dn * thick + up * minf(hi, spring), o + du * (mid + r) + up * minf(hi, spring), col, -du)
		if whole:
			for s in segs:
				var a := PI * s / segs; var c := PI * (s + 1) / segs; var m0 := o + du * (mid + cos(a) * r) + up * (spring + sin(a) * r); var m1 := o + du * (mid + cos(c) * r) + up * (spring + sin(c) * r)
				quad(m, m0, m1, m1 + dn * thick, m0 + dn * thick, col * 0.9, -(du * cos((a + c) * 0.5) + up * sin((a + c) * 0.5)))
			quad(m, o + up * hi, o + du * bay + up * hi, o + du * bay + dn * thick + up * hi, o + dn * thick + up * hi, col, up)
func fall(m: String, top: Vector3, du: Vector3, wide: float, down: float, c: Color, coarse := 1.0):
	var q: M = ms[m]; var a := top - du * wide * 0.5; var b := top + du * wide * 0.5; var d := Vector3.DOWN * down
	for x in [[a, 0, 0], [b, 1, 0], [b + d, 1, down], [a, 0, 0], [b + d, 1, down], [a + d, 0, down]]:
		q.v.append(x[0]); q.n.append(Vector3.BACK); q.c.append(c); q.u.append(Vector2(x[1], x[2])); q.u2.append(Vector2(wide, coarse))
func plane(mat: Material, at: Vector3, size: Vector2):
	var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = size; mi.mesh = pm; mi.material_override = mat; w.add_child(mi); mi.position = at; return mi

# --- light
func omni(at: Vector3, c: Color, e: float, r: float, shadow := false, fog := 1.0, att := 1.4):
	var l := OmniLight3D.new(); l.light_color = c; l.light_energy = e; l.omni_range = r; l.omni_attenuation = att; l.shadow_enabled = shadow; l.light_volumetric_fog_energy = fog; l.shadow_bias = 0.06; w.add_child(l); l.position = at; return l
func spot(at: Vector3, to: Vector3, c: Color, e: float, r: float, angle: float, fog := 1.0, shadow := true, att := 0.6):
	var l := SpotLight3D.new(); l.light_color = c; l.light_energy = e; l.spot_range = r; l.spot_angle = angle; l.spot_attenuation = att; l.spot_angle_attenuation = 0.6; l.shadow_enabled = shadow; l.light_volumetric_fog_energy = fog
	l.transform = Transform3D(Basis.looking_at(to - at, Vector3.UP if absf((to - at).normalized().y) < 0.98 else Vector3.RIGHT), at); w.add_child(l); return l
func lantern(at: Vector3, e := 1.6, r := 9.0, shadow := false, fog := 1.0, hang := 1.0):
	box("iron", at + Vector3.UP * 0.2, Vector3(0.3, 0.05, 0.3)); box("iron", at - Vector3.UP * 0.2, Vector3(0.3, 0.05, 0.3)); box("lamp", at, Vector3(0.17, 0.3, 0.17))
	for q in [[1, 1], [1, -1], [-1, 1], [-1, -1]]: box("iron", at + Vector3(q[0] * 0.12, 0, q[1] * 0.12), Vector3(0.035, 0.4, 0.035))
	if hang > 0.0: box("iron", at + Vector3.UP * (0.2 + hang * 0.5), Vector3(0.03, hang, 0.03))
	if e > 0.0: omni(at, Color(1.0, 0.58, 0.26), e, r, shadow, fog)
func chain(a: Vector3, b: Vector3, link := 0.3, thick := 0.05):
	var n := int(a.distance_to(b) / link); var d := (b - a) / n
	for i in n: beam("iron", a + d * i, a + d * (i + 1.05), thick * (1.0 if i % 2 else 2.0), Color.WHITE, 0.4 if i % 2 else 1.0)
func halo(at: Vector3, r: float, c: Color):
	var m := ShaderMaterial.new(); m.shader = load("res://mock/halo.gdshader"); m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(r, r) * 2.0; mi.mesh = q; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; w.add_child(mi); mi.position = at
