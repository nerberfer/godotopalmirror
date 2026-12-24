class_name GeodeRing
extends Node3D
## The look of the Geodeback's rings (Drayton, Dec 21 2026: they "should get a redesign to match the enemy better"; they
## were flat lavender bands and pale plain spikes): its own shell stone and amethyst, coming out of the floor or whirling
## round it. Only the look: Shockwave and ShellBurst own the speed, reach, hit and dodge, and tell it where the ring is.
##   LOW   the floor cracks like its shell, magenta light in the seams, and heaves up in slabs and small points as the
##         ring passes under them, knee high: jump it. Used by the Stomp (floor enemy and boss) and the shell phase.
##   HIGH  a halo of its crystals and slivers of shell, whirling at head height with streaks of light between: duck it.
##   WALL  a curtain of its magenta light taller than you (DashVeil, the look of every dash-through attack) standing on crystals
##         and slabs of floor bursting up waist high, row after row: dash through it. They used to be as tall as the wall.
## LOW and WALL pieces stand still where they broke through: rows of them ROW apart rise as the ring reaches them and sink
## behind it. While a wind-up holds the ring (`show_held`) one row stands at its radius; `show_at` sends it on from there.
## Pieces: assets/models/fx/geode_ring.glb (tools/models/geodeback_fx.py). LOW can wear another boss's materials (`wear`):
## the Scarab Queen's slam ring is sandstone, lapis and gold (SunTell.SKIN).

enum Kind { LOW, HIGH, WALL }

const PIECES := preload("res://assets/models/fx/geode_ring.glb")
const TINT := Color(1.0, 0.45, 0.82)                       # its magenta heart (PlateShell.HEART)
const HIGH_Y := 1.6                                        # ShellBurst.HIGH_Y
const WALL_H := 2.4                                        # ShellBurst.WALL_H
const ROW := {Kind.LOW: 0.55, Kind.WALL: 0.6}              # m from one row to the next
const GAP := {Kind.LOW: 0.52, Kind.WALL: 0.55}             # m between the pieces of a row
const AHEAD := {Kind.LOW: 0.35, Kind.WALL: 0.45}           # a row starts to rise this far before the ring,
const BEHIND := {Kind.LOW: 0.85, Kind.WALL: 0.75}          # and is gone this far behind it
const SIDES := 72                                          # flat pieces round the curtain
const HALO := 48                                           # shards round the halo at its widest

static var _meshes := {}                                   # glb -> {piece name -> its mesh with the game's outline}
var pieces := PIECES
var tint := TINT
var hot := Color(1.0, 0.75, 0.95)                          # the cracks at their brightest
var deep := Color(0.85, 0.5, 0.85)                         # ...and what the tint cools by

var arc := PI                     # LOW: only this far round each side of +Z (OpalWave)
var points := 0.4                 # LOW: how many of its pieces are points, not slabs (the Sporemother's thorn wave: all)...
var tall := 1.0                   # ...and how much bigger they stand
var kind := Kind.LOW
var reach := 9.0                  # how far the ring runs
var anchor := 0.5                 # the radius of the first row: where a wind-up held it
var spin := 0.0                   # HIGH: how far round it has whirled
var _sets := {}                   # piece name -> MultiMesh
var _rows: Array = []             # LOW, WALL: [radius, [[angle, piece, size, lean, turn, lag], ...]]
var _halo: Array = []             # HIGH: [angle, piece, size, height, tumble, shows from this many shards]
var _floor_mat: ShaderMaterial    # LOW, WALL: the cracks in the floor
var _light: MeshInstance3D        # HIGH: the light between the pieces
var _light_mat: ShaderMaterial
var _veil: ShaderMaterial         # WALL: its curtain
var _curtain: MeshInstance3D
var _torn_t := -1.0               # s since you dashed through it, at this bearing
var _torn_a := 0.0
var _rim := Vector3(0, 0, 1000)
var eta := 99.0                   # WALL: seconds until it reaches you (ShellBurst)

