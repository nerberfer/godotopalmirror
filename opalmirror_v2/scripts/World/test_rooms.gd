extends Node3D
class_name TestRooms
## Sandbox: five plain Sandstone rooms in a row, each built round one movement idea, for Drayton to play and
## rate before any of them is dressed and joins the generator (notes/world-movement.md, "Sandstone test rooms").
## Far from the floor, with their own navigation. F1 > World jumps to each one and puts a fight in it.
## Every room is 34 m square, 11 m high, entered at height 0 from the south and left to the north. Blue-grey
## pieces are the ones to move on; sand is plain floor, brown is wall.

const ROOMS := [
	{"name": "Dune bowl", "idea": "Slide down any side into the fight", "floor": -3.0},
	{"name": "Low arches", "idea": "Slide under an arch to get to the middle", "floor": 0.0},
	{"name": "Broken causeway", "idea": "Dash the wide gaps, jump the short ones, drop on the fight", "floor": -3.0},
	{"name": "Slot canyon", "idea": "Kick up a slot to the ledge, then drop on the fight", "floor": 0.0},
	{"name": "The loop", "idea": "Ramp, dash gap, slide, low arch: lap it without stopping", "floor": 0.0},
]
const HALF := 17.0              # wall to middle
const PITCH := 40.0             # room to room (a 4 m passage and two 1 m walls between them)
const TOP := 11.0               # ceiling
const BASE := -5.0              # everything solid goes down to here
const DOOR := 1.8               # half a doorway (3.6 m, a hallway's width)
const DOOR_H := 3.4
const SLOPE := 6.4              # length of a 3 m drop at 25 degrees
const ARCH_H := 1.5             # an arch you have to slide or crouch under
const FIGHT := [["sentry", Vector3(0, 0, -4)], ["burrower", Vector3(3.5, 0, 2)],
	["scarab", Vector3(-4, 0, -2)], ["scarab", Vector3(-3, 0, 1)], ["scarab", Vector3(-1.5, 0, -1.5)]]

var room := -1                  # the one the player is in
var _nav := NavigationRegion3D.new()
var _roof := Node3D.new()       # ceilings and lights: not part of the navigation
var _sand: Material
var _wall: Material
var _move: Material
var _at := Vector3.ZERO         # the middle of the room being built


func build() -> void:
	name = "TestRooms"
	add_child(_nav)
	add_child(_roof)
	_sand = MovementRange._grid_mat(Color(0.46, 0.38, 0.27), Color(0.58, 0.49, 0.35))
	_wall = MovementRange._grid_mat(Color(0.31, 0.23, 0.17), Color(0.4, 0.31, 0.23))
	_move = MovementRange._grid_mat(Color(0.33, 0.42, 0.48), Color(0.5, 0.62, 0.68))
	for i in ROOMS.size():
		_at = middle(i)
		_shell(i)
		match i:
			0: _bowl()
			1: _arches()
			2: _causeway()
			3: _canyon()
			4: _loop()
	_bake()


## The middle of room i, at doorway height.
func middle(i: int) -> Vector3:
	return global_position + Vector3(0, 0, -PITCH * i)


## Where you stand on arriving in room i: just inside its south doorway, facing the middle.
func entrance(i: int) -> Vector3:
	return middle(i) + Vector3(0, 1.1, HALF - 1.6)


## A Sandstone fight on the open middle of the room the player is in: [enemy kind, spot] each.
func fight_spots() -> Array:
	var out: Array = []
	if room >= 0:
		for f in FIGHT:
			out.append([f[0], middle(room) + Vector3(f[1]) + Vector3.UP * (float(ROOMS[room].floor) + 0.1)])
	return out


func _physics_process(_delta: float) -> void:
	var p := get_tree().get_first_node_in_group("Player") as Node3D
	if p == null:
		return
	var l := p.global_position - global_position
	var i := roundi(-l.z / PITCH)
	if absf(l.x) > HALF + 1.0 or absf(l.y) > 20.0 or i < 0 or i >= ROOMS.size():
		room = -1
	elif i != room and absf(l.z + PITCH * i) < HALF:
		room = i
		get_tree().call_group("HUD", "show_message", "%d. %s\n%s" % [i + 1, ROOMS[i].name, ROOMS[i].idea])


# ---------------- the rooms ----------------

