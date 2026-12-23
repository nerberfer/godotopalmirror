extends Node3D
## The weapon in your hand wears your statuses (Drayton, Dec 23 2026: runs should look different from each other; "starts
## pretty quiet and strengthens as the player has more pips of that status"). A pip is a node learned in a status's cluster on
## the skill tree, 7 in each. Your two strongest statuses show. It follows the tree, not the gear: the gem has its own
## look. The swing trail and the hit slash keep their own colours, which already mean something. notes/weapons.md.
## Weapon3D makes one each time it builds the weapon. No class_name on purpose (preload it).

const COAT := preload("res://shaders/weapon/weapon_looks.gdshader")
const MOST := 2                    # statuses showing at once
const LAYERS := 14                 # copies standing off the metal at full strength (flames, drips)
const HEIGHT := 8.0                # the furthest one's `layer` in the shader
const FLAME_STEP := 0.0085         # m it stands off for each 1 of that
const DRIP_STEP := -0.0106
const ALL_OVER := ["maul", "spear"]    # no long edge to follow: patches over the whole head
const SHARDS := 11
const SHARDS_FROM := 0.3
const C_ICE := Color(0.66, 0.86, 1.0)
const C_CRYSTAL := Color(0.68, 0.42, 1.0)
const MOTES := {                   # what falls or floats off it: [FX shape, size, colour, gravity up]
	"burn": [0, 0.012, Color(1.0, 0.62, 0.2), 0.45],
	"poison": [1, 0.012, Color(0.55, 0.9, 0.25), -0.7],
	"chill": [1, 0.016, Color(0.82, 0.94, 1.0), -0.12],
	"blood": [1, 0.012, Color(1.0, 0.45, 0.8), -0.45],
}
## A learned Fusion blends its two statuses on the weapon (Drayton, Dec 23 2026: "let's do fusions"): what its arcs, its
## shards and its extra motes look like, where it has any (`burn`: lower flames, so the rest shows; `leap`: arcs that
## jump further off it; `more`: that many times the arcs; `quiet`: a status whose own motes it does without). The rest is the shader's, a uniform by the Fusion's name.
const FUSED := {
	"steam_burst": {"motes": [1, 0.045, Color(0.92, 0.95, 1.0), 0.75], "quiet": "burn"},
	"firestorm": {"burn": 0.6, "leap": 1.9, "arcs": [Color(1.0, 0.36, 0.04), Color(1.0, 0.96, 0.66)], "motes": [0, 0.016, Color(1.0, 0.55, 0.12), 0.5]},
	"melting_point": {"burn": 0.45, "shards": Color(1.0, 0.46, 0.12), "motes": [1, 0.012, Color(1.0, 0.55, 0.15), -1.4]},
	"boiling_blood": {"burn": 0.45, "motes": [1, 0.030, Color(1.0, 0.72, 0.74, 0.8), 0.6]},
	"numbing_venom": {"shards": Color(0.36, 0.86, 0.62), "hang": true},
	"galvanic": {"arcs": [Color(0.25, 0.80, 0.08), Color(0.86, 1.0, 0.55)]},
	"weak_point": {"shards": Color(0.62, 0.90, 0.30)},
	"superconductor": {"arcs": [Color(0.10, 0.50, 1.0), Color(0.90, 0.98, 1.0)], "more": 2.0, "shards": Color(0.30, 0.75, 1.0)},
	"winter_heart": {"shards": Color(1.0, 0.66, 0.88)},
	"lightning_rod": {"arcs": [Color(0.62, 0.32, 1.0), Color(0.97, 0.92, 1.0)], "rod": true},
	"blood_circuit": {"arcs": [Color(1.0, 0.22, 0.62), Color(1.0, 0.84, 0.94)]},
	"open_vein": {"shards": Color(1.0, 0.24, 0.50), "motes": [1, 0.018, Color(1.0, 0.30, 0.62), -1.6]},
}
const DEV_FUSED := 4               # F1 > Skills: a Fusion without its statuses shows them at this many nodes
const MOTES_FROM := 0.4            # a quiet look sheds nothing at rest

static var _verts := {}            # mesh -> [vertices, normals]
static var _outs := {}             # mesh -> _edge_out

var fused := ""                   # the Fusion of the two showing, once learned
var look := {}                     # status -> strength (0..1) of the ones showing
var _swing: Array = []             # the thicker motes a swing throws off
var _fires: Array = []             # the coats that burn (White Heat)
var _white := 0.0


