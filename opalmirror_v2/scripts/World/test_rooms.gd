extends Node3D
class_name TestRooms
## Sandbox: five Sandstone rooms in a row, each built round one movement idea, for Drayton to play and
## rate before any of them is dressed and joins the generator (notes/world-movement.md, "Sandstone test rooms").
## Far from the floor, with their own navigation. F1 > World jumps to each one and puts a fight in it.
## Every room is 34 m square, 11 m high, entered at height 0 from the south and left to the north. Blue-grey
## pieces are the ones to move on; sand is plain floor, brown is wall.

const ROOMS := [
	{"name": "Dune bowl", "idea": "Slide down any side into the fight", "floor": -3.0},
	{"name": "Low arches", "idea": "Slide under a sunken arch to get to the middle", "floor": 0.0},
	{"name": "The island", "idea": "Dash the moat to get to the fight, and again to leave", "floor": 0.0},
	{"name": "The obelisk", "idea": "Kick off the obelisk onto the broken ring, then drop on the fight", "floor": 0.0,
		"fight": [Vector3(0, 0, -7.5), Vector3(8, 0, 0), Vector3(-8, 0, 0), Vector3(-9.5, 0, 1.5), Vector3(-9.5, 0, -1.5)]},
	{"name": "The crossing", "idea": "Dash over the middle, slide down, come back under your own ramp", "floor": 0.0,
		"fight": [Vector3(0, 0, 0), Vector3(8, 0, 1), Vector3(-8, 0, -2), Vector3(-9, 0, 1), Vector3(-7, 0, 3)]},
]
const HALF := 17.0              # wall to middle
const PITCH := 40.0             # room to room (a 4 m passage and two 1 m walls between them)
const TOP := 11.0               # ceiling
const BASE := -5.0              # everything solid goes down to here
const DOOR := 1.8               # half a doorway (3.6 m, a hallway's width)
const DOOR_H := 3.4
const SLOPE := 6.4              # length of a 3 m drop at 25 degrees
const ARCH_H := 1.5             # a low way through: you have to slide or crouch
const FIGHT := ["sentry", "burrower", "scarab", "scarab", "scarab"]
const SPOTS := [Vector3(0, 0, -4), Vector3(3.5, 0, 2), Vector3(-4, 0, -2), Vector3(-3, 0, 1), Vector3(-1.5, 0, -1.5)]
## The fallen arches, south side first and round: [crown height (m), sideways tilt, forward lean, turn (degrees),
## shift along its side (m)]. Under the crown you have to slide (you stand 2.3 m, and are 1.3 m low).
const FALLEN := [[1.75, 11.0, -8.0, 5.0, 0.3], [1.85, -15.0, 9.0, -8.0, -0.5], [1.75, 9.0, 13.0, -5.0, 0.4], [1.8, -13.0, -6.0, 9.0, 0.2]]
const ARCH_SCALE := Vector3(1.5, 1.5, 1.25)     # of the kit's great arch: only the top of it shows
const ARCH_CROWN := 4.01                        # its springing to the underside of its crown, before scaling

var room := -1                  # the one the player is in
var _nav := NavigationRegion3D.new()
var _roof := Node3D.new()       # ceilings and lights: not part of the navigation
var _sand: Material
var _wall: Material
var _move: Material
var _ruin: RuinBuilder          # the floors' stone and kit pieces, for the rooms past the plain stage
var _at := Vector3.ZERO         # the middle of the room being built


func build() -> void:
	name = "TestRooms"
	add_child(_nav)
	add_child(_roof)
	_sand = MovementRange._grid_mat(Color(0.46, 0.38, 0.27), Color(0.58, 0.49, 0.35))
	_wall = MovementRange._grid_mat(Color(0.31, 0.23, 0.17), Color(0.4, 0.31, 0.23))
	_move = MovementRange._grid_mat(Color(0.33, 0.42, 0.48), Color(0.5, 0.62, 0.68))
	_ruin = RuinBuilder.new()
	var stone := Node3D.new()                     # (it places its pieces in world space)
	stone.top_level = true
	_nav.add_child(stone)
	_ruin.solid = stone
	_ruin.roof = stone
	_ruin.props = stone
	_ruin.theme = LevelTheme.THEMES[0]
	_ruin._ramp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plain := [_sand, _wall]
	for i in ROOMS.size():
		_at = middle(i)
		_sand = _ruin._mat("floor", "Ground103") if i == 1 else plain[0]
		_wall = _ruin._mat("wall", "Bricks076A") if i == 1 else plain[1]
		_shell(i, 1.5 if i == 1 else 2.6)
		match i:
			0: _bowl()
			1: _arches()
			2: _island()
			3: _obelisk()
			4: _crossing()
	_ruin._commit()
	_bake()
	await get_tree().physics_frame                # (torches look for the stone they hang on)
	await get_tree().physics_frame
	_ruin.place_torches(get_world_3d().direct_space_state)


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
		var spots: Array = ROOMS[room].get("fight", SPOTS)
		for k in FIGHT.size():
			out.append([FIGHT[k], middle(room) + Vector3(spots[k]) + Vector3.UP * (float(ROOMS[room].floor) + 0.1)])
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
func _shell(i: int, light: float) -> void:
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
			l.light_energy = light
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


