extends Node3D
## A cut: what a strike, a dash or a thrown body leaves in the world once it is on its way (Reflections, notes/reflections.md).
## An arc of blade that flies where you aimed, or a ring that rolls out from where it began. It hits each enemy once, skims along a
## floor it comes down on, stops at walls, and never makes another cut. With Still Life it then hangs where it ended, and cuts whoever touches it.
## No class_name: Reflections preloads it.

const SHADER := preload("res://shaders/skills/blade_cut.gdshader")
const STEEL := Color(0.72, 0.88, 1.0)
const HALF := 1.35               # m either side of the middle of an arc
const BULGE := 0.75
const BOW := 0.5                 # m it arches across the way it flies, so from behind it is a crescent and not a line
const SLICES := 14
const RING_SLICES := 56
const STEEP := 0.7
const REACH_UP := 0.9            # a cut catches bodies this far above or below its line
const DEEP := 0.6                # m before and behind it that a hanging one still cuts: a blade's depth
const FLOOR := 0.65              # a surface this level is a floor...
const DIVE := 0.85               # ...and a cut going down steeper than this ends in it
const SKIM := 0.4                # m above it that it goes on
const FADE := 0.25               # the last share of the way it fades over

static var _arc: ArrayMesh
static var _ring: ArrayMesh

var by: RefCounted               # Reflections: what it does to whoever it meets
var ring := false
var dir := Vector3.FORWARD
var side := Vector3.RIGHT        # the blade's line, across the way it flies
var half := HALF
var from_r := 0.0                # a ring starts this far out
var reach := 10.0
var speed := 22.0
var mult := 1.0                  # of weapon damage
var colour := STEEL
var hit := {}                    # enemy ids it is done with
var gone := 0.0
var hang := 0.0                  # s it hangs once it stops (Still Life)
var own := false                 # a strike of yours goes on as this one: its hits fill the combo timer...
var lands := {}                  # ...and the first counts for the strike, if the blade missed (MeleeCombo.flew_on)
var _hanging := false
var _again := {}                 # enemy id -> s until it cuts them again
var _mat := ShaderMaterial.new()


func _ready() -> void:
	add_to_group("Cut")
	_mat.shader = SHADER
	_mat.set_shader_parameter("tint", colour)
	_mat.set_shader_parameter("ring", ring)
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh() if ring else _arc_mesh()
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-reach, -2, -reach), Vector3(reach * 2.0, 4, reach * 2.0)) if ring else AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	add_child(mi)
	if not ring:
		_turn()
	gone = from_r
	_show()


## Its mesh, the way it goes.
func _turn() -> void:
	var flat := dir.cross(Vector3.UP).normalized()
	if absf(side.y) > STEEP and flat != Vector3.ZERO:       # a chop leans over: seen end on it was a line down the middle of the screen
		side = flat * (signf(side.dot(flat)) if absf(side.dot(flat)) > 0.01 else 1.0) * sqrt(1.0 - STEEP * STEEP) + Vector3.UP * STEEP * signf(side.y)
	var x := (side - dir * side.dot(dir)).normalized()
	if x.y < -0.01:
		x = -x                                       # (which end is up makes no difference)
	global_basis = Basis(x, (-dir).cross(x).normalized(), -dir).scaled_local(Vector3(half / HALF, 1, 1))


func _physics_process(delta: float) -> void:
	if _hanging:
		_hold(delta)
		return
	var was := gone
	gone = minf(gone + speed * delta, reach)
	var over := gone >= reach
	if ring:
		_roll(was)
	else:
		var to := global_position + dir * (gone - was)
		var q := PhysicsRayQueryParameters3D.create(global_position, to + dir * 0.2, 1)
		var wall := get_world_3d().direct_space_state.intersect_ray(q)
		_fly(global_position, to if wall.is_empty() else wall.position)
		global_position = to
		if not wall.is_empty() and wall.normal.y > FLOOR and dir.y > -DIVE:
			dir = dir.slide(wall.normal).normalized()        # aimed low, it still reaches whoever stands further on
			global_position = wall.position + wall.normal * SKIM
			_turn()
		elif not wall.is_empty():
			FX.burst(get_parent(), wall.position, colour, 8, 3.0, 0.09, -4.0, 0.3)
			over = true
			if hang > 0.0:
				global_position = wall.position - dir * 0.1
	if over and not lands.is_empty():
		lands = {}
		by.missed()
	if over and hang > 0.0:
		_stay()
		return
	if over:
		queue_free()
		return
	_show()


func _show() -> void:
	_mat.set_shader_parameter("radius", gone)
	_mat.set_shader_parameter("fade", 1.0 - smoothstep(1.0 - FADE, 1.0, gone / maxf(reach, 0.01)))