## status -> how much of its cluster is learned (0..1), the strongest MOST only; the earlier learned on a tie.
static func wanted() -> Dictionary:
	var n := {}
	var most := {}
	if Game.tree != null:
		for st: String in Game.tree.STATUS:
			most[st] = (Game.tree.clusters[st] as Array).size()
		for id: String in Game.skills:
			var st: String = Game.tree.nodes[id].region if Game.tree.nodes.has(id) else ""
			if most.has(st):
				n[st] = int(n.get(st, 0)) + 1
	if Game.sandbox or Game.dev_run:
		for st: String in Game.dev_looks:             # F1 > Effects
			n[st] = int(Game.dev_looks[st])
		for st: String in _pair(Game.dev_perks):
			n[st] = maxi(int(n.get(st, 0)), DEV_FUSED)
	var ids: Array = n.keys().filter(func(st): return n[st] > 0)
	var out := {}
	for st: String in _pair(Game.perks if Game.dev_perks.is_empty() else Game.perks.merged(Game.dev_perks), n):      # a Fusion's two come first
		if n.get(st, 0) > 0:
			ids.erase(st)
			out[st] = clampf(float(n[st]) / float(most.get(st, 7)), 0.0, 1.0)
	while out.size() < MOST and not ids.is_empty():
		var best: String = ids[0]
		for st: String in ids:
			if n[st] > n[best]:
				best = st
		ids.erase(best)
		out[best] = clampf(float(n[best]) / float(most.get(best, 7)), 0.0, 1.0)
	return out


## The two statuses of a Fusion among `perks`, the one with the most nodes (`n`) in them; [] without one.
static func _pair(perks: Dictionary, n: Dictionary = {}) -> Array:
	var best: Array = []
	var most := -1
	if Game.tree != null and not perks.is_empty():
		var T: Script = Game.tree.get_script()
		for key: String in T.FUSIONS:
			if perks.has(T.perk_id(T.FUSIONS[key][0])) and Game.perk(T.perk_id(T.FUSIONS[key][0])):
				var two: Array = Array(key.split("+"))
				var sum := int(n.get(two[0], 0)) + int(n.get(two[1], 0))
				if sum > most:
					most = sum
					best = two
	return best


## The learned Fusion of the two statuses in `on`, else "".
static func fusion_of(on: Dictionary) -> String:
	if on.size() < 2 or Game.tree == null:
		return ""
	var T: Script = Game.tree.get_script()
	var f: Array = T.fusion_of(on.keys()[0], on.keys()[1])
	var id: String = T.perk_id(f[0]) if not f.is_empty() else ""
	return id if id != "" and Game.perk(id) else ""


## Puts `want` on the assembled weapon: `head` and `shaft` its two models, `a` and `b` the ends of its edge.
func dress(head: Node3D, head_type: String, shaft: Node3D, a: Node3D, b: Node3D, want: Dictionary) -> void:
	look = want
	fused = fusion_of(look)
	if look.is_empty() or a == null or b == null:
		return
	for part: Node3D in [shaft, head]:
		for mi: MeshInstance3D in _parts(part):
			_coat(mi, part == shaft, head_type in ALL_OVER, a, b, 0)
			if part == shaft:
				continue
			for st: String in ["burn", "poison"]:
				for i in ceili(LAYERS * _strength(st)):
					_coat(mi, false, head_type in ALL_OVER, a, b, i + 1, st)
			if look.has("charge"):
				_arcs(mi, _parts(part).size())
			for st: String in ["chill", "crit"]:
				if look.has(st):
					_shards(mi, st)
	for st: String in look:
		if MOTES.has(st) and FUSED.get(fused, {}).get("quiet", "") != st:
			_motes(head, look[st], MOTES[st])
	if FUSED.get(fused, {}).has("motes"):
		_motes(head, maxf(_both(), MOTES_FROM), FUSED[fused].motes)


func _strength(st: String) -> float:
	return float(look.get(st, 0.0)) * (FUSED.get(fused, {}).get("burn", 1.0) if st == "burn" else 1.0)


## How strong the Fusion shows: as strong as the weaker of its two.
func _both() -> float:
	return look.values().min()


## While the blade is cutting: it throws off more.
func set_swinging(on: bool) -> void:
	for p: CPUParticles3D in _swing:
		p.emitting = on


## White Heat: its flames burn white (0..1).
func set_white(k: float) -> void:
	if k == _white:
		return
	_white = k
	for m: ShaderMaterial in _fires:
		m.set_shader_parameter("white", k)