## A fighting ring under a crossing that fell in: four great piers, broken off, and the tops of the four arches
## they carried, come down whole between them. Each arch lies tilted and half buried, with its stones heaped at
## both ends; you slide under it. Each corner of the ring is a wide gap on foot. (Drayton, Dec 22 2026: the arches
## should belong to the level, then "it should look like a bigger arch top that crumbled down", with rubble at the
## corners and not so parallel with the ground.) In the floors' own stone, from the same kit pieces.
func _arches() -> void:
	_box(-HALF, -HALF, HALF, HALF, 0, BASE, _sand)
	var b := _ruin
	b._room = {"wall": "Bricks076A", "floor": "Ground103"}
	b._group = "test_arches"
	b._ruin = 2
	b._wear.seed = 11
	for turn in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, turn * PI / 2.0)
		var along := Vector3(1, 0, 0).rotated(Vector3.UP, turn * PI / 2.0)
		var f: Array = FALLEN[turn]
		var mid := _at + out * 9.5 + along * float(f[4])
		_fallen_arch(mid, Basis(along, Vector3.UP, out), f)
		for s: float in [-1.0, 1.0]:
			_pile(mid + along * s * 5.0 + out * 0.4, 1.3)
			_pile(mid + along * s * 4.7 - out * 1.1, 0.8)
		# the pier on this side's right, broken off at its own height, its stones round its foot
		var p := _at + (out + along) * 12.2
		var stump: float = [3.2, 5.4, 2.4, 4.2][turn]
		b._kit("great_pier_base", Transform3D(Basis(), p), "none")
		b._kit("great_pier_shaft", Transform3D(Basis().scaled(Vector3(1, stump, 1)), p + Vector3.UP * 1.1), "none")
		b._kit("great_pier_broken_" + "abca"[turn], Transform3D(Basis(Vector3.UP, turn * 1.3), p + Vector3.UP * (1.1 + stump)), "none")
		var col := CylinderShape3D.new()
		col.radius = 1.15
		col.height = stump + 2.2
		b._bodies.append([col, Transform3D(Basis(), p + Vector3.UP * col.height * 0.5)])
		_pile(p - along * 1.9 + out * 0.6, 0.9)
		_pile(p + along * 0.8 - out * 2.0, 0.7)
		b._torch(p, -out - along, 2.6)
		for s: float in [-1.0, 1.0]:
			b._torch(_at + out * HALF + along * s * 6.0, -out)


## The top of a great arch lying where it fell: `f` is its line of FALLEN, `side` its side of the ring (x along it,
## z out). It turns about the underside of its crown, so that ends up at the height given.
func _fallen_arch(mid: Vector3, side: Basis, f: Array) -> void:
	var turn := side * Basis(Vector3.UP, deg_to_rad(f[3])) * Basis(Vector3.BACK, deg_to_rad(f[1])) * Basis(Vector3.RIGHT, deg_to_rad(f[2]))
	var at := mid + Vector3.UP * float(f[0]) - turn * Vector3(0, ARCH_CROWN * ARCH_SCALE.y, 0)
	_ruin._kit("great_arch", Transform3D(turn * Basis.from_scale(ARCH_SCALE), at), "none")
	var faces := PackedVector3Array()                            # (a stretched collision shape misbehaves: stretch its points)
	for v: Vector3 in _ruin._faces["great_arch"]:
		faces.append(v * ARCH_SCALE)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	_ruin._bodies.append([sh, Transform3D(turn, at), "great_arch"])