## It stops, and hangs. Whoever it has just hit has a moment to leave.
func _stay() -> void:
	_hanging = true
	mult *= by.HANG_K
	for id in hit:
		_again[id] = by.HANG_AGAIN
	hit = {}
	_mat.set_shader_parameter("still", 1.0)
	_mat.set_shader_parameter("radius", gone)
	_mat.set_shader_parameter("fade", 1.0)
	by.hung(self)


func _hold(delta: float) -> void:
	hang -= delta
	_mat.set_shader_parameter("fade", clampf(hang / 0.5, 0.0, 1.0))
	if hang <= 0.0:
		queue_free()
		return
	for id in _again.keys():
		_again[id] -= delta * by.pace()
		if _again[id] <= 0.0:
			_again.erase(id)
	hit = _again.duplicate()                         # (_foes passes over these)
	if ring:
		_roll(gone)
	else:
		_fly(global_position - dir * DEEP, global_position + dir * DEEP)
	for id in hit:
		if not _again.has(id):
			_again[id] = by.HANG_AGAIN


func _fly(a: Vector3, b: Vector3) -> void:
	var across := Vector2(side.x, side.z) * half
	var mid := Vector2(b.x, b.z)
	for e: Enemy in _foes():
		var at := Vector2(e.global_position.x, e.global_position.z)
		var r := e.body_radius + 0.25
		# the blade's line swept from a to b, close enough at 0.4 m a frame to test at both ends and between
		for k: float in [0.0, 0.5, 1.0]:
			var c := Vector2(a.x, a.z).lerp(mid, k)
			if Geometry2D.get_closest_point_to_segment(at, c - across, c + across).distance_to(at) <= r:
				_meet(e, dir)
				break


func _roll(was: float) -> void:
	for e: Enemy in _foes():
		var to := e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d - e.body_radius <= gone and d + e.body_radius >= was - 0.1:
			_meet(e, to.normalized() if d > 0.05 else dir)


## Living enemies it hasn't met whose bodies its line passes through.
func _foes() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("Enemy"):
		var e := n as Enemy
		if e == null or e.is_dead or e.newborn() or e.collision_layer == 0 or hit.has(e.get_instance_id()):
			continue
		var foot := e.global_position.y
		if global_position.y >= foot - REACH_UP and global_position.y <= foot + e.body_height + REACH_UP:
			out.append(e)
	return out


func _meet(e: Enemy, way: Vector3) -> void:
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, e.center(), 1)).is_empty():
		return                                       # behind a wall: it may still come round
	hit[e.get_instance_id()] = true
	by.touch(e, mult, way)
	if not own or _hanging:
		return
	if lands.is_empty():
		by.p.melee.refill()
	else:
		by.p.melee.flew_on(lands)
		lands = {}


## A crescent, flat along the way it flies, with a thin upright edge so it still shows seen from behind.
## UV.y 1 at the edge that cuts to 0 behind it, UV.x along it.
static func _arc_mesh() -> ArrayMesh:
	if _arc != null:
		return _arc
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SLICES:
		var p: Array = []
		for j in 2:
			var u := float(i + j) / SLICES
			var a := (u * 2.0 - 1.0) * deg_to_rad(82.0)
			var thick := cos(a)
			var tip := Vector3(sin(a) * HALF / sin(deg_to_rad(82.0)), BOW * (thick - 0.5), -thick * BULGE)
			p.append([u, tip, tip + Vector3(0, -0.12 * thick, 0.62 * thick), Vector3.UP * 0.13 * thick])
		_quad(st, p[0][0], p[1][0], p[0][1], p[1][1], p[0][2], p[1][2])
		_quad(st, p[0][0], p[1][0], p[0][1], p[1][1], p[0][1] + p[0][3], p[1][1] + p[1][3])
		_quad(st, p[0][0], p[1][0], p[0][1], p[1][1], p[0][1] - p[0][3], p[1][1] - p[1][3])
	_arc = st.commit()
	return _arc


## A ring of radius 1; the shader sets how far out it is.
static func _ring_mesh() -> ArrayMesh:
	if _ring != null:
		return _ring
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RING_SLICES:
		var u := float(i) / RING_SLICES
		var w := float(i + 1) / RING_SLICES
		var a := Vector3(sin(u * TAU), 0, cos(u * TAU))
		var b := Vector3(sin(w * TAU), 0, cos(w * TAU))
		_quad(st, u, w, a, b, a, b)
		for up: float in [0.075, -0.075]:
			_quad(st, u, w, a, b, a + Vector3.UP * up, b + Vector3.UP * up)
	_ring = st.commit()
	return _ring


static func _quad(st: SurfaceTool, u: float, w: float, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Array in [[u, 1.0, a], [w, 1.0, b], [u, 0.0, c], [u, 0.0, c], [w, 1.0, b], [w, 0.0, d]]:
		st.set_uv(Vector2(v[0], v[1]))
		st.add_vertex(v[2])
