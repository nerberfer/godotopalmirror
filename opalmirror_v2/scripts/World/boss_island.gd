class_name BossIsland
extends Node3D
## Where the run ends: beyond floor 6's mirror, a round island of dark glass adrift in an opal sky, no walls, and the last boss
## on it (Drayton, Dec 23 2026: "maybe for the last floor the mirror spawns instead, gives you any final level upgrades, then
## takes you to the boss pit which has no walls?"; a pit's wall was always there to climb when the floor turned to crystal).
##   EDGE   a real drop: falling costs Dungeon.VOID_DAMAGE and puts you back (safe_spot). Bosses can't leave it: an unseen fence
##          on a layer of its own stands on it (FENCE), which their charges and rolls run into like a wall
##   RINGS  its floor is a core and two rings round it. The Opalbuster breaks them off (AbIslandBreak): warn() lights a ring's
##          seams, drop() lets it go. After that it is gone: radius() is smaller
## Built in code (shaders/world/opal_island.gdshader, opal_sky.gdshader). Its floor is at y 0 of this node.

const RINGS := [17.0, 13.0, 9.5]      # m to the edge: whole, one ring gone, both gone
const FENCE := 128                    # collision layer: only bosses are on its mask (Dungeon._spawn_boss)
const PLANKS := 14                    # its floor is this many boxes laid across each other: twice as many sides
const FENCE_TALL := 6.0
const DEEP := 14.0                    # m under the floor that you count as fallen
const PIECES := [14, 11]              # a ring is this many pieces
const FALL := 9.0                     # m/s2 they fall at
const FALL_TIME := 4.0
const EDGE_ROOM := 3.0                # m from the edge you are put back at
const SKY := preload("res://shaders/world/opal_sky.gdshader")
const GLASS := preload("res://shaders/world/opal_island.gdshader")
const DUST := Color(0.5, 0.44, 0.66)
const GLINT := Color(0.85, 0.75, 1.0)

signal shrunk

var ring := 0                         # how many rings are gone
var _rings: Array = [[], []]          # [node, way out, spin, delay] of each piece
var _mats: Array[ShaderMaterial] = []
var _falling: Array = []              # [pieces, seconds]
var _floor: StaticBody3D
var _fence: StaticBody3D
var _sky: MeshInstance3D
var _drift: Node3D                    # the broken glass adrift round it
var _heat := 0.0
var _rng := RandomNumberGenerator.new()


static func of(node: Node) -> BossIsland:
	return node.get_tree().get_first_node_in_group("BossIsland") as BossIsland if node.is_inside_tree() else null


func radius() -> float:
	return float(RINGS[ring])


## Its outline now, for the map and for finding room on it.
func outline() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 40:
		out.append(Vector2.from_angle(i * TAU / 40.0) * radius() + Vector2(global_position.x, global_position.z))
	return out


func _ready() -> void:
	add_to_group("BossIsland")
	_rng.seed = 23
	_floor = StaticBody3D.new()
	_floor.collision_layer = 1
	_floor.collision_mask = 0
	add_child(_floor)
	_fence = StaticBody3D.new()
	_fence.collision_layer = FENCE
	_fence.collision_mask = 0
	add_child(_fence)
	_solid()
	for i in 3:
		var m := ShaderMaterial.new()
		m.shader = GLASS
		m.set_shader_parameter("seams", Vector3(RINGS[2], RINGS[1], RINGS[0]))
		_mats.append(m)
	_make_core()
	for k in 2:
		_make_ring(k)
	_make_sky()
	_make_light()


func _solid() -> void:
	for c in _floor.get_children() + _fence.get_children():
		c.queue_free()
	var half := PI / (2.0 * PLANKS)                    # (one great hull let a boss's capsule fall through its middle)
	for i in PLANKS:
		var s := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0 * radius() * cos(half), 3.0, 2.0 * radius() * sin(half) + 0.02)
		s.shape = box
		_floor.add_child(s)
		s.position.y = -1.5
		s.rotation.y = i * PI / PLANKS
	var n := 32
	for i in n:
		var a := (i + 0.5) * TAU / n
		var s := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * radius() / n + 0.6, FENCE_TALL, 1.0)
		s.shape = box
		_fence.add_child(s)
		s.position = Vector3(sin(a) * (radius() + 0.5), FENCE_TALL * 0.5, cos(a) * (radius() + 0.5))
		s.rotation.y = a


# ---------------------------------------------------------------- the rings
## The seams of the ring that goes next, 0 .. 1.
func warn(heat: float) -> void:
	_heat = heat
	if ring < 2:
		_mats[ring].set_shader_parameter("warn", heat)