## A heap of an arch's stones, `r` across from its middle: the biggest sunk in the middle, one lying over them,
## smaller ones tumbled out round it.
func _pile(at: Vector3, r: float) -> void:
	var w := _ruin._wear
	var n := roundi(r * 7.0)
	var a0 := w.randf() * TAU
	for i in n + 2:
		var inner := i >= n                                       # (the last two: in the middle, one on the other)
		var a := a0 + TAU * i / n + w.randf_range(-0.3, 0.3)
		var size := w.randf_range(1.5, 1.9) * minf(r, 1.1) if inner else w.randf_range(0.7, 1.35)
		var piece: String = RuinBuilder.STONES[w.randi() % 3] if w.randf() < 0.8 else "rubble_slab"
		var p := at + Vector3(cos(a), 0, sin(a)) * (w.randf_range(0.0, 0.25) if inner else r * w.randf_range(0.55, 1.05))
		p.y += (0.45 * r if i == n + 1 else -0.12) if inner else w.randf_range(-0.2, -0.05)
		var lie := Basis(Vector3.UP, w.randf() * TAU) * Basis(Vector3.RIGHT, w.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, w.randf_range(-0.3, 0.3))
		_ruin._kit(piece, Transform3D(lie * Basis.from_scale(Vector3.ONE * size), p))


## The fight stands on an island in a dry moat 3 m deep: 6.5 m to dash from either doorway, stones to hop at the
## corners, and two ramps back up. (Its first version ran the platforms round the walls. Drayton: "when platforms
## are on the edges of rooms they don't get used much".)
func _island() -> void:
	_box(-HALF, -HALF, HALF, HALF, -3, BASE, _sand)
	_box(-7.5, -7.5, 7.5, 7.5, 0, -3, _sand)
	for turn in [0, 2]:
		_turned(turn, -4, 14, 4, HALF, 0, -3, _move)
	for turn in 4:
		_turned(turn, 9, 10, 12, 13, 0, -3, _move)
	for turn in [1, 3]:
		var foot := 7.5 + SLOPE
		_turned_slab(turn, [Vector3(-2, -3, foot), Vector3(2, -3, foot), Vector3(2, 0, 7.5), Vector3(-2, 0, 7.5)], _sand)


## One great stone in the middle of the fight, set cornerwise, and four broken blocks round it, 2.8 m high: too
## high to jump to. Run past the stone, jump at it and kick off, and you land on the block beside you. (Drayton
## turned down the first wall jump room, pairs of fins to climb like a chimney.)
func _obelisk() -> void:
	_box(-HALF, -HALF, HALF, HALF, 0, BASE, _sand)
	_turned(0.5, -3, -3, 3, 3, 8.0, 0, _move)
	for turn in 4:
		_turned(turn + 0.5, -3, 6.8, 3, 9.2, 2.8, 0, _sand)


## A broken bridge through the middle: up a ramp, dash the gap over the fight, slide down the far side, and back
## through a low arch under either half. The fight has open floor on both sides, joined through the gap.
func _crossing() -> void:
	const W := 2.2                                               # (narrow, so both sides show from the doorway)
	_box(-HALF, -HALF, HALF, HALF, 0, BASE, _sand)
	for turn in [0, 2]:
		_turned_slab(turn, [Vector3(-W, 0, 8.5 + SLOPE), Vector3(W, 0, 8.5 + SLOPE), Vector3(W, 3, 8.5), Vector3(-W, 3, 8.5)], _move)
		_turned(turn, -W, 3.5, W, 4.3, ARCH_H, 0, _sand)
		_turned(turn, -W, 7.7, W, 8.5, ARCH_H, 0, _sand)
		_turned(turn, -W, 3.5, W, 8.5, 3, ARCH_H, _move)


# ---------------- plain pieces ----------------

func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## A box from corner to corner (x and z from the room's middle), from height `lo` up to `hi`.
func _box(x0: float, z0: float, x1: float, z1: float, hi: float, lo: float, mat: Material, into: Node3D = _nav) -> void:
	_slab([Vector3(x0, hi, z0), Vector3(x1, hi, z0), Vector3(x1, hi, z1), Vector3(x0, hi, z1)], mat, lo, into)


## The same box for each side of the room: written for the south side (x along it, z out to the wall).
func _turned(turn: float, x0: float, z0: float, x1: float, z1: float, hi: float, lo: float, mat: Material) -> void:
	_turned_slab(turn, [Vector3(x0, hi, z0), Vector3(x1, hi, z0), Vector3(x1, hi, z1), Vector3(x0, hi, z1)], mat, lo)


func _turned_slab(turn: float, top: Array, mat: Material, lo: float = BASE) -> void:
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
