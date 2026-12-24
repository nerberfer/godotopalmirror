class_name HubSlam
extends AnimatableBody3D
## A great stone set in the wall of the hub course that slams out across the narrow walk, holds, and draws back (Drayton, Dec 23
## 2026, picked it over arms turning round a pier, whose throw was "way too strong for how it is moving"). They go one after the
## other, so that a run begun as the first draws back takes you past all of them. It shudders and glows red just before.

const PERIOD := 1.8
const WARN := 0.4                # s it shudders before it comes
const OUT := 0.1                 # s it takes to cross
const HOLD := 0.22
const BACK := 0.4
const REST := 3.3                # m from the middle its face waits
const FAR := -1.3                # ... and where it stops, past the middle
const SIZE := Vector3(1.5, 1.9, 7.4)      # along the course, up, into the wall
const THROW := 11.0
const HEARD := 24.0              # m

var t := 0.0
var _lag := 0.0
var _side := 1.0
var _mid := Vector3.ZERO         # the walk's middle in front of it
var _way := Vector3.RIGHT        # out of its wall, across the walk
var _shape := CollisionShape3D.new()
var _glow := StandardMaterial3D.new()
var _hit := 0.0
var _was := 0.0


## `s`: where on the course, `side`: 1 the outer wall, -1 the inner, `lag`: s after the first.
func setup(s: float, side: float, lag: float, b: RuinBuilder) -> void:
	_lag = lag
	_side = side
	_mid = RuinHub.at(s, 0.0, RuinHub.LOW + SIZE.y * 0.5 + 0.06)
	_way = (RuinHub.at(s) - RuinHub.at(s, side)).normalized()
	var turn := Basis(_way.cross(Vector3.UP), Vector3.UP, -_way)        # its face looks along -z
	transform = Transform3D(turn, _mid - _way * (REST + SIZE.z * 0.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := -SIZE.z * 0.5
	for k in 5:
		var long := SIZE.z / 5.0
		for up: float in [-1.0, 1.0]:
			RuinBlocks.block(st, Transform3D(Basis(), Vector3(0, up * SIZE.y * 0.25, face + (k + 0.5) * long)), Vector3(SIZE.x, SIZE.y * 0.5 - 0.02, long - 0.02))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = b._mat("block", "Bricks095").duplicate()
	(mi.material_override as StandardMaterial3D).uv1_world_triplanar = false
	add_child(mi)
	var bands := SurfaceTool.new()                     # iron round its head
	bands.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [0.16, 1.3]:
		RuinBlocks.block(bands, Transform3D(Basis(), Vector3(0, 0, face + z)), Vector3(SIZE.x + 0.1, SIZE.y + 0.08, 0.2))
	var iron := MeshInstance3D.new()
	iron.mesh = bands.commit()
	iron.material_override = b._iron_kit_mat()
	add_child(iron)
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for x: float in [-0.36, 0.36]:                     # two slits that light up
		var slit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, SIZE.y * 0.6, 0.06)
		slit.mesh = box
		slit.material_override = _glow
		add_child(slit)
		slit.position = Vector3(x, 0, face - 0.01)
	var form := BoxShape3D.new()
	form.size = SIZE
	_shape.shape = form
	add_child(_shape)


## Where in its round it is, s, `ahead` s from now: 0 as it starts to come.
func _at(ahead: float) -> float:
	return fposmod(t + ahead - _lag, PERIOD)


## How far its face is from the walk's middle on its own side, `ahead` s from now.
func face(ahead: float = 0.0) -> float:
	var u := _at(ahead)
	if u < OUT:
		return lerpf(REST, FAR, (u / OUT) * (u / OUT))
	if u < OUT + HOLD:
		return FAR
	return lerpf(FAR, REST, smoothstep(0.0, 1.0, minf((u - OUT - HOLD) / BACK, 1.0)))


## Whether it is over a point (feet) `ahead` s from now.
func hits(feet: Vector3, ahead: float = 0.0, slack: float = 0.35) -> bool:
	var to := feet - _mid
	return absf(to.dot(global_transform.basis.x)) < SIZE.x * 0.5 + slack and -to.dot(_way) > face(ahead) - slack \
			and to.y < SIZE.y * 0.5 - 0.1 and to.y > -SIZE.y * 0.5 - 1.6


func _physics_process(delta: float) -> void:
	t += delta
	_hit -= delta
	var u := _at(0.0)
	var warn := clampf((u - (PERIOD - WARN)) / WARN, 0.0, 1.0)
	var hot := 1.0 if u < OUT + HOLD else warn
	_glow.albedo_color = Color(0.1, 0.05, 0.05).lerp(Color(1.0, 0.32, 0.16), hot)
	var shake := Vector3(0, randf_range(-1, 1), 0) * 0.03 * warn + global_transform.basis.x * randf_range(-1, 1) * 0.03 * warn
	global_position = _mid - _way * (face() + 0.12 * warn + SIZE.z * 0.5) + shake
	var p := get_tree().get_first_node_in_group("Player") as Player
	if p == null:
		return
	if _was < OUT and u >= OUT and p.global_position.distance_to(_mid) < HEARD:
		var tip := _mid - _way * FAR
		Sfx.play_at("land_heavy", tip)
		FX.puffs(get_parent(), tip + Vector3.DOWN * 0.7, Color(0.62, 0.5, 0.4), 8, 1.6)
	_was = u
	var feet := p.global_position - Vector3.UP * Player.FEET
	var coming := u < OUT or u > PERIOD - delta * 2.0
	if coming and _hit <= 0.0 and hits(feet, delta * 1.5) and -(feet - _mid).dot(_way) < REST:
		_hit = 0.6
		p.blow_away(_way * THROW, 0.4, 3.0)
		p.add_shake(0.35)
		Sfx.play("land_heavy")
		FX.debris(get_parent(), p.global_position, Color(0.6, 0.48, 0.38), 16, 3.5)
	# (nobody is pressed into it: solid again once it has passed you)
	_shape.disabled = coming or _hit > 0.0