## The floor breaking: cracks between cells, in pixels, bright under the ring and cooling behind it.
const CRACKS := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.45, 0.82);
uniform vec3 hot = vec3(1.0, 0.75, 0.95);
uniform vec3 deep = vec3(0.85, 0.5, 0.85);
uniform float r = 1.0;
uniform float inner = 0.0;       // the cracks reach back no nearer the middle than this
uniform float trail = 1.6;       // metres they take to cool
uniform float power = 1.0;
uniform float arc = 4.0;         // rad each side of +z
uniform float fill = 0.0;        // light on the whole floor it has passed (LiveFloor: all of it will hurt)
uniform vec3 rim = vec3(0.0, 0.0, 1000.0);      // where the floor ends: middle, radius (BossIsland)
varying vec2 at;
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
void vertex() { at = VERTEX.xz; }
void fragment() {
	vec2 p = (floor(at * 20.0) + 0.5) / 20.0;
	vec2 g = floor(p * 1.7), f = fract(p * 1.7);
	float a = 9.0, b = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		float d = length(o + h2(g + o) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	float edge = b - a;
	float d = length(p) + (h2(g).x - 0.5) * 0.35;           // the front runs ahead along some cells
	float back = (r - d) / trail;                           // 0 at the ring .. 1 cold
	float on = step(inner, d) * step(0.0, back + 0.12) * (1.0 - smoothstep(0.0, 1.0, back));
	float seam = 1.0 - step(0.03 + 0.07 * on, edge);
	float front = 1.0 - smoothstep(0.0, 0.42, abs(length(p) - r));
	float v = seam * on * 0.8 + front * (0.12 + 0.6 * seam) + fill * step(d, r);
	v = floor(v * 5.0 + 0.5) / 5.0;
	ALBEDO = mix(tint * deep, hot, clamp(v * 2.0 - 1.4, 0.0, 0.7));
	v *= 1.0 - smoothstep(arc - 0.12, arc, abs(atan(at.x, at.y)));
	if (distance(p, rim.xy) > rim.z) {
		v = 0.0;
	}
	ALPHA = clamp(v * power, 0.0, 1.0);
}
"""

## The light between the halo's pieces: streaks whipping round its line.
const LIGHT := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.45, 0.82);
uniform float power = 0.5;
uniform float cols = 90.0;
uniform float turn = 0.0;
float rnd(float x) { return fract(sin(x * 91.7) * 4375.5); }
void fragment() {
	float h = 1.0 - UV.y * 2.0;                             // 0 at the foot, 1 at the top (a cylinder's side has half the UVs)
	float row = floor(h * 9.0);
	float mid = 1.0 - abs(row - 4.0) / 4.5;
	float u = floor(UV.x * cols) / cols;
	float s = fract(u * (5.0 + floor(rnd(row) * 4.0)) + turn * (0.6 + 0.5 * rnd(row + 5.0)) + rnd(row + 2.0));
	float streak = smoothstep(0.35, 1.0, s) * mid;
	float core = step(3.5, row) * step(row, 4.5);
	float v = floor((streak + 0.55 * core) * 5.0) / 5.0;
	ALBEDO = mix(tint, vec3(1.0, 0.85, 0.97), core * 0.5);
	ALPHA = clamp(v * power, 0.0, 1.0);
}
"""


## Call before adding it to the tree. from: where its first row stands (LOW, WALL).
func setup(k: Kind, run: float, from: float) -> void:
	kind = k
	reach = run
	anchor = from


## Other materials for a LOW ring (SunTell.SKIN: pieces, tint, hot, deep). Call before adding it to the tree.
func wear(skin: Dictionary) -> void:
	pieces = skin.pieces
	tint = skin.tint
	hot = skin.hot
	deep = skin.deep


## The meshes of a glb of pieces, by name, with the game's outline.
static func meshes_of(glb: PackedScene) -> Dictionary:
	if not _meshes.has(glb):
		var found := {}
		var inst := glb.instantiate()
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			found[String(mi.name)] = Outline.mesh_with_outline((mi as MeshInstance3D).mesh)
		inst.free()
		_meshes[glb] = found
	return _meshes[glb]


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11                                            # (the same ring every time: a wind-up and its ring match)
	if kind == Kind.HIGH:
		_plan_halo(rng)
	else:
		_plan_rows(rng)
		_make_floor()
	if kind == Kind.HIGH:
		_make_light()
	elif kind == Kind.WALL:
		_veil = DashVeil.make(Color(0.34, 0.05, 0.28), tint, WALL_H)
		_curtain = MeshInstance3D.new()
		_curtain.mesh = ImmediateMesh.new()
		_curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_curtain)