## It goes. Anything on it goes with it.
func drop() -> void:
	if ring >= 2:
		return
	_falling.append([_rings[ring], 0.0, _mats[ring]])
	var was := radius()
	ring += 1
	_heat = 0.0
	_solid()
	for i in 20:
		var a := i * TAU / 20.0
		var at := global_position + Vector3(cos(a), 0, sin(a)) * lerpf(radius(), was, 0.2)
		FX.debris(get_parent(), at + Vector3.UP * 0.1, GLINT, 6, 3.5, 0.16, -9.0, 0.9)
		if i % 2:
			FX.puffs(get_parent(), at, DUST, 3, 1.6, 0.4)
	Sfx.play("opal_crash")
	shrunk.emit()


func _process(delta: float) -> void:
	_drift.rotation.y += delta * 0.012
	var cam := get_viewport().get_camera_3d()
	if cam:
		_sky.global_position = cam.global_position
	if _heat > 0.0 and ring < 2:                                   # it strains before it goes
		for p: Array in _rings[ring]:
			(p[0] as Node3D).position.y = sin(Time.get_ticks_msec() * 0.05 + float(p[3]) * 40.0) * 0.02 * _heat
	for f: Array in _falling:
		f[1] += delta
		for p: Array in f[0]:
			var t := maxf(float(f[1]) - float(p[3]), 0.0)
			var n := p[0] as Node3D
			n.position = (p[1] as Vector3) * 0.9 * t + Vector3.DOWN * 0.5 * FALL * t * t
			n.basis = Basis(p[2] as Vector3, minf(t * t * 0.35, 2.4))
		if float(f[1]) > FALL_TIME:
			for p: Array in f[0]:
				(p[0] as Node3D).queue_free()
	_falling = _falling.filter(func(f): return float(f[1]) <= FALL_TIME)


## Where to put you back: on what is left, away from him and off anything standing there.
func safe_spot(from: Vector3, off: Vector3 = Vector3.INF) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.7
	var way := (from - global_position).slide(Vector3.UP)
	var a0 := atan2(way.x, way.z)
	var best := global_position + Vector3(sin(a0), 0, cos(a0)) * (radius() - EDGE_ROOM)
	var most := -INF
	for i in 16:
		var a := a0 + i * TAU / 16.0
		var at := global_position + Vector3(sin(a), 0, cos(a)) * (radius() - EDGE_ROOM)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.collision_mask = 1 | 4
		q.transform.origin = at + Vector3.UP * 1.1
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var good := -absf(wrapf(a - a0, -PI, PI))
		if off != Vector3.INF:
			good += minf(at.distance_to(off), 8.0) * 0.6
		if good > most:
			most = good
			best = at
	return best + Vector3.UP * 1.05


# ---------------------------------------------------------------- how it is made
## How far out the break between ring k and the next lies at this angle: never quite round.
func _edge(k: int, a: float) -> float:
	return float(RINGS[k]) + 0.22 * sin(a * 7.0 + k * 2.0) + 0.16 * sin(a * 17.0 + k * 5.0) + (0.25 if k == 0 else 0.0)


func _make_core() -> void:
	var rim := PackedVector2Array()
	for i in 60:
		var a := i * TAU / 60.0
		rim.append(Vector2.from_angle(a) * _edge(2, a))
	_add(_slab(rim, [[-1.6, 0.93], [-4.0, 0.66], [-7.5, 0.3]], -11.5, Vector2.ZERO), _mats[2])


func _make_ring(k: int) -> void:
	var n: int = PIECES[k]
	var cuts := []
	for i in n:
		cuts.append((i + _rng.randf_range(-0.2, 0.2)) * TAU / n)
	for i in n:
		var a: float = cuts[i]
		var b: float = cuts[(i + 1) % n] + (TAU if i == n - 1 else 0.0)
		var rim := PackedVector2Array()
		var steps := 6
		for s in steps + 1:
			var c := lerpf(a, b, float(s) / steps)
			rim.append(Vector2.from_angle(c) * _edge(k, c))
		for s in steps + 1:
			var c := lerpf(b, a, float(s) / steps)
			rim.append(Vector2.from_angle(c) * _edge(k + 1, c))
		var mid := Vector2.from_angle((a + b) * 0.5) * (float(RINGS[k]) * 0.55 + float(RINGS[k + 1]) * 0.45)
		var deep := _rng.randf_range(3.2, 5.6) - k * -1.2
		var mi := _add(_slab(rim, [[-deep * 0.3, 0.88], [-deep * 0.65, 0.55]], -deep, mid), _mats[k])
		var out := Vector3(mid.x, 0, mid.y).normalized()
		_rings[k].append([mi, out, Vector3.UP.cross(out).rotated(Vector3.UP, _rng.randf_range(-0.6, 0.6)).normalized(), _rng.randf_range(0.0, 0.55)])