## The model's own meshes, without its outline (Outline) or a set gem.
func _parts(n: Node3D) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(m):
		return m.visible and m.mesh is ArrayMesh and m.name != Outline.NODE_NAME and m.has_meta("weapon_part"))


func _coat(mi: MeshInstance3D, is_haft: bool, all_over: bool, a: Node3D, b: Node3D, layer: int, only: String = "") -> void:
	var m := ShaderMaterial.new()
	m.shader = COAT
	for st: String in look:
		if st != "charge" and (only == "" or only == st):
			m.set_shader_parameter(st, _strength(st))
	if fused != "":
		m.set_shader_parameter(fused, 0.4 + 0.6 * _both())
	var size := _size_of(mi)
	var inv := mi.global_transform.affine_inverse()
	var box := mi.mesh.get_aabb()
	m.set_shader_parameter("siphon_color", Vector3(EnemyStatus.C_SIPHON.r, EnemyStatus.C_SIPHON.g, EnemyStatus.C_SIPHON.b))
	m.set_shader_parameter("size", size)
	var ea := inv * a.global_position * size
	var eb := inv * b.global_position * size
	m.set_shader_parameter("edge_a", ea)
	m.set_shader_parameter("edge_b", eb)
	m.set_shader_parameter("edge_out", 0.0 if is_haft or all_over else _edge_out(mi, size, ea, eb))
	m.set_shader_parameter("all_over", all_over)
	m.set_shader_parameter("haft", is_haft)
	m.set_shader_parameter("low", box.position.y * size.y)
	m.set_shader_parameter("high", box.end.y * size.y)
	m.set_shader_parameter("layer", layer * HEIGHT / LAYERS)
	m.set_shader_parameter("rise", DRIP_STEP if only == "poison" else FLAME_STEP)
	if (only == "" or only == "burn") and look.has("burn"):
		_fires.append(m)
	m.render_priority = 1 + layer
	var c := MeshInstance3D.new()
	c.mesh = mi.mesh
	c.material_override = m
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(c)


## A part's own stretch (the sickle's head, a long haft), without the weapon's size in the hand.
func _size_of(mi: MeshInstance3D) -> Vector3:
	var s := Vector3.ONE
	var n: Node = mi
	while n is Node3D and n != get_parent():
		s *= (n as Node3D).scale
		n = n.get_parent()
	return s


## How far from the line between the edge's ends the metal starts (its nearest twentieth).
static func _edge_out(mi: MeshInstance3D, size: Vector3, a: Vector3, b: Vector3) -> float:
	if not _outs.has(mi.mesh):
		var far := PackedFloat32Array()
		for v: Vector3 in _surface(mi)[0]:
			far.append((v * size).distance_to(Geometry3D.get_closest_point_to_segment(v * size, a, b)))
		far.sort()
		_outs[mi.mesh] = far[far.size() / 20]
	return _outs[mi.mesh]


static func _surface(mi: MeshInstance3D) -> Array:
	if not _verts.has(mi.mesh):
		var arr := mi.mesh.surface_get_arrays(0)
		_verts[mi.mesh] = [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL]]
	return _verts[mi.mesh]