func _plan_rows(rng: RandomNumberGenerator) -> void:
	var most := {}
	var r := anchor
	while r < reach:
		var n := maxi(int(TAU * r / float(GAP[kind])), 6)
		var row := []
		for i in n:
			var piece := "SlabA"
			var crystal := rng.randf() < points if kind == Kind.LOW else i % 4 != 2      # (WALL: no gap in the crystals to aim for)
			if crystal:
				piece = "PointA" if rng.randf() < 0.5 else "PointB"
			else:
				piece = ["SlabA", "SlabB", "SlabC"][rng.randi() % 3]
			var size: float
			if kind == Kind.LOW:
				size = rng.randf_range(0.42, 0.62) * tall if crystal else rng.randf_range(0.45, 0.65)
			else:
				size = WALL_H * rng.randf_range(0.28, 0.45) if crystal else rng.randf_range(0.8, 1.15)
			row.append([(i + rng.randf_range(-0.3, 0.3)) / n * TAU, piece, size, rng.randf_range(0.15, 0.6),
					rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, 0.22)])
		row = row.filter(func(q: Array) -> bool: return absf(wrapf(float(q[0]), -PI, PI)) <= arc)
		_rows.append([r, row])
		r += float(ROW[kind])
	# a few rows are up at once: room for the widest of them
	var up := int(ceilf((float(AHEAD[kind]) + float(BEHIND[kind])) / float(ROW[kind]))) + 1
	for i in _rows.size():
		var sum := {}
		for j in range(i, mini(i + up, _rows.size())):
			for q in _rows[j][1]:
				sum[q[1]] = int(sum.get(q[1], 0)) + 1
		for nm in sum:
			most[nm] = maxi(int(most.get(nm, 0)), int(sum[nm]))
	for nm in most:
		_add_set(nm, most[nm])


func _plan_halo(rng: RandomNumberGenerator) -> void:
	var count := {}
	for i in HALO:
		var piece: String = "Shard" if i % 4 != 3 else ["SlabA", "SlabB", "SlabC"][rng.randi() % 3]
		count[piece] = int(count.get(piece, 0)) + 1
		var order := (i * 29) % HALO                         # which of them show first: spread evenly round it
		_halo.append([(order + rng.randf_range(-0.25, 0.25)) / HALO * TAU, piece,
				rng.randf_range(0.75, 1.15) if piece == "Shard" else rng.randf_range(0.26, 0.4),
				rng.randf_range(-0.1, 0.1), rng.randf() * TAU, i])
	for nm in count:
		_add_set(nm, count[nm])


func _add_set(nm: String, n: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = meshes_of(pieces)[nm]
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-reach - 1, -1, -reach - 1), Vector3(2 * reach + 2, 5, 2 * reach + 2))
	add_child(mi)
	_sets[nm] = mm


func _floor_ends() -> void:
	_rim = rim_of(self)
	if _floor_mat:
		_floor_mat.set_shader_parameter("rim", _rim)


