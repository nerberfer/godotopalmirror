extends RefCounted
## What the skill tree's skills look like at their moment, out in the world (Drayton, Dec 23 2026: "visual indicators for all
## of the skill tree effects that would make sense"). PlayerSkills, EnemyStatus and Player call these where the skill does
## its work; nothing here deals damage. What a skill looks like on your hands and gear is SkillLooks'. notes/items.md.
## Everything is quick (under a second, cracks a little longer), low or see-through, and reaches as far as the skill does,
## so an enemy's wind-up or marker is never hidden for long. No class_name on purpose (preload it).

const FLOOR := preload("res://shaders/skills/floor.gdshader")
const WALL := preload("res://shaders/skills/wall.gdshader")
const CUT := preload("res://shaders/skills/cut.gdshader")
enum { FIRE, ICE, BLOOD }
const HOT := [Color(1.1, 0.45, 0.10), Color(0.70, 0.90, 1.05), Color(1.0, 0.37, 0.77)]
const TALL := [0.55, 0.42, 0.34]   # m
const ROLL := 0.32                 # s a ring takes to its full reach
const C_OPAL := Color(0.55, 0.88, 1.0)
const C_CUT := Color(0.72, 0.42, 1.0)
const CELLS := 14                  # a floor patch's squares each way
const STEP_UP := 0.6               # m: a square over a ledge steeper than this is left out


# ---------------- the floor ----------------

## Earthshaker, Skyfall: the ground cracks out to `r`.
static func crack(parent: Node3D, at: Vector3, r: float, hot: Color = C_OPAL) -> void:
	var m := _patch(parent, at, r)
	if m == null:
		return
	m.set_shader_parameter("hot", Vector3(hot.r, hot.g, hot.b))
	FX.debris(parent, at + Vector3.UP * 0.1, Color(0.62, 0.45, 0.33), 26, 4.5, 0.13)
	_run(parent, m, 0.14, 0.75, 0.6)


## Searing and Sanguine Crescendo, Avalanche, Shatter: a low ring rolls out over the floor to `r`.
static func ring(parent: Node3D, at: Vector3, r: float, kind: int, tint := Color.TRANSPARENT) -> void:
	var m := _patch(parent, at, r)
	if m == null:
		return
	var hot: Color = HOT[kind] if tint.a == 0.0 else tint
	m.set_shader_parameter("kind", 1)
	m.set_shader_parameter("hot", Vector3(hot.r, hot.g, hot.b))
	m.set_shader_parameter("dark", Vector3(hot.r, hot.g, hot.b) * 0.25)
	_run(parent, m, ROLL, 0.0, 0.22)
	var w := MeshInstance3D.new()
	var round := ImmediateMesh.new()
	round.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 40
	for i in N:
		var a := TAU * i / N
		var b := TAU * (i + 1) / N
		_upright(round, Vector3(sin(a), 0, cos(a)), Vector3(sin(b), 0, cos(b)), a * r, b * r, 1.0)
	round.surface_end()
	w.mesh = round
	var wm := _wall(kind)
	if tint.a > 0.0:
		wm.set_shader_parameter("hot", Vector3(hot.r, hot.g, hot.b))
	w.material_override = wm
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(w)
	w.global_position = at + Vector3.UP * 0.02
	w.scale = Vector3(0.2, TALL[kind], 0.2)
	var tw := w.create_tween()
	tw.tween_property(w, "scale", Vector3(r, TALL[kind], r), ROLL).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(_put.bind(wm, "alpha"), 1.0, 0.0, 0.22)
	tw.tween_callback(w.queue_free)