## Walls, ceiling, doorways, the passage north and even light.
func _shell(i: int) -> void:
	var h := HALF
	_box(-h - 1, -h - 1, -h, h + 1, TOP, BASE, _wall)
	_box(h, -h - 1, h + 1, h + 1, TOP, BASE, _wall)
	for s: float in [-1.0, 1.0]:
		var a := minf(s * h, s * (h + 1))
		if (s > 0.0 and i == 0) or (s < 0.0 and i == ROOMS.size() - 1):
			_box(-h, a, h, a + 1, TOP, BASE, _wall)               # the row's two ends are shut
			continue
		_box(-h, a, -DOOR, a + 1, TOP, BASE, _wall)
		_box(DOOR, a, h, a + 1, TOP, BASE, _wall)
		_box(-DOOR, a, DOOR, a + 1, TOP, DOOR_H, _wall)
		_box(-DOOR, a, DOOR, a + 1, 0, BASE, _sand)
	if i < ROOMS.size() - 1:
		var z := -h - 1.0
		_box(-DOOR, z - 4, DOOR, z, 0, BASE, _sand)
		_box(-DOOR - 1, z - 4, -DOOR, z, DOOR_H, BASE, _wall)
		_box(DOOR, z - 4, DOOR + 1, z, DOOR_H, BASE, _wall)
		_box(-DOOR - 1, z - 4, DOOR + 1, z, DOOR_H + 0.5, DOOR_H, _wall, _roof)
	_box(-h - 1, -h - 1, h + 1, h + 1, TOP + 0.5, TOP, _wall, _roof)
	for x: float in [-9.0, 9.0]:
		for z: float in [-9.0, 9.0]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.88, 0.7)
			l.light_energy = 2.6
			l.omni_range = 26.0
			l.omni_attenuation = 0.8
			_roof.add_child(l)
			l.global_position = _at + Vector3(x, 8.0, z)


## A 3 m deep bowl: 14 m of flat floor, a slope to slide on every side, a rim to run round.
func _bowl() -> void:
	var foot := 7.4                                              # corners: the flats are 7.2 m out
	var top := foot + SLOPE
	_box(-HALF, -HALF, HALF, HALF, -3, BASE, _sand)
	for k in 16:
		var d0 := Vector2.from_angle(TAU * k / 16.0)
		var d1 := Vector2.from_angle(TAU * (k + 1) / 16.0)
		_slab([_v(d0 * foot, -3), _v(d1 * foot, -3), _v(d1 * top, 0), _v(d0 * top, 0)], _move)
		var q0 := d0 * HALF / maxf(absf(d0.x), absf(d0.y))       # (the rim runs out to the square walls)
		var q1 := d1 * HALF / maxf(absf(d1.x), absf(d1.y))
		_slab([_v(d0 * top, 0), _v(d1 * top, 0), _v(q1, 0), _v(q0, 0)], _sand)


## A fighting ring with a wall round it. Each side has one low arch, each corner a wide gap on foot.
func _arches() -> void:
	_box(-HALF, -HALF, HALF, HALF, 0, BASE, _sand)
	for turn in 4:
		for s: float in [-1.0, 1.0]:
			_turned(turn, minf(s * 2.0, s * 5.0), 8.0, maxf(s * 2.0, s * 5.0), 9.2, 3.2, 0.0, _wall)
		_turned(turn, -2.0, 8.0, 2.0, 9.2, 3.2, ARCH_H, _move)


## A broken walkway round the walls, 3 m over the fight: wide gaps (7 m) and short ones (4 m) by turns.
func _causeway() -> void:
	var w := HALF - 4.5
	_box(-HALF, -HALF, HALF, HALF, -3, BASE, _sand)
	for turn in 4:
		_turned(turn, -3.0, w, 3.0, HALF, 0, -3, _move)          # the middle of a side
		_turned(turn, 7.0, w, HALF, HALF, 0, -3, _move)          # the corner on its right: 4 m along
		if turn % 2 == 1:                                         # a way back up on two sides
			var foot := w - SLOPE
			_turned_slab(turn, [Vector3(-2, -3, foot), Vector3(2, -3, foot), Vector3(2, 0, w), Vector3(-2, 0, w)], _sand)
		_turned(turn, w, 10.0, HALF, w, 0, -3, _move)            # (the corner's other leg: 7 m along)