func _make_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0 * (reach + 0.6)
	_floor_mat = _shader(CRACKS)
	_floor_mat.set_shader_parameter("tint", tint)
	_floor_mat.set_shader_parameter("hot", Vector3(hot.r, hot.g, hot.b))
	_floor_mat.set_shader_parameter("deep", Vector3(deep.r, deep.g, deep.b))
	_floor_mat.set_shader_parameter("arc", arc if arc < PI else 4.0)
	plane.material = _floor_mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_light() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 48
	cyl.rings = 1
	_light_mat = _shader(LIGHT)
	cyl.material = _light_mat
	_light = MeshInstance3D.new()
	_light.mesh = cyl
	_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_light)


static var _shaders := {}

static func _shader(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	m.set_shader_parameter("tint", TINT)
	return m


## The wind-up: the ring stands at radius r, `up` (0 .. 1) of the way out; HIGH gathers from the floor to its line.
func show_held(r: float, up: float) -> void:
	if kind == Kind.HIGH:
		_draw_halo(r, up, 1.0)
		return
	_floor_ends()
	var used := {}
	for q in _rows[0][1]:
		# (some lag behind, and it all trembles as it strains)
		var h := up * lerpf(1.0 - float(q[5]) * 2.5, 1.0, up)
		_place(q, r, h, sin(Time.get_ticks_msec() * 0.03 + float(q[0]) * 9.0) * 0.03 * up, used)
	_show(used)
	_floor_mat.set_shader_parameter("r", r)
	_floor_mat.set_shader_parameter("inner", maxf(r - 0.9, 0.0))
	_floor_mat.set_shader_parameter("power", 0.4 + 0.6 * up)
	_draw_curtain(r, up)


## The ring on its way: at radius r.
func show_at(r: float) -> void:
	var left := 1.0 - smoothstep(0.8, 1.0, r / reach)        # it dies down over the last of its run
	if kind == Kind.HIGH:
		_draw_halo(r, 1.0, left)
		return
	_floor_ends()
	var used := {}
	for row in _rows:
		var past: float = maxf(r, anchor) - float(row[0])                  # < 0 still ahead of the ring
		if past < -float(AHEAD[kind]) or past > float(BEHIND[kind]):
			continue
		for q in row[1]:
			# (some start late, but all are up as the ring gets there: a wind-up's row is, when it is let go)
			var h := smoothstep(float(q[5]) - float(AHEAD[kind]), 0.0, past) * (1.0 - smoothstep(0.25, float(BEHIND[kind]), past))
			_place(q, minf(float(row[0]), r), h * left, 0.0, used)       # (a wall drawn in for the push starts from there)
	_show(used)
	_floor_mat.set_shader_parameter("r", r)
	_floor_mat.set_shader_parameter("inner", 0.0)
	_floor_mat.set_shader_parameter("power", left)
	_draw_curtain(r, left)


## One piece of a row, h (0 .. 1) of the way out of the floor: a slab tips outward as it is heaved up, a crystal grows.
func _place(q: Array, r: float, h: float, shiver: float, used: Dictionary) -> void:
	if h <= 0.02:
		return
	var a := float(q[0])
	var out := Vector3(sin(a), 0.0, cos(a))
	if Vector2(out.x * r - _rim.x, out.z * r - _rim.y).length() > _rim.z:
		return
	var side := Vector3.UP.cross(out)
	var slab := String(q[1]).begins_with("Slab")
	var size := float(q[2])
	var lean := float(q[3]) * (1.0 if slab else (0.7 if kind == Kind.LOW else 0.35))
	var b := Basis(side, Vector3.UP, out)
	b = Basis(side, lean * h + shiver) * Basis(Vector3.UP, float(q[4])) * b
	var wide := size if kind == Kind.LOW or slab else size * 0.62
	var pos := out * r
	if slab:
		pos += Vector3.DOWN * size * 0.95 * (1.0 - h)          # pushed up whole, out of the floor
		b = b.scaled_local(Vector3.ONE * size)
	else:
		pos += Vector3.DOWN * 0.05
		b = b.scaled_local(Vector3(wide * (0.4 + 0.6 * h), size * h, wide * (0.4 + 0.6 * h)))
	_put(String(q[1]), Transform3D(b, pos), used)


func _draw_halo(r: float, up: float, left: float) -> void:
	var used := {}
	var want := clampf(TAU * r / 0.62, 10.0, HALO)
	for q in _halo:
		var s := clampf(want - float(q[5]), 0.0, 1.0) * left * (0.35 + 0.65 * up)
		if s <= 0.02:
			continue
		var a := float(q[0]) + spin
		var out := Vector3(sin(a), 0.0, cos(a))
		var way := Vector3.UP.cross(out)                      # the way it whirls
		var b := Basis(way, Vector3.UP, way.cross(Vector3.UP))
		b = Basis(way, spin * 2.3 + float(q[4])) * Basis(out, 0.18 * sin(float(q[4]))) * b
		var y := lerpf(0.5, HIGH_Y, smoothstep(0.0, 1.0, up * 1.3 - 0.3 * absf(sin(float(q[4]))))) + float(q[3]) * up
		var mid := Vector3(0, 0, 0) if q[1] == "Shard" else -b.y * 0.42 * float(q[2])
		_put(String(q[1]), Transform3D(b.scaled_local(Vector3.ONE * float(q[2]) * s), out * r + Vector3.UP * y + mid), used)
	_show(used)
	_light.scale = Vector3(r, 0.34, r)
	_light.position.y = HIGH_Y
	_light_mat.set_shader_parameter("cols", floorf(TAU * r * 10.0))
	_light_mat.set_shader_parameter("turn", -spin)
	_light_mat.set_shader_parameter("power", (0.4 + 0.6 * up) * left)


func _draw_curtain(r: float, up: float) -> void:
	if _curtain == null:
		return
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	var at := 0.0
	if p:
		var d := to_local(p.global_position)
		at = atan2(d.x, d.z)
	if _torn_t >= 0.0:
		_torn_t += get_physics_process_delta_time()
		DashVeil.tear(_veil, _torn_a * r, _torn_t)
	else:
		DashVeil.follow(_veil, at * r, eta)
	_veil.set_shader_parameter("solid", smoothstep(0.0, 0.3, up))
	var m := _curtain.mesh as ImmediateMesh
	m.clear_surfaces()
	if up <= 0.02:
		return
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _veil)
	for i in SIDES:
		var a := (2.0 * i / SIDES - 1.0) * PI
		var b := (2.0 * (i + 1) / SIDES - 1.0) * PI
		DashVeil.piece(m, Vector3(sin(a), 0.0, cos(a)) * r, Vector3(sin(b), 0.0, cos(b)) * r, a * r, b * r, WALL_H * up)
	m.surface_end()


## You dashed through the curtain at `at`.
func tear(at: Vector3) -> void:
	var d := to_local(at)
	_torn_a = atan2(d.x, d.z)
	_torn_t = 0.0


func _put(nm: String, xf: Transform3D, used: Dictionary) -> void:
	var i := int(used.get(nm, 0))
	var mm: MultiMesh = _sets[nm]
	if i >= mm.instance_count:
		return
	mm.set_instance_transform(i, xf)
	used[nm] = i + 1


## Where the floor ends round it, in its own space: middle x and z, radius (no island: far away).
static func rim_of(node: Node3D) -> Vector3:
	var island := BossIsland.of(node)
	if island == null:
		return Vector3(0, 0, 1000)
	var c := node.to_local(island.global_position)
	return Vector3(c.x, c.z, island.radius() - 0.3)


func _show(used: Dictionary) -> void:
	for nm in _sets:
		(_sets[nm] as MultiMesh).visible_instance_count = int(used.get(nm, 0))