## Sweeping Slide: a low arc across everything in front of you, `deg` to each side, as far as the blade reaches.
static func sweep(parent: Node3D, feet: Vector3, fwd: Vector3, reach: float, deg: float) -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 24
	for i in N:
		var q: Array = []
		for u: float in [float(i) / N, float(i + 1) / N]:
			var d := fwd.rotated(Vector3.UP, deg_to_rad(lerpf(deg, -deg, u)))
			q.append([d * reach * 0.45, Vector2(u * 2.0 - 1.0, 0.0)])
			q.append([d * reach + Vector3.UP * 0.12, Vector2(u * 2.0 - 1.0, 1.0)])
		for v in [q[0], q[1], q[3], q[0], q[3], q[2]]:
			im.surface_set_uv(v[1])
			im.surface_add_vertex(v[0])
	im.surface_end()
	var m := _floor_mat(2, reach)
	_show(parent, im, m, feet + Vector3.UP * 0.35)
	_run(parent, m, 0.24, 0.0, 0.06)


# ---------------- from one spot to another ----------------

## Spreading Flame, Conflagration: fire crawls over the floor to the next enemy.
static func crawl(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var len := flat.length()
	if len < 0.2:
		return
	var n := maxi(ceili(len / 0.35), 2)
	var pts: Array = []
	for i in n + 1:
		var p := from + (to - from) * (float(i) / n)
		var y := _floor_y(parent, p, 2.5)
		pts.append(Vector3(p.x, (p.y if is_nan(y) else y) + 0.02, p.z))
	var side := flat.normalized().cross(Vector3.UP) * 0.16
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a := len * i / n
		var b := len * (i + 1) / n
		_upright(im, pts[i], pts[i + 1], a, b, TALL[FIRE])
		# two more, leaning out each way, so it has a body seen along its length
		for s: Vector3 in [side, -side]:
			for v: Array in [[pts[i], a, 0.0], [pts[i + 1], b, 0.0], [pts[i] + s * 1.6 + Vector3.UP * 0.32, a, 0.7],
					[pts[i] + s * 1.6 + Vector3.UP * 0.32, a, 0.7], [pts[i + 1], b, 0.0], [pts[i + 1] + s * 1.6 + Vector3.UP * 0.32, b, 0.7]]:
				im.surface_set_uv(Vector2(v[1], v[2]))
				im.surface_add_vertex(v[0])
	im.surface_end()
	var m := _wall(FIRE)
	m.set_shader_parameter("tail", 2.6)
	m.set_shader_parameter("reached", 0.0)
	var mi := _show(parent, im, m, Vector3.ZERO)
	var time := clampf(len / 11.0, 0.18, 0.5)
	var tw := mi.create_tween()
	tw.tween_method(_put.bind(m, "reached"), 0.0, len, time)
	tw.tween_method(_put.bind(m, "alpha"), 1.0, 0.0, 0.35)
	tw.tween_callback(mi.queue_free)


## Contagion: a glob of slime arcs over to the next enemy.
static func glob(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var g := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.15
	s.height = 0.26
	s.radial_segments = 10
	s.rings = 5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.66, 0.16)
	mat.roughness = 0.15
	mat.emission_enabled = true
	mat.emission = Color(0.20, 0.42, 0.06)
	s.material = mat
	g.mesh = s
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(g)
	g.global_position = from
	var drips := CPUParticles3D.new()
	FX.shape(drips, FX.PUFF, 0.10)
	drips.local_coords = false
	drips.amount = 18
	drips.lifetime = 0.45
	drips.color = Color(0.45, 0.78, 0.18)
	drips.spread = 40.0
	drips.initial_velocity_max = 0.5
	drips.gravity = Vector3(0, -6, 0)
	g.add_child(drips)
	var up := 0.7 + 0.18 * from.distance_to(to)
	var tw := g.create_tween()
	tw.tween_method(func(u: float):
		g.global_position = from.lerp(to, u) + Vector3.UP * up * sin(u * PI)
		g.scale = Vector3(1.0 - 0.2 * cos(u * TAU), 1.0 + 0.25 * cos(u * TAU), 1.0), 0.0, 1.0, 0.42)
	tw.tween_callback(func():
		FX.puffs(parent, to, Color(0.45, 0.78, 0.18), 16, 3.2, 0.16, -4.0, 0.5)
		g.queue_free())


## Undertow: dust dragged over the floor toward you with the enemy.
static func drag(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var d := to - from
	d.y = 0.0
	if d.length() < 0.3:
		return
	var p := CPUParticles3D.new()
	FX.shape(p, FX.PUFF, 0.20)
	p.amount = 22
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.45, 0.04, 0.45)
	p.direction = d.normalized() + Vector3.UP * 0.05
	p.spread = 9.0
	p.initial_velocity_min = d.length() * 1.4
	p.initial_velocity_max = d.length() * 2.6
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.gravity = Vector3.ZERO
	p.color = Color(0.74, 0.62, 0.48, 0.75)
	parent.add_child(p)
	p.global_position = from + Vector3.UP * 0.12
	p.emitting = true
	p.finished.connect(p.queue_free)


# ---------------- on one enemy ----------------

## Executioner: a second cut, violet, falls through the enemy.
static func execute(parent: Node3D, at: Vector3, tall: float) -> void:
	var m := _quad(parent, at, Vector2(tall * 0.8, tall * 1.5), 0, C_CUT)
	if m == null:
		return
	var mi: MeshInstance3D = m.get_meta("on")
	var tw := mi.create_tween()
	tw.tween_interval(0.05)                       # just behind your own
	tw.tween_method(_put.bind(m, "grow"), 0.0, 1.0, 0.09)
	tw.tween_interval(0.07)
	tw.tween_method(_put.bind(m, "alpha"), 1.0, 0.0, 0.16)
	tw.tween_callback(mi.queue_free)
	m.set_shader_parameter("grow", 0.0)


## Flashpoint, Brittle Bones: the finisher's cut bursts into flame or ice.
static func burst_cut(parent: Node3D, at: Vector3, kind: int) -> void:
	if kind == FIRE:
		FX.puffs(parent, at, Color(1.2, 0.5, 0.12), 14, 3.4, 0.24, 1.5, 0.45)
		FX.burst(parent, at, Color(1.3, 0.8, 0.3), 26, 6.0, 0.12, -2.0, 0.5)
	else:
		FX.debris(parent, at, Color(0.72, 0.88, 1.0), 26, 6.0, 0.15, -9.0, 0.7)
		FX.burst(parent, at, Color(0.9, 1.0, 1.1), 12, 5.0, 0.10, 0.0, 0.3)


## Retribution: a shockwave rings off the shield into whoever struck it.
static func shockwave(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var m := _quad(parent, from, Vector2.ONE, 1, Color(0.62, 0.90, 1.0), to - from)
	if m == null:
		return
	var mi: MeshInstance3D = m.get_meta("on")
	mi.scale = Vector3.ONE * 0.5
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "global_position", to, 0.16)
	tw.tween_property(mi, "scale", Vector3.ONE * 2.4, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(_put.bind(m, "alpha"), 1.0, 0.0, 0.14).set_delay(0.12)
	tw.chain().tween_callback(mi.queue_free)
	FX.burst(parent, to, Color(0.8, 0.97, 1.0), 18, 5.0, 0.12, 0.0, 0.35)


## Meat Hook: a hook stays stuck in the enemy, on the side it was caught from. `src`: Viewmodel.hook_model().
static func stick(e: Enemy, src: Array, from: Vector3, time: float) -> void:
	if src.is_empty():
		return
	var old := e.get_node_or_null("StuckHook")
	if old:
		old.free()
	var h := Stuck.new()
	h.name = "StuckHook"
	h.e = e
	h.left = time
	var mi := (src[0] as MeshInstance3D).duplicate(0) as MeshInstance3D
	mi.material_overlay = null
	preload("res://scripts/Player/weapon_looks.gd").strip(mi)
	mi.visible = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis.IDENTITY, -(src[1] as Vector3))
	h.add_child(mi)
	e.add_child(h)
	var dir := from - e.center()
	dir.y *= 0.4
	dir = dir.normalized()
	h.global_position = _skin(e, e.center() + Vector3.UP * e.body_height * 0.25, dir)
	h.global_position += dir * 0.10
	# leaning, because its flat face seen edge-on from where you stand is only a sliver
	h.global_basis = (Basis.looking_at(-dir, Vector3.UP, true) * Basis.from_euler(Vector3(0.35, 0.75, 0.5))).scaled(Vector3.ONE * 4.2)
	# a torn end of chain hanging from its eye, so it reads from across a room
	for i in 5:
		var l := MeshInstance3D.new()
		l.mesh = _link()
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.add_child(l)
		l.global_basis = Basis(Vector3.DOWN * 0.95, dir if i % 2 == 0 else dir.cross(Vector3.UP), Vector3.DOWN.cross(dir if i % 2 == 0 else dir.cross(Vector3.UP))).scaled(Vector3.ONE * 0.7)
		l.global_position = h.global_position + dir * 0.03 + Vector3.DOWN * (0.08 + 0.10 * i)
		l.reparent(h)


## Where a body's visible surface is about, going out from `from` along `dir`: its models are often wider than its
## body_radius (a Toad's by half), so a hook set at that radius sat inside them.
static func _skin(e: Enemy, from: Vector3, dir: Vector3) -> Vector3:
	var far := e.body_radius
	for n in e.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null or e.get_node("StuckHook").is_ancestor_of(mi):
			continue
		var box := mi.global_transform * mi.get_aabb()
		var hit: Variant = box.intersects_ray(from + dir * 6.0, -dir)
		if hit != null:
			far = maxf(far, ((hit as Vector3) - from).dot(dir))
	return from + dir * minf(far + 0.05, e.body_radius * 2.0)


class Stuck extends Node3D:
	var e: Enemy
	var left := 4.0

	func _process(delta: float) -> void:
		left -= delta
		if left <= 0.0 or e.is_dead:
			queue_free()


# ---------------- Fusions ----------------

const ARCS := {                    # Fusion -> its arcs' glow and core
	"firestorm": [Color(1.0, 0.34, 0.04), Color(1.0, 0.85, 0.35)],
	"superconductor": [Color(0.16, 0.52, 1.0), Color(0.88, 0.98, 1.0)],
	"galvanic": [Color(0.24, 0.85, 0.08), Color(0.85, 1.0, 0.55)],
	"blood_circuit": [Color(1.0, 0.22, 0.65), Color(1.0, 0.85, 0.95)],
}
const C_SLIME := Color(0.45, 0.78, 0.18)


## An arc that set off Fusions (`ids`, at least one): the first gives its glow, a second its core, and each does its own
## thing where it lands.
static func fused_arc(parent: Node, a: Vector3, b: Vector3, ids: Array, thick: float) -> void:
	var glow: Color = ARCS[ids[0]][0]
	bolt(parent, a, b, ARCS[ids[0]][1] if ids.size() < 2 else ARCS[ids[1]][0].lightened(0.35), thick * 0.7, Color(glow, 0.55))
	for id: String in ids:
		match id:
			"firestorm":                                     # it's fire that jumps, and catches
				for i in 4:
					FX.puffs(parent, a.lerp(b, (i + 0.5) / 4.0), Color(1.2, 0.48, 0.10), 3, 0.7, 0.20, 1.6, 0.4)
				FX.puffs(parent, b, Color(1.2, 0.5, 0.12), 12, 3.0, 0.24, 1.8, 0.45)
			"superconductor":
				FX.debris(parent, b, Color(0.72, 0.90, 1.0), 10, 4.5, 0.11, -9.0, 0.5)
				FX.burst(parent, b, Color(0.55, 0.85, 1.3), 14, 6.0, 0.11, 0.0, 0.25)
			"galvanic":                                      # spits slime
				FX.puffs(parent, b, C_SLIME, 14, 3.6, 0.15, -8.0, 0.5)


## Lightning Rod: the exposure calls a bolt down on it.
static func strike(parent: Node, at: Vector3) -> void:
	bolt(parent, at + Vector3(randf_range(-0.6, 0.6), 5.0, randf_range(-0.6, 0.6)), at, Color(0.98, 0.94, 1.0), 0.9, Color(0.60, 0.30, 1.0, 0.55))
	FX.burst(parent, at, Color(0.95, 0.80, 1.3), 20, 6.0, 0.13, -3.0, 0.35)


## Weak Point: the slime bursts out of the wound.
static func splatter(parent: Node, at: Vector3) -> void:
	FX.puffs(parent, at, C_SLIME, 34, 5.5, 0.22, -9.0, 0.7)
	FX.burst(parent, at, Color(0.66, 1.0, 0.30), 16, 6.5, 0.12, -9.0, 0.45)


## Overcharge: an arc past the usual jumps is a forked, jagged bolt, thicker with each jump (`thick`).
## With `glow`, `col` is only its core.
static func bolt(parent: Node, a: Vector3, b: Vector3, col: Color, thick: float, glow := Color(0, 0, 0, 0)) -> void:
	var two := glow.a > 0.0
	var d := b - a
	var n := clampi(int(d.length() / 0.45), 3, 9)
	var side := d.cross(Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(d).normalized()
	var at := a
	for i in range(1, n + 1):
		var to := b
		if i < n:
			to = a + d * (float(i) / n) + side * randf_range(-0.22, 0.22) + up * randf_range(-0.28, 0.28)
			if i % 2 == 1:      # a thin fork off every other bend
				Spells._beam(parent, to, to + d.normalized() * 0.25 + side * randf_range(-0.35, 0.35) + up * randf_range(-0.4, 0.4), glow if two else col, thick * 0.4, two)
		Spells._beam(parent, at, to, col, thick, two)
		if two:
			Spells._beam(parent, at, to, glow, thick * 2.6, true)
		at = to


## One steel chain link, lying along X.
static func _link() -> Mesh:
	var t := TorusMesh.new()
	t.inner_radius = 0.042
	t.outer_radius = 0.085
	t.rings = 8
	t.ring_segments = 5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.63, 0.68)
	m.metallic = 0.6
	m.roughness = 0.45
	m.emission_enabled = true
	m.emission = Color(0.20, 0.20, 0.23)
	t.material = m
	return t


## Chain Gang: a chain from the enemy you hooked to one dragged in with it, for `time` s.
static func chain(parent: Node3D, a: Enemy, b: Enemy, time: float) -> void:
	var c := Chain.new()
	c.a = a
	c.b = b
	c.left = time
	c.link = _link()
	parent.add_child(c)


class Chain extends MultiMeshInstance3D:
	const LINK := 0.20              # m from one link to the next
	const MOST := 60
	var a: Enemy
	var b: Enemy
	var link: Mesh
	var left := 0.7

	func _ready() -> void:
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = link
		multimesh.instance_count = MOST
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		top_level = true
		global_transform = Transform3D.IDENTITY
		_lay()

	func _process(delta: float) -> void:
		left -= delta
		if left <= 0.0 or not is_instance_valid(a) or not is_instance_valid(b):
			queue_free()
			return
		_lay()

	func _lay() -> void:
		var from := a.center()
		var d := b.center() - from
		var n := clampi(int(d.length() / LINK), 1, MOST)
		multimesh.visible_instance_count = n
		var dir := d.normalized()
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		var sag := 0.10 * d.length() * clampf(left, 0.0, 0.4)
		for i in n:
			var u := (i + 0.5) / n
			var flat := side if i % 2 == 0 else dir.cross(side)        # every other link stands on edge
			var basis := Basis(dir * 1.35, flat, dir.cross(flat))
			multimesh.set_instance_transform(i, Transform3D(basis, from + d * u + Vector3.DOWN * sag * sin(u * PI)))


# ---------------- pieces ----------------

static func _put(v: float, m: ShaderMaterial, what: String) -> void:
	m.set_shader_parameter(what, v)


static func _show(parent: Node3D, mesh: Mesh, m: ShaderMaterial, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at
	m.set_meta("on", mi)
	return mi


static func _floor_mat(kind: int, r: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLOOR
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("reach", r)
	m.set_shader_parameter("grow", 0.0)
	return m


## Grows over `out` s, stays `stay` s, fades over `fade` s, and goes.
static func _run(_parent: Node3D, m: ShaderMaterial, out: float, stay: float, fade: float) -> void:
	var mi: MeshInstance3D = m.get_meta("on")
	var tw := mi.create_tween()
	tw.tween_method(_put.bind(m, "grow"), 0.0, 1.0, out).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if stay > 0.0:
		tw.tween_interval(stay)
	tw.tween_method(_put.bind(m, "alpha"), 1.0, 0.0, fade)
	tw.tween_callback(mi.queue_free)


## A sheet lying on the floor round `at`, as uneven as the floor is; nothing where there is no floor. Returns its material.
static func _patch(parent: Node3D, at: Vector3, r: float) -> ShaderMaterial:
	var ys := PackedFloat32Array()
	for j in CELLS + 1:
		for i in CELLS + 1:
			var p := at + Vector3(float(i) / CELLS * 2.0 - 1.0, 0.0, float(j) / CELLS * 2.0 - 1.0) * r
			ys.append(_floor_y(parent, p, 1.2))
	var im := ImmediateMesh.new()
	var any := false
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in CELLS:
		for i in CELLS:
			var ids := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
			var lo := INF
			var hi := -INF
			for c in ids:
				var y: float = ys[c[1] * (CELLS + 1) + c[0]]
				lo = NAN if is_nan(y) or is_nan(lo) else minf(lo, y)
				hi = NAN if is_nan(y) or is_nan(hi) else maxf(hi, y)
			if is_nan(lo) or hi - lo > STEP_UP:
				continue
			any = true
			for k in [0, 1, 2, 0, 2, 3]:
				var uv := Vector2(ids[k][0], ids[k][1]) / CELLS * 2.0 - Vector2.ONE
				im.surface_set_uv(uv)
				im.surface_add_vertex(Vector3(uv.x * r, ys[ids[k][1] * (CELLS + 1) + ids[k][0]] - at.y + 0.035, uv.y * r))
	if not any:
		im.surface_set_uv(Vector2.ONE * 9.0)
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	if not any:
		return null
	var m := _floor_mat(0, r)
	_show(parent, im, m, at)
	return m


## The height of the floor under `p`, looking `down` metres below it (NAN: none).
static func _floor_y(parent: Node3D, p: Vector3, down: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.9, p + Vector3.DOWN * down, 1)
	var hit := parent.get_world_3d().direct_space_state.intersect_ray(q)
	return NAN if hit.is_empty() else float(hit.position.y)


static func _wall(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WALL
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("tall", TALL[kind])
	return m


## One upright piece from floor point `a` to `b`, `ua` and `ub` metres along.
static func _upright(im: ImmediateMesh, a: Vector3, b: Vector3, ua: float, ub: float, tall: float) -> void:
	var up := Vector3.UP * tall
	for v: Array in [[a, ua, 0.0], [b, ub, 0.0], [a + up, ua, 1.0], [a + up, ua, 1.0], [b, ub, 0.0], [b + up, ub, 1.0]]:
		im.surface_set_uv(Vector2(v[1], v[2]))
		im.surface_add_vertex(v[0])


## A flat shape in the air at `at`: facing the camera, or square to `along`.
static func _quad(parent: Node3D, at: Vector3, size: Vector2, kind: int, hot: Color, along := Vector3.ZERO) -> ShaderMaterial:
	var cam := parent.get_viewport().get_camera_3d()
	if cam == null:
		return null
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = CUT
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("hot", Vector3(hot.r, hot.g, hot.b))
	var mi := _show(parent, q, m, at)
	var face := along if along.length() > 0.1 else at - cam.global_position
	face = face.normalized()
	if kind == 0:
		face = Vector3(face.x, 0.0, face.z).normalized()
	if face.length() > 0.5 and absf(face.y) < 0.98:
		mi.global_basis = Basis.looking_at(face, Vector3.UP)
	return m