## A ledge 3 m up round three sides. Slots between pairs of fins to kick up; one ramp for the walk back.
func _canyon() -> void:
	_box(-HALF, -HALF, HALF, HALF, 0, BASE, _sand)
	var top := 3.0
	_box(-HALF, -HALF, -12, HALF, top, 0, _sand)
	_box(12, -HALF, HALF, 8.0 - SLOPE, top, 0, _sand)
	_slab([_v(Vector2(12, 8.0 - SLOPE), top), _v(Vector2(HALF, 8.0 - SLOPE), top), _v(Vector2(HALF, 8), 0), _v(Vector2(12, 8), 0)], _sand)
	_box(-12, -HALF, -DOOR, -13, top, 0, _sand)
	_box(DOOR, -HALF, 12, -13, top, 0, _sand)
	_box(-DOOR, -HALF, DOOR, -13, top, top - 0.4, _sand)         # a bridge over the way out
	for spot in [[-1.0, 5.0], [-1.0, -5.0], [1.0, -5.0]]:
		for side: float in [-1.0, 1.0]:
			var z: float = spot[1] + side * 1.5
			var s: float = spot[0]
			_box(minf(s * 12.0, s * 9.0), z - 0.2, maxf(s * 12.0, s * 9.0), z + 0.2, 5.5, 0, _move)


## One lap round an open middle: up a ramp, along a deck, dash a gap, slide down, under an arch, and round.
func _loop() -> void:
	var w := HALF - 4.5
	_box(-HALF, -HALF, HALF, HALF, 0, BASE, _sand)
	_slab([_v(Vector2(-HALF, 8), 0), _v(Vector2(-w, 8), 0), _v(Vector2(-w, 8 - SLOPE), 3), _v(Vector2(-HALF, 8 - SLOPE), 3)], _move)
	_box(-HALF, -HALF, -w, 8 - SLOPE, 3, 0, _sand)
	_box(-w, -HALF, -3.5, -w, 3, 0, _sand)
	_box(3.5, -HALF, w, -w, 3, 0, _sand)
	_box(w, -HALF, HALF, -6, 3, 0, _sand)
	_slab([_v(Vector2(w, -6), 3), _v(Vector2(HALF, -6), 3), _v(Vector2(HALF, -6 + SLOPE), 0), _v(Vector2(w, -6 + SLOPE), 0)], _move)
	_box(w, 5.0, HALF, 6.2, 3.2, ARCH_H, _move)
	_box(w - 1.0, 5.0, w, 6.2, 3.2, 0, _wall)                    # the arch's inner foot


# ---------------- plain pieces ----------------

func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## A box from corner to corner (x and z from the room's middle), from height `lo` up to `hi`.
func _box(x0: float, z0: float, x1: float, z1: float, hi: float, lo: float, mat: Material, into: Node3D = _nav) -> void:
	_slab([Vector3(x0, hi, z0), Vector3(x1, hi, z0), Vector3(x1, hi, z1), Vector3(x0, hi, z1)], mat, lo, into)


## The same box for each side of the room: written for the south side (x along it, z out to the wall).
func _turned(turn: int, x0: float, z0: float, x1: float, z1: float, hi: float, lo: float, mat: Material) -> void:
	_turned_slab(turn, [Vector3(x0, hi, z0), Vector3(x1, hi, z0), Vector3(x1, hi, z1), Vector3(x0, hi, z1)], mat, lo)


func _turned_slab(turn: int, top: Array, mat: Material, lo: float = BASE) -> void:
	_slab(top.map(func(p: Vector3): return p.rotated(Vector3.UP, turn * PI / 2.0)), mat, lo)


## A solid with a flat or sloping top (its corners in order), straight sides and a level bottom at `lo`.
func _slab(top: Array, mat: Material, lo: float = BASE, into: Node3D = _nav) -> void:
	var low := top.map(func(p: Vector3): return Vector3(p.x, lo, p.z))
	var mid := Vector3.ZERO
	for p: Vector3 in top + low:
		mid += p / (top.size() * 2.0)
	var faces: Array = [top, low]
	for k in top.size():
		var n := (k + 1) % top.size()
		faces.append([top[k], top[n], low[n], low[k]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in faces:
		var normal := (Vector3(f[1]) - Vector3(f[0])).cross(Vector3(f[2]) - Vector3(f[0])).normalized()
		var out := normal.dot(Vector3(f[0]) - mid) > 0.0
		st.set_normal(normal if out else -normal)
		for k in range(1, f.size() - 1):
			for c in ([0, k + 1, k] if out else [0, k, k + 1]):   # (Godot's front faces run clockwise)
				st.add_vertex(f[c])
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	body.add_child(mi)
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(top + low)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	into.add_child(body)
	body.global_position = _at


## The same walker as the floors' navigation (Dungeon._ready_ruin).
func _bake() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	_nav.navigation_mesh = nm
	_nav.bake_navigation_mesh(false)