func _add(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	return mi


## A piece of it: a flat top of this outline, and rock under it, drawn in to a point.
func _slab(rim: PackedVector2Array, layers: Array, tip: float, mid: Vector2) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tris := Geometry2D.triangulate_polygon(rim)
	for i in range(0, tris.size(), 3):
		var t := [rim[tris[i]], rim[tris[i + 1]], rim[tris[i + 2]]]
		_tri(st, Vector3(t[0].x, 0, t[0].y), Vector3(t[1].x, 0, t[1].y), Vector3(t[2].x, 0, t[2].y), Vector3.UP)
	var rows := []
	for l: Array in [[0.0, 1.0]] + layers:
		var row := []
		for v in rim:
			var j := 0.0 if float(l[0]) == 0.0 else _rng.randf_range(-0.35, 0.35)
			var w := mid + (v - mid) * (float(l[1]) + j * 0.12)
			row.append(Vector3(w.x, float(l[0]) + j, w.y))
		rows.append(row)
	var c := Vector3(mid.x, tip, mid.y)
	var n := rim.size()
	for i in n:
		var i2 := (i + 1) % n
		for r in rows.size() - 1:
			var p: Vector3 = rows[r][i]
			var q: Vector3 = rows[r][i2]
			var p2: Vector3 = rows[r + 1][i]
			var q2: Vector3 = rows[r + 1][i2]
			var out := (p + q) * 0.5 - Vector3(mid.x, (p.y + p2.y) * 0.5 + 0.3, mid.y)
			_tri(st, p, q, p2, out)
			_tri(st, q, q2, p2, out)
		var e: Vector3 = rows[-1][i]
		var e2: Vector3 = rows[-1][i2]
		_tri(st, e, e2, c, (e + e2) * 0.5 - Vector3(mid.x, e.y + 1.0, mid.y))
	st.generate_normals()
	return st.commit()


## Wound so that it faces along `out`.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var flip := (b - a).cross(c - a).dot(out) > 0.0
	for v: Vector3 in ([a, c, b] if flip else [a, b, c]):
		st.add_vertex(v)


func _make_sky() -> void:
	var s := SphereMesh.new()
	s.radius = 220.0
	s.height = 440.0
	s.radial_segments = 24
	s.rings = 12
	var m := ShaderMaterial.new()
	m.shader = SKY
	m.render_priority = -100
	_sky = _add(s, m)
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# shards of the same glass, a long way off
	_drift = Node3D.new()
	add_child(_drift)
	for i in 34:
		var rim := PackedVector2Array()
		var n := _rng.randi_range(4, 6)
		var size := _rng.randf_range(0.8, 4.5)
		for j in n:
			rim.append(Vector2.from_angle(j * TAU / n + _rng.randf_range(-0.3, 0.3)) * size * _rng.randf_range(0.6, 1.0))
		var mi := MeshInstance3D.new()
		mi.mesh = _slab(rim, [[-size * 0.4, 0.7]], -size * _rng.randf_range(0.8, 1.8), Vector2.ZERO)
		mi.material_override = _mats[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_drift.add_child(mi)
		var a := _rng.randf() * TAU
		mi.position = Vector3(cos(a), 0, sin(a)) * _rng.randf_range(34.0, 85.0) + Vector3.UP * _rng.randf_range(-26.0, 20.0)
		mi.rotation = Vector3(_rng.randf_range(-0.5, 0.5), a, _rng.randf_range(-0.5, 0.5))


func _make_light() -> void:
	for l: Array in [[Color(0.86, 0.8, 1.0), 0.85, Vector3(-52, 35, 0), true], [Color(0.45, 0.8, 0.9), 0.35, Vector3(-20, 205, 0), false]]:
		var d := DirectionalLight3D.new()
		d.light_color = l[0]
		d.light_energy = l[1]
		d.rotation_degrees = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 45.0
		add_child(d)


## The air out here: no fog, and light from every side.
func air(env: Environment) -> void:
	env.fog_enabled = false
	env.ambient_light_color = Color(0.62, 0.56, 0.86)
	env.ambient_light_energy = 0.55
	env.background_color = Color(0.03, 0.02, 0.07)
