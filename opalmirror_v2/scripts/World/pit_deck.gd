extends StaticBody3D
class_name PitDeck
## A wooden platform on the wall of a boss's pit (RuinBuilder.pit_decks): the climb out. As the gates slam for the fight it
## shudders and falls apart, so nobody fights the boss from up there; when they rise again a new one slides out of the wall
## (Dungeon._shut_pit; Drayton, Dec 28 2026).

const DEPTH := RuinBuilder.PIT_PLAT_D
const PLANKS := 8
const SHAKE := 0.45           # s it shudders first: time to feel it go
const SPREAD := 0.35          # s between the first piece to fall and the last
const FADE := 0.5             # s a piece takes to go once it has landed
const LIE := 0.9              # ... after lying there this long
const SLIDE := 1.1            # s the new one takes to come out of the wall
const GRAVITY := 16.0

enum { UP, SHAKING, FALLING, GONE, SLIDING }
var state := UP
var _t := 0.0
var _floor := 0.0             # the pit's floor, from the deck's top (m, below it)
var _pieces: Array = []       # [MeshInstance3D, its place, velocity, spin axis * rad/s, falls at (s), landed at (s, -1: not yet)]
var _shapes: Array[CollisionShape3D] = []


## at: the middle of its back edge, on the wall, at its top; along: the wall; inward: into the pit; floor_y: the pit's floor.
func setup(at: Vector3, along: Vector3, inward: Vector3, width: float, floor_y: float, mat: Material) -> void:
	collision_layer = 1
	collision_mask = 0
	var x := along.normalized()
	if x.cross(Vector3.UP).dot(inward) < 0.0:
		x = -x
	global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), at)      # (+Z into the pit)
	_floor = floor_y - at.y
	var long := DEPTH + 0.3
	var mid := Vector3(0, 0, DEPTH * 0.5 - 0.15)
	var w := width / PLANKS
	for k in PLANKS:
		_piece(Transform3D(Basis(), mid + Vector3(-width * 0.5 + w * (k + 0.5), -0.15, 0)), Vector3(w, 0.3, long), mat)
	_shape(Transform3D(Basis(), mid + Vector3.DOWN * 0.15), Vector3(width, 0.3, long))
	for s: float in [-1.0, 1.0]:
		var off := Vector3(s * (width * 0.5 - 0.35), 0, 0)
		var beam := Transform3D(Basis(), mid + off + Vector3.DOWN * 0.45)
		_piece(beam, Vector3(0.3, 0.3, long), mat)
		_shape(beam, Vector3(0.3, 0.3, long))
		var foot := off + Vector3.DOWN * 1.6
		var tip := off + Vector3(0, -0.6, DEPTH - 0.4)
		var up := (tip - foot).normalized()
		var strut := Transform3D(Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)), (foot + tip) * 0.5)
		_piece(strut, Vector3(0.22, foot.distance_to(tip), 0.22), mat)
		_shape(strut, Vector3(0.22, foot.distance_to(tip), 0.22))
	set_physics_process(false)


func _piece(xf: Transform3D, size: Vector3, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	RuinBlocks.block(st, Transform3D.IDENTITY, size)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.transform = xf
	add_child(mi)
	_pieces.append([mi, xf, Vector3.ZERO, Vector3.ZERO, 0.0, -1.0])


func _shape(xf: Transform3D, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.transform = xf
	add_child(cs)
	_shapes.append(cs)


func crumble() -> void:
	if state in [SHAKING, FALLING, GONE]:
		return
	state = SHAKING
	_t = 0.0
	set_physics_process(true)
	_dust(8)


## A new one out of the wall.
func rebuild() -> void:
	if state in [UP, SLIDING]:
		return
	state = SLIDING
	_t = 0.0
	for pc in _pieces:
		pc[0].visible = true
		pc[0].scale = Vector3.ONE
	_slide(0.0)
	set_physics_process(true)


func _slide(k: float) -> void:
	var back := Vector3(0, -0.02 * (1.0 - k), (k - 1.0) * (DEPTH + 0.2))
	for pc in _pieces:
		pc[0].transform = Transform3D(pc[1].basis, pc[1].origin + back)


func _solid(on: bool) -> void:
	for cs in _shapes:
		cs.disabled = not on


func _dust(n: int) -> void:
	for s: float in [-1.0, 0.0, 1.0]:
		FX.puffs(get_parent(), global_transform * Vector3(s * 1.2, -0.3, DEPTH * 0.5), Color(0.55, 0.45, 0.34), n, 1.4, 0.24)


func _physics_process(delta: float) -> void:
	_t += delta
	match state:
		SHAKING:
			for pc in _pieces:
				pc[0].position = pc[1].origin + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.035
			if _t >= SHAKE:
				_break()
		FALLING:
			_fall(delta)
		SLIDING:
			_slide(ease(minf(_t / SLIDE, 1.0), 0.4))
			if _t >= SLIDE:
				_solid(true)
				state = UP
				set_physics_process(false)


func _break() -> void:
	state = FALLING
	_t = 0.0
	_solid(false)
	Sfx.play_at("crumble_block", global_position, 0.0, 0.9)
	_dust(10)
	FX.debris(get_parent(), global_transform * Vector3(0, -0.4, DEPTH * 0.5), Color(0.42, 0.3, 0.2), 14, 2.5, 0.14)
	for pc in _pieces:
		pc[0].transform = pc[1]
		pc[2] = Vector3(randf_range(-0.8, 0.8), randf_range(-0.6, 0.4), randf_range(0.2, 1.4))
		pc[3] = Vector3(randf_range(-3, 3), randf_range(-1.5, 1.5), randf_range(-3, 3))
		pc[4] = randf() * SPREAD
		pc[5] = -1.0


func _fall(delta: float) -> void:
	var left := false
	for pc in _pieces:
		var mi: MeshInstance3D = pc[0]
		if not mi.visible:
			continue
		left = true
		if _t < pc[4]:
			continue
		if pc[5] < 0.0:
			pc[2].y -= GRAVITY * delta
			mi.position += pc[2] * delta
			mi.basis = Basis(pc[3].normalized(), pc[3].length() * delta) * mi.basis
			if mi.position.y <= _floor + 0.15:             # it lies flat where it lands
				mi.position.y = _floor + 0.15
				mi.basis = Basis(Vector3.UP, randf() * TAU) * (Basis(Vector3.RIGHT, PI * 0.5) if pc[1].basis.y.y < 0.99 else Basis())
				pc[5] = _t
				FX.puffs(get_parent(), mi.global_position, Color(0.55, 0.45, 0.34), 4, 1.0, 0.2)
		elif _t > pc[5] + LIE:
			var k: float = 1.0 - (_t - pc[5] - LIE) / FADE
			mi.scale = Vector3.ONE * maxf(k, 0.01)
			mi.visible = k > 0.0
	if not left:
		state = GONE
		set_physics_process(false)