## Ice or crystal growing out of the head: the same spots every time, so each pip adds to what was there.
func _shards(mi: MeshInstance3D, st: String) -> void:
	var k := clampf((float(look[st]) - SHARDS_FROM) / (1.0 - SHARDS_FROM), 0.0, 1.0)
	var col: Color = FUSED.get(fused, {}).get("shards", C_ICE if st == "chill" else C_CRYSTAL)
	var up := -1.0 if FUSED.get(fused, {}).has("hang") else 1.0        # Numbing Venom: icicles
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.2
	mat.emission_enabled = true
	mat.emission = col * 0.35
	var at: Array = _surface(mi)
	var size := _size_of(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 if st == "chill" else 23
	for i in roundi(SHARDS * k):
		var v := rng.randi_range(0, at[0].size() - 1)
		var h := rng.randf_range(0.014, 0.034) * lerpf(0.6, 1.0, k)
		var out: Vector3 = (at[1][v] + Vector3(rng.randf_range(-0.4, 0.4), 0.35 if up > 0.0 else -1.6, rng.randf_range(-0.4, 0.4))).normalized()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.height = h
		cone.bottom_radius = h * 0.22
		cone.radial_segments = 5
		cone.rings = 1
		cone.material = mat
		var s := MeshInstance3D.new()
		s.mesh = cone
		s.transform = Transform3D(Basis.from_scale(Vector3.ONE / size) * Basis(Quaternion(Vector3.UP, out)), at[0][v] + out * h * 0.35 / size)
		mi.add_child(s)


func _arcs(mi: MeshInstance3D, parts: int) -> void:
	var a := Arcs.new()
	a.points = _surface(mi)[0]
	a.k = look.charge
	a.more = FUSED.get(fused, {}).get("more", 1.0)
	a.cols = FUSED.get(fused, {}).get("arcs", a.cols)
	a.leap = FUSED.get(fused, {}).get("leap", 1.0)
	a.rod = FUSED.get(fused, {}).has("rod")
	a.share = 1.0 / parts
	a.size = _size_of(mi)
	mi.add_child(a)


## `kind`: a row of MOTES.
func _motes(head: Node3D, k: float, kind: Array) -> void:
	for swing: bool in [false, true]:
		if not swing and k < MOTES_FROM:
			continue
		var p := CPUParticles3D.new()
		p.amount = maxi(roundi((55.0 if swing else 14.0) * k), 3)
		p.lifetime = 0.7
		p.local_coords = false                       # left behind in the air
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.05, 0.05, 0.01)
		p.direction = Vector3.UP
		p.spread = 25.0
		p.initial_velocity_min = 0.02
		p.initial_velocity_max = 0.12
		p.gravity = Vector3(0.0, kind[3], 0.0)
		p.color = kind[2]
		FX.shape(p, kind[0], kind[1])
		p.position = Vector3(0.0, 0.05, 0.0)
		p.emitting = not swing
		head.add_child(p)
		if swing:
			_swing.append(p)


## Shock: jagged arcs between points of the head, redrawn a dozen times a second. The first pip only spits one now and then.
class Arcs extends MeshInstance3D:
	const EVERY := 0.08
	const STEPS := 7
	var points: PackedVector3Array
	var k := 1.0
	var cols: Array = [Color(0.95, 0.66, 0.12), Color(1.0, 0.98, 0.80)]      # their glow and their core
	var more := 1.0
	var leap := 1.0            # how far they bow out from it
	var rod := false           # Lightning Rod: now and then one stands straight up off the top
	var share := 1.0           # of the arcs, when the head is several meshes
	var size := Vector3.ONE
	var _t := 0.0
	var _rng := RandomNumberGenerator.new()
	static var _mat: StandardMaterial3D

	func _ready() -> void:
		if _mat == null:
			_mat = StandardMaterial3D.new()
			_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_mat.vertex_color_use_as_albedo = true
			_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_mat.no_depth_test = true
		mesh = ImmediateMesh.new()
		material_override = _mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_draw_arcs()

	func _process(delta: float) -> void:
		_t += delta
		if _t >= EVERY:
			_t = 0.0
			_draw_arcs()

	func _draw_arcs() -> void:
		var im: ImmediateMesh = mesh
		im.clear_surfaces()
		var want := k * 7.0 * share * more
		var n := int(want) + int(_rng.randf() < want - int(want))
		if n == 0 or points.is_empty():
			return
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in n:
			var a := points[_rng.randi_range(0, points.size() - 1)] * size
			var b := points[_rng.randi_range(0, points.size() - 1)] * size
			b = a + (b - a).limit_length(lerpf(0.06, 0.2, k))
			var bulge := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 1), _rng.randf_range(-1, 1)) * 0.035 * leap
			if rod and i == 0 and _rng.randf() < 0.45:
				for v in points:
					if v.y * size.y > a.y:
						a = v * size
				b = a + Vector3(_rng.randf_range(-0.03, 0.03), 0.20, _rng.randf_range(-0.03, 0.03))
				bulge *= 0.4
			var prev := a
			for j in range(1, STEPS + 1):
				var u := float(j) / STEPS
				var q := a.lerp(b, u) + bulge * sin(u * PI)
				if j < STEPS:
					q += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.011
				_line(im, prev, q, 0.0030, cols[0])
				_line(im, prev, q, 0.0013, cols[1])
				prev = q
		im.surface_end()

	func _line(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, c: Color) -> void:
		var side := (b - a).cross(Vector3(0.3, 0.1, 1.0)).normalized() * w
		for s: Vector3 in [side, (b - a).cross(side).normalized() * w]:
			for v: Vector3 in [a - s, a + s, b + s, a - s, b + s, b - s]:
				im.surface_set_color(c)
				im.surface_add_vertex(v / size)
